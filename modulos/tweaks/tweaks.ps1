# Módulo de tweaks do Windows: os 95 ajustes da seção 8, menos o perfil NVIDIA (frente gpu).
# Carregar este arquivo só define funções e dados. Quem guarda o original, confere e desfaz é o motor.
# Campos extras além do contrato: Lista (id da lista original), Lento (leitura demorada) e Explorer.

# ---------- Acesso ao sistema ----------
# Só as funções desta seção tocam o Windows fora do registro. Os testes trocam todas elas.
$script:TwCache = @{}
$script:TwPlanoMaximo = 'b0057b00-57ca-4d3a-9a11-6d6575626f6f'   # o mesmo do módulo gpu, para não criar dois planos iguais

# Com o motor em teste, nada aqui pode chegar ao sistema de verdade.
function Assert-TwReal { if ($script:Motor.Teste) { throw 'Bloqueado: o motor está em modo de teste.' } }
function Assert-TwConta {
    Assert-TwReal
    if ([Security.Principal.WindowsIdentity]::GetCurrent().User.Value -ne $script:Motor.Sid) {
        throw 'O Grabe Boost foi aberto com outra conta de administrador. Entre no Windows com a sua conta para mudar isto.'
    }
}
# Uma tela com muitos ajustes repete a mesma consulta lenta: guarda a resposta por alguns segundos.
function Get-TwCache([string]$nome, [scriptblock]$consulta) {
    $c = $script:TwCache[$nome]
    if ($c -and ((Get-Date) - $c.Hora).TotalSeconds -lt 5) { return $c.Valor }
    $v = & $consulta
    $script:TwCache[$nome] = @{ Hora = Get-Date; Valor = $v }
    return $v
}
function Clear-TwCache([string]$nome) { $script:TwCache.Remove($nome) }

function Invoke-TwExe([string]$exe, [string[]]$parametros) {
    Assert-TwReal
    $ErrorActionPreference = 'Continue'
    $saida = (& (Join-Path $env:windir "System32\$exe") $parametros 2>&1 | Out-String).Trim()
    if ($LASTEXITCODE -ne 0) { throw "$exe falhou (código $LASTEXITCODE): $saida" }
    return $saida
}
function Set-TwServicoRodando([string]$nome, [bool]$rodando) {
    Assert-TwReal
    if ($rodando) { Start-Service -Name $nome -ErrorAction SilentlyContinue } else { Stop-Service -Name $nome -Force -ErrorAction Stop }
}
function Get-TwPacotes { Assert-TwReal; return @(Get-TwCache 'pacotes' { Get-AppxPackage -User $script:Motor.Sid -ErrorAction Stop | ForEach-Object { $_.Name } }) }
function Remove-TwPacote([string]$nome) {
    Assert-TwConta; Clear-TwCache 'pacotes'
    # Só da conta atual: os arquivos costumam continuar no PC, e é isso que permite registrar de novo.
    Get-AppxPackage -Name $nome -ErrorAction Stop | Remove-AppxPackage -ErrorAction Stop
}
function Add-TwPacote([string]$nome) {
    Assert-TwConta; Clear-TwCache 'pacotes'
    foreach ($p in @(Get-AppxPackage -AllUsers -Name $nome -ErrorAction SilentlyContinue)) {
        try { Add-AppxPackage -RegisterByFamilyName -MainPackage $p.PackageFamilyName -ErrorAction Stop; return } catch { }
        if (-not $p.InstallLocation) { continue }
        try { Add-AppxPackage -Register (Join-Path $p.InstallLocation 'AppxManifest.xml') -DisableDevelopmentMode -ErrorAction Stop; return } catch { }
    }
    throw "O Windows não guardou uma cópia de $nome. Instale pela Microsoft Store e clique em desfazer de novo."
}
function Get-TwDefender([string]$n) { Assert-TwReal; return [string](Get-TwCache 'defender' { Get-MpPreference -ErrorAction Stop }).$n }
function Set-TwDefender([string]$n, $v) { Assert-TwReal; Clear-TwCache 'defender'; $p = @{ $n = $v }; Set-MpPreference @p -ErrorAction Stop }
function Test-TwProtegidoContraAdulteracao { Assert-TwReal; return [bool](Get-MpComputerStatus -ErrorAction Stop).IsTamperProtected }
function Get-TwCompressao { Assert-TwReal; return [bool](Get-MMAgent -ErrorAction Stop).MemoryCompression }
function Set-TwCompressao([bool]$ligar) { Assert-TwReal; if ($ligar) { Enable-MMAgent -MemoryCompression -ErrorAction Stop } else { Disable-MMAgent -MemoryCompression -ErrorAction Stop } }
function Get-TwReserva {
    Assert-TwReal
    $t = Get-WindowsReservedStorageState -ErrorAction Stop | Format-List * | Out-String
    # "disabled" contém "abled" e "desabilitado" contém "habilitado": o negativo vem primeiro.
    if ($t -match 'disabled|desabilitad|desativad') { return 'Disabled' }
    if ($t -match 'enabled|habilitad|ativad') { return 'Enabled' }
    throw 'Não entendi a resposta do Windows sobre o armazenamento reservado.'
}
function Set-TwReserva([string]$estado) { Assert-TwReal; Set-WindowsReservedStorageState -State $estado -ErrorAction Stop }
function Get-TwSombra {
    Assert-TwReal
    $vol = Get-CimInstance Win32_Volume -Filter "DriveLetter='C:'" -ErrorAction Stop
    $s = Get-CimInstance Win32_ShadowStorage -ErrorAction Stop | Where-Object { $_.Volume.DeviceID -eq $vol.DeviceID } | Select-Object -First 1
    if ($s) { return [string][uint64]$s.MaxSpace }
}
function Get-TwPlacas { if ($script:Motor.Teste) { return @('{TESTE}') }; return @(Get-TwCache 'placas' { Get-NetAdapter -Physical -ErrorAction Stop | ForEach-Object { [string]$_.InterfaceGuid } }) }
# Conta usada na tela de login (HKEY_USERS\.DEFAULT), que o motor não alcança por HKCU nem HKLM.
function Read-TwRegLogin([string]$sub, [string]$n) {
    Assert-TwReal
    $k = [Microsoft.Win32.Registry]::Users.OpenSubKey(".DEFAULT\$sub", $false)
    if ($k) { try { return $k.GetValue($n, $null) } finally { $k.Close() } }
}
function Write-TwRegLogin([string]$sub, [string]$n, $v) {
    Assert-TwReal
    $k = [Microsoft.Win32.Registry]::Users.CreateSubKey(".DEFAULT\$sub")
    try { if ($null -eq $v) { $k.DeleteValue($n, $false) } else { $k.SetValue($n, [string]$v, 'String') } } finally { $k.Close() }
}
function Start-TwOneDriveSetup([string]$exe, [string]$parametros) {
    Assert-TwConta
    $p = if ($parametros) { Start-Process -FilePath $exe -ArgumentList $parametros -PassThru -ErrorAction Stop } else { Start-Process -FilePath $exe -PassThru -ErrorAction Stop }
    if (-not $p.WaitForExit(180000)) { throw 'O instalador do OneDrive demorou mais de 3 minutos.' }
}
function Get-TwInstaladorOneDrive {
    foreach ($d in 'System32', 'SysWOW64') { $f = Join-Path $env:windir "$d\OneDriveSetup.exe"; if (Test-Path -LiteralPath $f) { return $f } }
}

function Initialize-TwNativo {
    if ('TW.Nativo' -as [type]) { return }
    Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
namespace TW {
    public static class Nativo {
        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        public struct DevMode {
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string DeviceName;
            public ushort SpecVersion, DriverVersion, Size, DriverExtra;
            public uint Fields;
            public int PosX, PosY; public uint Orientation, FixedOutput;
            public short Color, Duplex, YResolution, TTOption, Collate;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string FormName;
            public ushort LogPixels;
            public uint Bits, Width, Height, Flags, Hz;
            public uint IcmMethod, IcmIntent, MediaType, DitherType, R1, R2, PanWidth, PanHeight;
        }
        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        public struct DisplayDevice {
            public uint Size;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string Name;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string Text;
            public uint State;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string Id;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string Key;
        }
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern bool EnumDisplayDevicesW(string dev, uint i, ref DisplayDevice d, uint f);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern bool EnumDisplaySettingsW(string dev, int i, ref DevMode m);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int ChangeDisplaySettingsExW(string dev, ref DevMode m, IntPtr h, uint f, IntPtr p);
        [DllImport("user32.dll", SetLastError = true)] static extern bool SystemParametersInfoW(uint a, uint p, IntPtr v, uint f);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr SendMessageTimeoutW(IntPtr h, uint m, IntPtr w, string l, uint f, uint t, out IntPtr r);
        [DllImport("shell32.dll")] static extern void SHChangeNotify(int e, uint f, IntPtr a, IntPtr b);
        [DllImport("powrprof.dll")] static extern bool GetPwrCapabilities(IntPtr c);
        [DllImport("powrprof.dll")] static extern uint PowerReadFriendlyName(IntPtr r, ref Guid s, IntPtr sub, IntPtr set, IntPtr buf, ref uint size);

        static DevMode Novo() { var m = new DevMode(); m.Size = (ushort)Marshal.SizeOf(typeof(DevMode)); return m; }
        // Cada linha: aparelho=Hz atual=maior Hz na mesma resolução
        public static string[] Monitores() {
            var l = new List<string>(); var d = new DisplayDevice(); d.Size = (uint)Marshal.SizeOf(typeof(DisplayDevice));
            for (uint i = 0; EnumDisplayDevicesW(null, i, ref d, 0); i++) {
                if ((d.State & 1) == 0) continue;
                var a = Novo(); if (!EnumDisplaySettingsW(d.Name, -1, ref a)) continue;
                uint max = a.Hz; var m = Novo();
                for (int n = 0; EnumDisplaySettingsW(d.Name, n, ref m); n++)
                    if (m.Width == a.Width && m.Height == a.Height && m.Bits == a.Bits && (m.Flags & 2) == 0 && m.Hz > max) max = m.Hz;
                l.Add(d.Name + "=" + a.Hz + "=" + max);
            }
            return l.ToArray();
        }
        public static int Hertz(string dev, uint hz) {
            var m = Novo(); if (!EnumDisplaySettingsW(dev, -1, ref m)) return -100;
            m.Hz = hz; m.Fields = 0x40000 | 0x80000 | 0x100000 | 0x400000;
            int r = ChangeDisplaySettingsExW(dev, ref m, IntPtr.Zero, 2, IntPtr.Zero);   // 2 = só testar
            return r != 0 ? r : ChangeDisplaySettingsExW(dev, ref m, IntPtr.Zero, 1, IntPtr.Zero);
        }
        public static void Spi(uint acao, uint valor) { SystemParametersInfoW(acao, valor, IntPtr.Zero, 2); }
        // Estruturas de acessibilidade: tamanho no primeiro campo, opções no segundo. A leitura é sempre a ação anterior.
        public static void Acessibilidade(uint gravar, int tam, int opcoes) {
            IntPtr b = Marshal.AllocHGlobal(tam);
            try {
                for (int i = 0; i < tam; i++) Marshal.WriteByte(b, i, 0);
                Marshal.WriteInt32(b, tam);
                if (!SystemParametersInfoW(gravar - 1, (uint)tam, b, 0)) return;
                Marshal.WriteInt32(b, 4, opcoes);
                SystemParametersInfoW(gravar, (uint)tam, b, 0);
            }
            finally { Marshal.FreeHGlobal(b); }
        }
        public static void Avisar() {
            IntPtr r;
            foreach (var s in new string[] { "ImmersiveColorSet", "TraySettings", "Policy", "intl" })
                SendMessageTimeoutW(new IntPtr(0xffff), 0x1A, IntPtr.Zero, s, 2, 200, out r);
            SHChangeNotify(0x08000000, 0x1000, IntPtr.Zero, IntPtr.Zero);
        }
        public static bool EsperaModerna() {
            IntPtr b = Marshal.AllocHGlobal(256);
            try { return GetPwrCapabilities(b) && Marshal.ReadByte(b, 20) != 0; } finally { Marshal.FreeHGlobal(b); }
        }
        public static bool TemPlano(string g) { var x = new Guid(g); uint n = 0; uint r = PowerReadFriendlyName(IntPtr.Zero, ref x, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero, ref n); return (r == 0 || r == 234) && n > 0; }
    }
}
'@
}
function Get-TwMonitores { Assert-TwReal; Initialize-TwNativo; return @([TW.Nativo]::Monitores()) }
function Set-TwMonitor([string]$dev, [uint32]$hz) {
    Assert-TwReal; Initialize-TwNativo
    $r = [TW.Nativo]::Hertz($dev, $hz)
    if ($r -ne 0) { throw "O monitor $dev não aceitou $hz Hz (código $r)." }
}
function Test-TwPlano([string]$g) { Assert-TwReal; Initialize-TwNativo; return [TW.Nativo]::TemPlano($g) }
function Get-TwPlanoAtivo { Assert-TwReal; return [MB.Nativo]::LerPlano() }
function Test-TwEsperaModerna { Assert-TwReal; Initialize-TwNativo; return [TW.Nativo]::EsperaModerna() }

# Estas rodam no Depois, que o motor não chama em teste.
function Update-TwTela { Initialize-TwNativo; [TW.Nativo]::Avisar() }
function Update-TwTeclado {
    Initialize-TwNativo; $c = 'HKCU:\Control Panel\Keyboard'
    $v = Read-Reg $c 'KeyboardSpeed'; [TW.Nativo]::Spi(0x0B, [uint32]$(if ($v) { $v } else { 31 }))
    $d = Read-Reg $c 'KeyboardDelay'; [TW.Nativo]::Spi(0x17, [uint32]$(if ($d) { $d } else { 1 }))
}
function Update-TwAcessibilidade {
    Initialize-TwNativo; $c = 'HKCU:\Control Panel\Accessibility'
    foreach ($x in @(@('StickyKeys', 0x3B, 8), @('ToggleKeys', 0x35, 8), @('Keyboard Response', 0x33, 24))) {
        $f = Read-Reg "$c\$($x[0])" 'Flags'
        if ($f) { [TW.Nativo]::Acessibilidade($x[1], $x[2], [int]$f) }
    }
}
function Update-TwMenu { Initialize-TwNativo; $v = Read-Reg 'HKCU:\Control Panel\Desktop' 'MenuShowDelay'; [TW.Nativo]::Spi(0x6B, [uint32]$(if ($v) { $v } else { 400 })) }
function Restart-TwExplorer {
    Assert-TwReal
    $sessao = (Get-Process -Id $PID).SessionId
    Get-Process explorer -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $sessao } | Stop-Process -Force -ErrorAction Stop
    # O Windows reabre a barra de tarefas sozinho. Só abre daqui se isso não acontecer.
    for ($i = 0; $i -lt 10; $i++) {
        Start-Sleep -Milliseconds 500
        if (Get-Process explorer -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $sessao }) { return 'Explorer reiniciado.' }
    }
    Start-Process (Join-Path $env:windir 'explorer.exe')
    return 'Explorer reiniciado.'
}

# ---------- Regras ----------
# Ryzen com dois blocos de núcleos e 3D V-Cache em um deles: o Windows usa a Game Bar para saber que há um jogo aberto
# e deixá-lo no bloco com o cache. Sem ela, o jogo pode cair no bloco errado.
function Test-TwX3dDuplo([string]$cpu) { return $cpu -match '(?<!\d)(79[05]0X3D|99[05]0X3D|7945HX3D|9955HX3D)' }
function Get-TwNomeCpu { return [string](Read-Reg 'HKLM:\HARDWARE\DESCRIPTION\System\CentralProcessor\0' 'ProcessorNameString') }
function Test-TwPacoteProtegido([string]$nome) { return $nome -like 'Microsoft.XboxGamingOverlay*' -and (Test-TwX3dDuplo (Get-TwNomeCpu)) }
function Test-TwWin11($pc) { return [int]$pc.Build -ge 22000 }
# Marca a operação que só existe no Windows 10 ou no 11. O motor pula a do outro.
function Limit-TwWin([int]$win, $op) { $op.Win = $win; return $op }
# Depois de aplicado e reiniciado, o Windows passa a dizer que não há Espera Moderna: o próprio valor gravado conta.
function Test-TwTemS0([string]$p, [string]$n) { if ($null -ne (Read-Reg $p $n)) { return $true }; return Test-TwEsperaModerna }

# ---------- Leitura e gravação dos ajustes que não são um valor simples de registro ----------
# Início do serviço: Automatic, AutomaticDelayedStart, Manual ou Disabled.
function Get-TwInicio([string]$nome) {
    $c = "HKLM:\SYSTEM\CurrentControlSet\Services\$nome"
    switch (Read-Reg $c 'Start') {
        '2' { if ((Read-Reg $c 'DelayedAutostart') -eq '1') { return 'AutomaticDelayedStart' }; return 'Automatic' }
        '3' { return 'Manual' }
        '4' { return 'Disabled' }
    }
}
function Set-TwInicio([string]$nome, [string]$modo) {
    $sc = @{ Automatic = 'auto'; AutomaticDelayedStart = 'delayed-auto'; Manual = 'demand'; Disabled = 'disabled' }[$modo]
    if (-not $sc) { throw "Tipo de início desconhecido: $modo" }
    Invoke-TwExe 'sc.exe' @('config', $nome, 'start=', $sc) | Out-Null
}
# Serviço que não existe neste Windows conta como desativado: não há o que mudar.
$script:TwLerServico = { param($o) $m = Get-TwInicio $o.N; if ($m) { $m } else { 'Disabled' } }
$script:TwGravarServico = {
    param($o, $valor)
    Set-TwInicio $o.N $valor
    if ($valor -eq 'Disabled') { Set-TwServicoRodando $o.N $false } elseif ($valor -like 'Automatic*') { Set-TwServicoRodando $o.N $true }
}
# Só interessa o que inicia sozinho. Serviço ausente, manual ou desativado já conta como certo e não é tocado.
# Mesmos textos e mesma chave da frente manutenção, para o motor guardar um único original por serviço.
$script:TwLerManual = { param($o) $m = Get-TwInicio $o.N; if ($m -like 'Automatic*') { $m } else { 'Manual' } }
$script:TwGravarManual = { param($o, $valor) Set-TwInicio $o.N $valor }

$script:TwLerPacote = { param($o) if (Test-TwPacoteProtegido $o.N) { return 'ok' }; if (@(Get-TwPacotes) -contains $o.N) { 'instalado' } else { 'ok' } }
$script:TwGravarPacote = {
    param($o, $valor)
    if ($valor -eq 'instalado') { Add-TwPacote $o.N; return }
    if (Test-TwPacoteProtegido $o.N) { throw 'Este processador precisa da Game Bar. Ela não será removida.' }
    Remove-TwPacote $o.N
}

# Um bit dentro de um número: mexe só nele e preserva o resto do que o usuário escolheu.
$script:TwLerBit = { param($o) $v = Read-Reg $o.P $o.N; if ($null -eq $v) { return $null }; [string]([int]$v -band 4) }
$script:TwGravarBit = {
    param($o, $valor)
    if ($null -eq $valor) { Remove-RegBruto $o.P $o.N; return }
    $v = Read-Reg $o.P $o.N; if ($null -eq $v) { $v = $o.Padrao }
    Write-Reg $o.P $o.N 'String' ([string](([int]$v -band -bnot 4) -bor [int]$valor))
}

# Animações dentro de UserPreferencesMask: menus, listas, dicas, sombra das janelas e controles.
$script:TwMascara = [byte[]](0x0E, 0x0C, 0x04, 0, 0x02, 0, 0, 0)
$script:TwLerMascara = {
    param($o)
    $t = Read-Reg $o.P $o.N; if ($null -eq $t) { return $null }
    $b = [Convert]::FromBase64String($t); $s = ''
    for ($i = 0; $i -lt $b.Length -and $i -lt 8; $i++) { $s += '{0:x2}' -f ($b[$i] -band $script:TwMascara[$i]) }
    $s.PadRight(16, '0')
}
$script:TwGravarMascara = {
    param($o, $valor)
    if ($null -eq $valor) { Remove-RegBruto $o.P $o.N; return }
    $t = Read-Reg $o.P $o.N
    $b = if ($t) { [Convert]::FromBase64String($t) } else { [byte[]](0x9E, 0x1E, 0x07, 0x80, 0x12, 0, 0, 0) }
    for ($i = 0; $i -lt $b.Length -and $i -lt 8; $i++) {
        $b[$i] = ($b[$i] -band (0xFF -bxor $script:TwMascara[$i])) -bor [Convert]::ToByte($valor.Substring(2 * $i, 2), 16)
    }
    Write-Reg $o.P $o.N 'Binary' ([Convert]::ToBase64String($b))
}

# O mesmo valor em cada placa de rede física. Estado: "certo" ou guid=valor de cada placa ("-" = não existia).
function Get-TwChavePlaca([string]$tipo, [string]$guid) {
    if ($tipo -eq 'tcp') { return "HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\$guid" }
    $c = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e972-e325-11ce-bfc1-08002be10318}'
    for ($i = 0; $i -lt 100; $i++) { $k = '{0}\{1:d4}' -f $c, $i; if ((Read-Reg $k 'NetCfgInstanceId') -eq $guid) { return $k } }
}
$script:TwLerPlacas = {
    param($o)
    $tudo = $true; $l = @(foreach ($g in Get-TwPlacas) {
        $k = Get-TwChavePlaca $o.Onde $g; if (-not $k) { continue }
        $v = Read-Reg $k $o.N; if ($v -ne [string]$o.Alvo) { $tudo = $false }
        "$g=$(if ($null -eq $v) { '-' } else { $v })"
    })
    if (-not $l.Count) { return $null }
    if ($tudo) { 'certo' } else { $l -join ';' }
}
$script:TwGravarPlacas = {
    param($o, $valor)
    if ($valor -eq 'certo') { $pares = @(Get-TwPlacas | ForEach-Object { "$_=$($o.Alvo)" }) } else { $pares = @($valor.Split(';')) }
    $feitas = 0; $faltou = 0
    foreach ($p in $pares) {
        $g, $v = $p.Split('='); $k = Get-TwChavePlaca $o.Onde $g
        if (-not $k) { $faltou++; continue }
        if ($v -eq '-') { Remove-RegBruto $k $o.N } else { Write-Reg $k $o.N 'DWord' $v }
        $feitas++
    }
    if (-not $feitas) { throw 'Não encontrei nenhuma placa de rede física.' }
    if ($faltou -and $valor -ne 'certo') { throw 'Uma das placas de rede não está mais no PC.' }
}

$script:TwLerMonitores = {
    param($o)
    $m = @(Get-TwMonitores); if (-not $m.Count) { return $null }
    $f = @($m | ForEach-Object { , $_.Split('=') })
    if (@($f | Where-Object { $_[1] -ne $_[2] }).Count) { @($f | ForEach-Object { "$($_[0])=$($_[1])" }) -join ';' } else { 'maximo' }
}
$script:TwGravarMonitores = {
    param($o, $valor)
    if ($valor -eq 'maximo') { foreach ($x in Get-TwMonitores) { $f = $x.Split('='); if ($f[1] -ne $f[2]) { Set-TwMonitor $f[0] $f[2] } } }
    else { foreach ($x in $valor.Split(';')) { $f = $x.Split('='); Set-TwMonitor $f[0] $f[1] } }
}

$script:TwLerPlano = { param($o) if (Test-TwPlano $script:TwPlanoMaximo) { 'criado' } }
$script:TwGravarPlano = {
    param($o, $valor)
    if ($valor -eq 'criado') {
        Invoke-TwExe 'powercfg.exe' @('/duplicatescheme', 'e9a42b02-d5df-448d-aa00-03f14749eb61', $script:TwPlanoMaximo) | Out-Null
        Invoke-TwExe 'powercfg.exe' @('/changename', $script:TwPlanoMaximo, 'Grabe Boost - Desempenho Máximo') | Out-Null
        return
    }
    # Outro ajuste pode ter guardado valores dentro deste plano: apagar agora impediria desfazê-lo.
    $b = Read-Backup
    foreach ($k in $b.Keys) { foreach ($r in $b[$k].ops) { if ("$($r.chave)".EndsWith("|$($script:TwPlanoMaximo)")) { return } } }
    if ((Get-TwPlanoAtivo) -eq $script:TwPlanoMaximo) { return }
    Invoke-TwExe 'powercfg.exe' @('/delete', $script:TwPlanoMaximo) | Out-Null
}

$script:TwLerTick = {
    param($o)
    $t = Invoke-TwExe 'bcdedit.exe' @('/enum', '{current}')
    if ($t -notmatch '(?im)^\s*disabledynamictick\s+(\S+)') { return $null }
    # O valor vem no idioma do Windows (Yes, Sim, Sí...).
    if ($Matches[1] -match '^(y|s|j|o|t)') { 'yes' } else { 'no' }
}
$script:TwGravarTick = {
    param($o, $valor)
    if ($null -eq $valor) { Invoke-TwExe 'bcdedit.exe' @('/deletevalue', '{current}', 'disabledynamictick') | Out-Null }
    else { Invoke-TwExe 'bcdedit.exe' @('/set', '{current}', 'disabledynamictick', $valor) | Out-Null }
}

$script:TwLerCompressao = { param($o) if (Get-TwCompressao) { 'ligada' } else { 'desligada' } }
$script:TwGravarCompressao = { param($o, $valor) Set-TwCompressao ($valor -eq 'ligada') }

# Agrupar serviços = limite igual à memória do PC, em KB.
function Get-TwRamKB { Assert-TwReal; return [string](Get-TwCache 'ram' { [uint32][math]::Min([double][uint32]::MaxValue, [math]::Ceiling((Get-CimInstance Win32_PhysicalMemory -ErrorAction Stop | Measure-Object Capacity -Sum).Sum / 1KB)) }) }
$script:TwLerSvchost = { param($o) $v = Read-Reg $o.P $o.N; if ($null -eq $v) { return $null }; if ([uint64]$v -ge [uint64](Get-TwRamKB)) { "agrupado" } else { $v } }
$script:TwGravarSvchost = {
    param($o, $valor)
    if ($null -eq $valor) { Remove-RegBruto $o.P $o.N } elseif ($valor -eq 'agrupado') { Write-Reg $o.P $o.N 'DWord' (Get-TwRamKB) } else { Write-Reg $o.P $o.N 'DWord' $valor }
}

$script:TwEnergia = 'HKLM:\SYSTEM\CurrentControlSet\Control\Power'
$script:TwLerHibernar = {
    param($o)
    $v = Read-Reg $script:TwEnergia 'HibernateEnabled'; if ($null -eq $v) { $v = Read-Reg $script:TwEnergia 'HibernateEnabledDefault' }
    if ($v -eq '0') { return 'desligada' }
    "ligada;$(Read-Reg $script:TwEnergia 'HiberFileType');$(Read-Reg $script:TwEnergia 'HiberFileSizePercent')"
}
$script:TwGravarHibernar = {
    param($o, $valor)
    if ($valor -eq 'desligada') { Invoke-TwExe 'powercfg.exe' @('/hibernate', 'off') | Out-Null; return }
    Invoke-TwExe 'powercfg.exe' @('/hibernate', 'on') | Out-Null
    $x, $tipo, $pct = $valor.Split(';')
    # "off" pode apagar o tipo e o tamanho do arquivo: devolve os de antes.
    foreach ($i in @(@('HiberFileType', $tipo), @('HiberFileSizePercent', $pct))) { if ($i[1] -and (Read-Reg $script:TwEnergia $i[0]) -ne $i[1]) { Write-Reg $script:TwEnergia $i[0] 'DWord' $i[1] } }
}

$script:TwLerReserva = { param($o) Get-TwReserva }
$script:TwGravarReserva = { param($o, $valor) Set-TwReserva $valor }

$script:TwLimiteSombra = 10GB
$script:TwLerSombra = { param($o) $v = Get-TwSombra; if ($null -eq $v) { return $null }; if ([uint64]$v -le $script:TwLimiteSombra) { 'limitado' } else { $v } }
$script:TwGravarSombra = {
    param($o, $valor)
    if ($null -eq (Get-TwSombra)) { throw 'A Restauração do Sistema está desligada na unidade C:, então não há limite para mudar.' }
    if ($valor -eq 'limitado') { $t = [string]$script:TwLimiteSombra } elseif ([uint64]$valor -eq [uint64]::MaxValue) { $t = 'UNBOUNDED' } else { $t = $valor }
    Invoke-TwExe 'vssadmin.exe' @('Resize', 'ShadowStorage', '/For=C:', '/On=C:', "/MaxSize=$t") | Out-Null
}

$script:TwUninst = 'Software\Microsoft\Windows\CurrentVersion\Uninstall\OneDriveSetup.exe'
$script:TwLerOneDrive = { param($o) if ((Read-Reg "HKCU:\$($script:TwUninst)" 'UninstallString') -or (Read-Reg "HKLM:\$($script:TwUninst)" 'UninstallString')) { 'instalado' } else { 'removido' } }
$script:TwGravarOneDrive = {
    param($o, $valor)
    $setup = Get-TwInstaladorOneDrive
    if (-not $setup) { throw 'O Windows não tem o instalador do OneDrive guardado. Remova ou instale por Configurações > Aplicativos.' }
    if ($valor -eq 'instalado') { Start-TwOneDriveSetup $setup '' }
    else {
        foreach ($p in 'Desktop', 'Personal', 'My Pictures') {
            if ((Read-Reg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders' $p) -match 'OneDrive') {
                throw 'Sua Área de Trabalho, Documentos ou Imagens estão dentro do OneDrive. Pare o backup dessas pastas no OneDrive antes, para não perder o acesso aos arquivos.'
            }
        }
        $todos = ''; if (Read-Reg "HKLM:\$($script:TwUninst)" 'UninstallString') { $todos = ' /allusers' }
        Start-TwOneDriveSetup $setup "/uninstall$todos"
    }
    # O instalador termina antes de atualizar o registro.
    for ($i = 0; $i -lt 60 -and (& $script:TwLerOneDrive $o) -ne $valor; $i++) { Start-Sleep -Seconds 1 }
    if ((& $script:TwLerOneDrive $o) -ne $valor) { throw 'O instalador do OneDrive terminou, mas a mudança não apareceu.' }
}

$script:TwLerDefender = { param($o) Get-TwDefender $o.N }
$script:TwGravarDefender = {
    param($o, $valor)
    if ($o.N -eq 'DisableRealtimeMonitoring' -and $valor -eq 'True' -and (Test-TwProtegidoContraAdulteracao)) {
        throw 'A Proteção contra Adulterações do Windows bloqueia isto, e o Grabe Boost não a contorna. Se quiser mesmo, desligue em Segurança do Windows > Proteção contra vírus e ameaças.'
    }
    if ($valor -in 'True', 'False') { Set-TwDefender $o.N ($valor -eq 'True') } else { Set-TwDefender $o.N ([int]$valor) }
}

$script:TwLerPaginaInicial = { param($o) $v = Read-Reg $o.P $o.N; if ($null -eq $v) { return $null }; if ($v -match '^hide:' -and $v.Substring(5).Split(';') -contains 'home') { 'oculta' } else { 'visivel' } }
$script:TwGravarPaginaInicial = {
    param($o, $valor)
    if ($null -eq $valor) { Remove-RegBruto $o.P $o.N; return }
    $v = [string](Read-Reg $o.P $o.N)
    if ($v -match '^showonly:') { throw 'Este Windows já limita quais páginas de Configurações aparecem. Não vou mexer nessa regra.' }
    $l = @(($v -replace '^hide:', '').Split(';') | Where-Object { $_ -and $_ -ne 'home' })
    if ($valor -eq 'oculta') { $l += 'home' }
    Write-Reg $o.P $o.N 'String' $(if ($l.Count) { "hide:$($l -join ';')" } else { '' })
}

$script:TwLerLogin = { param($o) Read-TwRegLogin $o.Sub $o.N }
$script:TwGravarLogin = { param($o, $valor) Write-TwRegLogin $o.Sub $o.N $valor }

# Perfil padrão do Windows Terminal. O arquivo aceita comentários, então a troca é só no texto do valor.
function Get-TwArquivoTerminal { return [IO.Path]::Combine([string]$script:Motor.Local, 'Packages', 'Microsoft.WindowsTerminal_8wekyb3d8bbwe', 'LocalState', 'settings.json') }
function Get-TwPerfilPs7([string]$t) { foreach ($m in [regex]::Matches($t, '\{[^{}]*(\{[0-9a-fA-F-]{36}\})[^{}]*\}')) { if ($m.Value -match '"source"\s*:\s*"Windows\.Terminal\.PowershellCore"') { return $m.Groups[1].Value } } }
$script:TwLerTerminal = {
    param($o)
    $f = Get-TwArquivoTerminal; if (-not (Test-Path -LiteralPath $f)) { return $null }
    $t = [IO.File]::ReadAllText($f); if ($t -notmatch '"defaultProfile"\s*:\s*"([^"]*)"') { return $null }
    $a = $Matches[1]; if ($a -eq (Get-TwPerfilPs7 $t)) { 'powershell7' } else { $a }
}
$script:TwGravarTerminal = {
    param($o, $valor)
    $f = Get-TwArquivoTerminal; if (-not (Test-Path -LiteralPath $f)) { throw 'Abra o Windows Terminal uma vez antes de mudar isto.' }
    $t = [IO.File]::ReadAllText($f)
    $g = if ($valor -eq 'powershell7') { Get-TwPerfilPs7 $t } else { $valor }
    if (-not $g -or $t -notmatch '"defaultProfile"\s*:') { throw 'O Windows Terminal ainda não listou o PowerShell 7. Abra o Terminal uma vez e tente de novo.' }
    $r = New-Object Text.RegularExpressions.Regex '("defaultProfile"\s*:\s*")[^"]*(")'
    [IO.File]::WriteAllText($f, $r.Replace($t, ('${1}' + $g + '${2}'), 1), (New-Object Text.UTF8Encoding $false))
}

# ---------- Montagem do catálogo ----------
function New-TwReg([string]$p, [string]$n, $v, $padrao = $null, [string]$k = 'DWord') { return @{ T = 'Reg'; P = $p; N = $n; K = $k; V = $v; D = $padrao } }
function New-TwFunc([string]$p, [string]$n, [string]$v, [scriptblock]$ler, [scriptblock]$gravar, $mais = @{}) { return @{ T = 'Func'; P = $p; N = $n; V = $v; Ler = $ler; Gravar = $gravar } + $mais }
function New-Tw([string]$lista, [string]$icone, [string]$nome, [string]$texto, $ops, $mais = @{}) {
    $a = @{ Id = "tw-$lista"; Lista = $lista; Grupo = $script:TwGrupo; Icone = $icone; Nome = $nome; Curto = $nome; Pagina = 'tweaks'; Selo = 'gosto'
        Rec = $false; Risco = 'seguro'; Ops = @($ops) }
    foreach ($k in $mais.Keys) { $a[$k] = $mais[$k] }
    if ($a.Reinicio) { $texto += ' Vale após reiniciar o PC.' }
    elseif ($a.Sessao) { $texto += ' Vale após sair da conta e entrar de novo.' }
    elseif ($a.Explorer) { $texto += ' Se não mudar na hora, reinicie o Explorer.' }
    if ($a.Explorer -and -not $a.Depois) { $a.Depois = { Update-TwTela } }
    $a.Texto = $texto
    return $a
}

function Get-TwAjustes {
    $adv = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
    $cdm = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'
    $desk = 'HKCU:\Control Panel\Desktop'
    $busca = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search'
    $pol = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows'
    $polU = 'HKCU:\Software\Policies\Microsoft\Windows'
    $ctl = 'HKLM:\SYSTEM\CurrentControlSet\Control'
    $svc = 'HKLM:\SYSTEM\CurrentControlSet\Services'
    $cv = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion'
    $cpu = '54533251-82be-4824-96c1-47b60b740d00'
    $x3d = 'Seu processador precisa da Xbox Game Bar para manter o jogo nos núcleos com 3D V-Cache.'
    $win11 = { param($pc) Test-TwWin11 $pc }
    $pouca = { param($pc) if ($pc.RamGB -and $pc.RamGB -le 16) { "Este PC tem $($pc.RamGB) GB de memória. Com 16 GB ou menos, isto pode causar travadinhas quando a memória enche." } }

    # ----- Jogos, vídeo e entrada -----
    $script:TwGrupo = 'Jogos, vídeo e entrada'
    New-Tw 'enable-game-mode' 'E7FC' 'Modo de Jogo' 'Segura o Windows Update e tarefas de fundo enquanto você joga. Já vem ligado de fábrica.' @(
        New-TwReg 'HKCU:\Software\Microsoft\GameBar' 'AutoGameModeEnabled' 1 1) @{ Id = 'modojogo'; Selo = 'pequeno'; Rec = $true }
    New-Tw 'enable-hags' 'E9F5' 'Ligar agendamento de GPU por hardware (HAGS)' 'A placa de vídeo organiza a própria fila de trabalho. O DLSS Frame Generation precisa disto. No CS2 as fontes se contradizem: meça antes e depois.' @(
        New-TwReg "$ctl\GraphicsDrivers" 'HwSchMode' 2) @{ Curto = 'Ligar HAGS'; Selo = 'testar'; Risco = 'atencao'; Reinicio = $true }
    New-Tw 'enable-optimization-for-windowed-games' 'E7C4' 'Otimizações para jogos em janela' 'Reduz a latência de jogos DirectX 10 e 11 em janela ou janela sem borda, segundo a Microsoft. Em tela cheia não muda nada.' @(
        @{ T = 'Dx'; P = 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences'; N = 'SwapEffectUpgradeEnable'; V = 1 }) @{ Id = 'janela'; Curto = 'Jogos em janela'; Selo = 'funciona'; Rec = $true; Requisitos = $win11 }
    New-Tw 'monitor-max-refresh-rate' 'E7F4' 'Monitor na maior taxa de atualização' 'Coloca cada monitor no maior Hz que ele aceita na resolução atual da área de trabalho. Não muda a resolução.' @(
        New-TwFunc 'monitor' 'hz' 'maximo' $script:TwLerMonitores $script:TwGravarMonitores) @{ Curto = 'Hz do monitor'; Selo = 'funciona'; Rec = $true; Risco = 'seguro' }
    New-Tw 'disable-mouse-acceleration' 'E962' 'Desligar aceleração do mouse' 'O cursor anda sempre a mesma distância para o mesmo movimento. Vale na hora. O CS2 lê o mouse direto, então isto serve ao Windows e a jogos antigos.' @(
        New-TwReg 'HKCU:\Control Panel\Mouse' 'MouseSpeed' '0' '1' 'String'
        New-TwReg 'HKCU:\Control Panel\Mouse' 'MouseThreshold1' '0' '6' 'String'
        New-TwReg 'HKCU:\Control Panel\Mouse' 'MouseThreshold2' '0' '10' 'String') @{ Id = 'mouse'; Curto = 'Aceleração do mouse'; Rec = $true }
    New-Tw 'disable-usb-selective-suspend' 'E88E' 'Desligar suspensão seletiva de USB' 'Use se mouse, teclado ou headset falham ou demoram a responder. Sem esse sintoma, não espere diferença. No notebook vale só na tomada.' @(
        @{ T = 'Energia'; P = '2a737441-1930-4402-8d77-b2bebba308a3'; N = '48e6b7a6-50f5-4782-a5d4-53bb8f07e226'; V = 0 }) @{ Id = 'usb'; Curto = 'USB'; Selo = 'testar' }
    New-Tw 'disable-fullscreen-optimizations' 'E740' 'Desligar otimizações de tela cheia em todos os jogos' 'Pede tela cheia exclusiva no lugar do modo híbrido do Windows. Pode deixar o Alt+Tab mais lento e nem todo jogo respeita. Prefira testar em um jogo por vez.' @(
        New-TwReg 'HKCU:\System\GameConfigStore' 'GameDVR_FSEBehaviorMode' 2 0
        New-TwReg 'HKCU:\System\GameConfigStore' 'GameDVR_HonorUserFSEBehaviorMode' 1 0
        New-TwReg 'HKCU:\System\GameConfigStore' 'GameDVR_DXGIHonorFSEWindowsCompatible' 1 0
        New-TwReg 'HKCU:\System\GameConfigStore' 'GameDVR_EFSEFeatureFlags' 0) @{ Curto = 'Tela cheia'; Selo = 'testar'; Risco = 'atencao' }
    New-Tw 'disable-multiplane-overlay' 'E7F4' 'Desligar sobreposição de planos (MPO)' 'Só vale a pena se a tela pisca ou trava com navegador, Discord ou gravação abertos. Pode aumentar a latência em janela.' @(
        New-TwReg 'HKLM:\SOFTWARE\Microsoft\Windows\Dwm' 'OverlayTestMode' 5) @{ Curto = 'MPO'; Selo = 'testar'; Risco = 'atencao'; Reinicio = $true
        Avisos = { param($pc) if ([int]$pc.Build -ge 26100) { 'Há relatos de que o Windows 11 24H2 e mais novos ignoram este valor. Confira se o problema sumiu; se não, desfaça.' } } }
    New-Tw 'disable-background-capture' 'E714' 'Desligar gravação do Game Bar' 'Impede o Windows de capturar o jogo em segundo plano. Só dá ganho se a captura estava ativa. ShadowPlay e Medal continuam funcionando.' @(
        New-TwReg 'HKCU:\System\GameConfigStore' 'GameDVR_Enabled' 0 1
        New-TwReg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR' 'AppCaptureEnabled' 0 1
        New-TwReg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR' 'HistoricalCaptureEnabled' 0 0) @{ Id = 'gravacao'; Curto = 'Gravação em segundo plano'; Selo = 'funciona'; Rec = $true
        Avisos = { param($pc) if (Test-TwX3dDuplo $pc.Cpu) { 'Isto desliga só a gravação. Não remova a Xbox Game Bar: seu processador precisa dela para usar o 3D V-Cache.' } } }
    New-Tw 'disable-gamebar' 'E7FC' 'Não abrir a Game Bar pelo controle' 'O botão Xbox do controle deixa de abrir a Game Bar, e a tela de boas-vindas dela some. O Win+G continua funcionando.' @(
        New-TwReg 'HKCU:\Software\Microsoft\GameBar' 'UseNexusForGameBarEnabled' 0 1
        New-TwReg 'HKCU:\Software\Microsoft\GameBar' 'ShowStartupPanel' 0 1) @{ Curto = 'Game Bar'
        Requisitos = { param($pc) -not (Test-TwX3dDuplo $pc.Cpu) }; Avisos = { param($pc) if (Test-TwX3dDuplo $pc.Cpu) { 'Bloqueado: seu processador precisa da Xbox Game Bar para usar o 3D V-Cache.' } } }
    $jogos = 'Microsoft.GamingApp', 'Microsoft.XboxApp', 'Microsoft.Xbox.TCUI', 'Microsoft.XboxSpeechToTextOverlay', 'Microsoft.XboxGamingOverlay'
    New-Tw 'remove-gaming-apps' 'E74D' 'Remover os apps do Xbox' 'Tira o app Xbox, a Game Bar e os complementos da sua conta. O login do Xbox fica, porque alguns jogos usam.' @(
        foreach ($p in $jogos) { New-TwFunc 'pacote' $p 'ok' $script:TwLerPacote $script:TwGravarPacote }) @{ Curto = 'Apps do Xbox'; Risco = 'arriscado'; Lento = $true
        Avisos = { param($pc)
            'Não use se você joga pelo Game Pass ou usa a Game Bar.'
            'Desfazer reinstala os apps, mas as configurações deles se perdem. Se o Windows não tiver mais a cópia, será preciso baixar da Microsoft Store.'
            if (Test-TwX3dDuplo $pc.Cpu) { 'A Xbox Game Bar será mantida: seu processador precisa dela para usar o 3D V-Cache.' } } }
    New-Tw 'disable-call-volume-ducking' 'E767' 'Não abaixar o som durante chamadas' 'O Windows deixa de reduzir o volume do jogo quando detecta uma chamada de voz.' @(
        New-TwReg 'HKCU:\Software\Microsoft\Multimedia\Audio' 'UserDuckingPreference' 3 1) @{ Curto = 'Som em chamadas'; Selo = 'funciona'; Rec = $true }
    New-Tw 'disable-keyboard-layout-hotkey' 'E765' 'Desligar atalho de trocar o idioma do teclado' 'Alt+Shift e Ctrl+Shift deixam de trocar o layout no meio do jogo. O Win+Espaço continua.' @(
        New-TwReg 'HKCU:\Keyboard Layout\Toggle' 'Hotkey' '3' '1' 'String'
        New-TwReg 'HKCU:\Keyboard Layout\Toggle' 'Language Hotkey' '3' '1' 'String'
        New-TwReg 'HKCU:\Keyboard Layout\Toggle' 'Layout Hotkey' '3' '2' 'String') @{ Curto = 'Atalho de idioma'; Selo = 'funciona'; Sessao = $true }
    $acc = 'HKCU:\Control Panel\Accessibility'
    New-Tw 'disable-sticky-keys' 'E765' 'Desligar atalhos das teclas de aderência' 'Apertar Shift cinco vezes, ou segurar Shift ou Num Lock, deixa de abrir a janela que tira você do jogo. Os recursos continuam disponíveis em Acessibilidade.' @(
        New-TwFunc "$acc\StickyKeys" 'Flags' '0' $script:TwLerBit $script:TwGravarBit @{ Padrao = 510 }
        New-TwFunc "$acc\ToggleKeys" 'Flags' '0' $script:TwLerBit $script:TwGravarBit @{ Padrao = 62 }
        New-TwFunc "$acc\Keyboard Response" 'Flags' '0' $script:TwLerBit $script:TwGravarBit @{ Padrao = 126 }) @{ Curto = 'Teclas de aderência'; Selo = 'funciona'; Rec = $true; Depois = { Update-TwAcessibilidade } }
    New-Tw 'disable-surprise-update-restarts' 'E777' 'Não reiniciar por atualização entre 10h e 4h' 'Define 18 horas de uso, o máximo que o Windows aceita. As atualizações continuam chegando e o reinício fica para a madrugada. Configurações passa a mostrar "gerenciado pela organização".' @(
        New-TwReg "$pol\WindowsUpdate" 'SetActiveHours' 1
        New-TwReg "$pol\WindowsUpdate" 'ActiveHoursStart' 10
        New-TwReg "$pol\WindowsUpdate" 'ActiveHoursEnd' 4) @{ Curto = 'Reinício do Update'; Selo = 'funciona' }
    New-Tw 'global-timer-resolution' 'E916' 'Permitir temporizador preciso global' 'Volta ao comportamento antigo, em que um programa podia acelerar o relógio do sistema inteiro. Sozinho não faz nada: precisa de um programa pedindo 0,5 ms. Gasta mais energia.' @(
        New-TwReg "$ctl\Session Manager\kernel" 'GlobalTimerResolutionRequests' 1 0) @{ Curto = 'Temporizador global'; Selo = 'testar'; Risco = 'atencao'; Reinicio = $true; Requisitos = $win11 }
    New-Tw 'input-queue-size' 'E962' 'Reduzir a fila do mouse e do teclado' 'Diminui de 100 para 50 os eventos que o Windows guarda. Não achei medição que mostre menos atraso.' @(
        New-TwReg "$svc\mouclass\Parameters" 'MouseDataQueueSize' 50 100
        New-TwReg "$svc\kbdclass\Parameters" 'KeyboardDataQueueSize' 50 100) @{ Curto = 'Fila de entrada'; Selo = 'testar'; Risco = 'arriscado'; Reinicio = $true
        Avisos = { param($pc) 'Em mouses de 2000 a 8000 Hz a fila menor pode encher e perder movimentos. Não use nesse caso.' } }
    New-Tw 'keyboard-repeat-rate' 'E765' 'Repetição de tecla mais rápida' 'Menor espera e maior velocidade ao segurar uma tecla. Ajuda ao digitar. Jogos não usam isto.' @(
        New-TwReg 'HKCU:\Control Panel\Keyboard' 'KeyboardDelay' '0' '1' 'String'
        New-TwReg 'HKCU:\Control Panel\Keyboard' 'KeyboardSpeed' '31' '31' 'String') @{ Curto = 'Repetição de tecla'; Depois = { Update-TwTeclado } }

    # ----- Processador, energia, memória e sistema -----
    $script:TwGrupo = 'Processador, energia e sistema'
    New-Tw 'ultimate-performance-plan' 'EC4A' 'Plano Desempenho Máximo' 'Cria e ativa o plano que quase não deixa o processador descansar. Os testes que achei mostram pouca ou nenhuma diferença em jogos, com mais consumo.' @(
        New-TwFunc 'plano' 'desempenho-maximo' 'criado' $script:TwLerPlano $script:TwGravarPlano
        @{ T = 'Plano'; P = 'esquema'; N = 'ativo'; V = $script:TwPlanoMaximo }) @{ Selo = 'testar'; Risco = 'atencao'
        Avisos = { param($pc)
            if ($pc.Notebook) { 'Em notebook, esquenta mais e gasta a bateria mais rápido.' }
            if (Test-TwX3dDuplo $pc.Cpu) { 'Para o seu processador a recomendação é o plano Equilibrado: é ele que estaciona os núcleos sem 3D V-Cache durante o jogo.' } } }
    New-Tw 'disable-core-parking' 'E950' 'Não estacionar núcleos do processador' 'Mantém todos os núcleos acordados. O plano Equilibrado dos Ryzen e Intel atuais já faz isso quando há carga.' @(
        @{ T = 'Energia'; P = $cpu; N = '0cc5b647-c1df-4637-891a-dec35c318583'; V = 100 }) @{ Curto = 'Núcleos estacionados'; Selo = 'testar'; Risco = 'atencao'
        Requisitos = { param($pc) -not (Test-TwX3dDuplo $pc.Cpu) }
        Avisos = { param($pc) if (Test-TwX3dDuplo $pc.Cpu) { 'Bloqueado: seu processador precisa estacionar núcleos para manter o jogo no 3D V-Cache.' }; if ($pc.Notebook) { 'Em notebook, aumenta calor e consumo na tomada.' } } }
    New-Tw 'disable-core-isolation' 'EA18' 'Desligar Integridade da Memória' 'Reduz a segurança do Windows. Num teste com CS2, o ganho foi de 1,6% no FPS médio e o 1% low piorou.' @(
        New-TwReg "$ctl\DeviceGuard\Scenarios\HypervisorEnforcedCodeIntegrity" 'Enabled' 0) @{ Curto = 'Integridade da Memória'; Selo = 'testar'; Risco = 'arriscado'; Reinicio = $true
        Avisos = { param($pc)
            'Deixa drivers maliciosos rodarem com mais facilidade. Recomendo manter ligada.'
            if ($pc.Faceit) { 'Você usa o FACEIT: ele exige VBS de parte dos jogadores, e desligar isto pode impedir você de jogar.' }
            else { 'FACEIT e Vanguard podem exigir esta proteção e impedir você de jogar.' } } }
    New-Tw 'disable-cpu-turbo' 'E9CA' 'Desligar o turbo do processador' 'Limita o processador à frequência base. Esfria e silencia o PC, mas derruba o FPS.' @(
        @{ T = 'Energia'; P = $cpu; N = 'be337238-0d82-4146-a960-4f3749d470c7'; V = 0 }) @{ Curto = 'Turbo'; Risco = 'arriscado'
        Avisos = { param($pc) 'Reduz bastante o desempenho em jogos limitados pelo processador, como o CS2. Só faz sentido contra calor excessivo.' } }
    New-Tw 'disable-dynamic-ticking' 'E916' 'Desligar o relógio dinâmico' 'O Windows deixa de pausar o temporizador quando está ocioso. Gasta mais energia e não achei ganho medido em jogos.' @(
        New-TwFunc 'bcd' 'disabledynamictick' 'yes' $script:TwLerTick $script:TwGravarTick) @{ Curto = 'Relógio dinâmico'; Selo = 'testar'; Risco = 'atencao'; Reinicio = $true; Lento = $true
        Avisos = { param($pc) 'Muda a configuração de inicialização. Se você usa BitLocker, tenha a chave de recuperação em mãos.' } }
    New-Tw 'set-win32-priority-separation' 'E9D9' 'Prioridade para o programa em primeiro plano' 'Grava 26 em hexadecimal, que dá mais tempo de processador à janela ativa. Equivale ao que o Windows já usa em PCs, então não espere mudança.' @(
        New-TwReg "$ctl\PriorityControl" 'Win32PrioritySeparation' 38 2) @{ Curto = 'Primeiro plano'; Selo = 'testar' }
    New-Tw 'disable-memory-compression' 'E964' 'Desligar compressão de memória' 'Poupa um pouco de processador em troca de mais memória ocupada.' @(
        New-TwFunc 'memoria' 'compressao' 'desligada' $script:TwLerCompressao $script:TwGravarCompressao) @{ Curto = 'Compressão de memória'; Selo = 'testar'; Risco = 'atencao'; Reinicio = $true; Lento = $true; Avisos = $pouca }
    New-Tw 'disable-sysmain' 'E964' 'Desligar o SysMain (antigo Superfetch)' 'Para de pré-carregar programas na memória. Pode ajudar se ele estiver usando muito disco. Os programas abrem um pouco mais devagar.' @(
        New-TwFunc 'servico' 'SysMain' 'Disabled' $script:TwLerServico $script:TwGravarServico) @{ Curto = 'SysMain'; Selo = 'testar'; Risco = 'atencao'; Avisos = $pouca }
    New-Tw 'disable-paging-executive' 'E964' 'Manter o núcleo do Windows na memória' 'Impede que drivers e partes do sistema vão para o disco. Com memória sobrando, isso já quase não acontece.' @(
        New-TwReg "$ctl\Session Manager\Memory Management" 'DisablePagingExecutive' 1 0) @{ Curto = 'Núcleo na memória'; Selo = 'testar'; Risco = 'atencao'; Reinicio = $true; Avisos = $pouca }
    New-Tw 'svchost-split-threshold' 'E9D9' 'Agrupar serviços do Windows' 'Junta os serviços em menos processos. Economiza alguma memória, sem efeito esperado no FPS.' @(
        New-TwFunc $ctl 'SvcHostSplitThresholdInKB' 'agrupado' $script:TwLerSvchost $script:TwGravarSvchost) @{ Curto = 'Agrupar serviços'; Selo = 'testar'; Risco = 'atencao'; Reinicio = $true; Lento = $true
        Avisos = { param($pc) 'Com os serviços juntos, a falha de um pode derrubar os vizinhos.' } }
    New-Tw 'automatic-pagefile' 'E8B7' 'Memória virtual automática' 'Devolve ao Windows o controle do arquivo de paginação. É o padrão e evita jogos fechando por falta de memória.' @(
        New-TwReg "$ctl\Session Manager\Memory Management" 'PagingFiles' '?:\pagefile.sys' $null 'MultiString') @{ Curto = 'Memória virtual'; Selo = 'funciona'; Reinicio = $true }
    $manuais = 'MapsBroker', 'TrkWks', 'PcaSvc', 'DusmSvc', 'WpcMonSvc', 'PhoneSvc', 'RetailDemo', 'WMPNetworkSvc', 'Fax', 'edgeupdate', 'WalletService', 'workfolderssvc', 'AJRouter', 'InventorySvc'
    New-Tw 'set-services-to-manual' 'E9D9' 'Serviços pouco usados só sob demanda' 'Mapas, telefone, loja de demonstração, fax e outros deixam de abrir com o Windows, mas ainda iniciam se algo precisar. Nada é desativado, e os serviços essenciais ficam de fora.' @(
        foreach ($s in $manuais) { New-TwFunc 'servico' $s 'Manual' $script:TwLerManual $script:TwGravarManual }) @{ Curto = 'Serviços sob demanda'; Selo = 'pequeno'; Risco = 'atencao'; Reinicio = $true }
    New-Tw 'disable-hibernation' 'E708' 'Desligar hibernação' 'Apaga o arquivo de hibernação e libera alguns GB no disco. Também desliga a Inicialização Rápida.' @(
        New-TwFunc 'energia' 'hibernacao' 'desligada' $script:TwLerHibernar $script:TwGravarHibernar) @{ Curto = 'Hibernação'; Risco = 'atencao'
        Avisos = { param($pc) if ($pc.Notebook) { 'Em notebook, sem hibernação você perde o que estiver aberto se a bateria acabar durante a suspensão.' } } }
    New-Tw 'disable-fast-startup' 'E916' 'Desligar Inicialização Rápida' 'Faz "Desligar" encerrar o Windows por completo, o que evita drivers presos em estado ruim. O PC liga alguns segundos mais devagar.' @(
        New-TwReg "$ctl\Session Manager\Power" 'HiberbootEnabled' 0 1) @{ Id = 'inicializacaorapida'; Curto = 'Inicialização Rápida' }
    New-Tw 'enable-s3-sleep' 'E708' 'Usar a suspensão clássica (S3)' 'Troca a Espera Moderna pela suspensão que desliga quase tudo. Só funciona se a BIOS ainda oferecer S3.' @(
        New-TwReg "$ctl\Power" 'PlatformAoAcOverride' 0) @{ Curto = 'Suspensão S3'; Selo = 'testar'; Risco = 'arriscado'; Reinicio = $true
        Requisitos = { param($pc) Test-TwTemS0 'HKLM:\SYSTEM\CurrentControlSet\Control\Power' 'PlatformAoAcOverride' }
        Avisos = { param($pc) 'Se a BIOS não tiver S3, a opção Suspender some e o PC pode não acordar. Salve tudo antes do primeiro teste.' } }
    $rs0 = 'HKLM:\SOFTWARE\Policies\Microsoft\Power\PowerSettings\f15576e8-98b7-4186-b944-eafa664402d9'
    New-Tw 'disable-s0-sleep-network' 'E701' 'Sem internet durante a Espera Moderna' 'O PC deixa de baixar e-mails e atualizações enquanto dorme. Economiza bateria.' @(
        New-TwReg $rs0 'ACSettingIndex' 0
        New-TwReg $rs0 'DCSettingIndex' 0) @{ Curto = 'Rede na suspensão'; Selo = 'funciona'
        Requisitos = { param($pc) Test-TwTemS0 'HKLM:\SOFTWARE\Policies\Microsoft\Power\PowerSettings\f15576e8-98b7-4186-b944-eafa664402d9' 'ACSettingIndex' } }
    New-Tw 'disable-wake-timers' 'E823' 'Não deixar tarefas acordarem o PC' 'Impede que atualizações e manutenção liguem o PC suspenso de madrugada. Alarmes também deixam de acordá-lo.' @(
        @{ T = 'Energia'; P = '238c9fa8-0aad-41ed-83f4-97be242c8f20'; N = 'bd3b718a-0680-4d9d-8ab2-e1d2b4ac806d'; V = 0 }) @{ Curto = 'Acordar sozinho'; Selo = 'funciona' }
    New-Tw 'disable-ntfs-last-access' 'EDA2' 'Não gravar a data do último acesso' 'Menos escritas pequenas no disco. Muitos PCs já vêm assim. Programas de backup antigos podem usar essa data.' @(
        New-TwReg "$ctl\FileSystem" 'NtfsDisableLastAccessUpdate' 2147483649) @{ Curto = 'Último acesso'; Selo = 'pequeno'; Reinicio = $true }
    New-Tw 'disable-8dot3-names' 'E8A5' 'Não criar nomes curtos de arquivo' 'Deixa de criar os nomes antigos no estilo ARQUIV~1. Só vale para arquivos novos, e o ganho aparece em pastas com milhares de itens.' @(
        New-TwReg "$ctl\FileSystem" 'NtfsDisable8dot3NameCreation' 1) @{ Curto = 'Nomes curtos'; Selo = 'pequeno'; Risco = 'atencao'; Reinicio = $true
        Avisos = { param($pc) 'Instaladores muito antigos podem falhar sem os nomes curtos.' } }
    New-Tw 'disable-reserved-storage' 'EDA2' 'Liberar o armazenamento reservado' 'O Windows separa cerca de 7 GB para atualizações. Desligar devolve esse espaço.' @(
        New-TwFunc 'disco' 'reservado' 'Disabled' $script:TwLerReserva $script:TwGravarReserva) @{ Curto = 'Espaço reservado'; Selo = 'funciona'; Risco = 'atencao'; Lento = $true
        Avisos = { param($pc) 'Se o disco encher, as atualizações do Windows podem falhar. Também não funciona enquanto houver atualização pendente.' } }
    New-Tw 'disable-storage-sense' 'E74D' 'Desligar a limpeza automática do Windows' 'O Sensor de Armazenamento deixa de apagar temporários e itens da lixeira por conta própria. A limpeza passa a depender de você.' @(
        New-TwReg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\StorageSense\Parameters\StoragePolicy' '01' 0) @{ Curto = 'Sensor de Armazenamento' }
    New-Tw 'limit-restore-snapshots' 'E777' 'Limitar pontos de restauração a 10 GB' 'Define um teto para o espaço dos pontos de restauração na unidade C:.' @(
        New-TwFunc 'disco' 'sombra' 'limitado' $script:TwLerSombra $script:TwGravarSombra) @{ Curto = 'Pontos de restauração'; Selo = 'funciona'; Risco = 'arriscado'; Lento = $true
        Avisos = { param($pc) 'Se os pontos atuais passarem de 10 GB, o Windows apaga os mais antigos na hora. Desfazer devolve o limite, mas não os pontos apagados.' } }

    # ----- Rede -----
    $script:TwGrupo = 'Rede'
    New-Tw 'disable-nic-power-saving' 'E839' 'Desligar economia de energia da placa de rede' 'Evita que o link adormeça e que o Windows desligue a placa. Ajuda na estabilidade; não baixa o ping médio. A internet cai por alguns segundos ao aplicar.' @(
        @{ T = 'Nic'; N = '*EEE'; V = 0 }, @{ T = 'Nic'; N = 'EnableGreenEthernet'; V = 0 }, @{ T = 'Nic'; N = 'PowerSavingMode'; V = 0 }
        New-TwFunc 'placas' 'PnPCapabilities' 'certo' $script:TwLerPlacas $script:TwGravarPlacas @{ Onde = 'classe'; Alvo = 24 }) @{ Id = 'rede'; Curto = 'Economia da rede'; Selo = 'pequeno'; Rec = $true; FechaCs2 = $true; Reinicio = $true }
    New-Tw 'disable-delivery-optimization' 'E898' 'Não enviar atualizações para outros PCs' 'O Windows pode usar seu upload para distribuir atualizações, o que atrapalha o ping. Depois disto, Configurações mostra "gerenciado pela organização" nessa opção: é normal.' @(
        New-TwReg "$pol\DeliveryOptimization" 'DODownloadMode' 0) @{ Id = 'p2p'; Curto = 'Upload do Windows Update'; Selo = 'funciona'; Rec = $true }
    New-Tw 'prefer-ipv4-over-ipv6' 'E774' 'Preferir IPv4 ao IPv6' 'Ajuda quando sua operadora tem IPv6 com rota ruim. O IPv6 continua ligado.' @(
        New-TwReg "$svc\Tcpip6\Parameters" 'DisabledComponents' 32) @{ Curto = 'Preferir IPv4'; Selo = 'testar'; Risco = 'atencao'; Reinicio = $true
        Avisos = { param($pc) 'Usa a mesma opção que "Desligar IPv6": ligue só um dos dois.' } }
    New-Tw 'disable-ipv6' 'E774' 'Desligar IPv6' 'A Microsoft não recomenda: prefira a opção de priorizar o IPv4, que resolve o mesmo problema sem quebrar recursos.' @(
        New-TwReg "$svc\Tcpip6\Parameters" 'DisabledComponents' 255) @{ Curto = 'IPv6'; Selo = 'testar'; Risco = 'arriscado'; Reinicio = $true
        Avisos = { param($pc)
            'Pode quebrar recursos do Windows e jogos ou redes que dependem de IPv6.'
            'Usa a mesma opção que "Preferir IPv4 ao IPv6": ligue só um dos dois.' } }
    New-Tw 'optimize-network-settings' 'E839' 'Enviar pacotes TCP sem espera (Nagle)' 'Não ajuda no CS2: as partidas usam UDP, e isto só vale para TCP. Pode reduzir o atraso em jogos que usam TCP, como alguns MMOs.' @(
        New-TwFunc 'interfaces' 'TcpAckFrequency' 'certo' $script:TwLerPlacas $script:TwGravarPlacas @{ Onde = 'tcp'; Alvo = 1 }
        New-TwFunc 'interfaces' 'TCPNoDelay' 'certo' $script:TwLerPlacas $script:TwGravarPlacas @{ Onde = 'tcp'; Alvo = 1 }) @{ Curto = 'TCP sem espera'; Selo = 'testar'; Risco = 'atencao'; Reinicio = $true
        Avisos = { param($pc) 'O CS2 usa UDP: este ajuste não muda seu ping nem o registro dos tiros.' } }
    New-Tw 'disable-teredo' 'E774' 'Desligar Teredo' 'Remove um túnel IPv6 antigo que quase ninguém usa.' @(
        New-TwReg "$pol\TCPIP\v6Transition" 'Teredo_State' 'Disabled' $null 'String') @{ Curto = 'Teredo'; Risco = 'atencao'; Reinicio = $true
        Avisos = { param($pc) 'O chat e o multijogador do Xbox em alguns jogos, como Forza, ainda usam Teredo.' } }

    # ----- Privacidade e limpeza de apps -----
    $script:TwGrupo = 'Privacidade e segurança'
    $apps = 'Microsoft.BingNews', 'Microsoft.BingWeather', 'Microsoft.BingSearch', 'Microsoft.GetHelp', 'Microsoft.Getstarted', 'Microsoft.MicrosoftOfficeHub', 'Microsoft.MicrosoftSolitaireCollection',
        'Microsoft.People', 'Microsoft.WindowsFeedbackHub', 'Microsoft.WindowsMaps', 'Microsoft.ZuneVideo', 'Microsoft.MixedReality.Portal', 'Microsoft.Microsoft3DViewer', 'Microsoft.SkypeApp',
        'Microsoft.PowerAutomateDesktop', 'Microsoft.Todos', 'Microsoft.Copilot', 'Clipchamp.Clipchamp', 'MSTeams', 'Microsoft.Windows.DevHome',
        'Microsoft.549981C3F5F10', 'Microsoft.Print3D'   # Cortana e Print 3D, do Windows 10
    New-Tw 'debloat-windows' 'E74D' 'Remover apps que vêm com o Windows' 'Tira da sua conta: Notícias, Clima, Paciência, Mapas, Copilot, Clipchamp, Teams, To Do, Power Automate, Skype, Filmes e TV, Cortana e outros. Loja, Fotos, Calculadora, Bloco de Notas e Xbox ficam.' @(
        foreach ($p in $apps) { New-TwFunc 'pacote' $p 'ok' $script:TwLerPacote $script:TwGravarPacote }) @{ Curto = 'Apps de fábrica'; Risco = 'arriscado'; Lento = $true
        Avisos = { param($pc)
            'Desfazer reinstala os apps, mas os dados deles, como recordes e projetos do Clipchamp, se perdem. Se o Windows não tiver mais a cópia, será preciso baixar da Microsoft Store.'
            if (Test-TwX3dDuplo $pc.Cpu) { 'A Xbox Game Bar não entra nesta lista: seu processador precisa dela para usar o 3D V-Cache.' } } }
    New-Tw 'remove-onedrive' 'E753' 'Remover o OneDrive' 'Desinstala o programa. Seus arquivos na nuvem continuam lá.' @(
        New-TwFunc 'app' 'OneDrive' 'removido' $script:TwLerOneDrive $script:TwGravarOneDrive) @{ Curto = 'OneDrive'; Risco = 'arriscado'
        Avisos = { param($pc)
            'Arquivos que só estão na nuvem deixam de abrir pelo PC. Confira antes se está tudo sincronizado.'
            'Desfazer reinstala o OneDrive, mas você terá de entrar na conta de novo.' } }
    New-Tw 'disable-copilot' 'E99A' 'Desligar o Copilot do Windows' 'Desliga o painel e o botão do Copilot. A Microsoft aposentou essa opção nas versões novas, em que o Copilot é um app comum: lá, use "Remover apps que vêm com o Windows".' @(
        New-TwReg "$polU\WindowsCopilot" 'TurnOffWindowsCopilot' 1 0
        New-TwReg $adv 'ShowCopilotButton' 0) @{ Curto = 'Copilot'; Explorer = $true }
    New-Tw 'disable-telemetry' 'E9D9' 'Reduzir a coleta de dados do Windows' 'Limita o envio ao mínimo que o Windows Pro permite, desliga o serviço de telemetria, o ID de anúncios e as experiências personalizadas.' @(
        New-TwReg "$pol\DataCollection" 'AllowTelemetry' 1
        New-TwReg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\AdvertisingInfo' 'Enabled' 0
        New-TwReg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Privacy' 'TailoredExperiencesWithDiagnosticDataEnabled' 0
        New-TwFunc 'servico' 'DiagTrack' 'Disabled' $script:TwLerServico $script:TwGravarServico) @{ Curto = 'Telemetria'; Selo = 'pequeno' }
    New-Tw 'disable-recall' 'E722' 'Desligar o Recall' 'Impede o Windows de guardar capturas da sua tela. Só existe em PCs Copilot+.' @(
        New-TwReg "$pol\WindowsAI" 'DisableAIDataAnalysis' 1 0) @{ Curto = 'Recall'; Risco = 'atencao'; Requisitos = { param($pc) [int]$pc.Build -ge 26100 }
        Avisos = { param($pc) 'As capturas que o Recall já tiver guardado são apagadas, e desfazer não as traz de volta.' } }
    New-Tw 'disable-activity-history' 'E81C' 'Desligar histórico de atividades' 'O Windows deixa de registrar e enviar quais programas e arquivos você abriu.' @(
        New-TwReg "$pol\System" 'EnableActivityFeed' 0 1
        New-TwReg "$pol\System" 'PublishUserActivities' 0 1
        New-TwReg "$pol\System" 'UploadUserActivities' 0 1) @{ Curto = 'Histórico de atividades' }
    New-Tw 'disable-location-tracking' 'E707' 'Desligar localização' 'Nenhum programa consegue ler a localização do PC.' @(
        New-TwReg "$pol\LocationAndSensors" 'DisableLocation' 1 0) @{ Curto = 'Localização'; Risco = 'atencao'
        Avisos = { param($pc) 'Encontrar Meu Dispositivo e o fuso horário automático param de funcionar, e programas que listam redes Wi-Fi podem falhar.' } }
    New-Tw 'disable-consumer-features' 'E7BF' 'Não instalar apps patrocinados' 'Impede o Windows de instalar jogos e apps promocionais sozinho.' @(
        New-TwReg "$pol\CloudContent" 'DisableWindowsConsumerFeatures' 1 0
        New-TwReg $cdm 'SilentInstalledAppsEnabled' 0 1
        New-TwReg $cdm 'PreInstalledAppsEnabled' 0 1
        New-TwReg $cdm 'OemPreInstalledAppsEnabled' 0 1) @{ Curto = 'Apps patrocinados' }
    New-Tw 'disable-windows-suggestions' 'E82F' 'Desligar dicas e sugestões' 'Some com as dicas, os anúncios em Configurações e no Iniciar e o convite para "terminar de configurar o PC".' @(
        foreach ($n in 'SubscribedContent-338388Enabled', 'SubscribedContent-338389Enabled', 'SubscribedContent-338393Enabled', 'SubscribedContent-353694Enabled', 'SubscribedContent-353696Enabled', 'SubscribedContent-310093Enabled', 'SystemPaneSuggestionsEnabled', 'SoftLandingEnabled') { New-TwReg $cdm $n 0 1 }
        New-TwReg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\UserProfileEngagement' 'ScoobeSystemSettingEnabled' 0 1) @{ Curto = 'Dicas e sugestões' }
    New-Tw 'disable-background-ms-store-apps' 'E7B8' 'Bloquear apps da Loja em segundo plano' 'Apps da Microsoft Store só funcionam enquanto estão abertos. A Xbox Game Bar fica liberada.' @(
        New-TwReg "$pol\AppPrivacy" 'LetAppsRunInBackground' 2 0
        New-TwReg "$pol\AppPrivacy" 'LetAppsRunInBackground_ForceAllowTheseApps' 'Microsoft.XboxGamingOverlay_8wekyb3d8bbwe' $null 'MultiString') @{ Curto = 'Apps em segundo plano'; Selo = 'pequeno'; Risco = 'atencao'
        Avisos = { param($pc) 'WhatsApp, Alarmes, E-mail e outros apps da Loja deixam de avisar quando estão fechados.' } }
    New-Tw 'disable-store-search-suggestions' 'E721' 'Sem sugestões da Loja na busca' 'Pede ao Windows para não sugerir itens da internet e da Loja ao digitar no Iniciar. Não mexe nos arquivos da Microsoft Store, então ela continua baixando e atualizando.' @(
        New-TwReg "$polU\Explorer" 'DisableSearchBoxSuggestions' 1 0) @{ Curto = 'Sugestões da Loja'; Selo = 'testar'; Explorer = $true
        Avisos = { param($pc) if ([int]$pc.Build -ge 26100) { 'Há relatos de que versões recentes ainda mostram itens da Loja mesmo assim. O jeito que bloqueia de vez mexe na pasta da Loja e pode quebrá-la, por isso ficou de fora.' } } }
    New-Tw 'remove-ms-bing-integration' 'E721' 'Tirar o Bing da busca do Windows' 'A busca do Iniciar mostra só o que está no PC, sem resultados da web nem destaques do dia.' @(
        # Da versão 2004 em diante, o Windows 10 ignora BingSearchEnabled e obedece à regra do Explorer.
        Limit-TwWin 11 (New-TwReg $busca 'BingSearchEnabled' 0 1)
        Limit-TwWin 10 (New-TwReg "$polU\Explorer" 'DisableSearchBoxSuggestions' 1 0)
        New-TwReg "$pol\Windows Search" 'ConnectedSearchUseWeb' 0 1
        New-TwReg "$pol\Windows Search" 'DisableWebSearch' 1 0
        New-TwReg "$pol\Windows Search" 'EnableDynamicContentInWSB' 0 1) @{ Curto = 'Bing na busca'; Explorer = $true }
    New-Tw 'disable-wifi-sense' 'E701' 'Desligar o Sensor de Wi-Fi' 'Impede a conexão automática a redes abertas sugeridas. A Microsoft já removeu esse recurso do Windows, então hoje é só uma garantia.' @(
        New-TwReg 'HKLM:\SOFTWARE\Microsoft\WcmSvc\wifinetworkmanager\config' 'AutoConnectAllowedOEM' 0) @{ Curto = 'Sensor de Wi-Fi' }
    New-Tw 'wpbt' 'E950' 'Bloquear programas embutidos na BIOS' 'Impede que a placa-mãe instale programas do fabricante a cada inicialização, como o instalador de utilitários da Gigabyte ou da ASUS.' @(
        New-TwReg "$ctl\Session Manager" 'DisableWpbtExecution' 1 0) @{ Curto = 'Programas da BIOS'; Selo = 'funciona'; Risco = 'atencao'; Reinicio = $true
        Avisos = { param($pc) 'Se o notebook tem rastreamento antifurto pela BIOS, ele deixa de funcionar.' } }
    New-Tw 'lighter-defender-scans' 'E83D' 'Verificações do antivírus mais leves' 'O Defender passa a verificar com prioridade baixa, só com o PC ocioso e usando até 20% do processador. A proteção em tempo real não muda.' @(
        New-TwFunc 'defender' 'ScanAvgCPULoadFactor' '20' $script:TwLerDefender $script:TwGravarDefender
        New-TwFunc 'defender' 'EnableLowCpuPriority' 'True' $script:TwLerDefender $script:TwGravarDefender
        New-TwFunc 'defender' 'ScanOnlyIfIdleEnabled' 'True' $script:TwLerDefender $script:TwGravarDefender) @{ Curto = 'Defender mais leve'; Selo = 'pequeno'; Lento = $true }
    New-Tw 'disable-defender-rtp' 'EA18' 'Desligar a proteção em tempo real' 'O antivírus para de verificar arquivos quando são abertos. Não recomendo: prefira deixar as verificações mais leves.' @(
        New-TwFunc 'defender' 'DisableRealtimeMonitoring' 'True' $script:TwLerDefender $script:TwGravarDefender) @{ Curto = 'Proteção em tempo real'; Selo = 'testar'; Risco = 'arriscado'; Lento = $true
        Avisos = { param($pc)
            'Seu PC fica sem proteção contra vírus. O Windows costuma religar sozinho depois de um tempo.'
            'Com a Proteção contra Adulterações ligada, que é o padrão, o Windows recusa esta mudança.' } }

    # ----- Aparência, Explorer e geral -----
    $script:TwGrupo = 'Aparência e Explorer'
    New-Tw 'optimize-visual-effects' 'E790' 'Menos animações no Windows' 'Desliga animações de janelas, menus e barra de tarefas. Mantém letras suaves e miniaturas. O Windows parece mais rápido; o FPS não muda.' @(
        New-TwReg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\VisualEffects' 'VisualFXSetting' 3 0
        New-TwReg "$desk\WindowMetrics" 'MinAnimate' '0' '1' 'String'
        New-TwReg $adv 'TaskbarAnimations' 0 1
        New-TwFunc $desk 'UserPreferencesMask' '0000000000000000' $script:TwLerMascara $script:TwGravarMascara) @{ Curto = 'Animações'; Sessao = $true }
    New-Tw 'disable-transparency' 'E706' 'Desligar transparência das janelas' 'Deixa a área de trabalho mais leve. Não muda o FPS em tela cheia.' @(
        New-TwReg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' 'EnableTransparency' 0 1) @{ Id = 'transparencia'; Curto = 'Transparência'; Depois = { Update-TwTela } }
    New-Tw 'menu-show-delay-zero' 'E700' 'Menus sem espera' 'Os submenus abrem assim que o mouse passa por cima, sem os 400 ms de espera.' @(
        New-TwReg $desk 'MenuShowDelay' '0' '400' 'String') @{ Curto = 'Espera dos menus'; Depois = { Update-TwMenu } }
    New-Tw 'enable-dark-mode' 'E708' 'Modo escuro' 'Deixa o Windows e os apps com fundo escuro.' @(
        New-TwReg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' 'AppsUseLightTheme' 0 1
        New-TwReg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' 'SystemUsesLightTheme' 0 1) @{ Explorer = $true }
    New-Tw 'align-taskbar-left' 'E8E4' 'Barra de tarefas à esquerda' 'Coloca o botão Iniciar no canto esquerdo.' @(
        New-TwReg $adv 'TaskbarAl' 0 1) @{ Curto = 'Barra à esquerda'; Explorer = $true; Requisitos = $win11 }
    New-Tw 'hide-taskbar-search' 'E721' 'Esconder a busca da barra de tarefas' 'Tira a caixa de pesquisa. Você ainda busca abrindo o Iniciar e digitando.' @(
        New-TwReg $busca 'SearchboxTaskbarMode' 0) @{ Curto = 'Busca na barra'; Explorer = $true }
    New-Tw 'hide-taskview-and-widgets' 'ECA5' 'Esconder Visão de Tarefas e Widgets' 'Tira os dois botões da barra e encerra o painel de notícias e clima, que no Windows 10 se chama Notícias e interesses. Libera um pouco de memória. Win+Tab continua.' @(
        Limit-TwWin 11 (New-TwReg 'HKLM:\SOFTWARE\Policies\Microsoft\Dsh' 'AllowNewsAndInterests' 0 1)
        Limit-TwWin 10 (New-TwReg "$pol\Windows Feeds" 'EnableFeeds' 0 1)
        New-TwReg $adv 'ShowTaskViewButton' 0 1) @{ Id = 'widgets'; Curto = 'Widgets'; Reinicio = $true; Depois = { Update-TwTela }
        Avisos = { param($pc) if (-not (Test-Win11 $pc)) { 'A Microsoft só garante esta opção no Windows 10 Pro. Se o painel continuar no Home, desligue nele: botão direito na barra > Notícias e interesses.' } } }
    New-Tw 'hide-start-menu-recommendations' 'E8FD' 'Esconder "Recomendados" do Iniciar' 'Some com a lista de arquivos e apps recentes do menu Iniciar. Nas versões Home e Pro mais antigas, a área pode ficar vazia em vez de sumir.' @(
        New-TwReg "$pol\Explorer" 'HideRecommendedSection' 1 0
        New-TwReg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Start' 'ShowRecentSection' 0 1
        New-TwReg $adv 'Start_IrisRecommendations' 0 1) @{ Curto = 'Recomendados'; Explorer = $true; Requisitos = $win11 }
    New-Tw 'hide-settings-home-page' 'E713' 'Esconder a página inicial de Configurações' 'Configurações abre direto em Sistema, sem os anúncios da página inicial.' @(
        New-TwFunc "$cv\Policies\Explorer" 'SettingsPageVisibility' 'oculta' $script:TwLerPaginaInicial $script:TwGravarPaginaInicial) @{ Curto = 'Início de Configurações'; Requisitos = $win11 }
    New-Tw 'remove-explorer-home-and-gallery' 'EC50' 'Tirar Início e Galeria do Explorador' 'Some com os dois atalhos da lateral, e o Explorador abre em Este Computador.' @(
        New-TwReg 'HKCU:\Software\Classes\CLSID\{f874310e-b6b7-47dc-bc84-b9e6b38f5903}' 'System.IsPinnedToNameSpaceTree' 0
        New-TwReg 'HKCU:\Software\Classes\CLSID\{e88865ea-0e1c-4e20-9aa6-edcd0212c87c}' 'System.IsPinnedToNameSpaceTree' 0
        New-TwReg $adv 'LaunchTo' 1) @{ Curto = 'Início e Galeria'; Explorer = $true; Requisitos = $win11 }
    New-Tw 'revert-context-menu' 'E700' 'Menu do botão direito clássico' 'Mostra todas as opções de uma vez, como no Windows 10.' @(
        New-TwReg 'HKCU:\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}\InprocServer32' '' '' $null 'String') @{ Curto = 'Menu clássico'; Explorer = $true; Requisitos = $win11 }
    New-Tw 'revert-start-menu-layout' 'E8FD' 'Voltar ao menu Iniciar anterior' 'Desliga o menu Iniciar novo, de rolagem única, nas versões 24H2 e 25H2.' @(
        New-TwReg "$ctl\FeatureManagement\Overrides\8\3036241548" 'EnabledState' 1
        New-TwReg "$ctl\FeatureManagement\Overrides\8\3036241548" 'EnabledStateOptions' 0) @{ Curto = 'Iniciar anterior'; Selo = 'testar'; Risco = 'atencao'; Reinicio = $true
        Requisitos = { param($pc) [int]$pc.Build -in 26100, 26200 }
        Avisos = { param($pc) 'Usa um interruptor interno que a Microsoft não documenta. Uma atualização pode ignorá-lo.' } }
    New-Tw 'disable-notification-center' 'EA8F' 'Desligar notificações e a central' 'Nenhum aviso aparece na tela, e o painel de notificações com o calendário deixa de abrir.' @(
        New-TwReg "$polU\Explorer" 'DisableNotificationCenter' 1 0
        New-TwReg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\PushNotifications' 'ToastEnabled' 0 1) @{ Curto = 'Notificações'; Risco = 'atencao'; Sessao = $true
        Avisos = { param($pc) 'Você também deixa de ver avisos de segurança e de bateria. Para jogar, o Não Incomodar (no Windows 10, Assistente de foco) costuma bastar.' } }
    New-Tw 'disable-lockscreen' 'E72E' 'Pular a tela de bloqueio' 'Vai direto para a senha ou o PIN, sem a imagem antes.' @(
        New-TwReg "$pol\Personalization" 'NoLockScreen' 1 0) @{ Curto = 'Tela de bloqueio' }
    New-Tw 'disable-lockscreen-tips' 'E72E' 'Sem dicas na tela de bloqueio' 'Tira curiosidades, dicas e anúncios da imagem de bloqueio.' @(
        New-TwReg $cdm 'RotatingLockScreenOverlayEnabled' 0 1
        New-TwReg $cdm 'SubscribedContent-338387Enabled' 0 1) @{ Curto = 'Dicas no bloqueio' }
    New-Tw 'disable-logon-blur' 'E72E' 'Sem desfoque na tela de login' 'Mostra a imagem de fundo nítida na hora de digitar a senha.' @(
        New-TwReg "$pol\System" 'DisableAcrylicBackgroundOnLogon' 1 0) @{ Curto = 'Desfoque no login' }
    New-Tw 'disable-dynamic-lighting' 'E781' 'Desligar a Iluminação Dinâmica' 'O Windows deixa de controlar o RGB, e o programa do fabricante volta a mandar.' @(
        New-TwReg 'HKCU:\Software\Microsoft\Lighting' 'AmbientLightingEnabled' 0 1) @{ Curto = 'RGB do Windows'; Requisitos = $win11 }
    New-Tw 'disable-window-snapping' 'E7C4' 'Desligar encaixe de janelas' 'Arrastar uma janela até a borda deixa de redimensioná-la.' @(
        New-TwReg $desk 'WindowArrangementActive' '0' '1' 'String') @{ Curto = 'Encaixe de janelas'; Sessao = $true }
    New-Tw 'show-file-extensions' 'E8A5' 'Mostrar extensões dos arquivos' 'Mostra .exe, .txt e as demais. Ajuda a perceber um vírus disfarçado de imagem.' @(
        New-TwReg $adv 'HideFileExt' 0 1) @{ Curto = 'Extensões'; Explorer = $true }
    New-Tw 'show-hidden-files' 'E890' 'Mostrar arquivos ocultos' 'Exibe pastas como AppData no Explorador. Os arquivos protegidos do sistema continuam escondidos.' @(
        New-TwReg $adv 'Hidden' 1 2) @{ Curto = 'Arquivos ocultos'; Explorer = $true }
    New-Tw 'show-seconds-in-system-clock' 'E823' 'Segundos no relógio' 'Mostra os segundos na barra de tarefas. A própria Microsoft avisa que gasta um pouco mais de energia.' @(
        New-TwReg $adv 'ShowSecondsInSystemClock' 1 0) @{ Explorer = $true }
    New-Tw 'show-battery-percentage' 'E83F' 'Porcentagem da bateria' 'Mostra o número ao lado do ícone da bateria.' @(
        New-TwReg $adv 'IsBatteryPercentageEnabled' 1 0) @{ Explorer = $true; Requisitos = { param($pc) [bool]$pc.Notebook -and (Test-TwWin11 $pc) } }
    New-Tw '24-hour-clock' 'E823' 'Relógio de 24 horas' 'Mostra 21:30 em vez de 9:30 PM.' @(
        New-TwReg 'HKCU:\Control Panel\International' 'sShortTime' 'HH:mm' $null 'String'
        New-TwReg 'HKCU:\Control Panel\International' 'sTimeFormat' 'HH:mm:ss' $null 'String'
        New-TwReg 'HKCU:\Control Panel\International' 'iTime' '1' $null 'String') @{ Explorer = $true }
    New-Tw 'enable-end-task-right-click' 'E711' 'Finalizar tarefa pela barra' 'Adiciona "Finalizar tarefa" ao clicar com o botão direito em um programa na barra. Útil quando um jogo trava.' @(
        New-TwReg "$adv\TaskbarDeveloperSettings" 'TaskbarEndTask' 1 0) @{ Curto = 'Finalizar tarefa'; Explorer = $true; Requisitos = { param($pc) [int]$pc.Build -ge 22631 } }
    New-Tw 'enable-numlock-on-startup' 'E765' 'Num Lock ligado ao iniciar' 'O teclado numérico já funciona na tela de login.' @(
        New-TwReg 'HKCU:\Control Panel\Keyboard' 'InitialKeyboardIndicators' '2' '0' 'String'
        New-TwFunc 'login' 'InitialKeyboardIndicators' '2' $script:TwLerLogin $script:TwGravarLogin @{ Sub = 'Control Panel\Keyboard' }) @{ Curto = 'Num Lock'; Reinicio = $true
        Avisos = { param($pc) if ($pc.Notebook) { 'Em notebooks sem teclado numérico, parte das letras pode virar número.' } } }
    New-Tw 'enable-long-paths' 'E8B7' 'Permitir caminhos longos' 'Remove o limite de 260 letras no caminho dos arquivos para programas que aceitam. Útil para programar e para mods.' @(
        New-TwReg "$ctl\FileSystem" 'LongPathsEnabled' 1 0) @{ Curto = 'Caminhos longos'; Reinicio = $true }
    New-Tw 'enable-verbose-logon' 'E7BA' 'Mostrar o que o Windows faz ao ligar' 'Troca "Aguarde" por mensagens como "Iniciando serviços". Ajuda a descobrir o que deixa a inicialização lenta.' @(
        New-TwReg "$cv\Policies\System" 'VerboseStatus' 1 0) @{ Curto = 'Inicialização detalhada' }
    New-Tw 'detailed-bsod' 'E7BA' 'Tela de erro com detalhes técnicos' 'Se o Windows travar, mostra os códigos do erro no lugar da carinha triste.' @(
        New-TwReg "$ctl\CrashControl" 'DisplayParameters' 1 0
        New-TwReg "$ctl\CrashControl" 'DisableEmoticon' 1 0) @{ Curto = 'Tela de erro'; Reinicio = $true }
    New-Tw 'disable-rdp-warnings' 'E7F4' 'Voltar ao aviso antigo da Área de Trabalho Remota' 'Troca o alerta reforçado de arquivos .rdp, criado em abril de 2026, pelo anterior. Só interessa a quem abre esses arquivos todo dia.' @(
        New-TwReg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\Terminal Services\Client' 'RedirectionWarningDialogVersion' 1) @{ Curto = 'Avisos de RDP'; Risco = 'arriscado'
        Avisos = { param($pc)
            'O alerta novo existe contra golpes que chegam por e-mail com arquivos .rdp. Desligá-lo reduz essa proteção.'
            'A Microsoft avisa que pode retirar esta opção em uma atualização futura.' } }
    New-Tw 'set-time-utc' 'E823' 'Relógio da placa-mãe em UTC' 'Corrige a hora errada ao alternar entre Windows e Linux no mesmo PC.' @(
        New-TwReg "$ctl\TimeZoneInformation" 'RealTimeIsUniversal' 1 0) @{ Curto = 'Hora em UTC'; Risco = 'atencao'; Reinicio = $true
        Avisos = { param($pc) 'Se você só usa Windows, não ligue: a hora pode ficar errada após reiniciar, e isso atrapalha logins e jogos online.' } }
    New-Tw 'set-powershell7-default' 'E756' 'PowerShell 7 como padrão no Terminal' 'O Windows Terminal abre direto no PowerShell 7. Não muda o PowerShell que o Grabe Boost usa.' @(
        New-TwFunc 'terminal' 'defaultProfile' 'powershell7' $script:TwLerTerminal $script:TwGravarTerminal) @{ Curto = 'PowerShell 7'
        Requisitos = { param($pc) $f = Get-TwArquivoTerminal; (Test-Path -LiteralPath $f) -and [bool](Get-TwPerfilPs7 ([IO.File]::ReadAllText($f))) } }
    New-Tw 'edge-background-off' 'E774' 'Edge só quando estiver aberto' 'O Edge deixa de abrir junto com o Windows e de continuar rodando depois de fechado.' @(
        New-TwReg 'HKLM:\SOFTWARE\Policies\Microsoft\Edge' 'BackgroundModeEnabled' 0
        New-TwReg 'HKLM:\SOFTWARE\Policies\Microsoft\Edge' 'StartupBoostEnabled' 0) @{ Curto = 'Edge em segundo plano'; Selo = 'pequeno' }
}

$script:ModuloTweaks = @{
    Ajustes = @(Get-TwAjustes)
    Acoes   = @(
        @{ Id = 'tw-reiniciar-explorer'; Icone = 'E72C'; Nome = 'Reiniciar o Explorer'; Pagina = 'tweaks'; Irreversivel = $false
           Texto = 'Fecha e reabre a barra de tarefas e as janelas de pastas, para as mudanças de aparência valerem sem reiniciar o PC.'; Executar = { Restart-TwExplorer } }
    )
}
