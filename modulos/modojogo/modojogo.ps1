# Módulo Modo Jogo: ajustes ao vivo, ajustes por jogo, limpador de RAM e timer.
# Carregar este arquivo só define funções e dados. Depende do nucleo\Motor.ps1 já carregado.

if (-not ('MB.ModoJogo' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Runtime.InteropServices;
namespace MB {
    public static class ModoJogo {
        // ----- Topologia da CPU -----
        [DllImport("kernel32.dll", SetLastError = true)]
        static extern bool GetLogicalProcessorInformationEx(int relacao, IntPtr buffer, ref uint tamanho);
        public static byte[] Topologia() {
            uint n = 0;
            GetLogicalProcessorInformationEx(0, IntPtr.Zero, ref n);
            if (n == 0) throw new Win32Exception(Marshal.GetLastWin32Error());
            IntPtr p = Marshal.AllocHGlobal((int)n);
            try {
                if (!GetLogicalProcessorInformationEx(0, p, ref n)) throw new Win32Exception(Marshal.GetLastWin32Error());
                byte[] b = new byte[n]; Marshal.Copy(p, b, 0, (int)n); return b;
            } finally { Marshal.FreeHGlobal(p); }
        }

        // ----- Timer -----
        [StructLayout(LayoutKind.Sequential)]
        struct Throttling { public uint Versao, Controle, Estado; }
        [DllImport("ntdll.dll")] static extern int NtQueryTimerResolution(out uint maisLento, out uint maisFino, out uint atual);
        [DllImport("ntdll.dll")] static extern int NtSetTimerResolution(uint pedido, bool ligar, out uint atual);
        [DllImport("kernel32.dll")] static extern IntPtr GetCurrentProcess();
        [DllImport("kernel32.dll", SetLastError = true)] static extern bool SetProcessInformation(IntPtr h, int classe, ref Throttling dados, int tamanho);
        static uint pedidoTimer;
        // Devolve { mais lento, mais fino, atual } em unidades de 100 ns
        public static uint[] LerTimer() { uint a, b, c; int s = NtQueryTimerResolution(out a, out b, out c); if (s != 0) throw new Exception("NtQueryTimerResolution 0x" + s.ToString("X8")); return new uint[] { a, b, c }; }
        public static bool TimerPreso { get { return pedidoTimer != 0; } }
        public static void SegurarTimer() {
            uint[] t = LerTimer(); uint atual;
            // Sem isto o Windows 11 ignora o pedido quando a janela está minimizada. Falha no Windows 10, onde não é preciso.
            Throttling e = new Throttling(); e.Versao = 1; e.Controle = 4; e.Estado = 0;
            SetProcessInformation(GetCurrentProcess(), 4, ref e, Marshal.SizeOf(typeof(Throttling)));
            int s = NtSetTimerResolution(t[1], true, out atual);
            if (s != 0) throw new Exception("NtSetTimerResolution 0x" + s.ToString("X8"));
            pedidoTimer = t[1];
        }
        public static void SoltarTimer() {
            if (pedidoTimer == 0) return;
            uint atual; NtSetTimerResolution(pedidoTimer, false, out atual); pedidoTimer = 0;
        }

        // ----- Memória -----
        [StructLayout(LayoutKind.Sequential, Pack = 4)]
        struct Privilegio { public uint Quantos; public long Luid; public uint Atributos; }
        [DllImport("advapi32.dll", SetLastError = true)] static extern bool OpenProcessToken(IntPtr p, uint acesso, out IntPtr token);
        [DllImport("advapi32.dll", SetLastError = true, CharSet = CharSet.Unicode)] static extern bool LookupPrivilegeValue(string maquina, string nome, out long luid);
        [DllImport("advapi32.dll", SetLastError = true)] static extern bool AdjustTokenPrivileges(IntPtr token, bool tudo, ref Privilegio novo, int tam, IntPtr antes, IntPtr ret);
        [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
        [DllImport("ntdll.dll")] static extern int NtSetSystemInformation(int classe, ref int dados, int tamanho);
        [DllImport("kernel32.dll", SetLastError = true)] static extern bool SetSystemFileCacheSize(IntPtr min, IntPtr max, uint flags);
        static void Pedir(string nome) {
            IntPtr t; if (!OpenProcessToken(GetCurrentProcess(), 0x28, out t)) throw new Win32Exception(Marshal.GetLastWin32Error());
            try {
                Privilegio p = new Privilegio(); p.Quantos = 1; p.Atributos = 2;
                if (!LookupPrivilegeValue(null, nome, out p.Luid)) throw new Win32Exception(Marshal.GetLastWin32Error());
                AdjustTokenPrivileges(t, false, ref p, 0, IntPtr.Zero, IntPtr.Zero);
                int e = Marshal.GetLastWin32Error(); if (e != 0) throw new Win32Exception(e);
            } finally { CloseHandle(t); }
        }
        // 2 = working sets, 3 = páginas modificadas, 4 = espera, 5 = espera de baixa prioridade
        public static void ListaDeMemoria(int comando) {
            Pedir("SeProfileSingleProcessPrivilege");
            int s = NtSetSystemInformation(80, ref comando, 4);
            if (s != 0) throw new Exception("NtSetSystemInformation 0x" + s.ToString("X8"));
        }
        public static void CacheDoSistema() {
            Pedir("SeIncreaseQuotaPrivilege");
            if (!SetSystemFileCacheSize(new IntPtr(-1), new IntPtr(-1), 0)) throw new Win32Exception(Marshal.GetLastWin32Error());
        }

        // ----- Wi-Fi -----
        [DllImport("wlanapi.dll")] static extern uint WlanOpenHandle(uint versao, IntPtr r, out uint negociada, out IntPtr h);
        [DllImport("wlanapi.dll")] static extern uint WlanEnumInterfaces(IntPtr h, IntPtr r, out IntPtr lista);
        [DllImport("wlanapi.dll")] static extern uint WlanQueryInterface(IntPtr h, ref Guid g, int op, IntPtr r, out uint tam, out IntPtr dados, IntPtr tipo);
        [DllImport("wlanapi.dll")] static extern uint WlanSetInterface(IntPtr h, ref Guid g, int op, uint tam, ref int dados, IntPtr r);
        [DllImport("wlanapi.dll")] static extern void WlanFreeMemory(IntPtr p);
        static IntPtr wlan = IntPtr.Zero;   // fica aberto: a Microsoft não documenta se a opção sobrevive ao fechamento
        static bool AbrirWlan() {
            if (wlan != IntPtr.Zero) return true;
            uint v; try { return WlanOpenHandle(2, IntPtr.Zero, out v, out wlan) == 0; } catch (DllNotFoundException) { return false; }
        }
        public static string[] PlacasWifi() {
            List<string> l = new List<string>(); if (!AbrirWlan()) return l.ToArray();
            IntPtr p; if (WlanEnumInterfaces(wlan, IntPtr.Zero, out p) != 0) return l.ToArray();
            try {
                int n = Marshal.ReadInt32(p);
                // WLAN_INTERFACE_INFO: GUID (16) + descrição (512) + estado (4)
                for (int i = 0; i < n; i++) { byte[] g = new byte[16]; Marshal.Copy(new IntPtr(p.ToInt64() + 8 + i * 532L), g, 0, 16); l.Add(new Guid(g).ToString()); }
            } finally { WlanFreeMemory(p); }
            return l.ToArray();
        }
        public static bool LerVarredura(string placa) {
            if (!AbrirWlan()) throw new Exception("Wi-Fi indisponível");
            Guid g = new Guid(placa); uint t; IntPtr d; uint r = WlanQueryInterface(wlan, ref g, 2, IntPtr.Zero, out t, out d, IntPtr.Zero);
            if (r != 0) throw new Win32Exception((int)r);
            try { return Marshal.ReadInt32(d) != 0; } finally { WlanFreeMemory(d); }
        }
        public static void GravarVarredura(string placa, bool ligada) {
            if (!AbrirWlan()) throw new Exception("Wi-Fi indisponível");
            Guid g = new Guid(placa); int v = ligada ? 1 : 0; uint r = WlanSetInterface(wlan, ref g, 2, 4, ref v, IntPtr.Zero);
            if (r != 0) throw new Win32Exception((int)r);
        }
    }
}
'@
}

$script:ModojogoSessao = @{ Baixados = $null; Parados = $null; Jogo = $null; Ligados = @(); Falhas = [ordered]@{}; Ausente = 0; UltimaRam = $null }

# ---------- Listas ----------
# Exe = processos do jogo sem .exe; Steam = número do app, quando existe.
$script:ModojogoJogos = @(
    @{ Nome = 'Counter-Strike 2'; Exe = @('cs2'); Steam = 730 }
    @{ Nome = 'Dota 2'; Exe = @('dota2'); Steam = 570 }
    @{ Nome = 'Team Fortress 2'; Exe = @('tf_win64', 'tf'); Steam = 440 }
    @{ Nome = 'Left 4 Dead 2'; Exe = @('left4dead2'); Steam = 550 }
    @{ Nome = 'Deadlock'; Exe = @('deadlock', 'project8'); Steam = 1422450 }
    @{ Nome = 'PUBG'; Exe = @('TslGame'); Steam = 578080 }
    @{ Nome = 'Apex Legends'; Exe = @('r5apex', 'r5apex_dx12'); Steam = 1172470 }
    @{ Nome = 'Rust'; Exe = @('RustClient'); Steam = 252490 }
    @{ Nome = 'GTA V'; Exe = @('GTA5', 'GTA5_Enhanced'); Steam = 271590 }
    @{ Nome = 'Red Dead Redemption 2'; Exe = @('RDR2'); Steam = 1174180 }
    @{ Nome = 'Rainbow Six Siege'; Exe = @('RainbowSix', 'RainbowSix_Vulkan', 'RainbowSix_DX11'); Steam = 359550 }
    @{ Nome = 'Rocket League'; Exe = @('RocketLeague'); Steam = 252950 }
    @{ Nome = 'Dead by Daylight'; Exe = @('DeadByDaylight-Win64-Shipping'); Steam = 381210 }
    @{ Nome = 'ARK: Survival Evolved'; Exe = @('ShooterGame'); Steam = 346110 }
    @{ Nome = 'DayZ'; Exe = @('DayZ_x64'); Steam = 221100 }
    @{ Nome = 'Cyberpunk 2077'; Exe = @('Cyberpunk2077'); Steam = 1091500 }
    @{ Nome = 'Elden Ring'; Exe = @('eldenring'); Steam = 1245620 }
    @{ Nome = 'The Witcher 3'; Exe = @('witcher3'); Steam = 292030 }
    @{ Nome = 'Helldivers 2'; Exe = @('helldivers2'); Steam = 553850 }
    @{ Nome = 'Warframe'; Exe = @('Warframe.x64'); Steam = 230410 }
    @{ Nome = 'Destiny 2'; Exe = @('destiny2'); Steam = 1085660 }
    @{ Nome = 'Euro Truck Simulator 2'; Exe = @('eurotrucks2'); Steam = 227300 }
    @{ Nome = 'Forza Horizon 5'; Exe = @('ForzaHorizon5'); Steam = 1551360 }
    @{ Nome = 'Path of Exile 2'; Exe = @('PathOfExileSteam', 'PathOfExile'); Steam = 2694490 }
    @{ Nome = 'Terraria'; Exe = @('Terraria'); Steam = 105600 }
    @{ Nome = 'Call of Duty'; Exe = @('cod', 'cod24-cod', 'cod25-cod'); Steam = 1938090 }
    @{ Nome = 'Marvel Rivals'; Exe = @('Marvel-Win64-Shipping'); Steam = 2767030 }
    @{ Nome = 'Fortnite'; Exe = @('FortniteClient-Win64-Shipping') }
    @{ Nome = 'VALORANT'; Exe = @('VALORANT-Win64-Shipping') }
    @{ Nome = 'League of Legends'; Exe = @('League of Legends') }
    @{ Nome = 'Overwatch 2'; Exe = @('Overwatch') }
    @{ Nome = 'Roblox'; Exe = @('RobloxPlayerBeta') }
    @{ Nome = 'Escape from Tarkov'; Exe = @('EscapeFromTarkov') }
)

# Processos em que o Modo Jogo nunca mexe. Aceita curinga.
$script:ModojogoProtegidos = @(
    # Lojas e plataformas
    'steam', 'steamwebhelper', 'steamservice', 'gameoverlayui*', 'EpicGamesLauncher', 'EpicWebHelper', 'RiotClient*', 'Battle.net', 'Agent', 'EADesktop', 'EABackgroundService', 'upc', 'UbisoftConnect'
    # Anti-cheat
    'faceit*', 'vgc', 'vgtray', 'vgm', 'BEService*', 'EasyAntiCheat*', 'EAAntiCheat*', 'GamersClub*', 'GCAntiCheat*', 'gcac*', 'mhyprot*'
    # Voz, gravação e áudio
    'Discord*', 'ts3client*', 'TeamSpeak*', 'obs32', 'obs64', 'Streamlabs*', 'Medal*', 'voicemeeter*', 'Spotify', 'audiodg', 'SteelSeries*', 'NVIDIA Broadcast*'
    # Mouse, teclado e headset
    'lghub*', 'Razer*', 'Synapse*', 'iCUE*', 'Corsair*', 'Wooting*', 'HyperX*', 'NGENUITY*', 'Logi*'
    # Placa de vídeo e medição
    'nvcontainer', 'NVIDIA*', 'nvsphelper*', 'RadeonSoftware', 'AMDRSServ', 'MSIAfterburner', 'RTSS*', 'PresentMon*', 'CapFrameX*'
    # Windows
    'explorer', 'dwm', 'csrss', 'winlogon', 'wininit', 'lsass', 'services', 'smss', 'svchost', 'System', 'Idle', 'Registry', 'Memory Compression', 'sihost', 'ctfmon', 'fontdrvhost', 'MsMpEng', 'NisSrv', 'SecurityHealth*', 'TextInputHost', 'ShellExperienceHost', 'StartMenuExperienceHost', 'Taskmgr', 'conhost', 'dllhost', 'RuntimeBroker', 'ApplicationFrameHost', 'consent'
)

# 17 serviços que podem parar por algumas horas sem quebrar jogo, voz, rede, áudio ou anti-cheat.
$script:ModojogoServicos = @(
    'WSearch', 'SysMain', 'DiagTrack', 'dmwappushservice', 'BITS', 'DoSvc', 'MapsBroker', 'lfsvc', 'WerSvc',
    'PcaSvc', 'TrkWks', 'WMPNetworkSvc', 'Fax', 'Spooler', 'stisvc', 'edgeupdate', 'RetailDemo'
)

# ---------- Leituras do sistema (pequenas, para os testes trocarem) ----------
function Get-ModojogoProcessos {
    # Sem filtro de nome: devolve só o que dá para ler. Processo protegido pelo Windows lança erro no StartTime e fica fora.
    foreach ($p in [Diagnostics.Process]::GetProcesses()) {
        try { [pscustomobject]@{ Id = $p.Id; Nome = $p.ProcessName; Sessao = $p.SessionId; Inicio = $p.StartTime.ToUniversalTime().Ticks; Prioridade = [string]$p.PriorityClass } } catch { }
        finally { $p.Dispose() }
    }
}
function Get-ModojogoNomesProcessos { return @([Diagnostics.Process]::GetProcesses() | ForEach-Object { $_.ProcessName; $_.Dispose() } | Select-Object -Unique) }
function Set-ModojogoPrioridade([int]$id, [long]$inicio, [string]$prioridade) {
    # O número do processo é reutilizado pelo Windows: só mexe se o horário de início for o mesmo.
    $p = $null
    try { $p = [Diagnostics.Process]::GetProcessById($id) } catch { return $false }
    try {
        if ($p.StartTime.ToUniversalTime().Ticks -ne $inicio) { return $false }
        $p.PriorityClass = [Diagnostics.ProcessPriorityClass]$prioridade; return $true
    }
    catch { return $false }
    finally { $p.Dispose() }
}
function Get-ModojogoSessaoId { $p = [Diagnostics.Process]::GetCurrentProcess(); try { return $p.SessionId } finally { $p.Dispose() } }
function Get-ModojogoServico([string]$nome) {
    $s = Get-Service -Name $nome -ErrorAction SilentlyContinue
    if ($s) {
        $dep = @($s.DependentServices | Where-Object { $_.Status -ne 'Stopped' }).Count
        return [pscustomobject]@{ Nome = $s.Name; Rodando = ([string]$s.Status -eq 'Running'); Desativado = ([string]$s.StartType -eq 'Disabled'); Dependentes = $dep }
    }
}
function Stop-ModojogoServico([string]$nome) { $s = Get-Service -Name $nome -ErrorAction Stop; $s.Stop() }   # sem esperar: a tela não pode congelar
function Start-ModojogoServico([string]$nome) { Start-Service -Name $nome -ErrorAction Stop }
function Get-ModojogoAfinidade([int]$id) {
    $p = [Diagnostics.Process]::GetProcessById($id)
    try { return @{ Inicio = $p.StartTime.ToUniversalTime().Ticks; Mascara = [BitConverter]::ToUInt64([BitConverter]::GetBytes($p.ProcessorAffinity.ToInt64()), 0) } } finally { $p.Dispose() }
}
function Set-ModojogoAfinidade([int]$id, [uint64]$mascara) {
    $p = [Diagnostics.Process]::GetProcessById($id)
    try { $p.ProcessorAffinity = [IntPtr][BitConverter]::ToInt64([BitConverter]::GetBytes($mascara), 0) } finally { $p.Dispose() }
}
function Get-ModojogoTopologia { return , [MB.ModoJogo]::Topologia() }
function Get-ModojogoPlacasWifi { return @([MB.ModoJogo]::PlacasWifi()) }
function Get-ModojogoVarredura([string]$placa) { return [MB.ModoJogo]::LerVarredura($placa) }
function Set-ModojogoVarredura([string]$placa, [bool]$ligada) { [MB.ModoJogo]::GravarVarredura($placa, $ligada) }
function Test-ModojogoTimerPreso { return [MB.ModoJogo]::TimerPreso }
function Set-ModojogoTimer([bool]$prender) { if ($prender) { [MB.ModoJogo]::SegurarTimer() } else { [MB.ModoJogo]::SoltarTimer() } }
function Invoke-ModojogoMemoria([int]$comando) { if ($comando -eq 0) { [MB.ModoJogo]::CacheDoSistema() } else { [MB.ModoJogo]::ListaDeMemoria($comando) } }
function Get-ModojogoRamLivre { return [long](Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory * 1KB }
function Get-ModojogoRamUso { return [MB.Nativo]::Memoria() }
function Get-ModojogoAgora { return Get-Date }

# ---------- Detecção de jogo ----------
function Get-ModojogoJogoAberto {
    # Devolve @{ Nome; Exe } do primeiro jogo aberto, ou nada.
    $abertos = @(Get-ModojogoNomesProcessos)
    foreach ($j in $script:ModojogoJogos) { foreach ($e in $j.Exe) { if ($abertos -contains $e) { return @{ Nome = $j.Nome; Exe = $e } } } }
    foreach ($e in (Read-ModojogoConfig).JogosExtras) { if ($e -and $abertos -contains $e) { return @{ Nome = $e; Exe = $e } } }
}
function Test-ModojogoAntiCheat {
    foreach ($n in Get-ModojogoNomesProcessos) { if ($n -in 'faceitservice', 'faceitclient', 'vgc', 'BEService', 'BEService_x64', 'EasyAntiCheat', 'EasyAntiCheat_EOS') { return $true } }
    return $false
}

# ---------- Núcleos P e E ----------
function ConvertFrom-ModojogoTopologia([byte[]]$dados) {
    # Percorre os registros de SYSTEM_LOGICAL_PROCESSOR_INFORMATION_EX (um por núcleo físico, em 64 bits).
    $i = 0
    while ($i + 48 -le $dados.Length) {
        $tam = [BitConverter]::ToInt32($dados, $i + 4)
        if ($tam -le 0) { throw 'Topologia da CPU ilegível.' }
        if ([BitConverter]::ToInt32($dados, $i) -eq 0) {
            $grupos = [BitConverter]::ToUInt16($dados, $i + 30)
            for ($g = 0; $g -lt $grupos; $g++) {
                $o = $i + 32 + 16 * $g
                [pscustomobject]@{ Classe = [int]$dados[$i + 9]; Mascara = [BitConverter]::ToUInt64($dados, $o); Grupo = [int][BitConverter]::ToUInt16($dados, $o + 8) }
            }
        }
        $i += $tam
    }
}
function Get-ModojogoMascaraP($nucleos) {
    # Núcleos P = os de maior EfficiencyClass. $null quando a CPU não é híbrida ou tem mais de 64 threads.
    $l = @($nucleos)
    if (-not $l.Count -or @($l | Where-Object { $_.Grupo -ne 0 }).Count) { return $null }
    $max = ($l | Measure-Object Classe -Maximum).Maximum; $min = ($l | Measure-Object Classe -Minimum).Minimum
    if ($max -eq $min) { return $null }
    [uint64]$m = 0
    foreach ($n in $l) { if ($n.Classe -eq $max) { $m = $m -bor [uint64]$n.Mascara } }
    return $m
}
function Get-ModojogoMascaraAtual {
    if (-not $script:ModojogoSessao.Contains('MascaraP')) { $script:ModojogoSessao.MascaraP = Get-ModojogoMascaraP @(ConvertFrom-ModojogoTopologia (Get-ModojogoTopologia)) }
    return $script:ModojogoSessao.MascaraP
}

# ---------- Segundo plano ----------
function Test-ModojogoProtegido([string]$nome, [string[]]$extras) {
    foreach ($p in $script:ModojogoProtegidos) { if ($nome -like $p) { return $true } }
    foreach ($j in $script:ModojogoJogos) { if ($j.Exe -contains $nome) { return $true } }
    return ($extras -contains $nome)
}
function Get-ModojogoParaBaixar {
    $s = Get-ModojogoSessaoId; $extras = @((Read-ModojogoConfig).JogosExtras)
    foreach ($p in Get-ModojogoProcessos) {
        if ($p.Id -ne $PID -and $p.Sessao -eq $s -and $p.Prioridade -eq 'Normal' -and -not (Test-ModojogoProtegido $p.Nome $extras)) { @{ i = $p.Id; t = [string]$p.Inicio } }
    }
}
# Item a item: o ConvertTo-Json do PowerShell 5.1 às vezes embrulha listas em {value, Count}.
function ConvertTo-ModojogoTexto($lista) { return '[' + (@($lista | Where-Object { $null -ne $_ } | ForEach-Object { ConvertTo-Json $_ -Compress }) -join ',') + ']' }
# No PowerShell 5.1 o ConvertFrom-Json entrega a lista como um objeto só; o ForEach-Object abre.
function ConvertFrom-ModojogoTexto([string]$t) { return @(ConvertFrom-Json $t | ForEach-Object { $_ }) }

$script:ModojogoLerPrioridade = {
    param($o)
    if ($null -ne $script:ModojogoSessao.Baixados) { return 'baixa' }
    return ConvertTo-ModojogoTexto @(Get-ModojogoParaBaixar)
}
$script:ModojogoGravarPrioridade = {
    param($o, $valor)
    if ($valor -eq 'baixa') {
        $feitos = @(foreach ($p in Get-ModojogoParaBaixar) { if (Set-ModojogoPrioridade $p.i ([long]$p.t) 'BelowNormal') { $p } })
        $script:ModojogoSessao.Baixados = $feitos; return
    }
    # Só processos em prioridade Normal são baixados, então o original é sempre Normal.
    $todos = @($script:ModojogoSessao.Baixados | Where-Object { $_ })
    if ($valor) { $todos += @(ConvertFrom-ModojogoTexto $valor) }
    $vistos = @{}
    foreach ($p in $todos) { $k = "$($p.i)-$($p.t)"; if (-not $vistos[$k]) { $vistos[$k] = $true; Set-ModojogoPrioridade $p.i ([long]$p.t) 'Normal' | Out-Null } }
    $script:ModojogoSessao.Baixados = $null
}
$script:ModojogoLerServicos = {
    param($o)
    if ($null -ne $script:ModojogoSessao.Parados) { return 'pausados' }
    return ConvertTo-ModojogoTexto @(foreach ($n in $script:ModojogoServicos) { $s = Get-ModojogoServico $n; if ($s -and $s.Rodando) { $n } })
}
$script:ModojogoGravarServicos = {
    param($o, $valor)
    if ($valor -eq 'pausados') {
        $parados = @(); $tentou = 0
        foreach ($n in $script:ModojogoServicos) {
            $s = Get-ModojogoServico $n
            # Desativado mas rodando não voltaria a ligar; com dependentes, parar derrubaria outros serviços.
            if (-not $s -or -not $s.Rodando -or $s.Desativado -or $s.Dependentes) { continue }
            $tentou++
            try { Stop-ModojogoServico $n; $parados += $n } catch { Write-Verbose "$n não parou: $($_.Exception.Message)" }
        }
        if ($tentou -and -not $parados.Count) { throw 'O Windows não deixou pausar nenhum serviço.' }
        $script:ModojogoSessao.Parados = $parados; return
    }
    $erros = @()
    $lista = @(); if ($valor) { $lista = @(ConvertFrom-ModojogoTexto $valor) }
    foreach ($n in $lista) {
        if ($n -notin $script:ModojogoServicos) { continue }
        $s = Get-ModojogoServico $n
        if ($s -and -not $s.Rodando) { try { Start-ModojogoServico $n } catch { $erros += "$n ($($_.Exception.Message))" } }
    }
    if ($erros.Count) { throw "Serviços que não voltaram: $($erros -join ', ')" }
    $script:ModojogoSessao.Parados = $null
}

# ---------- Afinidade, Wi-Fi e timer ----------
$script:ModojogoLerAfinidade = {
    param($o)
    $j = Get-ModojogoJogoAberto; if (-not $j) { return $null }
    $p = @(Get-ModojogoProcessos | Where-Object { $_.Nome -eq $j.Exe })[0]; if (-not $p) { return $null }
    try { $a = Get-ModojogoAfinidade $p.Id } catch { return $null }   # o jogo fechou agora
    if ($a.Mascara -eq (Get-ModojogoMascaraAtual)) { return 'pcores' }
    return (ConvertTo-Json @{ i = $p.Id; t = [string]$a.Inicio; m = [string]$a.Mascara } -Compress)
}
$script:ModojogoGravarAfinidade = {
    param($o, $valor)
    if ($valor -eq 'pcores') {
        if (Test-ModojogoAntiCheat) { throw 'Anti-cheat aberto: o Grabe Boost não mexe no processo do jogo.' }
        $j = Get-ModojogoJogoAberto; if (-not $j) { throw 'Nenhum jogo aberto.' }
        foreach ($p in @(Get-ModojogoProcessos | Where-Object { $_.Nome -eq $j.Exe })) { Set-ModojogoAfinidade $p.Id (Get-ModojogoMascaraAtual) }
        return
    }
    if (-not $valor) { return }
    $v = ConvertFrom-Json $valor
    # Com o jogo fechado não há nada a devolver: a afinidade morre com o processo.
    try { $a = Get-ModojogoAfinidade $v.i } catch { return }
    if ([string]$a.Inicio -eq [string]$v.t) { Set-ModojogoAfinidade $v.i ([uint64]$v.m) }
}
$script:ModojogoLerWifi = {
    param($o)
    $l = @(foreach ($p in Get-ModojogoPlacasWifi) { @{ p = $p; v = [bool](Get-ModojogoVarredura $p) } })
    if (-not $l.Count) { return $null }
    if (-not @($l | Where-Object { $_.v }).Count) { return 'desligada' }
    return ConvertTo-ModojogoTexto $l
}
$script:ModojogoGravarWifi = {
    param($o, $valor)
    if ($valor -eq 'desligada') { foreach ($p in Get-ModojogoPlacasWifi) { Set-ModojogoVarredura $p $false }; return }
    if (-not $valor) { return }
    $agora = @(Get-ModojogoPlacasWifi)
    foreach ($x in ConvertFrom-ModojogoTexto $valor) { if ($agora -contains $x.p) { Set-ModojogoVarredura $x.p ([bool]$x.v) } }
}
$script:ModojogoLerTimer = { param($o) if (Test-ModojogoTimerPreso) { 'fino' } else { 'padrao' } }
$script:ModojogoGravarTimer = { param($o, $valor) Set-ModojogoTimer ($valor -eq 'fino') }

# ---------- Ajustes ao vivo ----------
# AoVivo = só vale com o jogo aberto. Padrao = vem escolhido na primeira vez. Rec é sempre falso:
# "Aplicar recomendados" deixaria o ajuste ligado o tempo todo.
$script:ModojogoSistema = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile'
$script:ModojogoAjustes = @(
    @{ Id = 'mj-segundoplano'; Icone = 'E9F5'; Curto = 'Segundo plano'; Nome = 'Segurar programas de fundo'; Pagina = 'modojogo'; Grupo = 'Durante o jogo'; Selo = 'pequeno'; Rec = $false; Risco = 'atencao'; AoVivo = $true; Padrao = $true
       Texto = 'Baixa a prioridade dos programas de fundo e pausa até 17 serviços, como busca, telemetria e downloads do Windows. Steam, anti-cheat, Discord, OBS, áudio e programas de mouse ficam de fora.'
       Avisos = { param($d) 'Impressora, busca do Windows e downloads em segundo plano ficam parados até você fechar o jogo.' }
       Ops = @(
           @{ T = 'Func'; P = 'mj'; N = 'prioridade'; V = 'baixa'; Ler = $script:ModojogoLerPrioridade; Gravar = $script:ModojogoGravarPrioridade }
           @{ T = 'Func'; P = 'mj'; N = 'servicos'; V = 'pausados'; Ler = $script:ModojogoLerServicos; Gravar = $script:ModojogoGravarServicos }) }
    @{ Id = 'mj-rede'; Icone = 'E839'; Curto = 'Rede e CPU para o jogo'; Nome = 'Tirar o freio de rede do áudio e vídeo'; Pagina = 'modojogo'; Grupo = 'Durante o jogo'; Selo = 'testar'; Rec = $false; Risco = 'seguro'; AoVivo = $true; Padrao = $true
       Texto = 'O Windows limita pacotes de rede enquanto toca áudio ou vídeo, e reserva 20% da CPU para tarefas comuns. Isto tira o limite e baixa a reserva para 10%, o menor valor que o Windows aceita: 0 volta a valer 20.'
       Avisos = { param($d) 'Não espere ping menor no CS2. O limite só pesa com muito tráfego.'; 'Talvez o Windows só leia estes valores ao iniciar. Para testar de verdade, use o ajuste fixo na página da GPU e reinicie.' }
       Ops = @(
           @{ T = 'Reg'; P = $script:ModojogoSistema; N = 'NetworkThrottlingIndex'; K = 'DWord'; V = 4294967295; D = 10 }
           @{ T = 'Reg'; P = $script:ModojogoSistema; N = 'SystemResponsiveness'; K = 'DWord'; V = 10; D = 20 }) }
    @{ Id = 'mj-gpu'; Icone = 'E7FC'; Curto = 'Prioridade de jogos'; Nome = 'Prioridade alta para tarefas de jogo'; Pagina = 'modojogo'; Grupo = 'Durante o jogo'; Selo = 'testar'; Rec = $false; Risco = 'seguro'; AoVivo = $true; Padrao = $true
       Texto = 'Coloca a categoria "Games" do agendador multimídia em Alta. Só ajuda jogos que se registram nessa categoria.'
       Avisos = { param($d) 'Com a categoria em Alta, o Windows trata o número da prioridade sempre como 2, segundo a Microsoft.' }
       Ops = @(
           @{ T = 'Reg'; P = "$script:ModojogoSistema\Tasks\Games"; N = 'Priority'; K = 'DWord'; V = 6; D = 2 }
           @{ T = 'Reg'; P = "$script:ModojogoSistema\Tasks\Games"; N = 'Scheduling Category'; K = 'String'; V = 'High'; D = 'Medium' }) }
    @{ Id = 'mj-disco'; Icone = 'EDA2'; Curto = 'Prioridade de disco'; Nome = 'Prioridade de disco para jogos'; Pagina = 'modojogo'; Grupo = 'Durante o jogo'; Selo = 'testar'; Rec = $false; Risco = 'seguro'; AoVivo = $true; Padrao = $true
       Texto = 'Marca a leitura de disco da categoria "Games" como Alta. A Microsoft diz que este valor não é usado, então não espere diferença. Está aqui para quem quer o pacote completo.'
       Ops = @(@{ T = 'Reg'; P = "$script:ModojogoSistema\Tasks\Games"; N = 'SFIO Priority'; K = 'String'; V = 'High'; D = 'Normal' }) }
    @{ Id = 'mj-aspm'; Icone = 'E950'; Curto = 'PCI Express'; Nome = 'PCI Express sempre acordado'; Pagina = 'modojogo'; Grupo = 'Durante o jogo'; Selo = 'testar'; Rec = $false; Risco = 'seguro'; AoVivo = $true; Padrao = $true
       Texto = 'Desliga a economia de energia do caminho entre CPU e placa de vídeo só durante o jogo. Vale para o PC ligado na tomada.'
       Ops = @(@{ T = 'Energia'; P = '501a4d13-42af-4429-9fd1-a8218c268e20'; N = 'ee12f906-d277-404b-b6da-e5fa1a576df5'; V = 0 }) }
    @{ Id = 'mj-nucleosp'; Icone = 'E945'; Curto = 'Núcleos P'; Nome = 'Jogo só nos núcleos de desempenho'; Pagina = 'modojogo'; Grupo = 'Durante o jogo'; Selo = 'testar'; Rec = $false; Risco = 'atencao'; AoVivo = $true; Padrao = $true
       Texto = 'Em processadores Intel híbridos, prende o jogo nos núcleos P. A lista de núcleos vem do próprio Windows, não de uma conta.'
       Requisitos = { param($d) try { $null -ne (Get-ModojogoMascaraAtual) } catch { $false } }
       Avisos = { param($d) 'Com FACEIT, Vanguard, BattlEye ou Easy Anti-Cheat abertos, o Grabe Boost não mexe no processo do jogo.'; 'Alguns jogos rodam melhor usando todos os núcleos. Meça antes e depois.' }
       Ops = @(@{ T = 'Func'; P = 'mj'; N = 'afinidade'; V = 'pcores'; Ler = $script:ModojogoLerAfinidade; Gravar = $script:ModojogoGravarAfinidade }) }
    @{ Id = 'mj-wifi'; Icone = 'E701'; Curto = 'Busca de Wi-Fi'; Nome = 'Pausar a busca por redes Wi-Fi'; Pagina = 'modojogo'; Grupo = 'Durante o jogo'; Selo = 'funciona'; Rec = $false; Risco = 'atencao'; AoVivo = $true; Padrao = $false
       Texto = 'Evita o pico de ping que aparece quando o Windows procura outras redes. Só serve para quem joga no Wi-Fi.'
       Requisitos = { param($d) try { [bool]@(Get-ModojogoPlacasWifi).Count } catch { $false } }
       Avisos = { param($d) 'Se o sinal cair durante o jogo, o Windows pode demorar mais para achar outra rede.' }
       Ops = @(@{ T = 'Func'; P = 'mj'; N = 'wifi'; V = 'desligada'; Ler = $script:ModojogoLerWifi; Gravar = $script:ModojogoGravarWifi }) }
    @{ Id = 'mj-timer'; Icone = 'E916'; Curto = 'Timer de 0,5 ms'; Nome = 'Segurar o timer no mínimo'; Pagina = 'modojogo'; Grupo = 'Durante o jogo'; Selo = 'testar'; Rec = $false; Risco = 'seguro'; AoVivo = $true; Padrao = $false
       Texto = 'Pede ao Windows o relógio mais fino que ele aceita, perto de 0,5 ms. Desde 2020 esse pedido vale só para o programa que pede, então sozinho não muda o timer do jogo. No Windows 10 não há como estender o pedido ao jogo.'
       Requisitos = { param($d) Test-Win11 $d }
       Avisos = {
           param($d)
           if ((Read-Reg 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\kernel' 'GlobalTimerResolutionRequests') -ne '1') { 'Só alcança o jogo com o ajuste de timer global ligado, no Windows 11, e o PC reiniciado.' }
           'Gasta um pouco mais de energia enquanto o jogo está aberto.'
       }
       Ops = @(@{ T = 'Func'; P = 'mj'; N = 'timer'; V = 'fino'; Ler = $script:ModojogoLerTimer; Gravar = $script:ModojogoGravarTimer }) }
)

# ---------- Configuração ----------
function Get-ModojogoArquivo { return Join-Path $script:Motor.Dados 'modojogo.json' }
function Read-ModojogoConfig {
    $c = @{ Ativo = $false; Escolhas = @($script:ModojogoAjustes | Where-Object { $_.Padrao } | ForEach-Object { $_.Id }); JogosExtras = @(); RamAgendada = $false; RamMinutos = 30; RamUsoMinimo = 80 }
    $f = Get-ModojogoArquivo
    if (Test-Path -LiteralPath $f) {
        try {
            $j = [IO.File]::ReadAllText($f) | ConvertFrom-Json
            foreach ($k in @($c.Keys)) { $p = $j.PSObject.Properties[$k]; if ($p -and $null -ne $p.Value) { if ($c[$k] -is [array]) { $c[$k] = @($p.Value) } else { $c[$k] = $p.Value } } }
        }
        catch { Write-Verbose "modojogo.json ilegível, usando o padrão: $($_.Exception.Message)" }
    }
    return $c
}
function Save-ModojogoConfig($c) {
    if (-not (Test-Path -LiteralPath $script:Motor.Dados)) { New-Item -ItemType Directory -Path $script:Motor.Dados -Force | Out-Null }
    [IO.File]::WriteAllText((Get-ModojogoArquivo), (ConvertTo-Json $c -Depth 4), (New-Object Text.UTF8Encoding $false))
}
function Set-ModojogoAtivo([bool]$ativo) { $c = Read-ModojogoConfig; $c.Ativo = $ativo; Save-ModojogoConfig $c }
function Set-ModojogoEscolha([string]$id, [bool]$usar) {
    if ($id -notin @($script:ModojogoAjustes | ForEach-Object { $_.Id })) { throw "Ajuste desconhecido: $id" }
    $c = Read-ModojogoConfig; $c.Escolhas = @($c.Escolhas | Where-Object { $_ -ne $id }); if ($usar) { $c.Escolhas += $id }
    Save-ModojogoConfig $c
}

# ---------- Ligar e desligar com o jogo ----------
function Get-ModojogoPendentes { return @((Read-Backup).Keys | Where-Object { $_ -like 'mj-*' }) }
function Disable-ModojogoAjuste([string]$id) {
    $a = Find-Ajuste $id
    if ($a) { Disable-Ajuste $a } else { throw "Ajuste desconhecido no backup: $id" }
}
# Chame uma vez ao abrir o app: desfaz o que uma queda de energia ou travamento deixou ligado.
function Restore-ModojogoPendente {
    $erros = @()
    foreach ($id in Get-ModojogoPendentes) { try { Disable-ModojogoAjuste $id } catch { $erros += $_.Exception.Message } }
    $script:ModojogoSessao.Ligados = @(); $script:ModojogoSessao.Jogo = $null; $script:ModojogoSessao.Falhas = [ordered]@{}
    if ($erros.Count) { throw ($erros -join ' ') }
}
# Chame a cada 3 a 5 segundos. Compara o que deveria estar ligado com o que está, e corrige a diferença.
# Devolve @{ Jogo; Ligados; Falhas; Mudou } para a tela.
function Invoke-ModojogoPasso {
    $s = $script:ModojogoSessao; $c = Read-ModojogoConfig; $mudou = $false
    $j = $null; if ($c.Ativo) { $j = Get-ModojogoJogoAberto }
    if ($j) { $s.Ausente = 0; if ($s.Jogo -ne $j.Nome) { $s.Jogo = $j.Nome; $s.Falhas = [ordered]@{}; $mudou = $true } }
    elseif ($s.Jogo) {
        # Dois passos sem o jogo antes de desfazer: alguns jogos fecham e reabrem o processo ao iniciar.
        $s.Ausente++
        if ($s.Ausente -ge 2 -or -not $c.Ativo) { $s.Jogo = $null; $s.Falhas = [ordered]@{}; $mudou = $true }
    }
    $quer = @(); if ($s.Jogo) { $quer = @($c.Escolhas) }
    foreach ($id in @($s.Ligados)) {
        if ($quer -contains $id) { continue }
        # Falhou ao desfazer: continua na lista e tenta de novo no próximo passo.
        try { Disable-ModojogoAjuste $id; $s.Ligados = @($s.Ligados | Where-Object { $_ -ne $id }); $s.Falhas.Remove($id); $mudou = $true }
        catch { if ($s.Falhas[$id] -ne $_.Exception.Message) { $s.Falhas[$id] = $_.Exception.Message; $mudou = $true } }
    }
    foreach ($id in $quer) {
        if ($s.Ligados -contains $id -or $s.Falhas.Contains($id)) { continue }
        $a = Find-Ajuste $id; if (-not $a) { continue }
        try { if (-not (Test-Requisitos $a)) { continue }; Enable-Ajuste $a; $s.Ligados += $id }
        catch { $s.Falhas[$id] = $_.Exception.Message }
        $mudou = $true
    }
    return @{ Jogo = $s.Jogo; Ligados = @($s.Ligados); Falhas = $s.Falhas; Mudou = $mudou }
}
# Chame ao fechar o app.
function Stop-Modojogo { Restore-ModojogoPendente }

# ---------- Limpador de RAM ----------
$script:ModojogoRamItens = @(
    @{ Id = 'EmptyWorkingSet'; Comando = 2; Nome = 'Memória parada dos programas' }
    @{ Id = 'SystemWorkingSet'; Comando = 0; Nome = 'Cache de arquivos do sistema' }
    @{ Id = 'ModifiedPageList'; Comando = 3; Nome = 'Páginas modificadas' }
    @{ Id = 'StandbyListLowPriority'; Comando = 5; Nome = 'Memória em espera de baixa prioridade' }
    @{ Id = 'StandbyList'; Comando = 4; Nome = 'Toda a memória em espera' }
)
function Clear-ModojogoRam([string[]]$itens) {
    $antes = Get-ModojogoRamLivre; $feitos = 0; $erros = @()
    foreach ($i in $script:ModojogoRamItens) {
        if ($itens -notcontains $i.Id) { continue }
        # Confere a cada etapa: o jogo pode abrir no meio da limpeza.
        $j = Get-ModojogoJogoAberto
        if ($j) { throw "$($j.Nome) está aberto. Limpar a memória agora causaria travadinhas, então a limpeza foi pausada." }
        try { Invoke-ModojogoMemoria $i.Comando; $feitos++ } catch { $erros += "$($i.Nome): $($_.Exception.Message)" }
    }
    if ($erros.Count) { throw ($erros -join ' ') }
    if (-not $feitos) { throw 'Nenhum item de limpeza escolhido.' }
    $mb = [int](((Get-ModojogoRamLivre) - $antes) / 1MB)
    if ($mb -le 0) { return 'Limpeza feita. Não sobrou mais memória livre do que antes.' }
    return "$mb MB liberados. O Windows volta a usar essa memória como cache aos poucos."
}
function Test-ModojogoRamDevida($c, $ultima, [datetime]$agora, [int]$uso) {
    if (-not $c.RamAgendada -or $uso -lt [int]$c.RamUsoMinimo) { return $false }
    return ($null -eq $ultima -or ($agora - [datetime]$ultima).TotalMinutes -ge [math]::Max(5, [int]$c.RamMinutos))
}
# Chame junto do Invoke-ModojogoPasso. Devolve texto quando limpou, ou nada.
function Invoke-ModojogoRamAgendada {
    $c = Read-ModojogoConfig; $agora = Get-ModojogoAgora
    if (-not (Test-ModojogoRamDevida $c $script:ModojogoSessao.UltimaRam $agora (Get-ModojogoRamUso))) { return }
    if (Get-ModojogoJogoAberto) { return }
    $script:ModojogoSessao.UltimaRam = $agora
    return Clear-ModojogoRam @('EmptyWorkingSet', 'StandbyListLowPriority')
}

$script:ModojogoAvisoRam = 'O ganho costuma ser pequeno, e com memória sobrando pode até piorar: o Windows usa a RAM livre como cache e vai ter de ler tudo do disco de novo. Não roda com jogo aberto.'
$script:ModojogoAcoes = @(
    @{ Id = 'ram-leve'; Icone = 'E950'; Nome = 'Limpeza leve de RAM'; Pagina = 'modojogo'; Grupo = 'Memória RAM'; Irreversivel = $false; FechaCs2 = $true
       Texto = "Libera a memória parada dos programas e o cache menos usado. $script:ModojogoAvisoRam"
       Medir = { "$(Get-ModojogoRamUso)% da memória em uso" }
       Executar = { Clear-ModojogoRam @('EmptyWorkingSet', 'StandbyListLowPriority') } }
    @{ Id = 'ram-completa'; Icone = 'E950'; Nome = 'Limpeza completa de RAM'; Pagina = 'modojogo'; Grupo = 'Memória RAM'; Irreversivel = $false; FechaCs2 = $true
       Texto = "Esvazia as cinco listas de memória do Windows. O PC fica mais lento por alguns minutos depois. $script:ModojogoAvisoRam"
       Medir = { "$(Get-ModojogoRamUso)% da memória em uso" }
       Executar = { Clear-ModojogoRam @($script:ModojogoRamItens | ForEach-Object { $_.Id }) } }
)

# ---------- Ajustes por jogo ----------
$script:ModojogoCamadas = 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers'
$script:ModojogoPrefGpu = 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences'
$script:ModojogoDpi = 'HIGHDPIAWARE', 'DPIUNAWARE', 'GDIDPISCALING'

function Get-ModojogoGrupoCamada([string]$n) { if ($n -eq 'dpi') { return $script:ModojogoDpi }; return @('DISABLEDXMAXIMIZEDWINDOWEDMODE') }
# Um mesmo valor de registro guarda várias opções do jogo. Troca só as do grupo e devolve o texto novo, ou $null se sobrar vazio.
function Edit-ModojogoCamada([string]$texto, [string[]]$grupo, [string]$novo) {
    $partes = @($texto.Split(' ') | Where-Object { $_ }); $vazio = -not $partes.Count
    $pos = -1; $saida = New-Object Collections.Generic.List[string]
    foreach ($p in $partes) { if ($grupo -contains $p) { if ($pos -lt 0) { $pos = $saida.Count } } else { $saida.Add($p) } }
    if ($novo) {
        if ($vazio) { $saida.Add('~') }
        if ($pos -lt 0) { $pos = $saida.Count }
        foreach ($n in $novo.Split(' ')) { $saida.Insert($pos, $n); $pos++ }
    }
    if (-not @($saida | Where-Object { $_ -ne '~' }).Count) { return $null }
    return ($saida -join ' ')
}
function Edit-ModojogoPreferencia([string]$texto, [string]$valor) {
    $partes = @($texto.Split(';') | Where-Object { $_ }); $achou = $false
    $saida = @(foreach ($p in $partes) { if ($p -like 'GpuPreference=*') { $achou = $true; if ($valor) { "GpuPreference=$valor" } } else { $p } })
    if ($valor -and -not $achou) { $saida += "GpuPreference=$valor" }
    if (-not $saida.Count) { return $null }
    return (($saida -join ';') + ';')
}
function Write-ModojogoTexto([string]$p, [string]$n, $valor) { if ($null -eq $valor) { Remove-RegBruto $p $n } else { Write-Reg $p $n 'String' $valor } }

$script:ModojogoLerCamada = {
    param($o)
    $g = Get-ModojogoGrupoCamada $o.P.Substring(5)
    $r = @(([string](Read-Reg $script:ModojogoCamadas $o.N)).Split(' ') | Where-Object { $g -contains $_ })
    if ($r.Count) { return ($r -join ' ') }
}
$script:ModojogoGravarCamada = {
    param($o, $valor)
    $t = [string](Read-Reg $script:ModojogoCamadas $o.N)
    Write-ModojogoTexto $script:ModojogoCamadas $o.N (Edit-ModojogoCamada $t (Get-ModojogoGrupoCamada $o.P.Substring(5)) $valor)
}
$script:ModojogoLerPrefGpu = { param($o) if ([string](Read-Reg $script:ModojogoPrefGpu $o.N) -match '(?:^|;)GpuPreference=([^;]*)') { $Matches[1] } }
$script:ModojogoGravarPrefGpu = { param($o, $valor) Write-ModojogoTexto $script:ModojogoPrefGpu $o.N (Edit-ModojogoPreferencia ([string](Read-Reg $script:ModojogoPrefGpu $o.N)) $valor) }

# Três ajustes para um executável. O Id leva o caminho, para o desfazer funcionar mesmo depois de desinstalar o jogo.
function Get-ModojogoAjustesDoExe([string]$caminho, [string]$jogo) {
    if (-not $jogo) { $jogo = [IO.Path]::GetFileNameWithoutExtension($caminho) }
    $comum = @{ Pagina = 'jogos'; Grupo = $jogo; Rec = $false; Risco = 'seguro'; FechaCs2 = ($caminho -like '*\cs2.exe'); Jogo = $jogo; Exe = $caminho }
    $comum + @{ Id = "jogo-telacheia:$caminho"; Icone = 'E740'; Curto = 'Tela cheia'; Nome = "${jogo}: desligar otimizações de tela cheia"; Selo = 'testar'
        Texto = 'Volta ao modo antigo de tela cheia exclusiva em jogos que o suportam. Em jogos atuais costuma não mudar nada ou deixar o Alt+Tab mais lento. Vale ao reabrir o jogo.'
        Ops = @(@{ T = 'Func'; P = 'jogo-telacheia'; N = $caminho; V = 'DISABLEDXMAXIMIZEDWINDOWEDMODE'; Ler = $script:ModojogoLerCamada; Gravar = $script:ModojogoGravarCamada }) }
    $comum + @{ Id = "jogo-dpi:$caminho"; Icone = 'E8A3'; Curto = 'DPI'; Nome = "${jogo}: ignorar a escala do Windows"; Selo = 'gosto'
        Texto = 'O Windows deixa de ampliar o jogo quando a escala da tela passa de 100%. Corrige imagem borrada ou mouse fora do lugar em jogos antigos.'
        Ops = @(@{ T = 'Func'; P = 'jogo-dpi'; N = $caminho; V = 'HIGHDPIAWARE'; Ler = $script:ModojogoLerCamada; Gravar = $script:ModojogoGravarCamada }) }
    $comum + @{ Id = "jogo-gpu:$caminho"; Icone = 'E7F4'; Curto = 'Placa de vídeo'; Nome = "${jogo}: usar a placa de vídeo dedicada"; Selo = 'funciona'
        Texto = 'Garante que o jogo abra na placa forte. Só faz diferença em PCs com vídeo integrado e placa dedicada ao mesmo tempo.'
        Ops = @(@{ T = 'Func'; P = 'jogo-gpu'; N = $caminho; V = '2'; Ler = $script:ModojogoLerPrefGpu; Gravar = $script:ModojogoGravarPrefGpu }) }
}

function Get-ModojogoPastasSteam {
    $s = Read-Reg 'HKCU:\Software\Valve\Steam' 'SteamPath'; if (-not $s) { return }
    $s = $s.Replace('/', '\'); $l = @($s); $f = Join-Path $s 'steamapps\libraryfolders.vdf'
    if (Test-Path -LiteralPath $f) { foreach ($m in [regex]::Matches([IO.File]::ReadAllText($f), '"path"\s+"([^"]+)"')) { $l += $m.Groups[1].Value.Replace('\\', '\') } }
    return @($l | Sort-Object -Unique)
}
function Find-ModojogoExe([string]$pasta, [string[]]$nomes) {
    foreach ($a in Get-ChildItem -LiteralPath $pasta -Filter '*.exe' -Recurse -File -ErrorAction SilentlyContinue) { if ($nomes -contains $a.BaseName) { $a.FullName } }
}
# Clientes que aparecem na lista de programas instalados. O anti-cheat em si fica de fora de propósito.
function Get-ModojogoClientes {
    foreach ($r in 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall', 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall') {
        foreach ($k in Get-ChildItem -Path (Resolve-Chave $r) -ErrorAction SilentlyContinue) {
            $n = [string]$k.GetValue('DisplayName'); $i = [string]$k.GetValue('DisplayIcon')
            if ($n -match '^(FACEIT|Gamers ?Club)' -and $n -notmatch 'anti|\bAC\b' -and $i -match '^"?([^"]+\.exe)') { @{ Nome = $n; Caminho = $Matches[1] } }
        }
    }
}
function Get-ModojogoInstalados {
    $vistos = @{}
    $lista = @(
        foreach ($b in Get-ModojogoPastasSteam) {
            foreach ($j in $script:ModojogoJogos) {
                if (-not $j.Steam) { continue }
                $m = Join-Path $b "steamapps\appmanifest_$($j.Steam).acf"
                if (-not (Test-Path -LiteralPath $m) -or [IO.File]::ReadAllText($m) -notmatch '"installdir"\s+"([^"]+)"') { continue }
                foreach ($e in Find-ModojogoExe (Join-Path $b "steamapps\common\$($Matches[1])") $j.Exe) { @{ Nome = $j.Nome; Caminho = $e } }
            }
        }
        foreach ($f in Get-ChildItem -Path (Join-Path $env:ProgramData 'Epic\EpicGamesLauncher\Data\Manifests\*.item') -ErrorAction SilentlyContinue) {
            try { $e = [IO.File]::ReadAllText($f.FullName) | ConvertFrom-Json } catch { continue }
            foreach ($j in $script:ModojogoJogos) { foreach ($x in $(if ($e.InstallLocation) { Find-ModojogoExe $e.InstallLocation $j.Exe })) { @{ Nome = $j.Nome; Caminho = $x } } }
        }
        foreach ($p in 'C:\Riot Games\VALORANT', 'C:\Riot Games\League of Legends') {
            if (Test-Path -LiteralPath $p) { foreach ($j in $script:ModojogoJogos) { if ($j.Nome -in 'VALORANT', 'League of Legends') { foreach ($x in Find-ModojogoExe $p $j.Exe) { @{ Nome = $j.Nome; Caminho = $x } } } } }
        }
        Get-ModojogoClientes
    )
    foreach ($i in $lista) { $k = $i.Caminho.ToLowerInvariant(); if (-not $vistos[$k]) { $vistos[$k] = $true; $i } }
}
# Chame depois de Initialize-Motor: acha os jogos e junta os ajustes deles ao catálogo.
# Inclui os que têm backup e já não estão no disco, para sempre dar para desfazer. -Extras recebe caminhos escolhidos pelo usuário.
function Register-ModojogoJogos([string[]]$Extras) {
    $l = @(Get-ModojogoInstalados) + @($Extras | Where-Object { $_ } | ForEach-Object { @{ Nome = $null; Caminho = $_ } })
    $tem = @($l | ForEach-Object { $_.Caminho })
    foreach ($id in (Read-Backup).Keys) { if ($id -match '^jogo-(?:telacheia|dpi|gpu):(.+)$' -and $tem -notcontains $Matches[1]) { $tem += $Matches[1]; $l += @{ Nome = $null; Caminho = $Matches[1] } } }
    Add-Modulo 'modojogo' @{ Ajustes = @(foreach ($i in $l) { Get-ModojogoAjustesDoExe $i.Caminho $i.Nome }); Acoes = @() }
    return $l
}

$script:ModuloModojogo = @{ Ajustes = $script:ModojogoAjustes; Acoes = $script:ModojogoAcoes }
