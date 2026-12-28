# Motor: lê, aplica e desfaz ajustes. Nenhuma função aqui mexe na interface.
# Regra central: o valor original vai para o backup ANTES de qualquer escrita.

if (-not ('MB.Nativo' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
namespace MB {
    // Linha exibida nas listas da interface
    public class Linha : System.ComponentModel.INotifyPropertyChanged {
        public event System.ComponentModel.PropertyChangedEventHandler PropertyChanged;
        public string Id { get; set; }
        public string Nome { get; set; }
        public string Texto { get; set; }
        public string Extra { get; set; }
        public string Selo { get; set; }
        public string SeloCor { get; set; }
        public string SeloFundo { get; set; }
        public string Estado { get; set; }
        public string EstadoCor { get; set; }
        public string Icone { get; set; }
        public string Cor { get; set; }
        public string CorFundo { get; set; }
        public string TextoA { get; set; }
        public string TextoB { get; set; }
        public double A { get; set; }
        public double B { get; set; }
        public object Brilho { get; set; }
        public object Imagem { get; set; }
        public bool Ligado { get; set; }
        public bool Pode { get; set; }
        // Registra o clique na linha. Sem isto, se o ajuste falhar, a tela não percebe que precisa voltar a chave.
        public void Marcar(bool v) { Ligado = v; if (PropertyChanged != null) PropertyChanged(this, new System.ComponentModel.PropertyChangedEventArgs("Ligado")); }
        public void Copiar(Linha o) {
            foreach (var p in typeof(Linha).GetProperties()) p.SetValue(this, p.GetValue(o, null), null);
            if (PropertyChanged != null) PropertyChanged(this, new System.ComponentModel.PropertyChangedEventArgs(null));
        }
    }
    public static class Nativo {
        [StructLayout(LayoutKind.Sequential)]
        struct MemStatus { public uint Len; public uint Load; public ulong Total, Avail, PTotal, PAvail, VTotal, VAvail, Ext; }
        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        struct OpenGdi { [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string Device; public uint Adapter; public uint LuidLow; public int LuidHigh; public uint VidPn; }
        [StructLayout(LayoutKind.Sequential)]
        struct Query { public uint Adapter; public int Type; public IntPtr Data; public uint Size; }
        [StructLayout(LayoutKind.Sequential)]
        struct CloseA { public uint Adapter; }

        [DllImport("kernel32.dll")] static extern bool GlobalMemoryStatusEx(ref MemStatus m);
        [DllImport("kernel32.dll")] static extern bool GetSystemTimes(out long idle, out long kernel, out long user);
        [DllImport("gdi32.dll", CharSet = CharSet.Unicode)] static extern int D3DKMTOpenAdapterFromGdiDisplayName(ref OpenGdi p);
        [DllImport("gdi32.dll")] static extern int D3DKMTQueryAdapterInfo(ref Query p);
        [DllImport("gdi32.dll")] static extern int D3DKMTCloseAdapter(ref CloseA p);
        [DllImport("powrprof.dll")] static extern uint PowerGetActualOverlayScheme(out Guid g);
        [DllImport("powrprof.dll")] static extern uint PowerSetActiveOverlayScheme(Guid g);
        [DllImport("powrprof.dll")] static extern uint PowerGetActiveScheme(IntPtr root, out IntPtr g);
        [DllImport("powrprof.dll")] static extern uint PowerSetActiveScheme(IntPtr root, ref Guid g);
        [DllImport("powrprof.dll")] static extern uint PowerReadACValueIndex(IntPtr r, ref Guid s, ref Guid sub, ref Guid set, out uint v);
        [DllImport("powrprof.dll")] static extern uint PowerWriteACValueIndex(IntPtr r, ref Guid s, ref Guid sub, ref Guid set, uint v);
        [DllImport("kernel32.dll")] static extern IntPtr LocalFree(IntPtr p);
        [DllImport("user32.dll")] static extern bool SystemParametersInfo(uint a, uint p, int[] v, uint f);
        [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr h, int a, ref int v, int s);

        static long li, lt;
        static void Check(uint r, string o) { if (r != 0) throw new System.ComponentModel.Win32Exception((int)r, o + " (codigo " + r + ")"); }

        public static int Memoria() { var m = new MemStatus(); m.Len = (uint)Marshal.SizeOf(m); return GlobalMemoryStatusEx(ref m) ? (int)m.Load : 0; }
        public static int Cpu() {
            long i, k, u; if (!GetSystemTimes(out i, out k, out u)) return 0;
            long t = k + u, dt = t - lt, di = i - li; lt = t; li = i;
            return dt <= 0 ? 0 : (int)Math.Max(0, Math.Min(100, 100 - (100 * di / dt)));
        }
        // 1 = ligado, 0 = desligado, -1 = sem suporte ou sem leitura
        public static int Hags(string tela) {
            var o = new OpenGdi(); o.Device = tela;
            if (D3DKMTOpenAdapterFromGdiDisplayName(ref o) != 0) return -1;
            IntPtr b = Marshal.AllocHGlobal(4); Marshal.WriteInt32(b, 0);
            var q = new Query { Adapter = o.Adapter, Type = 70, Data = b, Size = 4 };
            int s = D3DKMTQueryAdapterInfo(ref q); int v = Marshal.ReadInt32(b); Marshal.FreeHGlobal(b);
            var c = new CloseA { Adapter = o.Adapter }; D3DKMTCloseAdapter(ref c);
            if (s != 0 || (v & 1) == 0) return -1;
            return (v >> 1) & 1;
        }
        public static string LerModo() { Guid g; Check(PowerGetActualOverlayScheme(out g), "ler modo de energia"); return g.ToString(); }
        public static void GravarModo(string g) { Check(PowerSetActiveOverlayScheme(new Guid(g)), "gravar modo de energia"); }
        public static string LerPlano() { IntPtr p; Check(PowerGetActiveScheme(IntPtr.Zero, out p), "ler plano de energia"); var g = (Guid)Marshal.PtrToStructure(p, typeof(Guid)); LocalFree(p); return g.ToString(); }
        public static void GravarPlano(string g) { var x = new Guid(g); Check(PowerSetActiveScheme(IntPtr.Zero, ref x), "gravar plano de energia"); }
        public static uint LerEnergia(string plano, string sub, string cfg) { Guid s = new Guid(plano), a = new Guid(sub), b = new Guid(cfg); uint v; Check(PowerReadACValueIndex(IntPtr.Zero, ref s, ref a, ref b, out v), "ler opcao de energia"); return v; }
        public static void GravarEnergia(string plano, string sub, string cfg, uint v) { Guid s = new Guid(plano), a = new Guid(sub), b = new Guid(cfg); Check(PowerWriteACValueIndex(IntPtr.Zero, ref s, ref a, ref b, v), "gravar opcao de energia"); }
        public static void Mouse(int t1, int t2, int vel) { SystemParametersInfo(4, 0, new int[] { t1, t2, vel }, 0); }
        [DllImport("shell32.dll", CharSet = CharSet.Unicode)] static extern int SetCurrentProcessExplicitAppUserModelID(string id);
        public static void Identidade(string id) { SetCurrentProcessExplicitAppUserModelID(id); }
        // Tema escuro, e cantos arredondados no Windows 11. O Windows 10 ignora o que não conhece.
        public static void Moldura(IntPtr h) { int v = 1; DwmSetWindowAttribute(h, 20, ref v, 4); v = 2; DwmSetWindowAttribute(h, 33, ref v, 4); }
    }
}
'@
}

$script:Motor = @{}

function Initialize-Motor {
    param([string]$Sid, [string]$PastaDados, [string]$RaizTeste)
    if (-not $Sid) { $Sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value }
    $perfil = (Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList\$Sid" -ErrorAction SilentlyContinue).ProfileImagePath
    if (-not $perfil) { $perfil = $env:USERPROFILE }
    # O app já se chamou MeuBoost. Quem usou aquela versão tem os valores originais nessa pasta, então ela continua valendo.
    if (-not $PastaDados) {
        $PastaDados = Join-Path $env:ProgramData 'GrabeBoost'; $antiga = Join-Path $env:ProgramData 'MeuBoost'
        if (Test-Path -LiteralPath $antiga) { $PastaDados = $antiga }
    }
    $script:Motor = @{
        Sid = $Sid; Perfil = $perfil; Local = Join-Path $perfil 'AppData\Local'
        Dados = $PastaDados; Backup = Join-Path $PastaDados 'backup.json'; Medicoes = Join-Path $PastaDados 'medicoes.json'
        # Se o administrador que elevou for outra conta, HKCU apontaria para o usuário errado.
        HKCU = "Registry::HKEY_USERS\$Sid"; HKLM = 'Registry::HKEY_LOCAL_MACHINE'
        Teste = [bool]$RaizTeste; Falso = @{}; VideoCs2 = $null; Pc = $null
        ExigePonto = -not $RaizTeste; PontoAte = [datetime]::MinValue
        Admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    }
    if ($RaizTeste) { $script:Motor.HKCU = "$RaizTeste\HKCU"; $script:Motor.HKLM = "$RaizTeste\HKLM" }
    else { $script:Motor.VideoCs2 = Find-VideoCs2 }
}

function Resolve-Chave([string]$p) {
    if ($p.StartsWith('HKCU:')) { return $script:Motor.HKCU + $p.Substring(5) }
    if ($p.StartsWith('HKLM:')) { return $script:Motor.HKLM + $p.Substring(5) }
    throw "Caminho de registro inesperado: $p"
}

# ---------- Registro ----------
# Só estas funções tocam o registro de verdade. Os testes fora do Windows trocam as seis com "Bruto" no nome.
function Split-Chave([string]$p) {
    $c = (Resolve-Chave $p) -replace '^Registry::', '' -replace '^HKCU:', 'HKEY_CURRENT_USER' -replace '^HKLM:', 'HKEY_LOCAL_MACHINE'
    $i = $c.IndexOf('\'); $raiz = $c.Substring(0, $i)
    $base = switch ($raiz) { 'HKEY_USERS' { [Microsoft.Win32.Registry]::Users } 'HKEY_CURRENT_USER' { [Microsoft.Win32.Registry]::CurrentUser } 'HKEY_LOCAL_MACHINE' { [Microsoft.Win32.Registry]::LocalMachine } default { throw "Raiz de registro inesperada: $raiz" } }
    return @{ Base = $base; Sub = $c.Substring($i + 1).TrimEnd('\') }
}
function Read-RegBruto([string]$p, [string]$n) {
    $c = Split-Chave $p; $k = $c.Base.OpenSubKey($c.Sub, $false)
    if (-not $k) { return $null }
    try {
        $v = $k.GetValue($n, $null, 'DoNotExpandEnvironmentNames')
        if ($null -eq $v) { return $null }
        return @{ Valor = $v; Tipo = [string]$k.GetValueKind($n) }
    }
    finally { $k.Close() }
}
function Write-RegBruto([string]$p, [string]$n, [string]$tipo, $v) {
    $c = Split-Chave $p; $k = $c.Base.CreateSubKey($c.Sub)
    try { $k.SetValue($n, $v, [Microsoft.Win32.RegistryValueKind]$tipo) } finally { $k.Close() }
}
function Remove-RegBruto([string]$p, [string]$n) {
    $c = Split-Chave $p; $k = $c.Base.OpenSubKey($c.Sub, $true)
    if ($k) { try { $k.DeleteValue($n, $false) } finally { $k.Close() } }
}
function Test-ChaveBruto([string]$p) { $c = Split-Chave $p; $k = $c.Base.OpenSubKey($c.Sub, $false); if ($k) { $k.Close(); return $true }; return $false }
function Get-NomesBruto([string]$p) { $c = Split-Chave $p; $k = $c.Base.OpenSubKey($c.Sub, $false); if ($k) { try { return @($k.GetValueNames()) } finally { $k.Close() } }; return @() }
# Apaga a chave só se ela estiver vazia.
function Remove-ChaveBruto([string]$p) {
    $c = Split-Chave $p; $k = $c.Base.OpenSubKey($c.Sub, $false)
    if (-not $k) { return }
    $vazia = $k.ValueCount -eq 0 -and $k.SubKeyCount -eq 0; $k.Close()
    if ($vazia) { $c.Base.DeleteSubKey($c.Sub, $false) }
}

# Todo valor vira texto, para caber no backup e ser comparável: DWord sem sinal, Binary em base64, MultiString por linha.
function ConvertTo-TextoReg($v, [string]$tipo) {
    switch ($tipo) {
        'DWord'       { return [string][BitConverter]::ToUInt32([BitConverter]::GetBytes([int]$v), 0) }
        'QWord'       { return [string][BitConverter]::ToUInt64([BitConverter]::GetBytes([long]$v), 0) }
        'MultiString' { return (@($v) -join "`n") }
    }
    if ($v -is [byte[]]) { return [Convert]::ToBase64String($v) }
    return [string]$v
}
function ConvertFrom-TextoReg([string]$t, [string]$tipo) {
    switch ($tipo) {
        'DWord'       { if ($t.StartsWith('-')) { return [int]$t }; return [BitConverter]::ToInt32([BitConverter]::GetBytes([uint32]$t), 0) }
        'QWord'       { if ($t.StartsWith('-')) { return [long]$t }; return [BitConverter]::ToInt64([BitConverter]::GetBytes([uint64]$t), 0) }
        'MultiString' { return , [string[]]$(if ($t) { $t.Split([char]10) } else { @() }) }
        { $_ -in 'Binary', 'None', 'Unknown' } { return , [Convert]::FromBase64String($t) }
    }
    return $t
}
function Read-Reg([string]$p, [string]$n) {
    $r = Read-RegBruto $p $n
    if ($null -eq $r) { return $null }
    return ConvertTo-TextoReg $r.Valor $r.Tipo
}
function Write-Reg([string]$p, [string]$n, [string]$tipo, [string]$valor) { Write-RegBruto $p $n $tipo (ConvertFrom-TextoReg $valor $tipo) }

# Da mais funda para a mais rasa, as chaves que ainda não existem no caminho.
function Get-ChavesFaltando([string]$p) {
    while ($p.IndexOf('\') -gt 0 -and $p.IndexOf('\') -ne $p.Length - 1) {
        if (Test-ChaveBruto $p) { return }
        $p; $p = $p.Substring(0, $p.LastIndexOf('\'))
        if ($p.IndexOf('\') -lt 0) { return }
    }
}

function Find-VideoCs2 {
    $steam = Read-Reg 'HKCU:\Software\Valve\Steam' 'SteamPath'
    if (-not $steam) { return $null }
    $f = Get-ChildItem (Join-Path $steam 'userdata\*\730\local\cfg\cs2_video.txt') -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($f) { return $f.FullName }
}

function Test-Cs2Aberto { return [bool](Get-Process cs2 -ErrorAction SilentlyContinue) }

function Get-PlacasRede {
    if ($script:Motor.Teste) { return @([pscustomobject]@{ Name = 'Teste'; InterfaceGuid = '{TESTE}' }) }
    return @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'Up' -and $_.MediaType -eq '802.3' })
}

# ---------- Versão do Windows ----------
# Abaixo da 2004 faltam no Windows comandos que o app usa: HAGS, armazenamento reservado e reinício de dispositivo pelo pnputil.
$script:BuildMinimo = 19041
function Test-Win11($pc) { return -not $pc.Build -or [int]$pc.Build -ge 22000 }   # sem leitura, vale o Windows 11
function Get-MotivoWindows([int]$build) {
    if ($build -le 0 -or $build -ge $script:BuildMinimo) { return '' }
    return "Este Windows é antigo demais para o Grabe Boost (compilação $build). Ele precisa do Windows 10 versão 2004 ou mais novo, e o recomendado no Windows 10 é a 22H2. Nada foi mudado."
}

# Um item do catálogo vira uma ou mais operações concretas neste PC. Win = 10 ou 11: a operação só existe nesse Windows.
function Expand-Ops($ajuste) {
    foreach ($o in $ajuste.Ops) {
        if ($o.Win -and ($o.Win -eq 11) -ne (Test-Win11 (Get-PcEmCache))) { continue }
        if ($o.T -eq 'Nic') {
            foreach ($a in Get-PlacasRede) {
                $existe = $script:Motor.Teste -or (Get-NetAdapterAdvancedProperty -Name $a.Name -RegistryKeyword $o.N -ErrorAction SilentlyContinue)
                if ($existe) { @{ T = 'Nic'; P = [string]$a.InterfaceGuid; N = $o.N; V = $o.V; Nome = $a.Name } }
            }
        }
        elseif ($o.T -eq 'Cs2') { if ($script:Motor.VideoCs2) { @{ T = 'Cs2'; P = $script:Motor.VideoCs2; N = $o.N; V = $o.V; Min = $o.Min } } }
        elseif ($o.T -eq 'Energia') { @{ T = 'Energia'; P = $o.P; N = $o.N; V = $o.V; Plano = $(if ($script:Motor.Teste) { 'plano-teste' } else { [MB.Nativo]::LerPlano() }) } }
        else { $o }
    }
}

# Opções de energia pertencem a um plano: sem ele na chave, desfazer após trocar de plano gravaria no lugar errado.
function Get-ChaveOp($o) { $k = "$($o.T)|$($o.P)|$($o.N)"; if ($o.Plano) { $k += "|$($o.Plano)" }; return $k }

# Acha a operação de um registro do backup mesmo que o plano de energia ou a conta Steam ativa tenham mudado.
function Find-OpDoBackup($ajuste, $ops, [string]$chave) {
    foreach ($o in $ops) { if ((Get-ChaveOp $o) -eq $chave) { return $o } }
    $f = $chave.Split('|')
    foreach ($o in $ajuste.Ops) {
        if ($o.Win -and (Get-ChaveOp $o) -eq $chave) { return $o }   # feito no Windows 10 e desfeito depois de passar para o 11
        if ($o.T -ne $f[0]) { continue }
        if ($o.T -eq 'Energia' -and $o.P -eq $f[1] -and $o.N -eq $f[2]) { return @{ T = 'Energia'; P = $o.P; N = $o.N; V = $o.V; Plano = $f[3] } }
        if ($o.T -eq 'Cs2' -and $o.N -eq $f[2] -and $f[1] -like '*\userdata\*\730\local\cfg\cs2_video.txt' -and (Test-Path -LiteralPath $f[1])) { return @{ T = 'Cs2'; P = $f[1]; N = $o.N; V = $o.V } }
    }
}

function Read-Op($o) {
    if ($script:Motor.Teste -and $o.T -in 'Nic', 'Energia', 'Modo', 'Plano') { return $script:Motor.Falso[(Get-ChaveOp $o)] }
    switch ($o.T) {
        'Reg'     { return Read-Reg $o.P $o.N }
        'Func'    { $v = & $o.Ler $o; if ($null -eq $v) { return $null }; return (@($v) -join "`n") }
        'Dx'      {
            $t = Read-Reg $o.P 'DirectXUserGlobalSettings'
            if ($t -match "(?:^|;)$([regex]::Escape($o.N))=([^;]*)") { return $Matches[1] }
            return $null
        }
        'Nic'     { return [string](Get-NetAdapterAdvancedProperty -Name $o.Nome -RegistryKeyword $o.N -ErrorAction Stop).RegistryValue[0] }
        'Energia' { return [string][MB.Nativo]::LerEnergia($o.Plano, $o.P, $o.N) }
        'Modo'    { return [MB.Nativo]::LerModo() }
        'Plano'   { return [MB.Nativo]::LerPlano() }
        'Cs2'     {
            if ([IO.File]::ReadAllText($o.P) -match "`"$([regex]::Escape($o.N))`"\s+`"([^`"]*)`"") { return $Matches[1] }
            return $null
        }
    }
}

# $valor nulo significa "voltar a não existir".
# $tipo é o tipo que o valor tinha no registro antes; sem ele vale o do catálogo.
function Write-Op($o, $valor, [string]$tipo) {
    if ($script:Motor.Teste -and $o.T -in 'Nic', 'Energia', 'Modo', 'Plano') { $script:Motor.Falso[(Get-ChaveOp $o)] = $valor; return }
    switch ($o.T) {
        'Reg' {
            if (-not $tipo) { $tipo = $o.K }
            if ($null -eq $valor) { Remove-RegBruto $o.P $o.N } else { Write-Reg $o.P $o.N $tipo $valor }
        }
        'Func' { & $o.Gravar $o $valor | Out-Null }
        'Dx' {
            $t = [string](Read-Reg $o.P 'DirectXUserGlobalSettings')
            $partes = @($t.Split(';') | Where-Object { $_ -and -not $_.StartsWith("$($o.N)=") })
            if ($null -ne $valor) { $partes += "$($o.N)=$valor" }
            if ($partes.Count) { Write-Reg $o.P 'DirectXUserGlobalSettings' 'String' (($partes -join ';') + ';') }
            else { Remove-RegBruto $o.P 'DirectXUserGlobalSettings' }
        }
        'Nic'     { Set-NetAdapterAdvancedProperty -Name $o.Nome -RegistryKeyword $o.N -RegistryValue $valor -NoRestart -ErrorAction Stop }
        'Energia' {
            [MB.Nativo]::GravarEnergia($o.Plano, $o.P, $o.N, [uint32]$valor)
            [MB.Nativo]::GravarPlano([MB.Nativo]::LerPlano())   # reativar o plano atual faz o Windows reler as opções
        }
        'Modo'    { [MB.Nativo]::GravarModo($valor) }
        'Plano'   { [MB.Nativo]::GravarPlano($valor) }
        'Cs2'     {
            if ($null -eq $valor) { return }
            $t = [IO.File]::ReadAllText($o.P)
            $n = [regex]::Replace($t, "(`"$([regex]::Escape($o.N))`"\s+`")[^`"]*(`")", ('${1}' + $valor + '${2}'))
            # Há quem trave o arquivo como somente leitura para o CS2 não mudar nada: destrava só durante a gravação.
            $at = [IO.File]::GetAttributes($o.P); $travado = ($at -band [IO.FileAttributes]::ReadOnly) -ne 0
            if ($travado) { [IO.File]::SetAttributes($o.P, ($at -band (-bnot [IO.FileAttributes]::ReadOnly))) }
            try { [IO.File]::WriteAllText($o.P, $n, (New-Object Text.UTF8Encoding $false)) } finally { if ($travado) { [IO.File]::SetAttributes($o.P, $at) } }
        }
    }
}

function Test-Op($o) {
    $v = Read-Op $o
    if ($null -eq $o.V) { return $null -eq $v }   # V nulo: o ajuste é o valor não existir
    if ($null -eq $v) { $v = $o.D }
    if ($null -eq $v) { return $false }
    if ($o.Min) { return [int]$v -ge [int]$o.Min }
    return "$v" -eq "$($o.V)"
}

function Read-Backup {
    $h = [ordered]@{}
    if (Test-Path $script:Motor.Backup) {
        $j = Get-Content $script:Motor.Backup -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($p in $j.PSObject.Properties) { $h[$p.Name] = $p.Value }
    }
    return $h
}

function Save-Backup($h) {
    if (-not (Test-Path $script:Motor.Dados)) { New-Item -ItemType Directory -Path $script:Motor.Dados -Force | Out-Null }
    $tmp = "$($script:Motor.Backup).tmp"
    [IO.File]::WriteAllText($tmp, (ConvertTo-Json $h -Depth 6), (New-Object Text.UTF8Encoding $false))
    if (Test-Path $script:Motor.Backup) { [IO.File]::Replace($tmp, $script:Motor.Backup, [NullString]::Value) } else { [IO.File]::Move($tmp, $script:Motor.Backup) }
}

# ---------- Outro otimizador ----------
# Só leitura: nada do TogsBoost é mudado ou apagado. Serve para explicar por que um ajuste já estava ligado.
$script:PlanoTogs = '99999999-9999-9999-9999-999999999999'
function Test-PastaTogs { return Test-Path -LiteralPath (Join-Path ([Environment]::GetFolderPath('ProgramFiles')) 'togsboost') }
function Get-SinalTogs {
    try {
        $instalado = [bool](Test-PastaTogs); $rastro = $false
        foreach ($c in 'HKLM:\SOFTWARE\TogsBoost', 'HKCU:\SOFTWARE\TogsBoost') { if (Test-ChaveBruto $c) { $rastro = $true } }
        return @{ Instalado = $instalado; Mexeu = ($instalado -or $rastro); Plano = ((Read-PlanoAtivo) -eq $script:PlanoTogs) }
    }
    catch { return @{ Instalado = $false; Mexeu = $false; Plano = $false } }
}
function Read-PlanoAtivo { if ($script:Motor.Teste) { return $script:Motor.Falso['Plano|esquema|ativo'] }; return [MB.Nativo]::LerPlano() }

function Get-PcEmCache { if (-not $script:Motor.Pc) { $script:Motor.Pc = Get-DadosPc }; return $script:Motor.Pc }
function Test-Requisitos($ajuste) { if (-not $ajuste.Requisitos) { return $true }; return [bool](& $ajuste.Requisitos (Get-PcEmCache)) }
function Get-Avisos($ajuste) { if ($ajuste.Avisos) { return @(& $ajuste.Avisos (Get-PcEmCache) | Where-Object { $_ }) }; return @() }

function Get-EstadoAjuste($ajuste) {
    # Uma leitura que falha não pode derrubar a tela inteira nem parecer "ligado".
    try {
        if (-not (Test-Requisitos $ajuste)) { return 'indisponivel' }
        $ops = @(Expand-Ops $ajuste)
        if (-not $ops.Count) { return 'indisponivel' }
        foreach ($o in $ops) { if (-not (Test-Op $o)) { return 'desligado' } }
        return 'ligado'
    }
    catch { return 'indisponivel' }
}

function Assert-PodeMexer($ajuste) {
    if (-not $script:Motor.Admin -and -not $script:Motor.Teste) { throw 'Abra o Grabe Boost como administrador para mudar isto.' }
    if ($ajuste.FechaCs2 -and -not $script:Motor.Teste -and (Test-Cs2Aberto)) { throw 'Feche o CS2 antes de mudar isto.' }
}

# Nenhuma mudança sem um ponto de restauração recente. Quem confere ou cria o ponto é Confirm-PontoSessao.
# O Modo Jogo não passa por aqui: ele liga e devolve sozinho a cada partida, e o ponto é pedido quando a chave geral é ligada.
function Assert-Ponto([string]$id) {
    if ($script:Motor.ExigePonto -and $id -notlike 'mj-*' -and (Get-Date) -gt $script:Motor.PontoAte) { throw 'Nada foi mudado: falta um ponto de restauração do Windows.' }
}
# Procura um ponto das últimas 24 horas. Sem ele, cria um. Vale para tudo que for feito até o ponto completar 24 horas.
function Confirm-PontoSessao {
    if (-not (Get-Command New-ManutPontoRestauracao -CommandType Function -ErrorAction SilentlyContinue)) { throw 'O módulo de manutenção não carregou, então não consigo criar o ponto de restauração.' }
    $acha = { @(Get-ManutPontos | Where-Object { $_.Data -is [datetime] -and $_.Data -gt (Get-Date).AddHours(-24) -and $_.Data -lt (Get-Date).AddHours(1) }) | Sort-Object Data -Descending | Select-Object -First 1 }
    $criado = $false; $p = $null
    try { $p = & $acha } catch { }
    if (-not $p) {
        try { [void](New-ManutPontoRestauracao 'Antes do Grabe Boost') } catch { return @{ Ok = $false; Desligada = [bool](Test-ManutProtecaoDesligada); Motivo = $_.Exception.Message } }
        $criado = $true; $p = & $acha
        if (-not $p) { return @{ Ok = $false; Desligada = [bool](Test-ManutProtecaoDesligada); Motivo = 'O Windows disse que criou o ponto, mas ele não aparece na lista.' } }
    }
    $script:Motor.PontoAte = $p.Data.AddHours(24)
    return @{ Ok = $true; Criado = $criado; Nome = $p.Nome; Data = $p.Data; Ate = $script:Motor.PontoAte }
}

# ---------- Histórico ----------
# Uma linha por acontecimento, só neste PC, por 30 dias. Falha aqui nunca impede um ajuste nem um desfazer.
function Get-ArquivoHistorico { return Join-Path $script:Motor.Dados 'historico.jsonl' }
function Add-Historico([string]$tipo, [string]$nome, [bool]$ok = $true, [string]$detalhe) {
    try {
        if ($detalhe.Length -gt 400) { $detalhe = $detalhe.Substring(0, 400) + '...' }
        $linha = (ConvertTo-Json ([ordered]@{ data = (Get-Date).ToString('s'); tipo = $tipo; nome = $nome; ok = $ok; detalhe = $detalhe }) -Compress) + "`n"
        [void][IO.Directory]::CreateDirectory($script:Motor.Dados); $f = $null
        for ($i = 0; -not $f; $i++) { try { $f = [IO.File]::Open((Get-ArquivoHistorico), 'OpenOrCreate', 'ReadWrite', 'None') } catch { if ($i -ge 4) { throw }; Start-Sleep -Milliseconds 40 } }   # a tela e o trabalhador escrevem no mesmo arquivo
        try {
            $utf8 = New-Object Text.UTF8Encoding $false; $lim = (Get-Date).AddDays(-30).ToString('s')
            $l = New-Object IO.StreamReader $f, $utf8; $primeira = [string]$l.ReadLine()
            if (($primeira -and [string]::CompareOrdinal((Get-DataHistorico $primeira), $lim) -lt 0) -or $f.Length -gt 1MB) {
                [void]$f.Seek(0, 'Begin'); $l.DiscardBufferedData()
                $fica = @($l.ReadToEnd().Split([char]10) | Where-Object { $_ -and [string]::CompareOrdinal((Get-DataHistorico $_), $lim) -ge 0 } | Select-Object -Last 2000)
                $f.SetLength(0); if ($fica.Count) { $b = $utf8.GetBytes(($fica -join "`n") + "`n"); $f.Write($b, 0, $b.Length) }
            }
            [void]$f.Seek(0, 'End'); $b = $utf8.GetBytes($linha); $f.Write($b, 0, $b.Length)
        }
        finally { $f.Close() }
    }
    catch { Write-Verbose "Histórico: $($_.Exception.Message)" }
}
function Get-DataHistorico([string]$linha) { if ($linha -match '^\{"data":"([^"]{19})"') { return $Matches[1] }; return '' }
# Os mais novos primeiro. Linha estragada é pulada.
function Read-Historico([int]$Quantos = 60) {
    try {
        $a = Get-ArquivoHistorico; if (-not (Test-Path -LiteralPath $a)) { return @() }
        $lim = (Get-Date).AddDays(-30).ToString('s')
        $l = @([IO.File]::ReadAllLines($a) | Where-Object { [string]::CompareOrdinal((Get-DataHistorico $_), $lim) -ge 0 } | Select-Object -Last $Quantos); [array]::Reverse($l)
        return @(foreach ($x in $l) { try { $j = ConvertFrom-Json $x; [pscustomobject]@{ Data = [datetime]$j.data; Tipo = [string]$j.tipo; Nome = [string]$j.nome; Ok = [bool]$j.ok; Detalhe = [string]$j.detalhe } } catch { } })
    }
    catch { return @() }
}
function Clear-Historico { $a = Get-ArquivoHistorico; if (Test-Path -LiteralPath $a) { [IO.File]::Delete($a) } }

function Complete-Mudanca($ajuste, $ops) {
    if ($script:Motor.Teste) { return }
    if ($ops | Where-Object { $_.T -eq 'Nic' }) { $ops | ForEach-Object { $_.Nome } | Select-Object -Unique | ForEach-Object { Restart-NetAdapter -Name $_ -ErrorAction SilentlyContinue } }
    if ($ajuste.Id -eq 'mouse') {
        $v = 'MouseThreshold1', 'MouseThreshold2', 'MouseSpeed' | ForEach-Object { [int](Read-Reg 'HKCU:\Control Panel\Mouse' $_) }
        [MB.Nativo]::Mouse($v[0], $v[1], $v[2])
    }
    if ($ajuste.Depois) { & $ajuste.Depois | Out-Null }
}

# Registro do backup de OUTRO ajuste que mexe na mesma coisa. Dois ajustes podem dividir uma chave (ex.: GPU e Modo Jogo).
function Find-Vizinho($b, [string]$id, [string]$chave) {
    foreach ($k in $b.Keys) {
        if ($k -eq $id) { continue }
        foreach ($r in $b[$k].ops) { if ($r.chave -eq $chave) { return @{ Id = $k; Registro = $r } } }
    }
}

function New-RegistroBackup($b, [string]$id, $o) {
    $chave = Get-ChaveOp $o; $viz = Find-Vizinho $b $id $chave
    # O valor de agora é do vizinho, não do usuário: o original verdadeiro é o que o vizinho guardou.
    if ($viz) { return $viz.Registro | Select-Object * }
    $v = Read-Op $o; $tipo = ''; $criadas = @()
    if ($o.T -eq 'Reg') { $r = Read-RegBruto $o.P $o.N; if ($r) { $tipo = $r.Tipo } }
    if ($o.T -in 'Reg', 'Dx' -and $null -ne $o.V) {
        $deOutros = @(foreach ($k in $b.Keys) { foreach ($r in $b[$k].ops) { $r.chaves } }) | Where-Object { $_ -and "$($o.P)\".StartsWith("$_\", 'OrdinalIgnoreCase') }
        $criadas = @(@(Get-ChavesFaltando $o.P) + @($deOutros) | Where-Object { $_ } | Sort-Object Length -Descending -Unique)
    }
    return [pscustomobject]@{ chave = $chave; existia = ($null -ne $v); valor = $v; tipo = $tipo; chaves = $criadas }
}

# Ligar e desfazer passam por aqui para entrar no histórico. O Modo Jogo é resumido por Invoke-PassoIntegracao, para não encher a lista.
function Enable-Ajuste($ajuste) {
    try { Assert-Ponto $ajuste.Id; Set-AjusteLigado $ajuste } catch { if ($ajuste.Id -notlike 'mj-*') { Add-Historico 'ligar' $ajuste.Nome $false $_.Exception.Message }; throw }
    if ($ajuste.Id -notlike 'mj-*') { Add-Historico 'ligar' $ajuste.Nome }
}
function Disable-Ajuste($ajuste) {
    try { Set-AjusteDesfeito $ajuste } catch { if ($ajuste.Id -notlike 'mj-*') { Add-Historico 'desfazer' $ajuste.Nome $false $_.Exception.Message }; throw }
    if ($ajuste.Id -notlike 'mj-*') { Add-Historico 'desfazer' $ajuste.Nome }
}

function Set-AjusteLigado($ajuste) {
    Assert-PodeMexer $ajuste
    if (-not (Test-Requisitos $ajuste)) { throw 'Este ajuste não se aplica a este PC.' }
    $ops = @(Expand-Ops $ajuste)
    if (-not $ops.Count) { throw 'Este ajuste não se aplica a este PC.' }
    $b = Read-Backup
    # Só o primeiro valor conta como original: reaplicar acrescenta o que falta, nunca sobrescreve.
    $antes = @(); if ($b.Contains($ajuste.Id)) { $antes = @($b[$ajuste.Id].ops) }
    $novos = @(foreach ($o in $ops) {
        $k = Get-ChaveOp $o
        if (@($antes | Where-Object { $_.chave -eq $k }).Count) { continue }
        New-RegistroBackup $b $ajuste.Id $o
    })
    if ($novos.Count) {
        $b[$ajuste.Id] = [pscustomobject]@{ nome = $ajuste.Nome; data = (Get-Date).ToString('s'); ops = @($antes + $novos) }
        Save-Backup $b
    }
    try {
        foreach ($o in $ops) { if (-not (Test-Op $o)) { if ($null -eq $o.V) { Write-Op $o $null } else { Write-Op $o ([string]$o.V) } } }
        Complete-Mudanca $ajuste $ops
        # Confere relendo do sistema em vez de confiar que a escrita funcionou.
        foreach ($o in $ops) { if (-not (Test-Op $o)) { throw "O Windows não aceitou a mudança em '$($o.N)'." } }
    }
    catch {
        $motivo = $_.Exception.Message
        # Já estava aplicado antes desta chamada: desfazer apagaria algo que o usuário tinha escolhido.
        if ($antes.Count) { throw "$motivo Use Restaurar para voltar ao valor anterior." }
        try { Set-AjusteDesfeito $ajuste } catch { throw "$motivo Também não consegui voltar tudo: $($_.Exception.Message)" }
        throw "$motivo Voltei tudo ao que era."
    }
}

function Set-AjusteDesfeito($ajuste) {
    Assert-PodeMexer $ajuste
    $b = Read-Backup
    if (-not $b.Contains($ajuste.Id)) { throw 'Não há backup deste ajuste: ele não foi feito pelo Grabe Boost.' }
    $ops = @(Expand-Ops $ajuste); $faltou = 0; $erros = @(); $regs = @($b[$ajuste.Id].ops); [array]::Reverse($regs)
    foreach ($r in $regs) {
        $o = Find-OpDoBackup $ajuste $ops $r.chave
        if (-not $o) { $faltou++; continue }
        $existe = [bool]$r.existia; $alvo = $null; $tipo = [string]$r.tipo
        if ($existe) { $alvo = [string]$r.valor }
        # Outro ajuste ligado ainda precisa desta chave: fica o valor dele, e o original segue guardado no backup dele.
        $viz = Find-Vizinho $b $ajuste.Id $r.chave
        if ($viz) {
            $av = Find-Ajuste $viz.Id; $ov = $null
            if ($av) { $ov = Find-OpDoBackup $av @(Expand-Ops $av) $r.chave }
            if (-not $ov) { continue }
            $existe = $null -ne $ov.V; $alvo = $null; if ($existe) { $alvo = [string]$ov.V }; $tipo = [string]$ov.K
        }
        try {
            $agora = Read-Op $o; $igual = ($null -eq $agora -and -not $existe) -or ($null -ne $agora -and $existe -and [string]$agora -ceq $alvo)
            if ($igual -and $tipo -and $o.T -eq 'Reg') { $igual = (Read-RegBruto $o.P $o.N).Tipo -eq $tipo }
            if (-not $igual) { Write-Op $o $alvo $tipo }
            if (-not $viz) { foreach ($c in $r.chaves) { if ($c) { Remove-ChaveBruto $c } } }
        }
        catch { $erros += "'$($o.N)': $($_.Exception.Message)" }
    }
    Complete-Mudanca $ajuste $ops
    if ($erros) { throw "Não consegui voltar $($erros -join '; ') O backup foi mantido." }
    if ($faltou) { throw 'Parte deste ajuste está em um dispositivo que não encontrei agora (placa de rede desconectada?). O backup foi mantido.' }
    $b.Remove($ajuste.Id); Save-Backup $b
}

# ---------- Módulos ----------
# Junta os ajustes e ações dos módulos ao catálogo. Item malformado fica de fora e é listado, sem derrubar o app.
$script:Acoes = @(); $script:ErrosModulo = @()
function Test-FormatoAjuste($a) {
    foreach ($c in 'Id', 'Nome', 'Texto', 'Pagina', 'Selo') { if (-not $a[$c]) { return "falta $c" } }
    if ($a.Id -match '\|' -or $a.Id -like 'inicio:*') { return 'Id inválido' }
    if (-not $script:Selos[$a.Selo]) { return "selo desconhecido: $($a.Selo)" }
    if ($a.Risco -and $a.Risco -notin 'seguro', 'atencao', 'arriscado') { return "risco desconhecido: $($a.Risco)" }
    if ($a.Risco -eq 'arriscado' -and $a.Rec) { return 'arriscado não pode ser recomendado' }
    if (-not @($a.Ops).Count) { return 'sem operações' }
    foreach ($o in $a.Ops) {
        if ($o.T -notin 'Reg', 'Dx', 'Nic', 'Energia', 'Modo', 'Plano', 'Cs2', 'Func') { return "operação desconhecida: $($o.T)" }
        if ("$($o.P)$($o.N)" -match '\|') { return 'caminho ou nome com |' }
        if ($o.T -eq 'Reg' -and ($o.P -notmatch '^HK(CU|LM):\\.' -or ($null -ne $o.V -and $o.K -notin 'DWord', 'QWord', 'String', 'ExpandString', 'MultiString', 'Binary'))) { return "registro malformado: $($o.P) $($o.N)" }
        if ($o.T -eq 'Func' -and -not ($o.Ler -is [scriptblock] -and $o.Gravar -is [scriptblock])) { return "Func sem Ler ou Gravar: $($o.N)" }
    }
}
function Add-Modulo([string]$nome, $modulo) {
    foreach ($a in $modulo.Ajustes) {
        $e = Test-FormatoAjuste $a
        if ($e) { $script:ErrosModulo += "$nome/$($a.Id): $e"; continue }
        $i = -1; for ($n = 0; $n -lt $script:Catalogo.Count; $n++) { if ($script:Catalogo[$n].Id -eq $a.Id) { $i = $n; break } }
        if ($i -ge 0) { $script:Catalogo[$i] = $a } else { $script:Catalogo += $a }
    }
    foreach ($a in $modulo.Acoes) {
        if (-not ($a.Id -and $a.Nome -and $a.Executar -is [scriptblock]) -or $a.Id -in @($script:Acoes | ForEach-Object { $_.Id })) { $script:ErrosModulo += "$nome/$($a.Id): ação malformada ou repetida"; continue }
        $script:Acoes += $a
    }
}

# ---------- Inicialização com o Windows ----------
$script:RaizRun = @(
    @{ Run = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'; Ok = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run' }
    @{ Run = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run'; Ok = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run' }
    @{ Run = 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run'; Ok = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run32' }
)

function Get-Inicializacao {
    foreach ($r in $script:RaizRun) {
        foreach ($n in Get-NomesBruto $r.Run) {
            if (-not $n -or $n -eq 'SecurityHealth') { continue }
            $v = Read-Reg $r.Ok $n
            # Primeiro byte ímpar = desativado, o mesmo formato que o Gerenciador de Tarefas grava.
            $ativo = -not ($v -and ([Convert]::FromBase64String($v)[0] -band 1))
            $bloq = New-Object byte[] 12; $bloq[0] = 3; [BitConverter]::GetBytes((Get-Date).ToFileTime()).CopyTo($bloq, 4)
            [pscustomobject]@{
                Nome = $n; Comando = [string](Read-Reg $r.Run $n); Ativo = $ativo
                Ajuste = @{ Id = "inicio:$($r.Ok.Substring(0,4)):$(Split-Path $r.Ok -Leaf):$n"; Nome = "Não iniciar $n com o Windows"; Ops = @(@{ T = 'Reg'; P = $r.Ok; N = $n; K = 'Binary'; V = [Convert]::ToBase64String($bloq) }) }
            }
        }
    }
}

function Set-Inicializacao($item, [bool]$ativo) {
    $a = $item.Ajuste; Assert-PodeMexer $a
    if (-not $ativo) { Enable-Ajuste $a; return }
    if ((Read-Backup).Contains($a.Id)) { Disable-Ajuste $a }
    else { Assert-Ponto $a.Id; $on = New-Object byte[] 12; $on[0] = 2; Write-Op $a.Ops[0] ([Convert]::ToBase64String($on)) }
}

# Do id guardado no backup para o ajuste, inclusive de programas que já saíram da inicialização.
function Find-Ajuste([string]$id) {
    $a = $script:Catalogo | Where-Object { $_.Id -eq $id } | Select-Object -First 1
    if ($a) { return $a }
    # Serviços e tarefas desligados pela manutenção não ficam no catálogo: o módulo remonta o ajuste pelo Id.
    if ($id -like 'mn-*' -and (Get-Command Find-ManutAjuste -CommandType Function -ErrorAction SilentlyContinue)) { return Find-ManutAjuste $id }
    if ($id -notlike 'inicio:*') { return $null }
    $r = (Read-Backup)[$id]; if (-not $r) { return $null }
    $f = ([string]$r.ops[0].chave).Split([char[]]'|', 3)
    if ($f[1] -notin $script:RaizRun.Ok) { return $null }
    return @{ Id = $id; Nome = $r.nome; Ops = @(@{ T = 'Reg'; P = $f[1]; N = $f[2]; K = 'Binary'; V = '' }) }
}

# ---------- Limpeza ----------
function Get-CatalogoLimpeza {
    $l = $script:Motor.Local
    $itens = @(
        @{ Id = 'temp'; Icone = 'E8B7'; Nome = 'Temporários do seu usuário'; Texto = 'Restos de instaladores e programas. Só arquivos parados há mais de 2 dias.'; Pastas = @("$l\Temp"); Dias = 2; Padrao = $true }
        @{ Id = 'wintemp'; Icone = 'E770'; Nome = 'Temporários do Windows'; Texto = 'Mesma regra: só o que está parado há mais de 2 dias.'; Pastas = @("$env:windir\Temp"); Dias = 2; Padrao = $true }
        @{ Id = 'wu'; Icone = 'E895'; Nome = 'Downloads do Windows Update'; Texto = 'Instaladores de atualizações com mais de 7 dias. O Windows baixa de novo se precisar.'; Pastas = @("$env:windir\SoftwareDistribution\Download"); Dias = 7; Padrao = $true }
        @{ Id = 'erros'; Icone = 'E7BA'; Nome = 'Relatórios de erro'; Texto = 'Despejos de programas que travaram. Guarde se estiver investigando um travamento.'; Pastas = @("$l\CrashDumps", "$env:ProgramData\Microsoft\Windows\WER\ReportArchive", "$env:ProgramData\Microsoft\Windows\WER\ReportQueue"); Dias = 7; Padrao = $true }
        @{ Id = 'lixeira'; Icone = 'E74D'; Nome = 'Lixeira'; Texto = 'Esvazia a lixeira de todos os discos. Não dá para recuperar depois.'; Lixeira = $true; Padrao = $false }
        @{ Id = 'shader'; Icone = 'E9F5'; Nome = 'Cache de shaders da NVIDIA e do DirectX'; Texto = 'Não limpe por rotina: o jogo recompila tudo e trava nas primeiras partidas. Só use se houver falha gráfica ou travamento ao abrir jogos.'; Pastas = @("$l\NVIDIA\DXCache", "$l\D3DSCache"); Dias = 0; Padrao = $false }
    )
    # O módulo de CS2 tem uma limpeza de shaders mais completa.
    if (@($script:Acoes | Where-Object { $_.Id -eq 'cs2-shader' }).Count) { $itens = @($itens | Where-Object { $_.Id -ne 'shader' }) }
    return $itens
}

# Percorre sem entrar em links e junções, para nunca apagar algo fora da pasta.
function Get-ArquivosLimpeza([string]$pasta, [int]$dias) {
    $lim = (Get-Date).AddDays(-$dias)
    if (-not (Test-Path -LiteralPath $pasta)) { return }
    $raiz = New-Object IO.DirectoryInfo $pasta
    if ($raiz.Attributes -band [IO.FileAttributes]::ReparsePoint) { return }
    $fila = New-Object 'Collections.Generic.Stack[IO.DirectoryInfo]'; $fila.Push($raiz)
    while ($fila.Count) {
        $d = $fila.Pop()
        try { $itens = $d.GetFileSystemInfos() } catch { continue }
        foreach ($i in $itens) {
            if ($i.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
            if ($i -is [IO.DirectoryInfo]) { $fila.Push($i) }
            elseif ($i.LastWriteTime -lt $lim -and $i.CreationTime -lt $lim) { $i }
        }
    }
}

function Measure-Limpeza([string]$id) {
    $c = Get-CatalogoLimpeza | Where-Object { $_.Id -eq $id }; $soma = 0L
    if ($c.Lixeira) {
        foreach ($d in [IO.DriveInfo]::GetDrives() | Where-Object { $_.DriveType -eq 'Fixed' -and $_.IsReady }) {
            foreach ($a in Get-ArquivosLimpeza (Join-Path $d.Name "`$Recycle.Bin\$($script:Motor.Sid)") 0) { if ($a.Name -ne 'desktop.ini') { $soma += $a.Length } }
        }
    }
    else { foreach ($p in $c.Pastas) { foreach ($a in Get-ArquivosLimpeza $p $c.Dias) { $soma += $a.Length } } }
    return $soma
}

function Clear-Limpeza([string]$id) {
    $c = Get-CatalogoLimpeza | Where-Object { $_.Id -eq $id }; $soma = 0L; $presos = 0
    if ($c.Lixeira) { $soma = Measure-Limpeza $id; if ($soma) { Clear-RecycleBin -Force -ErrorAction SilentlyContinue }; return [pscustomobject]@{ Bytes = $soma; Presos = 0 } }
    foreach ($p in $c.Pastas) {
        foreach ($a in @(Get-ArquivosLimpeza $p $c.Dias)) {
            $t = $a.Length
            try { $a.Delete(); $soma += $t } catch { $presos++ }
        }
    }
    return [pscustomobject]@{ Bytes = $soma; Presos = $presos }
}

# ---------- Medição do CS2 ----------
function ConvertFrom-Vprof([string]$texto) {
    $ci = [Globalization.CultureInfo]::InvariantCulture
    if ($texto -match 'Avg\s*=\s*([\d.]+)\s*,\s*P1\s*=\s*([\d.]+)') {
        return [pscustomobject]@{ Media = [double]::Parse($Matches[1], $ci); P1 = [double]::Parse($Matches[2], $ci) }
    }
}
function Read-Medicoes { if (Test-Path $script:Motor.Medicoes) { return @(Get-Content $script:Motor.Medicoes -Raw -Encoding UTF8 | ConvertFrom-Json | ForEach-Object { $_ }) }; return @() }
function Add-Medicao([string]$rotulo, $r) {
    if (-not (Test-Path $script:Motor.Dados)) { New-Item -ItemType Directory -Path $script:Motor.Dados -Force | Out-Null }
    $l = @(Read-Medicoes) + [pscustomobject]@{ rotulo = $rotulo; data = (Get-Date).ToString('s'); media = $r.Media; p1 = $r.P1 }
    [IO.File]::WriteAllText($script:Motor.Medicoes, (ConvertTo-Json @($l) -Depth 4), (New-Object Text.UTF8Encoding $false))
}

# ---------- Leitura do PC ----------
function Get-DadosPc {
    $ErrorActionPreference = 'SilentlyContinue'
    $cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
    $gpu = Get-CimInstance Win32_VideoController | Sort-Object { $_.Name -notmatch 'NVIDIA|Radeon|Arc' } | Select-Object -First 1
    $ram = @(Get-CimInstance Win32_PhysicalMemory); $mb = Get-CimInstance Win32_BaseBoard; $bios = Get-CimInstance Win32_BIOS; $so = Get-CimInstance Win32_OperatingSystem
    $dg = Get-CimInstance -Namespace root\Microsoft\Windows\DeviceGuard -ClassName Win32_DeviceGuard
    $tpm = $null; if ($script:Motor.Admin) { $tpm = Get-CimInstance -Namespace root\cimv2\Security\MicrosoftTpm -ClassName Win32_Tpm }
    $bar = $null; $drv = $null
    $smi = Join-Path ([Environment]::SystemDirectory) 'nvidia-smi.exe'   # caminho completo: o app é administrador e não pode rodar um homônimo de outra pasta
    if (Test-Path -LiteralPath $smi) {
        $t = (& $smi -q -d MEMORY) -join "`n"
        if ($t -match 'BAR1 Memory Usage\s+Total\s*:\s*(\d+)\s*MiB') { $bar = [int]$Matches[1] }
        $drv = (& $smi --query-gpu=driver_version --format=csv,noheader | Select-Object -First 1)
    }
    $c = Get-PSDrive C
    $procs = Get-Process | Where-Object { $_.Name -notin 'cs2', 'Memory Compression', 'svchost', 'System', 'dwm', 'explorer', 'powershell' } |
        Group-Object Name | ForEach-Object { [pscustomobject]@{ Nome = $_.Name; MB = [int](($_.Group | Measure-Object WorkingSet64 -Sum).Sum / 1MB) } } | Sort-Object MB -Descending | Select-Object -First 3
    $script:Motor.Pc = [pscustomobject]@{
        Notebook = [bool](Get-CimInstance Win32_Battery)
        Cpu = ($cpu.Name).Trim(); Nucleos = "$($cpu.NumberOfCores) núcleos, $($cpu.NumberOfLogicalProcessors) threads"
        Gpu = $gpu.Name; Driver = $drv; Hz = [int]$gpu.CurrentRefreshRate; HzMax = [int]$gpu.MaxRefreshRate; Tela = "$($gpu.CurrentHorizontalResolution) x $($gpu.CurrentVerticalResolution)"
        RamGB = [math]::Round(($ram | Measure-Object Capacity -Sum).Sum / 1GB); RamPentes = $ram.Count
        RamVel = [int]($ram | Measure-Object ConfiguredClockSpeed -Minimum).Minimum; RamNominal = [int]($ram | Measure-Object Speed -Maximum).Maximum
        Placa = $mb.Product; PlacaMarca = $mb.Manufacturer; Bios = $bios.SMBIOSBIOSVersion; BiosData = $bios.ReleaseDate
        So = $so.Caption -replace 'Microsoft ', ''; Build = $so.BuildNumber; Boot = $so.LastBootUpTime
        Hvci = (@($dg.SecurityServicesRunning) -contains 2); SecureBoot = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot\State').UEFISecureBootEnabled -eq 1
        Tpm = $(if ($tpm) { [bool]$tpm.IsEnabled_InitialValue } else { $null }); Bar1 = $bar
        Uefi = (Test-Path 'HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot\State'); Trim = "$((Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\FileSystem').DisableDeleteNotification)" -ne '1'
        LivrePct = [int](100 * $c.Free / ($c.Free + $c.Used)); LivreGB = [int]($c.Free / 1GB)
        Faceit = [bool](Get-Service FACEITService); Pesados = @($procs)
        Disco = (@(Get-PhysicalDisk | ForEach-Object { $_.FriendlyName }) -join ', ')
    }
    return $script:Motor.Pc
}
