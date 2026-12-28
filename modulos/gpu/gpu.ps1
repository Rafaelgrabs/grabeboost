# Módulo GPU e hardware: otimizador de GPU, perfil NVIDIA, MSI, discos, periféricos e leitura da BIOS.
# Carregar este arquivo só define funções e dados. Depende do nucleo\Motor.ps1 já carregado.

if (-not ('MB.Nvidia' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;
namespace MB {
    // Fala com o driver pela NVAPI oficial. Não usa programa de terceiros.
    public static class Nvidia {
        [DllImport("nvapi64.dll", EntryPoint = "nvapi_QueryInterface", CallingConvention = CallingConvention.Cdecl)]
        static extern IntPtr Funcao(uint id);
        [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate int F0();
        [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate int F1(IntPtr a);
        [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate int FCria(out IntPtr a);
        [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate int FBase(IntPtr s, out IntPtr p);
        [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate int FLe(IntPtr s, IntPtr p, uint id, IntPtr dados);
        [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate int FGrava(IntPtr s, IntPtr p, IntPtr dados);
        [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate int FApaga(IntPtr s, IntPtr p, uint id);

        // NVDRS_SETTING_V1: 12320 bytes
        const int Tam = 12320, OId = 4100, OTipo = 4104, OPredef = 4112, OPredefValido = 4116, OValorPredef = 4120, OValor = 8220;
        const int NaoAchou = -160;

        static T Pegar<T>(uint id) where T : class {
            IntPtr p = Funcao(id); if (p == IntPtr.Zero) throw new Exception("O driver NVIDIA não tem a função 0x" + id.ToString("X8"));
            return (T)(object)Marshal.GetDelegateForFunctionPointer(p, typeof(T));
        }
        static void Conferir(int r, string o) {
            if (r == 0) return;
            if (r == -137) throw new Exception("O driver NVIDIA pediu permissão de administrador (" + o + ").");
            throw new Exception("O driver NVIDIA recusou: " + o + " (código " + r + ").");
        }
        delegate void Trabalho(IntPtr sessao, IntPtr perfil);
        static void ComPerfilBase(bool salvar, Trabalho t) {
            Conferir(Pegar<F0>(0x0150e828)(), "iniciar");
            try {
                IntPtr s, p; Conferir(Pegar<FCria>(0x0694d52e)(out s), "abrir sessão");
                try {
                    Conferir(Pegar<F1>(0x375dbd6b)(s), "carregar configurações");
                    Conferir(Pegar<FBase>(0xda8466a0)(s, out p), "abrir perfil global");
                    t(s, p);
                    if (salvar) Conferir(Pegar<F1>(0xfcbc7e14)(s), "salvar configurações");
                } finally { Pegar<F1>(0xdad9cff8)(s); }
            } finally { Pegar<F0>(0xd22bdd7e)(); }
        }
        static IntPtr Novo() {
            IntPtr b = Marshal.AllocHGlobal(Tam); Marshal.Copy(new byte[Tam], 0, b, Tam);
            Marshal.WriteInt32(b, Tam | (1 << 16)); return b;
        }
        // Só devolve o que existe no perfil. O que falta usa o padrão do driver.
        public static Dictionary<uint, uint> Ler(uint[] ids) {
            Dictionary<uint, uint> d = new Dictionary<uint, uint>();
            ComPerfilBase(false, delegate(IntPtr s, IntPtr p) {
                FLe le = Pegar<FLe>(0x73bf8338);
                foreach (uint id in ids) {
                    IntPtr b = Novo();
                    try {
                        int r = le(s, p, id, b); if (r == NaoAchou) continue;
                        Conferir(r, "ler 0x" + id.ToString("X8"));
                        if (Marshal.ReadInt32(b, OTipo) != 0) throw new Exception("Tipo inesperado na opção 0x" + id.ToString("X8"));
                        d[id] = unchecked((uint)Marshal.ReadInt32(b, OValor));
                    } finally { Marshal.FreeHGlobal(b); }
                }
            });
            return d;
        }
        public static void Gravar(uint id, uint valor) {
            ComPerfilBase(true, delegate(IntPtr s, IntPtr p) {
                IntPtr b = Novo();
                try {
                    // Igual ao que a NVIDIA já traz no perfil: volta ao padrão em vez de criar uma opção do usuário.
                    if (Pegar<FLe>(0x73bf8338)(s, p, id, b) == 0 && Marshal.ReadInt32(b, OPredefValido) != 0 && unchecked((uint)Marshal.ReadInt32(b, OValorPredef)) == valor) {
                        if (Marshal.ReadInt32(b, OPredef) == 0) Conferir(Pegar<FApaga>(0x53f0381e)(s, p, id), "voltar ao padrão");
                        return;
                    }
                    Marshal.Copy(new byte[Tam], 0, b, Tam);
                    Marshal.WriteInt32(b, Tam | (1 << 16)); Marshal.WriteInt32(b, OId, unchecked((int)id));
                    Marshal.WriteInt32(b, OTipo, 0); Marshal.WriteInt32(b, OValor, unchecked((int)valor));
                    Conferir(Pegar<FGrava>(0x577dd202)(s, p, b), "gravar 0x" + id.ToString("X8"));
                } finally { Marshal.FreeHGlobal(b); }
            });
        }
        public static void Apagar(uint id) {
            ComPerfilBase(true, delegate(IntPtr s, IntPtr p) {
                int r = Pegar<FApaga>(0xe4a26362)(s, p, id); if (r != NaoAchou) Conferir(r, "apagar 0x" + id.ToString("X8"));
            });
        }
    }
    public static class Firmware {
        [DllImport("kernel32.dll", SetLastError = true)] static extern uint EnumSystemFirmwareTables(uint fonte, byte[] b, uint n);
        // Nomes das tabelas ACPI que a BIOS entrega (ex.: IVRS = IOMMU da AMD, DMAR = VT-d da Intel)
        public static string[] TabelasAcpi() {
            uint n = EnumSystemFirmwareTables(0x41435049, null, 0); List<string> l = new List<string>(); if (n == 0) return l.ToArray();
            byte[] b = new byte[n]; EnumSystemFirmwareTables(0x41435049, b, n);
            for (int i = 0; i + 4 <= b.Length; i += 4) l.Add(Encoding.ASCII.GetString(b, i, 4));
            return l.ToArray();
        }
    }
}
'@
}

$script:GpuNvCache = @{ Quando = [datetime]::MinValue; Dados = $null }

# ---------- Leituras do sistema (pequenas, para os testes trocarem) ----------
function Read-GpuNvidia([uint32[]]$ids) { return [MB.Nvidia]::Ler($ids) }
function Write-GpuNvidia([uint32]$id, [uint32]$valor) { [MB.Nvidia]::Gravar($id, $valor) }
function Remove-GpuNvidia([uint32]$id) { [MB.Nvidia]::Apagar($id) }
function Test-GpuNvidia { return Test-Path -LiteralPath (Join-Path $env:windir 'System32\nvapi64.dll') }
function Invoke-GpuPowercfg([string[]]$argumentos) {
    $r = & "$env:windir\System32\powercfg.exe" $argumentos 2>&1
    if ($LASTEXITCODE -ne 0) { throw "powercfg $($argumentos[0]): $(@($r) -join ' ')" }
    return (@($r) -join "`n")
}
function Get-GpuCim([string]$classe, [string]$espaco) { if (-not $espaco) { $espaco = 'root\cimv2' }; return @(Get-CimInstance -Namespace $espaco -ClassName $classe -ErrorAction SilentlyContinue) }
function Get-GpuTabelasAcpi { return @([MB.Firmware]::TabelasAcpi()) }
function Get-GpuDispositivosPci { return @(Get-CimInstance Win32_PnPEntity -Filter "PNPDeviceID LIKE 'PCI\\%'" -ErrorAction SilentlyContinue | Where-Object { $_.Present -ne $false }) }
function Get-GpuVolumes {
    foreach ($v in Get-Volume -ErrorAction SilentlyContinue | Where-Object { $_.DriveLetter -and $_.DriveType -eq 'Fixed' }) {
        $m = @(Get-Partition -DriveLetter $v.DriveLetter -ErrorAction SilentlyContinue | Get-Disk -ErrorAction SilentlyContinue | Get-PhysicalDisk -ErrorAction SilentlyContinue)[0]
        [pscustomobject]@{ Letra = [string]$v.DriveLetter; Tipo = [string]$m.MediaType; Modelo = [string]$m.FriendlyName; Sistema = [string]$v.FileSystemType }
    }
}
function Optimize-GpuVolume([string]$letra, [string]$modo) {
    if ($modo -eq 'ReTrim') { Optimize-Volume -DriveLetter $letra -ReTrim -ErrorAction Stop } else { Optimize-Volume -DriveLetter $letra -Defrag -ErrorAction Stop }
}

# ---------- Perfil NVIDIA ----------
# Ids e valores da NVAPI pública da NVIDIA (NvApiDriverSettings.h). As duas últimas não estão lá: vêm da referência do
# Profile Inspector e, por terem padrão 0, só são gravadas se alguém as tiver ligado.
# D = o que o driver usa quando a opção não está no perfil.
$script:GpuNvOpcoes = @(
    @{ Id = 0x00AC8497; Nome = 'Cache de shaders de 16 GB'; V = 16384; D = 16384 }
    @{ Id = 0x00198FFF; Nome = 'Cache de shaders ligado'; V = 1; D = 1 }
    @{ Id = 0x1057EB71; Nome = 'Energia: desempenho máximo'; V = 1; D = 5 }
    @{ Id = 0x00CE2691; Nome = 'Filtro de textura: alto desempenho'; V = 20; D = 0 }
    @{ Id = 0x007BA09E; Nome = 'Um quadro na fila'; V = 1; D = 0 }
    @{ Id = 0x20C1221E; Nome = 'Otimização em threads (OpenGL)'; V = 1; D = 0 }
    @{ Id = 0x20FDD1F9; Nome = 'Buffer triplo desligado (OpenGL)'; V = 0; D = 0 }
    @{ Id = 0x1074C972; Nome = 'FXAA desligado'; V = 0; D = 0 }
    @{ Id = 0x0098C1AC; Nome = 'MFAA desligado'; V = 0; D = 0 }
    @{ Id = 0x00667329; Nome = 'Oclusão de ambiente desligada'; V = 0; D = 0 }
    @{ Id = 0x0064B541; Nome = 'Taxa de atualização: a mais alta'; V = 1; D = 0 }
    @{ Id = 0x10444444; Nome = 'NVIDIA Image Scaling desligado'; V = 0; D = 0 }
    @{ Id = 0x10115C8A; Nome = 'Whisper Mode desligado'; V = 0; D = 0 }
)
$script:GpuNvVsync = @{ Id = 0x00A879CF; Nome = 'V-Sync desligado'; V = 0x08416747; D = 0x60925292 }

function Get-GpuNvidiaEmCache {
    # Cada leitura abre uma sessão no driver. Um instantâneo de 2 s evita dezenas de sessões por clique.
    $c = $script:GpuNvCache
    if ($null -eq $c.Dados -or ((Get-Date) - $c.Quando).TotalSeconds -gt 2) {
        $c.Dados = Read-GpuNvidia ([uint32[]]@(@($script:GpuNvOpcoes) + $script:GpuNvVsync | ForEach-Object { $_.Id })); $c.Quando = Get-Date
    }
    return $c.Dados
}
$script:GpuLerNvidia = {
    param($o)
    $id = [Convert]::ToUInt32($o.N, 16); $d = Get-GpuNvidiaEmCache
    if ($d.ContainsKey($id)) { return [string]$d[$id] }
}
$script:GpuGravarNvidia = {
    param($o, $valor)
    $id = [Convert]::ToUInt32($o.N, 16)
    try { if ($null -eq $valor -or $valor -eq '') { Remove-GpuNvidia $id } else { Write-GpuNvidia $id ([uint32]$valor) } }
    finally { $script:GpuNvCache.Dados = $null }
}
function Get-GpuNvidiaOps([bool]$comVsync) {
    $l = @($script:GpuNvOpcoes); if ($comVsync) { $l += $script:GpuNvVsync }
    foreach ($x in $l) { @{ T = 'Func'; P = 'nvidia-global'; N = ('0x{0:X8}' -f $x.Id); V = [string]$x.V; D = [string]$x.D; Rotulo = $x.Nome; Ler = $script:GpuLerNvidia; Gravar = $script:GpuGravarNvidia } }
}

# ---------- Plano de energia ----------
$script:GpuPlano = 'b0057b00-57ca-4d3a-9a11-6d6575626f6f'   # id fixo do plano criado pelo Grabe Boost
$script:GpuPlanoModelo = 'e9a42b02-d5df-448d-aa00-03f14749eb61'   # Desempenho Máximo, já vem escondido no Windows
function Test-GpuPlano { return (Invoke-GpuPowercfg @('/list')) -match $script:GpuPlano }
$script:GpuLerPlano = { param($o) if (Test-GpuPlano) { 'criado' } }
$script:GpuGravarPlano = {
    param($o, $valor)
    # Ao desfazer, quem apaga o plano é o Depois, quando ele já não está em uso.
    if ($valor -ne 'criado' -or (Test-GpuPlano)) { return }
    Invoke-GpuPowercfg @('-duplicatescheme', $script:GpuPlanoModelo, $script:GpuPlano) | Out-Null
    Invoke-GpuPowercfg @('/changename', $script:GpuPlano, 'Grabe Boost - Desempenho Máximo') | Out-Null
}
function Remove-GpuPlanoParado { if ((Test-GpuPlano) -and [MB.Nativo]::LerPlano() -ne $script:GpuPlano) { Invoke-GpuPowercfg @('/delete', $script:GpuPlano) | Out-Null } }

# ---------- Ajustes ----------
$script:GpuSistema = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile'
$script:GpuDriver = 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers'
$script:GpuNtfs = 'HKLM:\SYSTEM\CurrentControlSet\Control\FileSystem'
$script:GpuLatencias = @(
    'DefaultD3TransitionLatencyActivelyUsed', 'DefaultD3TransitionLatencyIdleLongTime', 'DefaultD3TransitionLatencyIdleMonitorOff',
    'DefaultD3TransitionLatencyIdleNoContext', 'DefaultD3TransitionLatencyIdleShortTime', 'DefaultD3TransitionLatencyIdleVeryLongTime',
    'DefaultLatencyToleranceIdle0', 'DefaultLatencyToleranceIdle0MonitorOff', 'DefaultLatencyToleranceIdle1', 'DefaultLatencyToleranceIdle1MonitorOff',
    'DefaultLatencyToleranceMemory', 'DefaultLatencyToleranceNoContext', 'DefaultLatencyToleranceNoContextMonitorOff', 'DefaultLatencyToleranceOther',
    'DefaultLatencyToleranceTimerPeriod', 'DefaultMemoryRefreshLatencyToleranceActivelyUsed', 'DefaultMemoryRefreshLatencyToleranceMonitorOff',
    'DefaultMemoryRefreshLatencyToleranceNoContext', 'MonitorLatencyTolerance', 'MonitorRefreshLatencyTolerance'
)
$script:GpuAvisosNvidia = {
    param($d)
    'Desempenho máximo mantém a placa com clock alto e gasta mais energia mesmo com o PC parado.'
    'Um perfil próprio do jogo no Painel de Controle NVIDIA vale mais que este, que é o global.'
    if ($d.Notebook) { 'Em notebook, espere mais calor e menos bateria.' }
}
$script:GpuAjustes = @(
    @{ Id = 'gpu-hags'; Icone = 'E9F5'; Curto = 'HAGS ligado'; Nome = 'Ligar agendamento de GPU por hardware (HAGS)'; Pagina = 'gpu'; Grupo = 'Placa de vídeo'; Selo = 'testar'; Rec = $false; Risco = 'seguro'; Reinicio = $true
       Texto = 'A placa de vídeo passa a organizar a própria fila. O DLSS Frame Generation precisa disto. No CS2 as fontes se contradizem: meça antes e depois.'
       Avisos = { param($d) 'É o oposto do ajuste "Desligar HAGS". Use só um dos dois.' }
       Ops = @(@{ T = 'Reg'; P = $script:GpuDriver; N = 'HwSchMode'; K = 'DWord'; V = 2 }) }
    @{ Id = 'gpu-latencia'; Icone = 'E945'; Curto = 'Latência da GPU'; Nome = 'Latência mínima de energia da GPU (20 chaves)'; Pagina = 'gpu'; Grupo = 'Placa de vídeo'; Selo = 'testar'; Rec = $false; Risco = 'arriscado'; Reinicio = $true
       Texto = 'Pede ao Windows para não deixar a placa entrar em repouso profundo. São chaves sem documentação da Microsoft e sem medição que eu tenha achado.'
       Requisitos = { param($d) "$($d.Gpu)" -notmatch 'Radeon|AMD' }
       Avisos = {
           param($d)
           if ($d.Notebook) { 'Não recomendado em notebook: esquenta e gasta bateria mesmo parado.' }
           'Pode aumentar o consumo com o PC parado. Se a tela piscar ou o driver reiniciar, desfaça.'
       }
       Ops = @(foreach ($n in $script:GpuLatencias) { @{ T = 'Reg'; P = "$script:GpuDriver\Power"; N = $n; K = 'DWord'; V = 1 } }) }
    @{ Id = 'gpu-multimidia'; Icone = 'E7FC'; Curto = 'Prioridade multimídia'; Nome = 'Prioridade multimídia para jogos'; Pagina = 'gpu'; Grupo = 'Windows'; Selo = 'testar'; Rec = $false; Risco = 'seguro'; Reinicio = $true
       Texto = 'Versão fixa dos ajustes de rede e prioridade do Modo Jogo, sem depender de um jogo aberto. Os dois usam os mesmos valores e podem ficar ligados juntos.'
       Avisos = { param($d) 'A reserva de CPU fica em 10%, e não em 0: abaixo de 10 o Windows volta a usar 20.'; 'A Microsoft diz que a prioridade de disco desta categoria não é usada.' }
       Ops = @(
           @{ T = 'Reg'; P = $script:GpuSistema; N = 'NetworkThrottlingIndex'; K = 'DWord'; V = 4294967295; D = 10 }
           @{ T = 'Reg'; P = $script:GpuSistema; N = 'SystemResponsiveness'; K = 'DWord'; V = 10; D = 20 }
           @{ T = 'Reg'; P = "$script:GpuSistema\Tasks\Games"; N = 'Priority'; K = 'DWord'; V = 6; D = 2 }
           @{ T = 'Reg'; P = "$script:GpuSistema\Tasks\Games"; N = 'Scheduling Category'; K = 'String'; V = 'High'; D = 'Medium' }
           @{ T = 'Reg'; P = "$script:GpuSistema\Tasks\Games"; N = 'SFIO Priority'; K = 'String'; V = 'High'; D = 'Normal' }) }
    @{ Id = 'gpu-disco'; Icone = 'EDA2'; Curto = 'NTFS mais leve'; Nome = 'Menos gravações do NTFS'; Pagina = 'gpu'; Grupo = 'Windows'; Selo = 'pequeno'; Rec = $false; Risco = 'atencao'; Reinicio = $true
       Texto = 'O Windows deixa de anotar o último acesso a cada arquivo e de criar o nome curto no formato antigo. Ajuda em pastas com milhares de arquivos, não no FPS.'
       Avisos = { param($d) 'Instaladores muito antigos podem precisar do nome curto. Os nomes que já existem não são apagados.' }
       Ops = @(
           @{ T = 'Reg'; P = $script:GpuNtfs; N = 'NtfsDisableLastAccessUpdate'; K = 'DWord'; V = 2147483649 }
           @{ T = 'Reg'; P = $script:GpuNtfs; N = 'NtfsDisable8dot3NameCreation'; K = 'DWord'; V = 1; D = 2 }) }
    @{ Id = 'gpu-plano'; Icone = 'EC4A'; Curto = 'Desempenho Máximo'; Nome = 'Plano de energia Desempenho Máximo'; Pagina = 'gpu'; Grupo = 'Windows'; Selo = 'testar'; Rec = $false; Risco = 'atencao'
       Texto = 'Cria uma cópia do plano escondido do Windows e passa a usá-la. Ao desfazer, volta ao plano que você usava e apaga a cópia.'
       Avisos = {
           param($d)
           if ($d.Notebook) { 'Não recomendado em notebook: esquenta e gasta bateria.' }
           if ("$($d.Cpu)" -match 'Ryzen') { 'No Ryzen, os testes que achamos mostram pouca ou nenhuma diferença em jogos, com mais consumo parado.' }
       }
       Depois = { Remove-GpuPlanoParado }
       Ops = @(
           @{ T = 'Func'; P = 'plano'; N = 'desempenho-maximo'; V = 'criado'; Ler = $script:GpuLerPlano; Gravar = $script:GpuGravarPlano }
           @{ T = 'Plano'; P = 'esquema'; N = 'ativo'; V = $script:GpuPlano }) }
    @{ Id = 'gpu-nvidia-livre'; Icone = 'E7F4'; Curto = 'NVIDIA sem G-SYNC'; Nome = 'Perfil NVIDIA: competitivo, sem G-SYNC'; Pagina = 'gpu'; Grupo = 'Perfil NVIDIA'; Selo = 'pequeno'; Rec = $false; Risco = 'atencao'
       Texto = 'Ajusta o perfil global do driver para menor atraso e força o V-Sync desligado. Para quem joga com FPS livre. Cada opção volta ao valor exato de antes.'
       Requisitos = { param($d) Test-GpuNvidia }; Avisos = $script:GpuAvisosNvidia; Ops = @(Get-GpuNvidiaOps $true) }
    @{ Id = 'gpu-nvidia-gsync'; Icone = 'E7F4'; Curto = 'NVIDIA com G-SYNC'; Nome = 'Perfil NVIDIA: G-SYNC com Reflex'; Pagina = 'gpu'; Grupo = 'Perfil NVIDIA'; Selo = 'pequeno'; Rec = $false; Risco = 'atencao'
       Texto = 'O mesmo perfil, mas sem tocar no V-Sync. Com G-SYNC, o indicado é V-Sync ligado no painel da NVIDIA, desligado no jogo, e Reflex ligado.'
       Requisitos = { param($d) Test-GpuNvidia }
       Avisos = { param($d) if ((Read-Backup).Contains('gpu-nvidia-livre')) { 'O perfil sem G-SYNC também está ligado e mantém o V-Sync desligado. Desfaça ele.' }; & $script:GpuAvisosNvidia $d }
       Ops = @(Get-GpuNvidiaOps $false) }
)

# ---------- MSI Mode ----------
$script:GpuClassesMsi = @{ '{4d36e968-e325-11ce-bfc1-08002be10318}' = 'Placa de vídeo'; '{4d36e972-e325-11ce-bfc1-08002be10318}' = 'Rede'; '{36fc9e60-c465-11cf-8056-444553540000}' = 'USB' }
function Get-GpuChaveMsi([string]$id) { return "HKLM:\SYSTEM\CurrentControlSet\Enum\$id\Device Parameters\Interrupt Management\MessageSignaledInterruptProperties" }
# Estado: ligado | desligado | sem suporte (o driver não declara a chave, então o Grabe Boost não a cria)
function Get-GpuMsi {
    foreach ($p in Get-GpuDispositivosPci) {
        $t = $script:GpuClassesMsi[[string]$p.ClassGuid]; if (-not $t) { continue }
        $c = Get-GpuChaveMsi $p.PNPDeviceID; $v = Read-Reg $c 'MSISupported'
        $e = 'sem suporte'; if ($v -eq '1') { $e = 'ligado' } elseif (Test-ChaveBruto $c) { $e = 'desligado' }
        [pscustomobject]@{ Nome = [string]$p.Name; Tipo = $t; Dispositivo = [string]$p.PNPDeviceID; Estado = $e }
    }
}
function New-GpuAjusteMsi([string]$dispositivo, [string]$nome, [string]$tipo) {
    return @{ Id = "gpu-msi:$dispositivo"; Icone = 'E950'; Curto = "MSI: $tipo"; Nome = "MSI Mode: $nome"; Pagina = 'hardware'; Grupo = 'MSI Mode'; Selo = 'testar'; Rec = $false; Risco = 'arriscado'; Reinicio = $true
        Texto = 'Troca o jeito como este dispositivo avisa o processador. Placas de vídeo atuais já vêm assim. Só vale a pena se ele estiver desligado e houver travadinhas.'
        Avisos = { param($d) 'Se o driver não aceitar, o dispositivo pode parar ou o Windows pode não iniciar. Crie um ponto de restauração antes.'; 'Atualizar o driver pode voltar o valor.' }
        Ops = @(@{ T = 'Reg'; P = (Get-GpuChaveMsi $dispositivo); N = 'MSISupported'; K = 'DWord'; V = 1 }) }
}
# Chame depois de Initialize-Motor. Junta ao catálogo só os dispositivos desligados, mais os que têm backup.
function Register-GpuMsi {
    $l = @(Get-GpuMsi); $tem = @(); $aj = @()
    foreach ($x in $l) { if ($x.Estado -eq 'desligado') { $tem += $x.Dispositivo; $aj += New-GpuAjusteMsi $x.Dispositivo $x.Nome $x.Tipo } }
    $b = Read-Backup
    foreach ($id in $b.Keys) {
        if ($id -notmatch '^gpu-msi:(PCI\\.+)$' -or $tem -contains $Matches[1]) { continue }
        $aj += New-GpuAjusteMsi $Matches[1] (([string]$b[$id].nome) -replace '^MSI Mode: ', '') 'dispositivo'
    }
    Add-Modulo 'gpu' @{ Ajustes = $aj; Acoes = @() }
    return $l
}

# ---------- Discos ----------
function Get-GpuModoDisco([string]$tipo) { switch ($tipo) { 'SSD' { return 'ReTrim' } 'HDD' { return 'Defrag' } }; return $null }
function Get-GpuJogoAberto {
    # Usa a lista completa do Modo Jogo quando ele está carregado.
    if (Get-Command Get-ModojogoJogoAberto -ErrorAction SilentlyContinue) { $j = Get-ModojogoJogoAberto; if ($j) { return $j.Nome }; return }
    if (Test-Cs2Aberto) { return 'Counter-Strike 2' }
}
function Invoke-GpuDiscos {
    $r = @(); $erros = @()
    foreach ($v in Get-GpuVolumes) {
        $j = Get-GpuJogoAberto; if ($j) { throw "$j está aberto. Feche o jogo antes de otimizar os discos." }
        $m = Get-GpuModoDisco $v.Tipo
        # Sem saber se é SSD ou HD, não faz nada: desfragmentar um SSD só gasta o disco.
        if (-not $m) { $r += "$($v.Letra): pulado, o Windows não informou o tipo do disco"; continue }
        try { Optimize-GpuVolume $v.Letra $m; if ($m -eq 'ReTrim') { $r += "$($v.Letra): TRIM feito" } else { $r += "$($v.Letra): desfragmentado" } }
        catch { $erros += "$($v.Letra): $($_.Exception.Message)" }
    }
    if ($erros.Count) { throw ((@($r) + $erros) -join '. ') }
    if (-not $r.Count) { return 'Nenhum disco interno encontrado.' }
    return ($r -join '. ') + '.'
}
$script:GpuAcoes = @(
    @{ Id = 'gpu-discos'; Icone = 'EDA2'; Nome = 'Otimizar discos'; Pagina = 'hardware'; Grupo = 'Discos'; Irreversivel = $true; FechaCs2 = $true; Demorado = $true
       Texto = 'Faz TRIM nos SSDs e desfragmenta os HDs. O Windows já faz isso toda semana. Em HD grande pode levar horas.'
       Medir = { (@(Get-GpuVolumes | ForEach-Object { "$($_.Letra): $(if ($_.Tipo) { $_.Tipo } else { 'desconhecido' })" }) -join ', ') }
       Executar = { Invoke-GpuDiscos } }
)

# ---------- Periféricos ----------
function Get-GpuPerifericos {
    foreach ($x in Get-GpuCim 'Win32_PointingDevice') { [pscustomobject]@{ Tipo = 'Mouse'; Nome = [string]$x.Name; Fabricante = [string]$x.Manufacturer; Detalhe = '' } }
    foreach ($x in Get-GpuCim 'Win32_Keyboard') { [pscustomobject]@{ Tipo = 'Teclado'; Nome = [string]$x.Description; Fabricante = ''; Detalhe = '' } }
    foreach ($x in Get-GpuCim 'Win32_NetworkAdapter' | Where-Object { $_.PhysicalAdapter -and "$($_.PNPDeviceID)" -match '^(PCI|USB)\\' }) {
        $v = ''; if ($x.NetConnectionStatus -eq 2 -and $x.Speed -and [uint64]$x.Speed -lt 100000000000) { $v = "$([math]::Round([uint64]$x.Speed / 1000000)) Mbps" } elseif ($x.NetConnectionStatus -ne 2) { $v = 'desconectada' }
        [pscustomobject]@{ Tipo = 'Rede'; Nome = [string]$x.Name; Fabricante = [string]$x.Manufacturer; Detalhe = $v }
    }
}

# ---------- BIOS: só leitura ----------
# Situacao: ok | atencao | info | desconhecido. Nada aqui grava.
function New-GpuLinhaBios([string]$id, [string]$nome, [string]$valor, [string]$situacao, [string]$texto) { return [pscustomobject]@{ Id = $id; Nome = $nome; Valor = $valor; Situacao = $situacao; Texto = $texto } }
function Get-GpuBiosEstado($d) {
    if (-not $d) { $d = Get-PcEmCache }
    New-GpuLinhaBios 'placa' 'Placa-mãe e BIOS' "$($d.Placa), BIOS $($d.Bios)" 'info' $(if ($d.BiosData) { "BIOS de $(([datetime]$d.BiosData).ToString('dd/MM/yyyy')). Atualize só pelo site do fabricante da placa." } else { 'Atualize só pelo site do fabricante da placa.' })

    if ($d.Uefi) { New-GpuLinhaBios 'uefi' 'Modo de inicialização' 'UEFI' 'ok' 'Necessário para o Secure Boot.' }
    else { New-GpuLinhaBios 'uefi' 'Modo de inicialização' 'Legado ou não identificado' 'atencao' 'O Secure Boot só funciona em UEFI com disco GPT. Converter exige cuidado: faça backup antes.' }

    if ($d.SecureBoot) { New-GpuLinhaBios 'secureboot' 'Secure Boot' 'Ligado' 'ok' 'O FACEIT exige.' }
    else { New-GpuLinhaBios 'secureboot' 'Secure Boot' 'Desligado' 'atencao' 'O FACEIT exige. Ligue na BIOS, com o PC em modo UEFI.' }

    $t = @(Get-GpuCim 'Win32_Tpm' 'root\cimv2\Security\MicrosoftTpm')[0]
    if (-not $t) { New-GpuLinhaBios 'tpm' 'TPM' 'Não encontrado' 'atencao' 'O FACEIT exige TPM 2.0. Na AMD chama-se fTPM e na Intel PTT. Sem administrador, esta leitura também falha.' }
    else {
        $v = ([string]$t.SpecVersion).Split(',')[0].Trim()
        if ($v -like '2.*' -and $t.IsEnabled_InitialValue) { New-GpuLinhaBios 'tpm' 'TPM' "$v ligado" 'ok' 'O FACEIT exige.' }
        else { New-GpuLinhaBios 'tpm' 'TPM' $(if ($t.IsEnabled_InitialValue) { "Versão $v" } else { "Versão $v, desligado" }) 'atencao' 'O FACEIT exige TPM 2.0 ligado.' }
    }

    $g = @(Get-GpuCim 'Win32_DeviceGuard' 'root\Microsoft\Windows\DeviceGuard')[0]
    if (-not $g) { New-GpuLinhaBios 'vbs' 'VBS' 'Sem leitura' 'desconhecido' 'Não consegui ler a segurança baseada em virtualização.' }
    else {
        $s = [int]$g.VirtualizationBasedSecurityStatus
        $n = 'Desligada'; if ($s -eq 1) { $n = 'Ligada, mas parada' } elseif ($s -eq 2) { $n = 'Ligada' }
        New-GpuLinhaBios 'vbs' 'Segurança por virtualização (VBS)' $n $(if ($s -eq 2) { 'ok' } else { 'info' }) 'O FACEIT pede VBS junto com IOMMU de parte dos jogadores.'
        $h = @($g.SecurityServicesRunning) -contains 2
        New-GpuLinhaBios 'hvci' 'Integridade da Memória (HVCI)' $(if ($h) { 'Ligada' } else { 'Desligada' }) 'info' 'Custa pouco ou nenhum FPS no CS2 e protege o Windows. Deixe como está.'
    }

    $c = @(Get-GpuCim 'Win32_Processor')[0]; $hv = [bool]@(Get-GpuCim 'Win32_ComputerSystem')[0].HypervisorPresent
    # Com o hipervisor rodando, o Windows informa "falso" nesse campo mesmo com a virtualização ligada.
    if ($hv -or $c.VirtualizationFirmwareEnabled) { New-GpuLinhaBios 'svm' 'Virtualização da CPU (SVM / VT-x)' 'Ligada' 'ok' 'A VBS precisa dela. Não desligue.' }
    else { New-GpuLinhaBios 'svm' 'Virtualização da CPU (SVM / VT-x)' 'Desligada' 'atencao' 'A VBS precisa dela. Ligue na BIOS se o FACEIT pedir.' }

    $a = @(); try { $a = @(Get-GpuTabelasAcpi) } catch { $a = @() }
    if (-not $a.Count) { New-GpuLinhaBios 'iommu' 'IOMMU' 'Sem leitura' 'desconhecido' 'Não consegui ler as tabelas ACPI.' }
    elseif ($a -contains 'IVRS' -or $a -contains 'DMAR') { New-GpuLinhaBios 'iommu' 'IOMMU' 'Oferecido pela BIOS' 'ok' 'O FACEIT exige de parte dos jogadores. Não desligue.' }
    else { New-GpuLinhaBios 'iommu' 'IOMMU' 'Não oferecido' 'atencao' 'Ligue IOMMU (AMD) ou VT-d (Intel) na BIOS se o FACEIT pedir.' }
    if ($a.Count) {
        $u = @($a | Sort-Object -Unique)
        New-GpuLinhaBios 'acpi' 'Tabelas ACPI' "$($u.Count) tipos" 'info' $(if ($u -contains 'WPBT') { "Inclui WPBT: a placa-mãe pode instalar um programa do fabricante sozinha. Lista: $($u -join ', ')" } else { "Lista: $($u -join ', ')" })
    }

    $v = @(Get-GpuCim 'Win32_EncryptableVolume' 'root\cimv2\Security\MicrosoftVolumeEncryption')
    if (-not $v.Count) { New-GpuLinhaBios 'bitlocker' 'BitLocker' 'Sem leitura' 'desconhecido' 'Procure por BitLocker no menu Iniciar e confira antes de mexer na BIOS.' }
    else {
        $l = @($v | Where-Object { $_.ProtectionStatus -eq 1 } | ForEach-Object { $_.DriveLetter })
        # 2 = desconhecido, por exemplo um disco bloqueado
        $x = @($v | Where-Object { $_.ProtectionStatus -eq 2 }).Count
        if ($l.Count) { New-GpuLinhaBios 'bitlocker' 'BitLocker' "Ligado em $($l -join ', ')" 'atencao' 'Antes de mudar a BIOS, salve a chave de recuperação (aka.ms/myrecoverykey) e suspenda o BitLocker. Sem ela, você pode perder o acesso aos arquivos.' }
        elseif ($x) { New-GpuLinhaBios 'bitlocker' 'BitLocker' 'Não identificado' 'desconhecido' 'Procure por BitLocker no menu Iniciar e confira antes de mexer na BIOS.' }
        else { New-GpuLinhaBios 'bitlocker' 'BitLocker' 'Desligado' 'ok' 'Mudar a BIOS não vai pedir chave de recuperação.' }
    }

    if ($d.RamVel -and $d.RamNominal) {
        if ($d.RamVel -lt $d.RamNominal) { New-GpuLinhaBios 'ram' 'Velocidade da memória' "$($d.RamVel) de $($d.RamNominal) MT/s" 'atencao' 'Ligue o perfil XMP, DOCP ou EXPO na BIOS. No CS2 a memória pesa bastante.' }
        else { New-GpuLinhaBios 'ram' 'Velocidade da memória' "$($d.RamVel) MT/s" 'ok' 'Se a caixa da memória promete mais do que isto, ligue o perfil XMP, DOCP ou EXPO.' }
    }
    if ($null -ne $d.Bar1) {
        if ($d.Bar1 -gt 256) { New-GpuLinhaBios 'rebar' 'Resizable BAR' 'Ligado' 'ok' 'Ajuda em parte dos jogos. No CS2 é neutro.' }
        else { New-GpuLinhaBios 'rebar' 'Resizable BAR' 'Desligado' 'info' 'Ligue Above 4G Decoding e Re-Size BAR na BIOS. Ajuda em parte dos jogos; no CS2 é neutro.' }
    }
}

$script:GpuBiosPassos = @(
    'Salve a chave de recuperação do BitLocker, se ele estiver ligado, e suspenda a proteção.'
    'Feche tudo. Em Configurações > Sistema > Recuperação (no Windows 10, Atualização e Segurança > Recuperação), escolha Inicialização avançada e depois Configurações de firmware UEFI. Ou aperte Del ou F2 ao ligar o PC.'
    'Tire uma foto de cada tela antes de mudar. Se a sua BIOS permite salvar um perfil, salve um.'
    'Mude uma coisa por vez, salve com F10 e teste o Windows e um jogo antes da próxima.'
    'Se o PC não ligar, desligue da tomada e limpe a CMOS pelo jumper ou pela bateria, como mostra o manual da placa.'
    'De volta ao Windows, abra o Grabe Boost e confira aqui se a leitura mudou.'
)
# Conselho: deixe (não mexa) | opcional | evite. Nomes na BIOS variam por placa; Texto diz o que esperar.
$script:GpuBiosGuia = @(
    @{ Id = 'gearDownMode'; Grupo = 'Memória'; Nome = 'Gear Down Mode'; Conselho = 'evite'; Texto = 'Desligar economiza muito pouca latência e pode deixar a memória instável. O sintoma é travamento ou arquivo corrompido.' }
    @{ Id = 'memoryInterleaving'; Grupo = 'Memória'; Nome = 'Memory Interleaving'; Conselho = 'deixe'; Texto = 'Em Auto já fica ligado com dois pentes. Desligar derruba o desempenho.' }
    @{ Id = 'dramMapInversion'; Grupo = 'Memória'; Nome = 'DRAM Map Inversion'; Conselho = 'deixe'; Texto = 'Muda a ordem interna dos endereços. Sem ganho medido em jogos.' }
    @{ Id = 'aggressorChannel'; Grupo = 'Memória'; Nome = 'Aggressor Channel'; Conselho = 'deixe'; Texto = 'Opção de teste de memória, não de desempenho.' }
    @{ Id = 'dataScramble'; Grupo = 'Memória'; Nome = 'Data Scramble'; Conselho = 'deixe'; Texto = 'Embaralha os dados para reduzir interferência elétrica. Desligar só traz risco.' }
    @{ Id = 'memoryContextRestore'; Grupo = 'Memória'; Nome = 'Memory Context Restore'; Conselho = 'opcional'; Texto = 'Encurta o tempo de ligar, sobretudo em DDR5. Se aparecer tela azul, desligue. Não muda o FPS.' }
    @{ Id = 'powerDownEnable'; Grupo = 'Energia'; Nome = 'Power Down Enable'; Conselho = 'evite'; Texto = 'Desligar reduz um pouco a latência da memória, mas esquenta e pode instabilizar. Mexa só se souber testar memória.' }
    @{ Id = 'powerSupplyIdle'; Grupo = 'Energia'; Nome = 'Power Supply Idle Control'; Conselho = 'opcional'; Texto = 'Use "Typical Current Idle" só se um Ryzen trava com o PC parado.' }
    @{ Id = 'latencyUnderLoad'; Grupo = 'Energia'; Nome = 'Latency Under Load'; Conselho = 'deixe'; Texto = 'Existe em Ryzen mais novos. Em Auto a placa escolhe bem.' }
    @{ Id = 'unusedGppClocksOff'; Grupo = 'Energia'; Nome = 'Unused GPP Clocks Off'; Conselho = 'deixe'; Texto = 'Desliga o relógio de slots vazios. Não afeta jogos.' }
    @{ Id = 'l1Substates'; Grupo = 'Energia'; Nome = 'L1 Substates'; Conselho = 'opcional'; Texto = 'Economia do PCI Express. Desligue só se SSD ou placa de rede somem do Windows.' }
    @{ Id = 'nativeAspm'; Grupo = 'Energia'; Nome = 'Native ASPM'; Conselho = 'deixe'; Texto = 'Decide se o Windows controla a economia do PCI Express. O ajuste do Modo Jogo faz isso sem BIOS.' }
    @{ Id = 'aspm'; Grupo = 'Energia'; Nome = 'ASPM'; Conselho = 'deixe'; Texto = 'Use o ajuste de PCI Express do Grabe Boost, que tem desfazer.' }
    @{ Id = 'pcieClockGating'; Grupo = 'Energia'; Nome = 'PCIe Clock Gating'; Conselho = 'deixe'; Texto = 'Só economia de energia. Sem ganho medido em jogos.' }
    @{ Id = 'renderStandby'; Grupo = 'Energia'; Nome = 'Render Standby'; Conselho = 'deixe'; Texto = 'Vale para o vídeo integrado da Intel. Não afeta a placa dedicada.' }
    @{ Id = 'ecoMode'; Grupo = 'Energia'; Nome = 'ECO Mode'; Conselho = 'opcional'; Texto = 'Limita o consumo do Ryzen. Deixe desligado para jogar; ligue se o PC esquenta demais.' }
    @{ Id = 'prefetchL2Stream'; Grupo = 'CPU'; Nome = 'L2 Stream Prefetcher'; Conselho = 'evite'; Texto = 'Desligar os prefetchers piora o FPS no CS2.' }
    @{ Id = 'prefetchL2UpDown'; Grupo = 'CPU'; Nome = 'L2 Up/Down Prefetcher'; Conselho = 'evite'; Texto = 'Desligar os prefetchers piora o FPS no CS2.' }
    @{ Id = 'prefetchL1Stream'; Grupo = 'CPU'; Nome = 'L1 Stream Prefetcher'; Conselho = 'evite'; Texto = 'Desligar os prefetchers piora o FPS no CS2.' }
    @{ Id = 'prefetchL1Stride'; Grupo = 'CPU'; Nome = 'L1 Stride Prefetcher'; Conselho = 'evite'; Texto = 'Desligar os prefetchers piora o FPS no CS2.' }
    @{ Id = 'prefetchL1Region'; Grupo = 'CPU'; Nome = 'L1 Region Prefetcher'; Conselho = 'evite'; Texto = 'Desligar os prefetchers piora o FPS no CS2.' }
    @{ Id = 'prefetchL1Burst'; Grupo = 'CPU'; Nome = 'L1 Burst Prefetcher'; Conselho = 'evite'; Texto = 'Desligar os prefetchers piora o FPS no CS2.' }
    @{ Id = 'prefetchHardware'; Grupo = 'CPU'; Nome = 'Hardware Prefetcher'; Conselho = 'evite'; Texto = 'Desligar os prefetchers piora o FPS no CS2.' }
    @{ Id = 'prefetchAdjacent'; Grupo = 'CPU'; Nome = 'Adjacent Cache Line Prefetch'; Conselho = 'evite'; Texto = 'Desligar os prefetchers piora o FPS no CS2.' }
    @{ Id = 'peakCurrentControl'; Grupo = 'CPU'; Nome = 'Peak Current Control'; Conselho = 'deixe'; Texto = 'Limite elétrico da CPU. Mudar pode causar desligamentos.' }
    @{ Id = 'cepIntel'; Grupo = 'CPU'; Nome = 'CEP (Intel)'; Conselho = 'deixe'; Texto = 'Proteção da Intel contra tensão baixa. Só interessa a quem reduz a tensão da CPU.' }
    @{ Id = 'prochotVrm'; Grupo = 'CPU'; Nome = 'PROCHOT do VRM'; Conselho = 'evite'; Texto = 'É a proteção que reduz a CPU quando a placa superaquece. Desligar pode queimar componentes.' }
    @{ Id = 'cStates'; Grupo = 'CPU'; Nome = 'C-States'; Conselho = 'deixe'; Texto = 'Com núcleos dormindo, os outros sobem mais o clock. Desligar costuma baixar o clock máximo.' }
    @{ Id = 'monitorMwait'; Grupo = 'CPU'; Nome = 'MONITOR/MWAIT'; Conselho = 'deixe'; Texto = 'O Windows usa para pôr núcleos em repouso. Sem ganho em jogos.' }
    @{ Id = 'legacyUsbSupport'; Grupo = 'Geral'; Nome = 'Legacy USB Support'; Conselho = 'deixe'; Texto = 'Sem ele, o teclado pode não funcionar dentro da BIOS.' }
    @{ Id = 'igpuDisable'; Grupo = 'Geral'; Nome = 'Desligar vídeo integrado'; Conselho = 'opcional'; Texto = 'Só faz sentido se o processador tem vídeo integrado e o monitor está na placa dedicada. Se ela falhar, você fica sem imagem.' }
    @{ Id = 'igpuDisableWithDgpu'; Grupo = 'Geral'; Nome = 'Desligar vídeo integrado com placa dedicada'; Conselho = 'opcional'; Texto = 'Mais seguro que desligar de vez: ele volta se a placa dedicada sair.' }
    @{ Id = 'igpuDisplayPriority'; Grupo = 'Geral'; Nome = 'Vídeo principal'; Conselho = 'opcional'; Texto = 'Escolha PEG ou PCIe se a imagem de inicialização sai na saída errada.' }
    @{ Id = 'opcacheControl'; Grupo = 'Geral'; Nome = 'Opcache Control'; Conselho = 'deixe'; Texto = 'Desligar derruba muito o desempenho do Ryzen.' }
    @{ Id = 'coreWatchdogTimer'; Grupo = 'Geral'; Nome = 'Core Watchdog'; Conselho = 'deixe'; Texto = 'Reinicia o PC quando um núcleo trava. Desligar só esconde o defeito.' }
    @{ Id = 'fchSpreadSpectrum'; Grupo = 'Geral'; Nome = 'Spread Spectrum'; Conselho = 'opcional'; Texto = 'Desligar deixa o clock base mais perto de 100 MHz. O ganho é menor que o erro de medição.' }
    @{ Id = 'psppPolicy'; Grupo = 'Geral'; Nome = 'PSPP Policy'; Conselho = 'deixe'; Texto = 'Economia de velocidade do PCI Express. Em Auto a placa de vídeo já sobe ao jogar.' }
    @{ Id = 'ln2Mode'; Grupo = 'Geral'; Nome = 'LN2 Mode'; Conselho = 'evite'; Texto = 'É para overclock com nitrogênio líquido. Tira proteções da CPU.' }
)
function Get-GpuBiosGuia { return $script:GpuBiosGuia }

$script:ModuloGpu = @{ Ajustes = $script:GpuAjustes; Acoes = $script:GpuAcoes }
