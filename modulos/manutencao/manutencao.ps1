# Manutenção: limpeza, registro, DNS, drivers, apps, utilitários, saúde e backup.
# Carregar este arquivo só define funções e dados. Depende do Motor.ps1 (Read-Reg, Write-Reg, Resolve-Chave, $script:Motor).
# Regra desta frente: o que apaga recebe a prévia que a pessoa viu e só apaga o que está nela.

$script:ManutJogos = @('cs2', 'csgo', 'valorant', 'valorant-win64-shipping', 'fortniteclient-win64-shipping', 'r5apex', 'r5apex_dx12',
    'gta5', 'gta5_enhanced', 'rdr2', 'dota2', 'league of legends', 'overwatch', 'rocketleague', 'tslgame', 'rainbowsix', 'cod',
    'eldenring', 'javaw', 'bf6', 'bf2042', 'fc25', 'fc26', 'rustclient', 'deadlock')

# ---------- Base ----------
function Get-ManutProcessos { return @(Get-Process -ErrorAction SilentlyContinue | ForEach-Object { $_.ProcessName }) }

function Get-ManutJogoAberto {
    foreach ($p in Get-ManutProcessos) { if ($script:ManutJogos -contains $p) { return $p } }
    return $null
}

function Assert-ManutSemJogo {
    $j = Get-ManutJogoAberto
    if ($j) { throw "Feche o jogo antes ($j está aberto)." }
}

function Assert-ManutAdmin {
    if (-not $script:Motor.Admin -and -not $script:Motor.Teste) { throw 'Abra o Grabe Boost como administrador para fazer isto.' }
}

function Get-ManutSistema([string]$exe) { return Join-Path $env:windir "System32\$exe" }

# Aspas no formato que CommandLineToArgvW entende.
function ConvertTo-ManutArgumento([string]$a) {
    if ($a -ne '' -and $a -notmatch '[\s"]') { return $a }
    $t = [regex]::Replace($a, '(\\*)"', '$1$1\"')
    $t = [regex]::Replace($t, '(\\+)$', '$1$1')
    return '"' + $t + '"'
}

function Invoke-ManutPrograma {
    param([string]$Arquivo, [string[]]$Argumentos = @(), [int]$LimiteSeg = 600, [Text.Encoding]$Codificacao)
    $i = New-Object Diagnostics.ProcessStartInfo
    $i.FileName = $Arquivo
    $i.Arguments = (@($Argumentos | ForEach-Object { ConvertTo-ManutArgumento $_ }) -join ' ')
    $i.UseShellExecute = $false; $i.CreateNoWindow = $true
    $i.RedirectStandardOutput = $true; $i.RedirectStandardError = $true
    if ($Codificacao) { $i.StandardOutputEncoding = $Codificacao; $i.StandardErrorEncoding = $Codificacao }
    $p = [Diagnostics.Process]::Start($i)
    try {
        # As duas saídas são lidas ao mesmo tempo: ler uma de cada vez trava quando a outra enche.
        $s = $p.StandardOutput.ReadToEndAsync(); $e = $p.StandardError.ReadToEndAsync()
        if (-not $p.WaitForExit($LimiteSeg * 1000)) {
            try { $p.Kill() } catch { Write-Verbose 'O programa terminou sozinho.' }
            throw "$([IO.Path]::GetFileName($Arquivo)) passou de $LimiteSeg segundos e foi encerrado."
        }
        return [pscustomobject]@{ Codigo = $p.ExitCode; Saida = (($s.Result + "`n" + $e.Result) -replace "`0", '').Trim() }
    }
    finally { $p.Dispose() }
}

# Roda uma ferramenta do Windows e lança erro se o código de saída não for de sucesso.
function Invoke-ManutFerramenta {
    param([string]$Exe, [string[]]$Argumentos = @(), [int[]]$Sucesso = @(0), [int]$LimiteSeg = 600, [Text.Encoding]$Codificacao)
    $r = Invoke-ManutPrograma -Arquivo (Get-ManutSistema $Exe) -Argumentos $Argumentos -LimiteSeg $LimiteSeg -Codificacao $Codificacao
    if ($Sucesso -notcontains $r.Codigo) {
        throw "$Exe falhou (código $($r.Codigo)). $(Get-ManutFimTexto $r.Saida)"
    }
    return $r
}

function Get-ManutFimTexto([string]$t, [int]$linhas = 4) {
    $l = @($t -split "[\r\n]+" | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    return (@($l | Select-Object -Last $linhas) -join ' ')
}

function Open-ManutJanela([string]$alvo, [string]$argumentos) {
    if ($argumentos) { Start-Process -FilePath $alvo -ArgumentList $argumentos -ErrorAction Stop } else { Start-Process -FilePath $alvo -ErrorAction Stop }
}

function Format-ManutTamanho([double]$b) {
    $c = [Globalization.CultureInfo]::GetCultureInfo('pt-BR')
    if ($b -ge 1GB) { return ($b / 1GB).ToString('N1', $c) + ' GB' }
    if ($b -ge 1MB) { return ($b / 1MB).ToString('N0', $c) + ' MB' }
    return ($b / 1KB).ToString('N0', $c) + ' KB'
}

function Get-ManutPasta([string]$sub) {
    $p = Join-Path $script:Motor.Dados $sub
    if (-not [IO.Directory]::Exists($p)) { [void][IO.Directory]::CreateDirectory($p) }
    return $p
}

function Get-ManutCarimbo { return (Get-Date).ToString('yyyyMMdd-HHmmss') + '-' + [guid]::NewGuid().ToString('N').Substring(0, 4) }

# Grava em arquivo temporário e troca: uma queda no meio não deixa o arquivo pela metade.
function Save-ManutJson([string]$arquivo, $dados) {
    $tmp = "$arquivo.tmp"
    [IO.File]::WriteAllText($tmp, (ConvertTo-Json -InputObject $dados -Depth 8), (New-Object Text.UTF8Encoding $false))
    if ([IO.File]::Exists($arquivo)) { [IO.File]::Replace($tmp, $arquivo, [NullString]::Value) } else { [IO.File]::Move($tmp, $arquivo) }
}

function Read-ManutJson([string]$arquivo) {
    if (-not [IO.File]::Exists($arquivo)) { return $null }
    return ConvertFrom-Json ([IO.File]::ReadAllText($arquivo))
}

# ---------- Limpeza de arquivos ----------
# Os ids temp, wintemp, wu, erros e lixeira são os mesmos de Get-CatalogoLimpeza e o substituem.
function Get-ManutLimpeza {
    $l = $script:Motor.Local; $w = $env:windir; $pd = $env:ProgramData
    @(
        @{ Id = 'temp'; Icone = 'E8B7'; Nome = 'Temporários do seu usuário'; Padrao = $true; Dias = 2; Pastas = @("$l\Temp"); RemoverVazias = $true
           Texto = 'Restos de instaladores e programas. Só arquivos parados há mais de 2 dias.' }
        @{ Id = 'wintemp'; Icone = 'E770'; Nome = 'Temporários do Windows'; Padrao = $true; Dias = 2; Pastas = @("$w\Temp"); RemoverVazias = $true
           Texto = 'Mesma regra: só o que está parado há mais de 2 dias.' }
        @{ Id = 'wu'; Icone = 'E895'; Nome = 'Downloads do Windows Update'; Padrao = $true; Dias = 7; Pastas = @("$w\SoftwareDistribution\Download"); RemoverVazias = $true; Servicos = @('wuauserv', 'bits')
           Texto = 'Instaladores de atualizações com mais de 7 dias. O Windows baixa de novo se precisar.' }
        @{ Id = 'miniaturas'; Icone = 'E91B'; Nome = 'Miniaturas de imagens'; Padrao = $true; Dias = 0; Pastas = @("$l\Microsoft\Windows\Explorer"); Filtro = 'thumbcache_*.db'; SoTopo = $true
           Texto = 'O Windows recria as miniaturas quando você abre as pastas. As que estiverem em uso ficam.' }
        @{ Id = 'erros'; Icone = 'E7BA'; Nome = 'Relatórios de erro e despejos'; Padrao = $true; Dias = 7
           Pastas = @("$l\CrashDumps", "$pd\Microsoft\Windows\WER\ReportArchive", "$pd\Microsoft\Windows\WER\ReportQueue", "$w\Minidump", "$w\LiveKernelReports"); Arquivos = @("$w\MEMORY.DMP"); RemoverVazias = $true
           Texto = 'Registros de programas e do Windows que travaram. Guarde se estiver investigando tela azul.' }
        @{ Id = 'meuboost'; Icone = 'E74C'; Nome = 'Cache do Grabe Boost'; Padrao = $true; Dias = 0; Pastas = @((Join-Path $script:Motor.Dados 'cache')); RemoverVazias = $true
           Texto = 'Downloads que o próprio app fez. Os backups ficam em outra pasta e não são tocados.' }
        @{ Id = 'prefetch'; Icone = 'E945'; Nome = 'Prefetch'; Padrao = $false; Dias = 0; Pastas = @("$w\Prefetch"); Filtro = '*.pf'; SoTopo = $true
           Texto = 'Não recomendado. O Windows usa estes arquivos para abrir programas mais rápido. Apagar deixa as próximas aberturas mais lentas.' }
        @{ Id = 'lixeira'; Icone = 'E74D'; Nome = 'Lixeira'; Padrao = $false; Dias = 0; Lixeira = $true; RemoverVazias = $true
           Texto = 'Apaga de vez o que está na lixeira. Não dá para recuperar depois.' }
    )
}

function Get-ManutDiscosFixos { return @([IO.DriveInfo]::GetDrives() | Where-Object { $_.DriveType -eq 'Fixed' -and $_.IsReady } | ForEach-Object { $_.Name }) }

function Get-ManutPastasLimpeza($c) {
    if ($c.Lixeira) { return @(foreach ($d in Get-ManutDiscosFixos) { Join-Path $d "`$Recycle.Bin\$($script:Motor.Sid)" }) }
    return @($c.Pastas)
}

function ConvertTo-ManutCaminho([string]$p) { return [IO.Path]::GetFullPath($p).TrimEnd('\', '/') }

# $true se $filho é $pai ou está dentro dele.
function Test-ManutDentro([string]$filho, [string]$pai) {
    $f = ConvertTo-ManutCaminho $filho; $p = ConvertTo-ManutCaminho $pai
    return ($f -eq $p) -or $f.StartsWith($p + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)
}

function Get-ManutPastasProtegidas {
    $m = $script:Motor
    return @(@($env:windir, "$env:windir\System32", "$env:windir\SysWOW64", $env:ProgramFiles, ${env:ProgramFiles(x86)}, "$env:ProgramFiles\Common Files", $env:ProgramData,
        $m.Perfil, $m.Local, "$($m.Perfil)\AppData\Roaming", "$($m.Perfil)\AppData\LocalLow", "$($m.Perfil)\Documents", "$($m.Perfil)\Desktop",
        "$($m.Perfil)\Downloads", "$($m.Perfil)\Pictures", "$($m.Perfil)\Videos", "$($m.Perfil)\OneDrive") | Where-Object { $_ })
}

# Uma variável de ambiente errada (TEMP = C:\) não pode virar "apagar o disco".
function Test-ManutRaizSegura([string]$pasta) {
    if (-not $pasta -or -not [IO.Path]::IsPathRooted($pasta)) { return $false }
    $p = ConvertTo-ManutCaminho $pasta
    if (-not $p -or $p -match '^[A-Za-z]:$') { return $false }
    if ($p -match '[\\/](System32|SysWOW64|WinSxS)([\\/]|$)') { return $false }
    foreach ($x in Get-ManutPastasProtegidas) { if (Test-ManutDentro $x $p) { return $false } }
    return $true
}

function Test-ManutLink([IO.FileSystemInfo]$i) { return [bool]($i.Attributes -band [IO.FileAttributes]::ReparsePoint) }

# Percorre sem entrar em links e junções, para nunca sair da pasta.
function Get-ManutArquivos {
    param([string]$Raiz, [int]$Dias, [string]$Filtro = '*', [switch]$SoTopo)
    if (-not [IO.Directory]::Exists($Raiz) -or -not (Test-ManutRaizSegura $Raiz)) { return }
    $r = New-Object IO.DirectoryInfo $Raiz
    if (Test-ManutLink $r) { return }
    $lim = (Get-Date).AddDays(-$Dias)
    $fila = New-Object 'Collections.Generic.Stack[IO.DirectoryInfo]'; $fila.Push($r)
    while ($fila.Count) {
        $d = $fila.Pop()
        try { $itens = $d.GetFileSystemInfos() } catch { continue }
        foreach ($i in $itens) {
            # O PowerShell 5.1 falha com caminhos de 260 caracteres ou mais: ficam onde estão.
            if ($d.FullName.Length + $i.Name.Length -gt 245 -or (Test-ManutLink $i)) { continue }
            if ($i -is [IO.DirectoryInfo]) { if (-not $SoTopo) { $fila.Push($i) } }
            elseif ($i.Name -ne 'desktop.ini' -and $i.Name -like $Filtro -and ($Dias -le 0 -or ($i.LastWriteTime -lt $lim -and $i.CreationTime -lt $lim))) { $i }
        }
    }
}

# Os $I da lixeira guardam o caminho original do arquivo apagado.
function Get-ManutNomeLixeira([string]$arquivo) {
    try { $b = [IO.File]::ReadAllBytes($arquivo) } catch { return $null }
    if ($b.Length -lt 28) { return $null }
    $versao = [BitConverter]::ToInt64($b, 0)
    if ($versao -eq 2) { $ini = 28; $n = [BitConverter]::ToInt32($b, 24) * 2 } elseif ($versao -eq 1) { $ini = 24; $n = 520 } else { return $null }
    if ($n -le 0 -or $n -gt ($b.Length - $ini)) { $n = $b.Length - $ini }
    if ($n -le 0) { return $null }
    return ([Text.Encoding]::Unicode.GetString($b, $ini, $n) -split "`0")[0]
}

# Mostra o que seria apagado. Não muda nada.
function Get-ManutPreviaLimpeza([string[]]$Ids) {
    $itens = New-Object 'Collections.Generic.List[object]'; $grupos = @()
    foreach ($c in Get-ManutLimpeza) {
        if ($Ids -notcontains $c.Id) { continue }
        $ini = $itens.Count; $soma = 0L; $nomes = @()
        $filtro = '*'; if ($c.Filtro) { $filtro = $c.Filtro }
        foreach ($p in Get-ManutPastasLimpeza $c) {
            foreach ($a in Get-ManutArquivos -Raiz $p -Dias $c.Dias -Filtro $filtro -SoTopo:([bool]$c.SoTopo)) {
                $itens.Add([pscustomobject]@{ Id = $c.Id; Raiz = $p; Caminho = $a.FullName; Bytes = $a.Length; Data = $a.LastWriteTimeUtc.Ticks }); $soma += $a.Length
                if ($c.Lixeira -and $a.Name -like '$I*') { $n = Get-ManutNomeLixeira $a.FullName; if ($n) { $nomes += $n } }
            }
        }
        foreach ($p in @($c.Arquivos | Where-Object { $_ })) {
            $a = New-Object IO.FileInfo $p
            if ($a.Exists -and -not (Test-ManutLink $a) -and $a.LastWriteTime -lt (Get-Date).AddDays(-$c.Dias)) {
                $itens.Add([pscustomobject]@{ Id = $c.Id; Raiz = $null; Caminho = $a.FullName; Bytes = $a.Length; Data = $a.LastWriteTimeUtc.Ticks }); $soma += $a.Length
            }
        }
        $grupos += [pscustomobject]@{ Id = $c.Id; Nome = $c.Nome; Quantidade = $itens.Count - $ini; Bytes = $soma; Originais = $nomes }
    }
    $total = 0L; foreach ($g in $grupos) { $total += $g.Bytes }
    return [pscustomobject]@{ Tipo = 'limpeza'; Grupos = $grupos; Itens = $itens; Bytes = $total
        Texto = "$($itens.Count) arquivos, $(Format-ManutTamanho $total)" }
}

function Get-ManutServico([string]$n) { return Get-Service -Name $n -ErrorAction SilentlyContinue }
function Stop-ManutServico([string]$n) { Stop-Service -Name $n -Force -ErrorAction Stop }
function Start-ManutServico([string]$n) { Start-Service -Name $n -ErrorAction Stop }

function Test-ManutReinicioPendente {
    foreach ($p in 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired', 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') {
        if (Get-ManutRegChave $p) { return $true }
    }
    return $false
}

function Clear-ManutLimpeza($Previa) {
    if (-not $Previa -or $Previa.Tipo -ne 'limpeza') { throw 'Veja a prévia antes de limpar.' }
    Assert-ManutAdmin; Assert-ManutSemJogo
    $cat = @{}; foreach ($c in Get-ManutLimpeza) { $cat[$c.Id] = $c }
    $ids = @($Previa.Itens | ForEach-Object { $_.Id } | Select-Object -Unique)
    if ($ids -contains 'wu' -and (Test-ManutReinicioPendente)) { throw 'O Windows tem uma atualização esperando reinício. Reinicie o PC antes de limpar os downloads do Windows Update.' }
    $bytes = 0L; $apagados = 0; $presos = 0; $mudaram = 0
    foreach ($id in $ids) {
        $c = $cat[$id]; if (-not $c) { throw "Categoria desconhecida: $id" }
        $permitidas = @(Get-ManutPastasLimpeza $c)
        $parados = @(); $pastas = @{}; $seguras = @{}
        try {
            foreach ($s in @($c.Servicos | Where-Object { $_ })) {
                $v = Get-ManutServico $s
                if ($v -and "$($v.Status)" -eq 'Running') { $parados += $s; Stop-ManutServico $s }
            }
            foreach ($i in $Previa.Itens) {
                if ($i.Id -ne $id) { continue }
                # A prévia passou pela tela: o caminho é conferido de novo contra o catálogo antes de apagar.
                if ($i.Raiz) {
                    if ($permitidas -notcontains $i.Raiz -or -not (Test-ManutRaizSegura $i.Raiz) -or -not (Test-ManutDentro $i.Caminho $i.Raiz)) { throw "Caminho fora da pasta de limpeza: $($i.Caminho)" }
                    $dir = [IO.Path]::GetDirectoryName($i.Caminho)
                    if (-not $seguras.ContainsKey($dir)) { $seguras[$dir] = Test-ManutSemLinks $dir $i.Raiz }
                    if (-not $seguras[$dir]) { $mudaram++; continue }
                }
                elseif (@($c.Arquivos) -notcontains $i.Caminho) { throw "Caminho fora da pasta de limpeza: $($i.Caminho)" }
                $a = New-Object IO.FileInfo $i.Caminho
                if (-not $a.Exists) { continue }
                if ((Test-ManutLink $a) -or $a.LastWriteTimeUtc.Ticks -ne $i.Data) { $mudaram++; continue }
                try {
                    if ($a.IsReadOnly) { $a.IsReadOnly = $false }
                    $a.Delete(); $bytes += $i.Bytes; $apagados++
                    if ($c.RemoverVazias -and $i.Raiz) { $pastas[[IO.Path]::GetDirectoryName($i.Caminho)] = $i.Raiz }
                }
                catch { $presos++ }
            }
            if ($pastas.Count) { Remove-ManutPastasVazias $pastas }
        }
        finally { foreach ($s in $parados) { try { Start-ManutServico $s } catch { Write-Warning "O serviço $s não voltou: $($_.Exception.Message)" } } }
    }
    $t = "$(Format-ManutTamanho $bytes) liberados em $apagados arquivos."
    if ($presos) { $t += " $presos estavam em uso e ficaram." }
    if ($mudaram) { $t += " $mudaram mudaram depois da prévia e foram mantidos." }
    return [pscustomobject]@{ Bytes = $bytes; Apagados = $apagados; Presos = $presos; Mudaram = $mudaram; Texto = $t }
}

# Nenhuma pasta entre $dir e $raiz pode ter virado link depois da prévia.
function Test-ManutSemLinks([string]$dir, [string]$raiz) {
    $d = New-Object IO.DirectoryInfo $dir
    while ($d -and (Test-ManutDentro $d.FullName $raiz)) {
        if (-not $d.Exists -or (Test-ManutLink $d)) { return $false }
        $d = $d.Parent
    }
    return $true
}

# Só remove pastas de onde saiu algum arquivo, e só se ficaram vazias. A raiz nunca sai.
function Remove-ManutPastasVazias([hashtable]$pastas) {
    foreach ($k in @($pastas.Keys | Sort-Object Length -Descending)) {
        $d = $k; $raiz = ConvertTo-ManutCaminho $pastas[$k]
        while ($d -and (ConvertTo-ManutCaminho $d) -ne $raiz -and (Test-ManutDentro $d $raiz)) {
            try { [IO.Directory]::Delete($d, $false) } catch { break }
            $d = [IO.Path]::GetDirectoryName($d)
        }
    }
}

# ---------- BleachBit ----------
# A 6.0.6 era a estável em 28/12/2026. Ao trocar a versão, confira em https://www.bleachbit.org/download/windows
$script:ManutBleachBit = @{ Versao = '6.0.6'; Url = 'https://download.bleachbit.org/get/BleachBit-6.0.6-portable.zip' }

function Save-ManutDownload([string]$url, [string]$destino) {
    if ($url -notlike 'https://*') { throw 'Só baixo por HTTPS.' }
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $antes = $ProgressPreference; $ProgressPreference = 'SilentlyContinue'   # a barra de progresso do 5.1 deixa o download muito lento
    try { Invoke-WebRequest -Uri $url -OutFile $destino -UseBasicParsing -ErrorAction Stop } finally { $ProgressPreference = $antes }
}

function Get-ManutAssinatura([string]$arquivo) {
    $s = Get-AuthenticodeSignature -LiteralPath $arquivo
    $quem = $null; if ($s.SignerCertificate) { $quem = $s.SignerCertificate.Subject }
    return [pscustomobject]@{ Valida = ("$($s.Status)" -eq 'Valid'); Assinante = $quem; Estado = "$($s.Status)" }
}

function Expand-ManutZip([string]$zip, [string]$destino) {
    Add-Type -AssemblyName System.IO.Compression; Add-Type -AssemblyName System.IO.Compression.FileSystem
    $z = [IO.Compression.ZipFile]::OpenRead($zip)
    try {
        foreach ($e in $z.Entries) {
            $alvo = [IO.Path]::GetFullPath((Join-Path $destino $e.FullName))
            if (-not (Test-ManutDentro $alvo $destino)) { throw 'O arquivo baixado tem caminhos inválidos e foi recusado.' }
            if ($e.FullName -match '[\\/]$') { [void][IO.Directory]::CreateDirectory($alvo); continue }
            [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($alvo))
            [IO.Compression.ZipFileExtensions]::ExtractToFile($e, $alvo, $true)
        }
    }
    finally { $z.Dispose() }
}

# Baixa e confere. Devolve quem assinou para a tela mostrar; quem confirma o nome é a pessoa.
function Get-ManutBleachBit {
    $pasta = Join-Path (Get-ManutPasta 'cache') "bleachbit-$($script:ManutBleachBit.Versao)"
    $exe = $null
    if ([IO.Directory]::Exists($pasta)) { $exe = Get-ChildItem -LiteralPath $pasta -Recurse -Filter 'bleachbit.exe' | Select-Object -First 1 }
    if (-not $exe) {
        $zip = "$pasta.zip"
        Save-ManutDownload $script:ManutBleachBit.Url $zip
        Expand-ManutZip $zip $pasta
        [IO.File]::Delete($zip)
        $exe = Get-ChildItem -LiteralPath $pasta -Recurse -Filter 'bleachbit.exe' | Select-Object -First 1
        if (-not $exe) { throw 'O pacote baixado não tem o bleachbit.exe.' }
    }
    $a = Get-ManutAssinatura $exe.FullName
    if (-not $a.Valida) { throw "A assinatura do BleachBit não é válida ($($a.Estado)). Nada foi aberto." }
    return [pscustomobject]@{ Exe = $exe.FullName; Assinante = $a.Assinante; Versao = $script:ManutBleachBit.Versao }
}

function Start-ManutBleachBit($Pacote, [string]$AssinanteConfirmado) {
    $a = Get-ManutAssinatura $Pacote.Exe   # confere de novo: o arquivo pode ter mudado desde o download
    if (-not $a.Valida -or -not $AssinanteConfirmado -or $a.Assinante -ne $AssinanteConfirmado) { throw 'Confirme quem assinou o BleachBit antes de abrir.' }
    Open-ManutJanela $Pacote.Exe
}

# ---------- Registro: leitura, backup .reg e remoção ----------
function Open-ManutReg([string]$p, [bool]$escrever) { $c = Split-Chave $p; return $c.Base.OpenSubKey($c.Sub, $escrever) }

function Get-ManutNomeReg([string]$p) { return (Resolve-Chave $p) -replace '^Registry::', '' -replace '^HKCU:', 'HKEY_CURRENT_USER' -replace '^HKLM:', 'HKEY_LOCAL_MACHINE' }

function Get-ManutRegChave([string]$p) {
    $k = Open-ManutReg $p $false
    if (-not $k) { return $null }
    try {
        $v = @(foreach ($n in $k.GetValueNames()) { [pscustomobject]@{ Nome = $n; Tipo = "$($k.GetValueKind($n))"; Valor = $k.GetValue($n, $null, 'DoNotExpandEnvironmentNames') } })
        return [pscustomobject]@{ Subchaves = @($k.GetSubKeyNames()); Valores = $v }
    }
    finally { $k.Close() }
}

function Remove-ManutRegValor([string]$p, [string]$n) {
    $k = Open-ManutReg $p $true; if (-not $k) { return }
    try { $k.DeleteValue($n, $false) } finally { $k.Close() }
}

function Remove-ManutRegArvore([string]$p) {
    $i = $p.LastIndexOf('\'); $k = Open-ManutReg $p.Substring(0, $i) $true; if (-not $k) { return }
    try { $k.DeleteSubKeyTree($p.Substring($i + 1), $false) } finally { $k.Close() }
}

function Set-ManutRegValor([string]$p, [string]$n, [string]$tipo, $valor) {
    $k = Open-ManutReg $p $true; if (-not $k) { throw "A chave $p não existe mais." }
    try { $k.SetValue($n, $valor, [Microsoft.Win32.RegistryValueKind]$tipo) } finally { $k.Close() }
}

function ConvertTo-ManutRegHex([byte[]]$b) { if ($null -eq $b) { return '' }; return (@($b | ForEach-Object { $_.ToString('x2') }) -join ',') }

function ConvertTo-ManutRegLinha($v) {
    $nome = '@'; if ($v.Nome -ne '') { $nome = '"' + $v.Nome.Replace('\', '\\').Replace('"', '\"') + '"' }
    $u = [Text.Encoding]::Unicode
    $d = switch ($v.Tipo) {
        'String' {
            $s = [string]$v.Valor
            if ($s -match "[\r\n]") { 'hex(1):' + (ConvertTo-ManutRegHex $u.GetBytes($s + "`0")) } else { '"' + $s.Replace('\', '\\').Replace('"', '\"') + '"' }
        }
        'ExpandString' { 'hex(2):' + (ConvertTo-ManutRegHex $u.GetBytes([string]$v.Valor + "`0")) }
        'MultiString'  { 'hex(7):' + (ConvertTo-ManutRegHex $u.GetBytes((@($v.Valor | ForEach-Object { "$_`0" }) -join '') + "`0")) }
        'DWord'        { 'dword:' + ([int]$v.Valor).ToString('x8') }
        'QWord'        { 'hex(b):' + (ConvertTo-ManutRegHex ([BitConverter]::GetBytes([long]$v.Valor))) }
        'Binary'       { 'hex:' + (ConvertTo-ManutRegHex ([byte[]]$v.Valor)) }
        'None'         { 'hex(0):' + (ConvertTo-ManutRegHex ([byte[]]$v.Valor)) }
        default        { throw "Tipo de registro sem backup possível: $($v.Tipo) em $($v.Nome)" }
    }
    return "$nome=$d"
}

function ConvertTo-ManutRegArvore([string]$p) {
    $k = Get-ManutRegChave $p; if (-not $k) { return }
    "[$(Get-ManutNomeReg $p)]"
    foreach ($v in $k.Valores) { ConvertTo-ManutRegLinha $v }
    ''
    foreach ($s in $k.Subchaves) { ConvertTo-ManutRegArvore "$p\$s" }
}

# Texto .reg só do que o item apaga. Serve de backup e também de assinatura para saber se mudou.
function Get-ManutRegTexto($i) {
    if ($i.Acao -eq 'valor') {
        $k = Get-ManutRegChave $i.Caminho; if (-not $k) { return '' }
        $v = $k.Valores | Where-Object { $_.Nome -eq $i.Nome } | Select-Object -First 1
        if (-not $v) { return '' }
        return "[$(Get-ManutNomeReg $i.Caminho)]`r`n$(ConvertTo-ManutRegLinha $v)`r`n"
    }
    return (@(ConvertTo-ManutRegArvore $i.Caminho) -join "`r`n")
}

function Save-ManutRegBackup([string[]]$textos, [string]$motivo) {
    $arq = Join-Path (Get-ManutPasta 'registro') "$(Get-ManutCarimbo)-$motivo.reg"
    $t = "Windows Registry Editor Version 5.00`r`n`r`n" + ($textos -join "`r`n") + "`r`n"
    [IO.File]::WriteAllText($arq, $t, [Text.Encoding]::Unicode)
    if ([IO.File]::ReadAllText($arq) -ne $t) { throw 'O backup do registro não foi gravado direito. Nada foi apagado.' }
    return $arq
}

function Get-ManutRegBackups { return @(Get-ChildItem -LiteralPath (Get-ManutPasta 'registro') -Filter '*.reg' | Sort-Object Name -Descending) }

function Restore-ManutRegBackup([string]$Arquivo) {
    Assert-ManutAdmin
    if (-not (Test-ManutDentro $Arquivo (Get-ManutPasta 'registro')) -or -not [IO.File]::Exists($Arquivo)) { throw 'Escolha um backup feito pelo Grabe Boost.' }
    [void](Invoke-ManutFerramenta 'reg.exe' @('import', $Arquivo))
    return 'Registro restaurado a partir do backup.'
}

# ---------- Limpeza de registro ----------
function Test-ManutCaminhoBruto([string]$p) {
    try { [void][IO.File]::GetAttributes($p); return 'existe' }
    catch {
        $e = $_.Exception; if ($e.InnerException) { $e = $e.InnerException }
        if ($e -is [IO.FileNotFoundException] -or $e -is [IO.DirectoryNotFoundException]) { return 'faltando' }
        return 'incerto'   # sem permissão não é o mesmo que não existir
    }
}

# Na dúvida responde "incerto", e o que é incerto nunca entra na limpeza.
function Get-ManutEstadoArquivo([string]$p, [switch]$Wow) {
    if (-not $p) { return 'incerto' }
    $x = [Environment]::ExpandEnvironmentVariables($p.Trim().Trim('"'))
    if ($x -notmatch '^[A-Za-z]:\\' -or $x.IndexOfAny([char[]]'*?%<>|"') -ge 0) { return 'incerto' }
    if ($x -match '\\WindowsApps\\') { return 'incerto' }
    if (@(Get-ManutDiscosFixos) -notcontains ($x.Substring(0, 1).ToUpper() + ':\')) { return 'incerto' }
    $r = Test-ManutCaminhoBruto $x
    if ($r -eq 'faltando' -and $Wow -and $x -match '\\System32\\') { $r = Test-ManutCaminhoBruto ($x -replace '\\System32\\', '\SysWOW64\') }
    return $r
}

# Separa programa e argumentos, inclusive sem aspas e com espaços no caminho.
function Split-ManutComando([string]$c) {
    $c = $c.Trim()
    if ($c -match '^"([^"]+)"\s*(.*)$') { return [pscustomobject]@{ Exe = $Matches[1]; Args = $Matches[2] } }
    # Todo ".exe" do texto pode ser o fim do caminho: vale o primeiro que existe.
    $cand = @([regex]::Matches($c, '(?i)\.(exe|com|bat|cmd)(?=\s|,|$)') | ForEach-Object { $_.Index + $_.Length })
    foreach ($f in $cand) { if ((Get-ManutEstadoArquivo $c.Substring(0, $f)) -eq 'existe') { return [pscustomobject]@{ Exe = $c.Substring(0, $f); Args = $c.Substring($f).Trim() } } }
    if ($cand.Count) { return [pscustomobject]@{ Exe = $c.Substring(0, $cand[0]); Args = $c.Substring($cand[0]).Trim() } }
    return [pscustomobject]@{ Exe = $c; Args = '' }
}

$script:ManutCv = 'Software\Microsoft\Windows\CurrentVersion'
$script:ManutUninstall = @("HKLM:\$script:ManutCv\Uninstall", 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall', "HKCU:\$script:ManutCv\Uninstall")

# Raizes é também a lista do que pode ser apagado: nada fora delas passa.
$script:ManutRegCategorias = @(
    @{ Id = 'uninstall'; Nome = 'Desinstaladores órfãos'; Modo = 'chave'; Raizes = $script:ManutUninstall; Texto = 'Programas listados em Aplicativos cujo desinstalador e pasta não existem mais.' }
    @{ Id = 'app_paths'; Nome = 'Atalhos de execução'; Modo = 'chave'; Raizes = @("HKLM:\$script:ManutCv\App Paths", "HKCU:\$script:ManutCv\App Paths"); Texto = 'Nomes do Win+R que apontam para programas que não existem.' }
    @{ Id = 'startup'; Nome = 'Inicialização quebrada'; Modo = 'valor'; Raizes = @("HKLM:\$script:ManutCv\Run", "HKCU:\$script:ManutCv\Run", 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run'); Texto = 'Itens que tentam abrir programas que não existem.' }
    @{ Id = 'fonts'; Nome = 'Fontes sem arquivo'; Modo = 'valor'; Raizes = @('HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Fonts', 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Fonts'); Texto = 'Fontes registradas cujo arquivo sumiu.' }
    @{ Id = 'shared_dlls'; Nome = 'DLLs compartilhadas'; Modo = 'valor'; Raizes = @("HKLM:\$script:ManutCv\SharedDLLs", 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\SharedDLLs'); Texto = 'Contadores de DLLs que não existem.' }
    @{ Id = 'app_events'; Nome = 'Sons sem arquivo'; Modo = 'valor'; Raizes = @('HKCU:\AppEvents\Schemes\Apps'); Texto = 'Eventos de som que apontam para arquivos que não existem.' }
    @{ Id = 'recent_docs'; Nome = 'Documentos recentes'; Modo = 'conteudo'; Raizes = @("HKCU:\$script:ManutCv\Explorer\RecentDocs"); Texto = 'Histórico. Só privacidade.' }
    @{ Id = 'run_mru'; Nome = 'Histórico do Win+R'; Modo = 'conteudo'; Raizes = @("HKCU:\$script:ManutCv\Explorer\RunMRU"); Texto = 'Histórico. Só privacidade.' }
    @{ Id = 'typed_paths'; Nome = 'Caminhos digitados no Explorador'; Modo = 'conteudo'; Raizes = @("HKCU:\$script:ManutCv\Explorer\TypedPaths"); Texto = 'Histórico. Só privacidade.' }
    @{ Id = 'open_save_mru'; Nome = 'Histórico de Abrir e Salvar'; Modo = 'conteudo'; Raizes = @("HKCU:\$script:ManutCv\Explorer\ComDlg32\OpenSavePidlMRU"); Texto = 'Histórico. Só privacidade.' }
    @{ Id = 'last_visited_mru'; Nome = 'Últimas pastas visitadas'; Modo = 'conteudo'; Raizes = @("HKCU:\$script:ManutCv\Explorer\ComDlg32\LastVisitedPidlMRU"); Texto = 'Histórico. Só privacidade.' }
)
$script:ManutRegAviso = 'Não aumenta o FPS nem deixa o PC mais rápido: chaves velhas não pesam. Nada vem marcado, e o que sair fica em um backup .reg.'

function Get-ManutValor($chave, [string]$nome) { foreach ($v in $chave.Valores) { if ($v.Nome -eq $nome) { return $v.Valor } }; return $null }

function New-ManutRegItem([string]$cat, [string]$acao, [string]$caminho, [string]$nome, [string]$mostra, [string]$motivo) {
    $i = [pscustomobject]@{ Categoria = $cat; Acao = $acao; Caminho = $caminho; Nome = $nome; Mostra = $mostra; Motivo = $motivo; Reg = '' }
    $i.Reg = Get-ManutRegTexto $i
    return $i
}

function Find-ManutRegItens($c) {
    foreach ($raiz in $c.Raizes) {
        $k = Get-ManutRegChave $raiz; if (-not $k) { continue }
        $wow = $raiz -like '*WOW6432Node*'
        switch ($c.Id) {
            'uninstall' {
                foreach ($s in $k.Subchaves) {
                    $u = Get-ManutRegChave "$raiz\$s"; if (-not $u) { continue }
                    $cmd = [string](Get-ManutValor $u 'UninstallString'); $loc = [string](Get-ManutValor $u 'InstallLocation')
                    if (-not $cmd -or (Get-ManutValor $u 'SystemComponent') -eq 1 -or (Get-ManutValor $u 'WindowsInstaller') -eq 1 -or $cmd -match '(?i)msiexec') { continue }
                    if ((Get-ManutEstadoArquivo (Split-ManutComando $cmd).Exe -Wow:$wow) -ne 'faltando') { continue }
                    if ($loc -and (Get-ManutEstadoArquivo $loc) -ne 'faltando') { continue }
                    $n = [string](Get-ManutValor $u 'DisplayName'); if (-not $n) { $n = $s }
                    New-ManutRegItem $c.Id 'chave' "$raiz\$s" '' $n 'O desinstalador e a pasta não existem mais.'
                }
            }
            'app_paths' {
                foreach ($s in $k.Subchaves) {
                    $u = Get-ManutRegChave "$raiz\$s"; $e = [string](Get-ManutValor $u '')
                    if ($e -and (Get-ManutEstadoArquivo $e -Wow) -eq 'faltando') { New-ManutRegItem $c.Id 'chave' "$raiz\$s" '' $s "Não existe: $e" }
                }
            }
            'startup' {
                foreach ($v in $k.Valores) {
                    if (-not $v.Nome) { continue }
                    $e = (Split-ManutComando ([string]$v.Valor)).Exe
                    if ((Get-ManutEstadoArquivo $e -Wow:$wow) -eq 'faltando') { New-ManutRegItem $c.Id 'valor' $raiz $v.Nome $v.Nome "Não existe: $e" }
                }
            }
            'fonts' {
                foreach ($v in $k.Valores) {
                    $f = [string]$v.Valor; if (-not $v.Nome -or -not $f) { continue }
                    if ($f -notmatch '[\\/]') { $f = "$env:windir\Fonts\$f" }
                    if ((Get-ManutEstadoArquivo $f) -eq 'faltando') { New-ManutRegItem $c.Id 'valor' $raiz $v.Nome $v.Nome "Não existe: $f" }
                }
            }
            'shared_dlls' {
                foreach ($v in $k.Valores) { if ($v.Nome -and (Get-ManutEstadoArquivo $v.Nome -Wow:$wow) -eq 'faltando') { New-ManutRegItem $c.Id 'valor' $raiz $v.Nome $v.Nome 'O arquivo não existe.' } }
            }
            'app_events' {
                foreach ($app in $k.Subchaves) {
                    $ka = Get-ManutRegChave "$raiz\$app"
                    foreach ($ev in $ka.Subchaves) {
                        $cam = "$raiz\$app\$ev\.Current"; $u = Get-ManutRegChave $cam; if (-not $u) { continue }
                        $e = [string](Get-ManutValor $u '')
                        if ($e -and (Get-ManutEstadoArquivo $e) -eq 'faltando') { New-ManutRegItem $c.Id 'valor' $cam '' "$app, $ev" "Não existe: $e" }
                    }
                }
            }
            default { if ($k.Valores.Count -or $k.Subchaves.Count) { New-ManutRegItem $c.Id 'conteudo' $raiz '' $c.Nome "$($k.Valores.Count) registros e $($k.Subchaves.Count) grupos" } }
        }
    }
}

function Get-ManutPreviaRegistro([string[]]$Ids) {
    $l = @(foreach ($c in $script:ManutRegCategorias) { if ($Ids -contains $c.Id) { Find-ManutRegItens $c } })
    return [pscustomobject]@{ Tipo = 'registro'; Itens = $l; Texto = "$($l.Count) itens" }
}

# Só passa o que está exatamente onde a categoria manda.
function Test-ManutRegPermitido($i) {
    $c = $script:ManutRegCategorias | Where-Object { $_.Id -eq $i.Categoria } | Select-Object -First 1
    if (-not $c -or $c.Modo -ne $i.Acao) { return $false }
    foreach ($r in $c.Raizes) {
        if ($c.Id -eq 'app_events') { if ($i.Nome -eq '' -and $i.Caminho -match ('^' + [regex]::Escape($r) + '\\[^\\]+\\[^\\]+\\\.Current$')) { return $true } }
        elseif ($i.Acao -eq 'chave') { if ($i.Caminho -match ('^' + [regex]::Escape($r) + '\\[^\\]+$')) { return $true } }
        elseif ($i.Caminho -eq $r) { return $true }
    }
    return $false
}

function Clear-ManutRegistro($Previa) {
    if (-not $Previa -or $Previa.Tipo -ne 'registro') { throw 'Veja a prévia antes de limpar o registro.' }
    Assert-ManutAdmin
    $fazer = @(); $mudaram = 0
    foreach ($i in $Previa.Itens) {
        if (-not (Test-ManutRegPermitido $i)) { throw "Chave protegida, não vou apagar: $($i.Caminho)" }
        if (-not $i.Reg -or (Get-ManutRegTexto $i) -ne $i.Reg) { $mudaram++; continue }
        $fazer += $i
    }
    if (-not $fazer.Count) { return [pscustomobject]@{ Apagados = 0; Mudaram = $mudaram; Backup = $null; Texto = 'Nada para apagar.' } }
    $arq = Save-ManutRegBackup @($fazer | ForEach-Object { $_.Reg }) 'limpeza'
    $n = 0; $falhas = @()
    foreach ($i in $fazer) {
        try {
            if ($i.Acao -eq 'valor') { Remove-ManutRegValor $i.Caminho $i.Nome }
            elseif ($i.Acao -eq 'chave') { Remove-ManutRegArvore $i.Caminho }
            else {
                $k = Get-ManutRegChave $i.Caminho
                foreach ($s in $k.Subchaves) { Remove-ManutRegArvore "$($i.Caminho)\$s" }
                foreach ($v in $k.Valores) { Remove-ManutRegValor $i.Caminho $v.Nome }
            }
            $n++
        }
        catch { $falhas += "$($i.Mostra): $($_.Exception.Message)" }
    }
    $t = "$n itens removidos. Backup: $arq"
    if ($mudaram) { $t += " $mudaram mudaram depois da prévia e foram mantidos." }
    if ($falhas.Count) { $t += " Não consegui: $($falhas -join '; ')" }
    return [pscustomobject]@{ Apagados = $n; Mudaram = $mudaram; Backup = $arq; Falhas = $falhas; Texto = $t }
}

# ---------- DNS ----------
$script:ManutDns = [ordered]@{
    cloudflare = @{ Nome = 'Cloudflare'; V4 = '1.1.1.1,1.0.0.1'; V6 = '2606:4700:4700::1111,2606:4700:4700::1001'; Texto = 'Rápido e sem filtro.' }
    google     = @{ Nome = 'Google'; V4 = '8.8.8.8,8.8.4.4'; V6 = '2001:4860:4860::8888,2001:4860:4860::8844'; Texto = 'Muito estável e sem filtro.' }
    opendns    = @{ Nome = 'OpenDNS'; V4 = '208.67.222.222,208.67.220.220'; V6 = '2620:119:35::35,2620:119:53::53'; Texto = 'Da Cisco. Bloqueia sites de golpe conhecidos.' }
    quad9      = @{ Nome = 'Quad9'; V4 = '9.9.9.9,149.112.112.112'; V6 = '2620:fe::fe,2620:fe::9'; Texto = 'Bloqueia sites maliciosos.' }
    adguard    = @{ Nome = 'AdGuard'; V4 = '94.140.14.14,94.140.15.15'; V6 = '2a10:50c0::ad1:ff,2a10:50c0::ad2:ff'; Texto = 'Bloqueia anúncios e rastreadores. Alguns sites podem quebrar.' }
}
$script:ManutDnsAviso = 'Muda só a velocidade para achar endereços. Não baixa o ping dentro da partida.'

function Get-ManutPlacas { return @(Get-NetAdapter -Physical -ErrorAction Stop | Where-Object { $_.Status -notin 'Not Present', 'Disabled' }) }
function Set-ManutDnsPlaca($placa, [string[]]$servidores) {
    # Volta ao automático antes: gravar só IPv4 deixaria o IPv6 do provedor anterior.
    Set-DnsClientServerAddress -InterfaceIndex $placa.ifIndex -ResetServerAddresses -ErrorAction Stop
    if ($servidores.Count) { Set-DnsClientServerAddress -InterfaceIndex $placa.ifIndex -ServerAddresses $servidores -ErrorAction Stop }
}

function ConvertTo-ManutListaIp([string]$t) {
    return (@($t -split '[,; ]+' | Where-Object { $_ } | ForEach-Object { $ip = $null; if ([Net.IPAddress]::TryParse($_, [ref]$ip)) { $ip.ToString() } else { $_ } }) -join ',')
}

# Estado fixo de cada placa. Vazio = automático (o roteador escolhe).
function Get-ManutDnsPlacas {
    $r = [ordered]@{}
    foreach ($a in Get-ManutPlacas) {
        $g = [string]$a.InterfaceGuid; $p = 'HKLM:\SYSTEM\CurrentControlSet\Services'; $i = "Parameters\Interfaces\$g"
        $r[$g] = [pscustomobject]@{ v4 = ConvertTo-ManutListaIp (Read-Reg "$p\Tcpip\$i" 'NameServer'); v6 = ConvertTo-ManutListaIp (Read-Reg "$p\Tcpip6\$i" 'NameServer') }
    }
    return $r
}

# Texto igual ao V do ajuste quando todas as placas estão nele; senão, o estado completo de cada placa em JSON.
function Read-ManutDns($o) {
    $e = Get-ManutDnsPlacas
    if (-not $e.Count) { throw 'Nenhuma placa de rede encontrada.' }
    $u = @($e.Values | ForEach-Object { "v4=$($_.v4);v6=$($_.v6)" } | Select-Object -Unique)
    if ($u.Count -eq 1 -and $u[0] -eq $o.V) { return $o.V }
    return (ConvertTo-Json -InputObject ([pscustomobject]$e) -Depth 4 -Compress)
}

function Write-ManutDns($valor) {
    if (-not $valor) { throw 'Estado de DNS vazio.' }
    $erros = @(); $achei = 0; $quero = @{}; $placas = @(Get-ManutPlacas)
    if ($valor.StartsWith('{')) { foreach ($x in (ConvertFrom-Json $valor).PSObject.Properties) { $quero[$x.Name] = $x.Value } }
    else {
        if ($valor -notmatch '^v4=([^;]*);v6=(.*)$') { throw 'Estado de DNS inválido.' }
        foreach ($a in $placas) { $quero[[string]$a.InterfaceGuid] = @{ v4 = $Matches[1]; v6 = $Matches[2] } }
    }
    foreach ($a in $placas) {
        $q = $quero[[string]$a.InterfaceGuid]; if (-not $q) { continue }
        $achei++
        try { Set-ManutDnsPlaca $a @(("$($q.v4),$($q.v6)") -split ',' | Where-Object { $_ }) } catch { $erros += "$($a.Name): $($_.Exception.Message)" }
    }
    if ($erros.Count) { throw ($erros -join '; ') }
    if ($achei -lt $quero.Count) { throw 'Uma placa de rede que estava ligada antes não foi encontrada agora.' }
}

function New-ManutAjusteDns([string]$id, [string]$nome, [string]$texto, [string]$v4, [string]$v6) {
    return @{ Id = "mn-dns-$id"; Icone = 'E774'; Curto = "DNS $nome"; Pagina = 'utilitarios'; Grupo = 'DNS'; Selo = 'gosto'; Rec = $false; Risco = 'seguro'; FechaCs2 = $true; Nome = "DNS $nome"; Texto = "$texto $script:ManutDnsAviso"
        Ops = @(@{ T = 'Func'; P = 'dns'; N = 'placas'; V = "v4=$(ConvertTo-ManutListaIp $v4);v6=$(ConvertTo-ManutListaIp $v6)"; Ler = { param($o) Read-ManutDns $o }; Gravar = { param($o, $valor) [void]$o; Write-ManutDns $valor } }) }
}

function Get-ManutArquivoDns { return Join-Path $script:Motor.Dados 'dns-personalizado.json' }

# Valida e guarda. Depois é ligar o ajuste mn-dns-custom como qualquer outro.
function Set-ManutDnsPersonalizado([string[]]$Servidores) {
    $v4 = @(); $v6 = @()
    foreach ($s in @($Servidores | Where-Object { $_ -and $_.Trim() })) {
        $ip = $null
        if ($s.Trim() -notmatch '^(\d{1,3}(\.\d{1,3}){3}|[0-9A-Fa-f:]*:[0-9A-Fa-f:.]*)$' -or -not [Net.IPAddress]::TryParse($s.Trim(), [ref]$ip)) { throw "'$s' não é um endereço válido." }
        if ([Net.IPAddress]::IsLoopback($ip) -or $ip.Equals([Net.IPAddress]::Any) -or $ip.Equals([Net.IPAddress]::IPv6Any)) { throw "'$s' não serve como DNS." }
        if ($ip.AddressFamily -eq 'InterNetwork') { $v4 += $ip.ToString() } else { $v6 += $ip.ToString() }
    }
    if (-not $v4.Count) { throw 'Informe pelo menos um endereço IPv4.' }
    [void](Get-ManutPasta '.')
    Save-ManutJson (Get-ManutArquivoDns) @{ v4 = ($v4 -join ','); v6 = ($v6 -join ',') }
    Update-ManutDnsPersonalizado
}

# O arquivo vale para todos os processos do app: cada um relê antes de usar o ajuste.
function Update-ManutDnsPersonalizado {
    $d = Read-ManutJson (Get-ManutArquivoDns); if (-not $d) { return $false }
    $a = $script:ModuloManutencao.Ajustes | Where-Object { $_.Id -eq 'mn-dns-custom' } | Select-Object -First 1
    $a.Ops[0].V = "v4=$($d.v4);v6=$($d.v6)"
    return $true
}

function New-ManutConsultaDns([string]$dominio, [int]$id) {
    $b = New-Object 'Collections.Generic.List[byte]'
    $b.AddRange([byte[]]@(($id -shr 8), ($id -band 255), 1, 0, 0, 1, 0, 0, 0, 0, 0, 0))
    foreach ($p in $dominio.Split('.')) { $x = [Text.Encoding]::ASCII.GetBytes($p); $b.Add([byte]$x.Length); $b.AddRange($x) }
    $b.AddRange([byte[]]@(0, 0, 1, 0, 1))
    return , $b.ToArray()
}

# Tempo de uma consulta em ms, ou $null se não respondeu.
function Measure-ManutDnsConsulta([string]$servidor, [string]$dominio, [int]$limite = 1500, [int]$porta = 53) {
    $u = New-Object Net.Sockets.UdpClient
    try {
        $id = Get-Random -Minimum 1 -Maximum 65535; $q = New-ManutConsultaDns $dominio $id
        $u.Client.ReceiveTimeout = $limite; $u.Connect($servidor, $porta)
        $t = [Diagnostics.Stopwatch]::StartNew(); [void]$u.Send($q, $q.Length)
        $de = New-Object Net.IPEndPoint ([Net.IPAddress]::Any), 0
        $r = $u.Receive([ref]$de); $t.Stop()
        if ($r.Length -lt 12 -or (($r[0] * 256) + $r[1]) -ne $id -or ($r[3] -band 15) -ne 0) { return $null }
        return $t.Elapsed.TotalMilliseconds
    }
    catch { return $null }
    finally { $u.Close() }
}

function Get-ManutMediana([double[]]$v) {
    $s = @($v | Sort-Object); $n = $s.Count; if (-not $n) { return $null }
    if ($n % 2) { return $s[($n - 1) / 2] }
    return ($s[$n / 2 - 1] + $s[$n / 2]) / 2
}

function Test-ManutDnsLatencia([int]$Repeticoes = 2) {
    $sites = 'steampowered.com', 'faceit.com', 'google.com', 'discord.com'
    $r = foreach ($k in $script:ManutDns.Keys) {
        $ip = $script:ManutDns[$k].V4.Split(',')[0]
        $m = @(for ($i = 0; $i -lt $Repeticoes; $i++) { foreach ($s in $sites) { Measure-ManutDnsConsulta $ip $s } }) | Where-Object { $null -ne $_ }
        $total = $Repeticoes * $sites.Count; $med = Get-ManutMediana @($m)
        [pscustomobject]@{ Id = $k; Nome = $script:ManutDns[$k].Nome; Servidor = $ip; Ms = $(if ($null -ne $med) { [math]::Round($med, 1) } else { $null }); Falhas = $total - @($m).Count }
    }
    return @($r | Sort-Object @{ Expression = { $null -eq $_.Ms } }, Falhas, Ms)
}

# ---------- Curas ----------
function Get-ManutTcp { return @(Get-NetTCPSetting -ErrorAction Stop | Where-Object { $_.SettingName -ne 'Automatic' } | ForEach-Object { [pscustomobject]@{ Nome = "$($_.SettingName)"; Provedor = "$($_.CongestionProvider)" } }) }
function Set-ManutTcp([string]$modelo, [string]$provedor) { [void](Invoke-ManutFerramenta 'netsh.exe' @('int', 'tcp', 'set', 'supplemental', "template=$modelo", "congestionprovider=$provedor")) }

function Read-ManutBbr {
    $t = @(Get-ManutTcp); if (-not $t.Count) { throw 'Não consegui ler os modelos de TCP.' }
    $b = @($t | Where-Object { $_.Provedor -like 'BBR*' }); if (-not $b.Count) { return 'sem-bbr' }
    return (ConvertTo-Json -InputObject @($b) -Compress)
}
function Write-ManutBbr([string]$valor) {
    if ($valor -eq 'sem-bbr') { foreach ($m in Get-ManutTcp) { if ($m.Provedor -like 'BBR*') { Set-ManutTcp $m.Nome 'cubic' } }; return }
    foreach ($m in @(ConvertFrom-Json $valor | ForEach-Object { $_ })) {
        if ($m.Nome -notmatch '^\w+$' -or $m.Provedor -notmatch '^\w+$') { throw 'Backup de TCP inválido.' }
        Set-ManutTcp $m.Nome $m.Provedor.ToLowerInvariant()
    }
}

# Valores que pacotes de "tweaks" gravam como 1 no driver da AMD, conferidos em dois pacotes públicos.
$script:ManutAmdNomes = @('LTRSnoopL1Latency', 'LTRSnoopL0Latency', 'LTRNoSnoopL1Latency', 'LTRMaxNoSnoopLatency', 'KMD_RpmComputeLatency', 'DalUrgentLatencyNs',
    'memClockSwitchLatency', 'PP_RTPMComputeF1Latency', 'PP_DGBMMMaxTransitionLatencyUvd', 'PP_DGBPMMaxTransitionLatencyGfx', 'DalNBLatencyForUnderFlow',
    'BGM_LTRSnoopL1Latency', 'BGM_LTRSnoopL0Latency', 'BGM_LTRNoSnoopL1Latency', 'BGM_LTRNoSnoopL0Latency', 'BGM_LTRMaxSnoopLatencyValue', 'BGM_LTRMaxNoSnoopLatencyValue')
$script:ManutClasseVideo = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}'

function Find-ManutAmd {
    $c = Get-ManutRegChave $script:ManutClasseVideo; if (-not $c) { return }
    foreach ($s in @($c.Subchaves | Where-Object { $_ -match '^\d{4}$' })) {
        $p = "$script:ManutClasseVideo\$s"
        if ("$(Read-Reg $p 'ProviderName') $(Read-Reg $p 'DriverDesc')" -notmatch 'Advanced Micro Devices|AMD|Radeon') { continue }
        foreach ($n in $script:ManutAmdNomes) { if ((Read-Reg $p $n) -eq '1') { [pscustomobject]@{ p = $p; n = $n } } }
    }
}
function Read-ManutAmd { $l = @(Find-ManutAmd); if (-not $l.Count) { return 'limpo' }; return (ConvertTo-Json -InputObject $l -Compress) }
function Write-ManutAmd([string]$valor) {
    if ($valor -eq 'limpo') { foreach ($i in @(Find-ManutAmd)) { Remove-ManutRegValor $i.p $i.n }; return }
    foreach ($i in @(ConvertFrom-Json $valor | ForEach-Object { $_ })) {
        if (-not $i.p.StartsWith("$script:ManutClasseVideo\") -or $script:ManutAmdNomes -notcontains $i.n) { throw 'Backup de AMD inválido.' }
        Set-ManutRegValor $i.p $i.n 'DWord' 1
    }
}

# ---------- Drivers ----------
function Get-ManutCim([string]$classe) { return @(Get-CimInstance -ClassName $classe -ErrorAction Stop) }

function Get-ManutDrivers {
    return @(Get-ManutCim 'Win32_PnPSignedDriver' | Where-Object { $_.DeviceName -and $_.InfName } | ForEach-Object {
        [pscustomobject]@{ Dispositivo = $_.DeviceName; Classe = "$($_.DeviceClass)"; Fabricante = "$($_.DriverProviderName)"; Versao = "$($_.DriverVersion)"; Data = $_.DriverDate
            Inf = "$($_.InfName)"; IdDispositivo = "$($_.DeviceID)"; Assinado = [bool]$_.IsSigned; Terceiros = ("$($_.InfName)" -match '^oem\d+\.inf$') }
    } | Sort-Object Classe, Dispositivo)
}

function Search-ManutWu([string]$criterio) {
    $s = New-Object -ComObject Microsoft.Update.Session
    $r = $s.CreateUpdateSearcher().Search($criterio)
    return @(for ($i = 0; $i -lt $r.Updates.Count; $i++) { $r.Updates.Item($i) })
}

# Busca na internet; leva de segundos a minutos.
function Find-ManutDriverNovo {
    return @(foreach ($u in Search-ManutWu "IsInstalled=0 and Type='Driver'") {
        [pscustomobject]@{ Id = "$($u.Identity.UpdateID)"; Revisao = [int]$u.Identity.RevisionNumber; Titulo = "$($u.Title)"; Classe = "$($u.DriverClass)"; Fabricante = "$($u.DriverProvider)"; Data = $u.DriverVerDate
            HardwareId = "$($u.DriverHardwareID)"; Bytes = [long]$u.MaxDownloadSize; Ignorado = [bool]$u.IsHidden; PedeLicenca = -not [bool]$u.EulaAccepted; Licenca = "$($u.EulaText)" }
    })
}

function Find-ManutWuPorId([string]$id, [int]$revisao) {
    if ($id -notmatch '^[0-9A-Fa-f-]{36}$') { throw 'Atualização inválida.' }
    $u = @(Search-ManutWu "UpdateID='$id' and RevisionNumber=$revisao" | Where-Object { "$($_.Identity.UpdateID)" -eq $id })
    if (-not $u.Count) { throw 'Esta atualização não está mais disponível. Busque de novo.' }
    return $u[0]
}

function Set-ManutDriverIgnorado([string]$Id, [int]$Revisao, [bool]$Ignorar) {
    Assert-ManutAdmin
    $u = Find-ManutWuPorId $Id $Revisao; $u.IsHidden = $Ignorar
    if ([bool]$u.IsHidden -ne $Ignorar) { throw 'O Windows Update não aceitou a mudança.' }
    if ($Ignorar) { return 'Driver ignorado. O Windows Update não vai mais oferecê-lo.' }
    return 'O driver volta a aparecer nas buscas.'
}

# ----- Driver direto da NVIDIA: só consulta. Baixar e instalar é com a pessoa, na página oficial. -----
$script:ManutNvListas = 'https://www.nvidia.com/Download/API/lookupValueSearch.aspx?TypeID=3'
$script:ManutNvBusca = 'https://gfwsl.geforce.com/services_toolkit/services/com/nvidia/services/AjaxDriverService.php?func=DriverManualLookup&psid={0}&pfid={1}&osID={2}&languageCode=1033&isWHQL=1&dch=1&upCRD=0&numberOfResults=1'
$script:ManutNvPagina = 'https://www.nvidia.com/Download/index.aspx'
function Get-ManutTextoWeb([string]$url) {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $ProgressPreference = 'SilentlyContinue'
    $c = (Invoke-WebRequest -Uri $url -UseBasicParsing -TimeoutSec 20 -ErrorAction Stop).Content
    if ($c -is [byte[]]) { return [Text.Encoding]::UTF8.GetString($c) }; return [string]$c
}
# Estado: novo | emdia | desconhecido | nao-se-aplica
function Get-ManutNvidia {
    $pc = Get-PcEmCache; $placa = "$($pc.Gpu)".Trim(); $inst = "$($pc.Driver)".Trim()
    $sai = { param($estado, $texto, $nova, $pagina) if (-not $pagina) { $pagina = $script:ManutNvPagina }; [pscustomobject]@{ Estado = $estado; Placa = $placa; Instalada = $inst; Nova = $nova; Data = $null; Texto = $texto; Pagina = $pagina } }
    if ($placa -notmatch '^NVIDIA ') { return & $sai 'nao-se-aplica' 'A placa de vídeo deste PC não é NVIDIA.' }
    if ($inst -notmatch '^\d{3}\.\d{2}$') { return & $sai 'desconhecido' 'Não consegui ler a versão instalada.' }
    try {
        $x = New-Object Xml.XmlDocument; $x.XmlResolver = $null; $x.LoadXml((Get-ManutTextoWeb $script:ManutNvListas).TrimStart([char]0xFEFF).Trim())
        $a = @($x.SelectNodes('/LookupValueSearch/LookupValues/LookupValue') | Where-Object { $_.SelectSingleNode('Name').InnerText.Trim() -in $placa, $placa.Substring(7) })
        # Placas antigas têm o mesmo nome no desktop e no notebook, com drivers em listas diferentes: não dá para escolher por ela.
        if ($a.Count -ne 1) { return & $sai 'desconhecido' $(if ($a.Count) { 'O site da NVIDIA tem mais de uma placa com este nome.' } else { 'Não achei esta placa na lista da NVIDIA.' }) }
        $ps = $a[0].GetAttribute('ParentID'); $pf = $a[0].SelectSingleNode('Value').InnerText.Trim()
        if ($ps -notmatch '^\d+$' -or $pf -notmatch '^\d+$') { throw 'lista em formato inesperado' }
        $r = Get-ManutTextoWeb ($script:ManutNvBusca -f $ps, $pf, $(if ([int]$pc.Build -ge 22000) { 135 } else { 57 })) | ConvertFrom-Json
        $d = @($r.IDS)[0].downloadInfo; $v = "$($d.Version)"
        if ("$($r.Success)" -ne '1' -or $v -notmatch '^\d{3}\.\d{2}$') { throw 'resposta em formato inesperado' }
    }
    catch { return & $sai 'desconhecido' "Não deu para conferir no site da NVIDIA: $($_.Exception.Message)" }
    $pag = "$($d.DetailsURL)"; $u = $null
    if (-not ([uri]::TryCreate($pag, 'Absolute', [ref]$u) -and $u.Scheme -eq 'https' -and $u.Host -match '(^|\.)nvidia\.com$')) { $pag = '' }   # só abre endereço da própria NVIDIA
    $o = if ([version]$v -gt [version]$inst) { & $sai 'novo' "Há a versão $v. Você usa a $inst." $v $pag } else { & $sai 'emdia' "Você usa a $inst, e a mais nova no site é a $v." $v $pag }
    if (-not (Test-Win11 $pc)) { $o.Texto += ' No Windows 10, desde outubro de 2026 a NVIDIA só lança correções de segurança.' }
    $dt = [datetime]::MinValue; if ([datetime]::TryParse("$($d.ReleaseDateTime)", [Globalization.CultureInfo]::InvariantCulture, 'None', [ref]$dt)) { $o.Data = $dt }
    return $o
}
# Pelo Explorer, para o navegador abrir como usuário comum e não como administrador.
function Open-ManutNvidia([string]$Pagina) {
    $u = $null; if (-not ([uri]::TryCreate($Pagina, 'Absolute', [ref]$u) -and $u.Scheme -eq 'https' -and $u.Host -match '(^|\.)nvidia\.com$')) { $u = [uri]$script:ManutNvPagina }
    Open-ManutJanela (Join-Path $env:windir 'explorer.exe') "`"$($u.AbsoluteUri)`""
    return 'Página da NVIDIA aberta no navegador.'
}

function Get-ManutDispositivosDoDriver([string]$hardwareId, $drivers) {
    $ids = @(Get-ManutCim 'Win32_PnPEntity' | Where-Object { @($_.HardwareID) -contains $hardwareId -or @($_.CompatibleID) -contains $hardwareId } | ForEach-Object { "$($_.DeviceID)" })
    return @($drivers | Where-Object { $ids -contains $_.IdDispositivo })
}

function Install-ManutWu($u) {
    $c = New-Object -ComObject Microsoft.Update.UpdateColl; [void]$c.Add($u); $s = New-Object -ComObject Microsoft.Update.Session
    if (-not $u.IsDownloaded) {
        $d = $s.CreateUpdateDownloader(); $d.Updates = $c; $r = $d.Download()
        if ($r.ResultCode -ne 2) { throw "O download falhou (resultado $($r.ResultCode))." }
    }
    $i = $s.CreateUpdateInstaller(); $i.Updates = $c; $r = $i.Install(); $x = $r.GetUpdateResult(0)
    return [pscustomobject]@{ Codigo = [int]$x.ResultCode; Erro = [int]$x.HResult; Reiniciar = [bool]$r.RebootRequired }
}

function Get-ManutHistoricoDrivers { return @(Get-ChildItem -LiteralPath (Get-ManutPasta 'drivers') -Directory | ForEach-Object { Read-ManutJson (Join-Path $_.FullName 'registro.json') } | Where-Object { $_ } | Sort-Object Id -Descending) }

# Exporta o driver atual antes. Sem cópia do driver atual, não instala.
function Install-ManutDriver([string]$Id, [int]$Revisao, [switch]$AceitarLicenca) {
    Assert-ManutAdmin; Assert-ManutSemJogo
    $u = Find-ManutWuPorId $Id $Revisao
    if (-not $u.EulaAccepted) { if (-not $AceitarLicenca) { throw 'Este driver tem uma licença. Leia e aceite antes de instalar.' }; $u.AcceptEula() }
    $antes = @(Get-ManutDispositivosDoDriver "$($u.DriverHardwareID)" (Get-ManutDrivers))
    if (-not $antes.Count) { throw 'Não achei o dispositivo deste driver, então não consigo guardar o atual para voltar depois. Nada foi instalado.' }
    $reg = "$(Get-ManutCarimbo)"; $pasta = Get-ManutPasta "drivers\$reg"
    foreach ($inf in @($antes | Where-Object { $_.Terceiros } | ForEach-Object { $_.Inf } | Select-Object -Unique)) {
        $dest = Join-Path $pasta ([IO.Path]::GetFileNameWithoutExtension($inf)); [void][IO.Directory]::CreateDirectory($dest)
        [void](Invoke-ManutFerramenta 'pnputil.exe' @('/export-driver', $inf, $dest))
        if (-not @(Get-ChildItem -LiteralPath $dest -Recurse -Filter '*.inf').Count) { throw "A cópia do driver $inf saiu vazia. Nada foi instalado." }
    }
    $r = [pscustomobject]@{ Id = $reg; Titulo = "$($u.Title)"; Data = (Get-Date).ToString('s'); Antes = @($antes | Select-Object IdDispositivo, Dispositivo, Inf, Versao, Terceiros); Depois = @(); Desfeito = $false }
    Save-ManutJson (Join-Path $pasta 'registro.json') $r
    $ponto = ''; try { [void](New-ManutPontoRestauracao "Grabe Boost: antes de $($u.Title)") } catch { $ponto = " Sem ponto de restauração: $($_.Exception.Message)" }
    $x = Install-ManutWu $u
    if ($x.Codigo -ne 2) { throw "O Windows não instalou o driver (resultado $($x.Codigo), erro 0x$($x.Erro.ToString('X8')))." }
    $ids = @($antes | ForEach-Object { $_.IdDispositivo })
    $r.Depois = @(Get-ManutDrivers | Where-Object { $ids -contains $_.IdDispositivo } | Select-Object IdDispositivo, Dispositivo, Inf, Versao, Terceiros)
    Save-ManutJson (Join-Path $pasta 'registro.json') $r
    $t = "Driver instalado: $($r.Titulo)."; if ($x.Reiniciar) { $t += ' Reinicie para concluir.' }
    return $t + $ponto
}

function Restore-ManutDriver([string]$Id) {
    Assert-ManutAdmin; Assert-ManutSemJogo
    $r = @(Get-ManutHistoricoDrivers | Where-Object { $_.Id -eq $Id }) | Select-Object -First 1
    if (-not $r) { throw 'Não achei esta instalação no histórico.' }
    if ($r.Desfeito) { throw 'Esta instalação já foi desfeita.' }
    $pasta = Join-Path (Get-ManutPasta 'drivers') $r.Id; $agora = @(Get-ManutDrivers); $trocas = @()
    foreach ($a in @($r.Antes)) {
        $d = $agora | Where-Object { $_.IdDispositivo -eq $a.IdDispositivo } | Select-Object -First 1
        if (-not $d) { throw "$($a.Dispositivo) não está conectado agora." }
        if ($d.Inf -eq $a.Inf -and $d.Versao -eq $a.Versao) { continue }
        $trocas += [pscustomobject]@{ Antes = $a; Novo = $d }
    }
    if (-not $trocas.Count) { throw 'O driver em uso já é o anterior.' }
    $ids = @($r.Antes | ForEach-Object { $_.IdDispositivo })
    $novos = @($trocas | Where-Object { $_.Novo.Terceiros } | ForEach-Object { $_.Novo.Inf } | Select-Object -Unique)
    # Tudo é conferido antes de remover: não pode sobrar um dispositivo sem driver.
    foreach ($n in $novos) { $x = @($agora | Where-Object { $_.Inf -eq $n -and $ids -notcontains $_.IdDispositivo }); if ($x.Count) { throw "O driver novo também é usado por $($x[0].Dispositivo). Use a restauração do sistema." } }
    $copias = @{}
    foreach ($inf in @($trocas | Where-Object { $_.Antes.Terceiros } | ForEach-Object { $_.Antes.Inf } | Select-Object -Unique)) {
        $copias[$inf] = @(Get-ChildItem -LiteralPath (Join-Path $pasta ([IO.Path]::GetFileNameWithoutExtension($inf))) -Recurse -Filter '*.inf' -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName })
        if (-not $copias[$inf].Count) { throw "A cópia do driver anterior ($inf) sumiu. Nada foi mudado." }
    }
    $reiniciar = $false
    foreach ($n in $novos) { if ((Invoke-ManutFerramenta 'pnputil.exe' @('/delete-driver', $n, '/uninstall') @(0, 3010)).Codigo -eq 3010) { $reiniciar = $true } }
    foreach ($inf in $copias.Keys) { foreach ($f in $copias[$inf]) { if ((Invoke-ManutFerramenta 'pnputil.exe' @('/add-driver', $f, '/install') @(0, 259, 3010)).Codigo -eq 3010) { $reiniciar = $true } } }
    [void](Invoke-ManutFerramenta 'pnputil.exe' @('/scan-devices'))
    if (-not $reiniciar) {
        $agora = @(Get-ManutDrivers)
        foreach ($t in $trocas) {
            $d = $agora | Where-Object { $_.IdDispositivo -eq $t.Antes.IdDispositivo } | Select-Object -First 1
            if (-not $d -or $d.Versao -ne $t.Antes.Versao) { throw "$($t.Antes.Dispositivo) não voltou para a versão $($t.Antes.Versao). Reinicie e confira; a cópia está em $pasta." }
        }
    }
    $r.Desfeito = $true; Save-ManutJson (Join-Path $pasta 'registro.json') $r
    if ($reiniciar) { return 'Driver anterior recolocado. Reinicie para concluir e confira a versão na lista.' }
    return 'Driver anterior de volta.'
}

# ---------- Serviços, tarefas e pasta Inicializar ----------
# Anti-cheat, jogo, áudio, vídeo, rede e segurança ficam fora da lista.
$script:ManutServicosFora = '^(faceit|vgc$|vgk|beservice|easyanticheat|eaanticheat|punkbuster|steam client|nvdisplay|nvcontainer|amd|atiesrx|intel|igfx|audiosrv|audioendpoint|rtk|realtek|nahimic|windefend|sense|wdnissvc|mpssvc|securityhealth|wsc|bfe|rpc|dcom|dhcp|dnscache|nlasvc|netprofm|wlansvc|wuauserv|bits|trustedinstaller|cryptsvc|eventlog|winmgmt|vss|swprv|gamesdk|bthserv|bluetooth|killer|avast|avg|bitdefender|vsserv|ekrn|kaspersky|avp|mbam|mcafee|norton)'

function ConvertFrom-ManutInicioServico($inicio, $atrasado) {
    switch ("$inicio") { '2' { if ("$atrasado" -eq '1') { return 'AutomaticDelayedStart' }; return 'Automatic' } '3' { return 'Manual' } '4' { return 'Disabled' } }
    return $null
}

function Read-ManutServico([string]$n) {
    $p = "HKLM:\SYSTEM\CurrentControlSet\Services\$n"
    return ConvertFrom-ManutInicioServico (Read-Reg $p 'Start') (Read-Reg $p 'DelayedAutostart')
}

function Write-ManutServico([string]$n, [string]$valor) {
    $m = @{ Automatic = 'auto'; AutomaticDelayedStart = 'delayed-auto'; Manual = 'demand'; Disabled = 'disabled' }[$valor]
    if (-not $m) { throw "Início de serviço desconhecido: $valor" }
    [void](Invoke-ManutFerramenta 'sc.exe' @('config', $n, 'start=', $m))
}

function New-ManutAjusteServico([string]$n, [string]$titulo) {
    return @{ Id = "mn-servico:$n"; Icone = 'E912'; Curto = $titulo; Pagina = 'apps'; Grupo = 'Serviços'; Selo = 'pequeno'; Rec = $false; Risco = 'atencao'; Nome = "Não iniciar $titulo com o Windows"
        Texto = 'O serviço passa para manual: o programa ainda pode ligá-lo quando precisar. Vale no próximo início.'
        Ops = @(@{ T = 'Func'; P = 'servico'; N = $n; V = 'Manual'; Ler = { param($o) Read-ManutServico $o.N }; Gravar = { param($o, $valor) Write-ManutServico $o.N $valor } }) }
}

function Get-ManutFabricante([string]$exe) { try { return [Diagnostics.FileVersionInfo]::GetVersionInfo($exe).CompanyName } catch { return $null } }

# Só serviços de terceiros que ligam sozinhos.
function Get-ManutServicos {
    return @(foreach ($s in Get-ManutCim 'Win32_Service') {
        if ($s.StartMode -ne 'Auto' -or $s.Name -match $script:ManutServicosFora -or $s.DisplayName -match $script:ManutServicosFora -or $s.Name -match '\|') { continue }
        if ("$($s.PathName)" -match '(?i)\\windows\\(system32|syswow64|servicing)\\') { continue }
        $fab = Get-ManutFabricante (Split-ManutComando "$($s.PathName)").Exe
        if ($fab -match 'Microsoft') { continue }
        [pscustomobject]@{ Tipo = 'servico'; Nome = $s.DisplayName; Fabricante = $fab; Rodando = ($s.State -eq 'Running'); Ativo = $true; Ajuste = New-ManutAjusteServico $s.Name $s.DisplayName }
    })
}

function Get-ManutTarefaBruta([string]$caminho) {
    $i = $caminho.LastIndexOf('\'); return Get-ScheduledTask -TaskPath $caminho.Substring(0, $i + 1) -TaskName $caminho.Substring($i + 1) -ErrorAction SilentlyContinue
}
function Set-ManutTarefaBruta([string]$caminho, [bool]$ligada) {
    $t = Get-ManutTarefaBruta $caminho; if (-not $t) { throw 'A tarefa não existe mais.' }
    if ($ligada) { [void]($t | Enable-ScheduledTask -ErrorAction Stop) } else { [void]($t | Disable-ScheduledTask -ErrorAction Stop) }
}
function Read-ManutTarefa([string]$c) { $t = Get-ManutTarefaBruta $c; if (-not $t) { return $null }; if ("$($t.State)" -eq 'Disabled') { return 'Disabled' }; return 'Enabled' }

function New-ManutAjusteTarefa([string]$caminho) {
    $n = $caminho.Substring($caminho.LastIndexOf('\') + 1)
    return @{ Id = "mn-tarefa:$caminho"; Icone = 'E823'; Curto = $n; Pagina = 'apps'; Grupo = 'Tarefas agendadas'; Selo = 'pequeno'; Rec = $false; Risco = 'atencao'; Nome = "Desligar a tarefa $n"
        Texto = 'Muitas são atualizadores: com ela desligada, atualize o programa por conta própria.'
        Ops = @(@{ T = 'Func'; P = 'tarefa'; N = $caminho; V = 'Disabled'; Ler = { param($o) Read-ManutTarefa $o.N }; Gravar = { param($o, $valor) Set-ManutTarefaBruta $o.N ($valor -eq 'Enabled') } }) }
}

function Get-ManutTarefasBrutas { return @(Get-ScheduledTask -ErrorAction Stop) }
function Get-ManutTarefas {
    return @(foreach ($t in Get-ManutTarefasBrutas) {
        $c = "$($t.TaskPath)$($t.TaskName)"
        if ($t.TaskPath -like '\Microsoft\*' -or "$($t.State)" -eq 'Disabled' -or $c -match '\|' -or $t.TaskName -match $script:ManutServicosFora -or $c -match '(?i)meuboost|grabe ?boost') { continue }
        [pscustomobject]@{ Tipo = 'tarefa'; Nome = $t.TaskName; Fabricante = "$($t.Author)"; Rodando = ("$($t.State)" -eq 'Running'); Ativo = $true; Ajuste = New-ManutAjusteTarefa $c }
    })
}

function New-ManutAjustePasta([string]$raiz, [string]$n) {
    $b = New-Object byte[] 12; $b[0] = 3; [BitConverter]::GetBytes((Get-Date).ToFileTime()).CopyTo($b, 4)
    return @{ Id = "mn-pasta:$($raiz):$n"; Icone = 'E8B7'; Curto = $n; Pagina = 'apps'; Grupo = 'Pasta Inicializar'; Selo = 'pequeno'; Rec = $false; Risco = 'seguro'; Nome = "Não iniciar $([IO.Path]::GetFileNameWithoutExtension($n)) com o Windows"
        Texto = 'Atalho da pasta Inicializar. Fica no lugar, só deixa de abrir sozinho.'
        Ops = @(@{ T = 'Func'; P = 'pasta-inicializar'; N = "$($raiz):$n"; V = 'desligado'; Marca = [Convert]::ToBase64String($b); Ler = { param($o) Read-ManutPastaInicio $o }; Gravar = { param($o, $valor) Write-ManutPastaInicio $o $valor } }) }
}
function Split-ManutPastaInicio($o) { return @{ P = "$($o.N.Substring(0, 4)):\$script:ManutCv\Explorer\StartupApproved\StartupFolder"; N = $o.N.Substring(5) } }
# Primeiro byte ímpar = desligado, o mesmo formato do Gerenciador de Tarefas. Ligado, o valor inteiro vai para o backup.
function Read-ManutPastaInicio($o) {
    $c = Split-ManutPastaInicio $o; $v = Read-Reg $c.P $c.N
    if (-not $v) { return $null }
    if ([Convert]::FromBase64String($v)[0] -band 1) { return 'desligado' }
    return $v
}
function Write-ManutPastaInicio($o, $valor) {
    $c = Split-ManutPastaInicio $o
    if ($null -eq $valor) { Remove-RegBruto $c.P $c.N; return }
    if ($valor -eq 'desligado') { $valor = $o.Marca }
    Write-Reg $c.P $c.N 'Binary' $valor
}

function Get-ManutPastaInicializar {
    $l = @(@{ R = 'HKCU'; P = "$($script:Motor.Perfil)\AppData\Roaming\Microsoft\Windows\Start Menu\Programs\Startup" }, @{ R = 'HKLM'; P = "$env:ProgramData\Microsoft\Windows\Start Menu\Programs\StartUp" })
    return @(foreach ($x in $l) {
        foreach ($f in @(Get-ChildItem -LiteralPath $x.P -File -Force -ErrorAction SilentlyContinue | Where-Object { $_.Name -ne 'desktop.ini' })) {
            $a = New-ManutAjustePasta $x.R $f.Name; $c = Split-ManutPastaInicio $a.Ops[0]; $v = Read-Reg $c.P $c.N
            [pscustomobject]@{ Tipo = 'pasta'; Nome = $f.BaseName; Fabricante = ''; Rodando = $false; Ativo = -not ($v -and ([Convert]::FromBase64String($v)[0] -band 1)); Ajuste = $a }
        }
    })
}

# Recria o ajuste a partir do id guardado no backup, para desfazer depois de reabrir o app.
function Find-ManutAjuste([string]$id) {
    if ($id -like 'mn-servico:*') { $n = $id.Substring(11); return New-ManutAjusteServico $n $n }
    if ($id -like 'mn-tarefa:*') { return New-ManutAjusteTarefa $id.Substring(10) }
    if ($id -match '^mn-pasta:(HKCU|HKLM):(.+)$') { return New-ManutAjustePasta $Matches[1] $Matches[2] }
    return $script:ModuloManutencao.Ajustes | Where-Object { $_.Id -eq $id } | Select-Object -First 1
}

# ---------- Programas: lista, desinstalar e sobras ----------
function Get-ManutProgramas {
    $l = foreach ($raiz in $script:ManutUninstall) {
        $k = Get-ManutRegChave $raiz; if (-not $k) { continue }
        foreach ($s in $k.Subchaves) {
            $u = Get-ManutRegChave "$raiz\$s"; if (-not $u) { continue }
            $n = [string](Get-ManutValor $u 'DisplayName'); $cmd = [string](Get-ManutValor $u 'UninstallString')
            if (-not $n -or -not $cmd -or (Get-ManutValor $u 'SystemComponent') -eq 1 -or (Get-ManutValor $u 'ParentKeyName') -or (Get-ManutValor $u 'NoRemove') -eq 1) { continue }
            $pasta = ([string](Get-ManutValor $u 'InstallLocation')).Trim('"', ' '); if ($pasta -notmatch '^[A-Za-z]:\\[^:*?"<>|]*$') { $pasta = '' }
            [pscustomobject]@{ Nome = $n; Versao = [string](Get-ManutValor $u 'DisplayVersion'); Fabricante = [string](Get-ManutValor $u 'Publisher'); Bytes = 1KB * [long](Get-ManutValor $u 'EstimatedSize')
                Pasta = $pasta; Comando = $cmd; Chave = "$raiz\$s"; Msi = ((Get-ManutValor $u 'WindowsInstaller') -eq 1 -and $s -match '^\{[0-9A-Fa-f-]{36}\}$'); Codigo = $s }
        }
    }
    return @($l | Sort-Object Nome, Versao)
}

# Abre o desinstalador do próprio programa. A pessoa confirma nele.
function Start-ManutDesinstalar($Programa) {
    Assert-ManutAdmin
    $p = @(Get-ManutProgramas | Where-Object { $_.Chave -eq $Programa.Chave }) | Select-Object -First 1
    if (-not $p) { throw 'Este programa não está mais instalado.' }
    if ($p.Msi) { Open-ManutJanela (Get-ManutSistema 'msiexec.exe') "/x $($p.Codigo)"; return 'Siga a janela do Windows Installer. Quando terminar, procure as sobras.' }
    if ($p.Comando -match '^steam://uninstall/\d+$') { Open-ManutJanela $p.Comando; return 'A Steam vai pedir a confirmação.' }
    $c = Split-ManutComando $p.Comando
    if ($c.Exe -match '(?i)^msiexec(\.exe)?$') { $c.Exe = Get-ManutSistema 'msiexec.exe' }
    elseif ((Get-ManutEstadoArquivo $c.Exe) -eq 'faltando') { throw 'O desinstalador deste programa não existe mais. Use a limpeza de registro, item "Desinstaladores órfãos".' }
    Open-ManutJanela ([Environment]::ExpandEnvironmentVariables($c.Exe)) $c.Args
    return 'Siga o desinstalador do programa. Quando terminar, procure as sobras.'
}

$script:ManutNomesFora = @('microsoft', 'windows', 'common files', 'steam', 'steamapps', 'nvidia', 'nvidia corporation', 'amd', 'intel', 'google', 'mozilla', 'adobe', 'packages', 'programs', 'temp', 'meuboost', 'grabeboost', 'grabe boost', 'epic games', 'riot games', 'ea games', 'ubisoft', 'games', 'java', 'python', 'default', 'users', 'system', 'drivers', 'classes', 'policies', 'wow6432node')

function Get-ManutNomeLimpo([string]$n) { return (($n -replace '\s*\((x64|x86|64-bit|32-bit|User|Machine)[^)]*\)', '' -replace '\s+v?\d+(\.\d+)+.*$', '').Trim()) }

function Get-ManutTamanhoPasta([string]$p) { $s = 0L; foreach ($a in Get-ManutArquivos -Raiz $p -Dias 0) { $s += $a.Length }; return $s }

# Só nome idêntico, só em pastas de programa, e só depois de o programa sair da lista. $Programa é o objeto lido antes de desinstalar.
function Get-ManutSobras($Programa) {
    $todos = @(Get-ManutProgramas)
    if (@($todos | Where-Object { $_.Chave -eq $Programa.Chave }).Count) { throw 'O programa ainda está instalado. Termine o desinstalador primeiro.' }
    $m = $script:Motor; $nome = Get-ManutNomeLimpo $Programa.Nome; $itens = @(); $cand = @()
    $bases = @($env:ProgramFiles, ${env:ProgramFiles(x86)}, $env:ProgramData, $m.Local, "$($m.Local)\Programs", "$($m.Perfil)\AppData\Roaming", "$($m.Perfil)\AppData\LocalLow") | Where-Object { $_ }
    $valido = $nome.Length -ge 4 -and $script:ManutNomesFora -notcontains $nome.ToLowerInvariant() -and $nome.IndexOfAny([IO.Path]::GetInvalidFileNameChars()) -lt 0 -and $nome -notmatch '[\\/*?]|^\.+$'
    if ($valido) { $cand += @($bases | ForEach-Object { Join-Path $_ $nome }) }
    # A pasta de instalação só conta se estiver logo abaixo de uma pasta de programas conhecida.
    if ($Programa.Pasta -and [IO.Path]::IsPathRooted($Programa.Pasta) -and (Test-ManutRaizSegura $Programa.Pasta)) {
        $loc = ConvertTo-ManutCaminho $Programa.Pasta
        if (@($bases | Where-Object { (Test-ManutDentro $loc $_) }).Count -and $script:ManutNomesFora -notcontains [IO.Path]::GetFileName($loc).ToLowerInvariant()) { $cand += $loc }
    }
    foreach ($c in @($cand | Select-Object -Unique)) {
        if (-not [IO.Directory]::Exists($c) -or -not (Test-ManutRaizSegura $c) -or (Test-ManutLink (New-Object IO.DirectoryInfo $c))) { continue }
        # Outro programa ainda mora aqui dentro.
        if (@($todos | Where-Object { $_.Pasta -and [IO.Path]::IsPathRooted($_.Pasta) -and (Test-ManutDentro $_.Pasta $c) }).Count) { continue }
        $itens += [pscustomobject]@{ Tipo = 'pasta'; Caminho = $c; Bytes = Get-ManutTamanhoPasta $c; Reg = '' }
    }
    if ($valido) {
        foreach ($r in 'HKCU:\Software', 'HKLM:\SOFTWARE', 'HKLM:\SOFTWARE\WOW6432Node') {
            if (Get-ManutRegChave "$r\$nome") { $i = [pscustomobject]@{ Acao = 'chave'; Caminho = "$r\$nome"; Nome = '' }; $itens += [pscustomobject]@{ Tipo = 'registro'; Caminho = "$r\$nome"; Bytes = 0L; Reg = Get-ManutRegTexto $i } }
        }
    }
    return [pscustomobject]@{ Tipo = 'sobras'; Programa = $Programa; Itens = $itens; Texto = "$($itens.Count) sobras. Confira a lista: configurações e jogos salvos podem estar nestas pastas." }
}

# O nome antigo do app continua valendo no disco que já tem quarentena, para dar para devolver o que está lá.
function Get-ManutRaizQuarentena([string]$caminho) {
    $r = [IO.Path]::GetPathRoot([IO.Path]::GetFullPath($caminho)); $antiga = Join-Path $r 'MeuBoost-Quarentena'
    if (Test-Path -LiteralPath $antiga) { return $antiga }
    return Join-Path $r 'GrabeBoost-Quarentena'
}

# Nada é apagado: as pastas vão para a quarentena no mesmo disco e o registro vai para um .reg.
function Move-ManutSobras($Previa, [string[]]$Caminhos) {
    if (-not $Previa -or $Previa.Tipo -ne 'sobras') { throw 'Veja a prévia antes de remover sobras.' }
    Assert-ManutAdmin
    $agora = Get-ManutSobras $Previa.Programa   # refaz a busca: só vale o que ainda passa nas regras
    $quero = @($agora.Itens | Where-Object { $Caminhos -contains $_.Caminho -and @($Previa.Itens | ForEach-Object { $_.Caminho }) -contains $_.Caminho })
    if (-not $quero.Count) { throw 'Nenhuma sobra selecionada ainda existe.' }
    $id = Get-ManutCarimbo; $movidos = @(); $falhas = @(); $reg = $null; $n = 0
    $arq = Join-Path (Get-ManutPasta 'quarentena') "$id.json"
    $regs = @($quero | Where-Object { $_.Tipo -eq 'registro' })
    if ($regs.Count) { $reg = Save-ManutRegBackup @($regs | ForEach-Object { $_.Reg }) 'sobras' }
    $m = [pscustomobject]@{ Id = $id; Programa = $Previa.Programa.Nome; Data = (Get-Date).ToString('s'); Itens = @(); Reg = $reg }
    foreach ($i in @($quero | Where-Object { $_.Tipo -eq 'pasta' })) {
        $dest = Join-Path (Join-Path (Get-ManutRaizQuarentena $i.Caminho) $id) "$n"; $n++
        $x = [pscustomobject]@{ De = $i.Caminho; Para = $dest }
        $m.Itens = @($movidos + $x); Save-ManutJson $arq $m   # anota antes de mover
        try { [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest)); [IO.Directory]::Move($i.Caminho, $dest); $movidos += $x }
        catch { $falhas += "$($i.Caminho): $($_.Exception.Message)" }
    }
    $m.Itens = @($movidos); Save-ManutJson $arq $m
    foreach ($r in $regs) { try { Remove-ManutRegArvore $r.Caminho } catch { $falhas += "$($r.Caminho): $($_.Exception.Message)" } }
    if ($falhas.Count -eq $quero.Count) { throw "Não consegui mover: $($falhas -join '; ')" }
    $t = "$($quero.Count - $falhas.Count) sobras na quarentena. Dá para devolver ou apagar de vez depois."
    if ($falhas.Count) { $t += " Ficaram: $($falhas -join '; ')" }
    return $t
}

function Get-ManutQuarentena { return @(Get-ChildItem -LiteralPath (Get-ManutPasta 'quarentena') -Filter '*.json' | ForEach-Object { Read-ManutJson $_.FullName } | Sort-Object Id -Descending) }

function Get-ManutQuarentenaItem([string]$id) {
    if ($id -notmatch '^\d{8}-\d{6}-[0-9a-f]{4}$') { throw 'Item de quarentena inválido.' }
    $m = Read-ManutJson (Join-Path (Get-ManutPasta 'quarentena') "$id.json"); if (-not $m) { throw 'Este item não está mais na quarentena.' }
    foreach ($i in @($m.Itens)) { if (-not (Test-ManutDentro $i.Para (Join-Path (Get-ManutRaizQuarentena $i.De) $id))) { throw 'O registro da quarentena foi alterado.' } }
    return $m
}

function Restore-ManutQuarentena([string]$Id) {
    Assert-ManutAdmin; $m = Get-ManutQuarentenaItem $Id
    foreach ($i in @($m.Itens)) { if ([IO.Directory]::Exists($i.Para) -and [IO.Directory]::Exists($i.De)) { throw "Já existe uma pasta em $($i.De). Renomeie-a antes de devolver." } }
    foreach ($i in @($m.Itens)) {
        if (-not [IO.Directory]::Exists($i.Para)) { if ([IO.Directory]::Exists($i.De)) { continue }; throw "A cópia de $($i.De) sumiu da quarentena." }
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($i.De)); [IO.Directory]::Move($i.Para, $i.De)
    }
    if ($m.Reg) { [void](Restore-ManutRegBackup $m.Reg) }
    [IO.File]::Delete((Join-Path (Get-ManutPasta 'quarentena') "$Id.json"))
    return "Sobras de $($m.Programa) devolvidas ao lugar."
}

# Apaga de vez um item. O .reg fica.
function Remove-ManutQuarentena([string]$Id) {
    Assert-ManutAdmin; $m = Get-ManutQuarentenaItem $Id; $presos = 0
    foreach ($i in @($m.Itens)) {
        if (-not [IO.Directory]::Exists($i.Para)) { continue }
        # Links saem como links; o destino deles não é tocado.
        $fila = New-Object 'Collections.Generic.Stack[IO.DirectoryInfo]'; $fila.Push((New-Object IO.DirectoryInfo $i.Para)); $dirs = @()
        while ($fila.Count) {
            $d = $fila.Pop(); $dirs += $d
            foreach ($x in $d.GetFileSystemInfos()) {
                if ($x -is [IO.DirectoryInfo] -and -not (Test-ManutLink $x)) { $fila.Push($x); continue }
                try { if ($x -is [IO.FileInfo] -and -not (Test-ManutLink $x) -and $x.IsReadOnly) { $x.IsReadOnly = $false }; $x.Delete() } catch { $presos++ }
            }
        }
        [array]::Reverse($dirs); foreach ($d in $dirs) { try { $d.Delete() } catch { $presos++ } }
    }
    if ($presos) { throw "$presos itens estavam em uso. Tente de novo depois de reiniciar." }
    [IO.File]::Delete((Join-Path (Get-ManutPasta 'quarentena') "$Id.json"))
    return "Sobras de $($m.Programa) apagadas de vez."
}

# ---------- Instalador ----------
# Ids do winget. Install-ManutApp confere cada um no winget antes de instalar.
$script:ManutLoja = @(
    @{ Nome = 'Steam'; Id = 'Valve.Steam' }, @{ Nome = 'Discord'; Id = 'Discord.Discord' }, @{ Nome = 'OBS Studio'; Id = 'OBSProject.OBSStudio' }
    @{ Nome = 'Google Chrome'; Id = 'Google.Chrome' }, @{ Nome = 'Mozilla Firefox'; Id = 'Mozilla.Firefox' }, @{ Nome = 'Brave'; Id = 'Brave.Brave' }
    @{ Nome = 'Spotify'; Id = 'Spotify.Spotify' }, @{ Nome = 'VLC'; Id = 'VideoLAN.VLC' }, @{ Nome = '7-Zip'; Id = '7zip.7zip' }
    @{ Nome = 'Notepad++'; Id = 'Notepad++.Notepad++' }, @{ Nome = 'HWiNFO'; Id = 'REALiX.HWiNFO' }, @{ Nome = 'CPU-Z'; Id = 'CPUID.CPU-Z' }
    @{ Nome = 'GPU-Z'; Id = 'TechPowerUp.GPU-Z' }, @{ Nome = 'MSI Afterburner'; Id = 'Guru3D.Afterburner' }, @{ Nome = 'Chocolatey'; Id = 'Chocolatey.Chocolatey' }
)

function Get-ManutComando([string]$n) { $c = Get-Command $n -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1; if ($c) { return $c.Source }; return $null }

function Find-ManutApp([string]$Busca) {
    if (-not $Busca.Trim() -or $Busca.Trim().StartsWith('-')) { throw 'Digite o nome do programa.' }
    $w = Get-ManutComando 'winget.exe'; if (-not $w) { throw 'O winget não está neste Windows. Instale "Instalador de Aplicativo" pela Microsoft Store.' }
    return (Invoke-ManutPrograma -Arquivo $w -Argumentos @('search', '--query', $Busca.Trim(), '--source', 'winget', '--accept-source-agreements', '--disable-interactivity') -LimiteSeg 120 -Codificacao ([Text.Encoding]::UTF8)).Saida
}

function Install-ManutApp([string]$Id, [ValidateSet('winget', 'choco')][string]$Fonte = 'winget', [switch]$AceitarTermos) {
    Assert-ManutAdmin; Assert-ManutSemJogo
    if ($Id -notmatch '^[A-Za-z0-9][A-Za-z0-9.+_-]*$') { throw 'Id de programa inválido.' }
    if (-not $AceitarTermos) { throw 'Instalar por aqui aceita a licença do programa. Confirme antes.' }
    $e = Get-ManutComando "$Fonte.exe"
    if ($Fonte -eq 'choco') {
        if (-not $e) { throw 'O Chocolatey não está instalado. Instale-o pela lista de programas e abra o Grabe Boost de novo.' }
        $r = Invoke-ManutPrograma -Arquivo $e -Argumentos @('install', $Id, '-y', '--no-progress') -LimiteSeg 1800
        if ($r.Codigo -notin 0, 1641, 3010) { throw "O Chocolatey não instalou $Id (código $($r.Codigo)). $(Get-ManutFimTexto $r.Saida)" }
        return "$Id instalado."
    }
    if (-not $e) { throw 'O winget não está neste Windows. Instale "Instalador de Aplicativo" pela Microsoft Store.' }
    $u = [Text.Encoding]::UTF8; $base = @('--id', $Id, '--exact', '--source', 'winget', '--accept-source-agreements', '--disable-interactivity')
    if ((Invoke-ManutPrograma -Arquivo $e -Argumentos (@('show') + $base) -LimiteSeg 120 -Codificacao $u).Codigo -ne 0) { throw "O winget não encontrou $Id. Se outros programas também falham, o winget pode ser antigo: atualize o Instalador de Aplicativo pela Microsoft Store." }
    $r = Invoke-ManutPrograma -Arquivo $e -Argumentos (@('install') + $base + @('--silent', '--accept-package-agreements')) -LimiteSeg 1800 -Codificacao $u
    if ($r.Codigo -eq -1978335189) { return "$Id já está instalado e atualizado." }   # 0x8A15002B
    if ($r.Codigo -ne 0) { throw "O winget não instalou $Id (código 0x$($r.Codigo.ToString('X8'))). $(Get-ManutFimTexto $r.Saida)" }
    return "$Id instalado."
}

function Get-ManutVcRuntime {
    return @(foreach ($a in 'x64', 'x86') {
        $v = $null
        foreach ($p in "HKLM:\SOFTWARE\Microsoft\VisualStudio\14.0\VC\Runtimes\$a", "HKLM:\SOFTWARE\WOW6432Node\Microsoft\VisualStudio\14.0\VC\Runtimes\$a") { if (-not $v -and (Read-Reg $p 'Installed') -eq '1') { $v = Read-Reg $p 'Version' } }
        [pscustomobject]@{ Arquitetura = $a; Instalado = [bool]$v; Versao = $v }
    })
}

function Install-ManutVcRuntime {
    Assert-ManutAdmin; Assert-ManutSemJogo; $reinicia = $false
    foreach ($a in 'x64', 'x86') {
        $f = Join-Path (Get-ManutPasta 'cache') "vc_redist.$a.exe"
        Save-ManutDownload "https://aka.ms/vc14/vc_redist.$a.exe" $f
        $s = Get-ManutAssinatura $f
        if (-not $s.Valida -or $s.Assinante -notmatch '(^|,\s*)O=Microsoft Corporation(,|$)') { [IO.File]::Delete($f); throw 'O instalador baixado não tem a assinatura da Microsoft. Nada foi instalado.' }
        $r = Invoke-ManutPrograma -Arquivo $f -Argumentos @('/install', '/quiet', '/norestart') -LimiteSeg 900
        if ($r.Codigo -notin 0, 1638, 3010) { throw "O instalador $a falhou (código $($r.Codigo))." }   # 1638 = já há versão mais nova
        if ($r.Codigo -eq 3010) { $reinicia = $true }
    }
    if ($reinicia) { return 'Visual C++ atualizado. Reinicie para concluir.' }
    return 'Visual C++ x64 e x86 em dia.'
}

# ---------- Utilitários ----------
function Restart-ManutServicos([string[]]$nomes) {
    foreach ($n in $nomes) {
        $s = Get-ManutServico $n; if (-not $s) { throw "O serviço $n não existe neste Windows." }
        if ("$($s.Status)" -eq 'Running') { Stop-ManutServico $n }
    }
    $x = @($nomes); [array]::Reverse($x); foreach ($n in $x) { Start-ManutServico $n }
}

function Restart-ManutVideo {
    if (-not ('MBManut.Teclas' -as [type])) {
        Add-Type -TypeDefinition 'using System; using System.Runtime.InteropServices; namespace MBManut { public static class Teclas { [DllImport("user32.dll")] static extern void keybd_event(byte k, byte s, uint f, UIntPtr e); public static void Video() { byte[] t = { 0x5B, 0x11, 0x10, 0x42 }; foreach (byte k in t) keybd_event(k, 0, 0, UIntPtr.Zero); for (int i = t.Length - 1; i >= 0; i--) keybd_event(t[i], 0, 2, UIntPtr.Zero); } } }'
    }
    [MBManut.Teclas]::Video()
}

function Get-ManutBluetooth { return @(Get-PnpDevice -Class Bluetooth -PresentOnly -ErrorAction SilentlyContinue | Where-Object { $_.InstanceId -match '^(USB|PCI)\\' } | ForEach-Object { $_.InstanceId }) }

function Repair-ManutBluetooth {
    $r = @(Get-ManutBluetooth); if (-not $r.Count) { throw 'Não achei um adaptador Bluetooth ligado neste PC.' }
    Restart-ManutServicos @('bthserv'); $reinicia = $false
    foreach ($i in $r) { if ((Invoke-ManutFerramenta 'pnputil.exe' @('/restart-device', $i) @(0, 3010) 60).Codigo -eq 3010) { $reinicia = $true } }
    if ($reinicia) { return 'Bluetooth reiniciado, mas o Windows pede para reiniciar o PC.' }
    return 'Bluetooth reiniciado. Os aparelhos reconectam em alguns segundos.'
}

# Guarda a configuração de rede atual antes. O reset apaga IP fixo e afins.
function Reset-ManutRede {
    $r = Invoke-ManutFerramenta 'netsh.exe' @('-c', 'interface', 'dump')
    if ($r.Saida.Length -lt 40) { throw 'Não consegui guardar a configuração de rede atual. Nada foi mudado.' }
    $f = Join-Path (Get-ManutPasta 'rede') "$(Get-ManutCarimbo).txt"
    [IO.File]::WriteAllText($f, $r.Saida, (New-Object Text.UTF8Encoding $false))
    [void](Invoke-ManutFerramenta 'netsh.exe' @('winsock', 'reset'))
    $ip = Invoke-ManutPrograma -Arquivo (Get-ManutSistema 'netsh.exe') -Argumentos @('int', 'ip', 'reset')
    $t = 'Rede redefinida. Reinicie o PC para valer.'
    if ($ip.Codigo -ne 0) { $t = "Winsock redefinido, mas o reset de IP terminou com aviso (código $($ip.Codigo)): uma chave protegida costuma causar isso. Reinicie o PC e teste." }
    return "$t A configuração anterior ficou em $f."
}

function Invoke-ManutSfc {
    $r = Invoke-ManutPrograma -Arquivo (Get-ManutSistema 'sfc.exe') -Argumentos @('/scannow') -LimiteSeg 3600 -Codificacao ([Text.Encoding]::Unicode)
    if ($r.Codigo -ne 0) { throw "O verificador terminou com código $($r.Codigo). $(Get-ManutFimTexto $r.Saida 3)" }
    return "Verificação concluída. $(Get-ManutFimTexto $r.Saida 3)"
}

function Invoke-ManutChkdsk {
    $r = Invoke-ManutPrograma -Arquivo (Get-ManutSistema 'chkdsk.exe') -Argumentos @($env:SystemDrive, '/scan') -LimiteSeg 3600
    if ($r.Codigo -eq 0) { return "Nenhum erro no disco $env:SystemDrive." }
    throw "O chkdsk encontrou algo ou não terminou (código $($r.Codigo)). Faça backup dos arquivos importantes. $(Get-ManutFimTexto $r.Saida 3)"
}

# Os 16 da lista original e onde cada um mora. fastStartup já existe no catálogo como ajuste.
$script:ManutUtilitarios = [ordered]@{
    diskCleaner = 'mn-cleanmgr'; storageSense = 'mn-sensor'; systemInfo = 'mn-info'; fastStartup = 'inicializacaorapida'; graphicsDriver = 'mn-video'; windowsSearch = 'mn-busca'
    powerPlan = 'mn-energia'; flushDns = 'mn-flushdns'; releaseIp = 'mn-soltarip'; renewIp = 'mn-renovarip'; fixBluetooth = 'mn-bluetooth'; sfc = 'mn-sfc'; dism = 'mn-dism'
    checkDisk = 'mn-chkdsk'; restartAudio = 'mn-audio'; networkReset = 'mn-redereset'
}

# ---------- Análise de saúde ----------
# Avaliar é separado de ler. O que não foi lido vira "desconhecido", nunca "ok".
function New-ManutSaude([string]$id, [string]$nome, [string]$estado, [string]$resumo, [string]$dica) { return [pscustomobject]@{ Id = $id; Nome = $nome; Estado = $estado; Resumo = $resumo; Dica = $dica } }

function Test-ManutSaudeDisco($d) {
    if (-not $d -or -not @($d).Count) { return New-ManutSaude 'disco' 'Discos' 'desconhecido' 'O Windows não informou a saúde dos discos.' '' }
    foreach ($x in @($d)) {
        $e = 'ok'; $r = @(); $dica = ''
        if ($null -ne $x.Desgaste) { $r += "desgaste $($x.Desgaste)%"; if ($x.Desgaste -ge 90) { $e = 'atencao'; $dica = 'O SSD está perto do fim da vida prevista. Planeje a troca.' } }
        if ($x.Temperatura) { $r += "$($x.Temperatura) °C"; if ($x.Temperatura -ge 70) { $e = 'atencao'; $dica = 'Disco quente. Confira a ventilação.' } }
        if ($x.ErrosLeitura) { $e = 'atencao'; $r += "$($x.ErrosLeitura) erros de leitura sem correção"; $dica = 'Faça backup e acompanhe.' }
        if ($x.Saude -ne 'Healthy') { $e = 'problema'; $dica = 'Faça backup agora: o disco avisa que pode falhar.'; if (-not $x.Saude -or $x.Saude -eq 'Unknown') { $e = 'desconhecido'; $dica = '' } }
        $s = @{ Healthy = 'saudável'; Warning = 'em alerta'; Unhealthy = 'com falha' }["$($x.Saude)"]; if (-not $s) { $s = 'saúde não informada' }
        New-ManutSaude "disco:$($x.Nome)" "Disco $($x.Nome)" $e ((@($s) + $r) -join ', ') $dica
    }
}
function Test-ManutSaudeEspaco($d) {
    foreach ($x in @($d)) {
        $p = [int](100 * $x.Livre / $x.Total); $e = 'ok'; $dica = ''
        if ($p -lt 15) { $e = 'atencao'; $dica = 'SSD muito cheio fica mais lento. Veja a Limpeza.' }; if ($p -lt 5) { $e = 'problema' }
        New-ManutSaude "espaco:$($x.Nome)" "Espaço em $($x.Nome)" $e "$(Format-ManutTamanho $x.Livre) livres ($p%)" $dica
    }
}
function Test-ManutSaudeQuedas($q) {
    $n = @($q).Count; if (-not $n) { return New-ManutSaude 'kernel41' 'Desligamentos inesperados' 'ok' 'Nenhum nos últimos 30 dias.' '' }
    $tela = @($q | Where-Object { $_.Codigo -ne 0 }); $e = 'atencao'; if ($n -ge 3 -or $tela.Count) { $e = 'problema' }
    $cod = @($tela | ForEach-Object { '0x{0:X}' -f [long]$_.Codigo } | Select-Object -Unique) -join ', '
    $r = "$n nos últimos 30 dias. Último em $(([datetime]@($q)[0].Data).ToString('dd/MM HH:mm'))."
    if ($tela.Count) { return New-ManutSaude 'kernel41' 'Desligamentos inesperados' $e "$r Com tela azul: $cod." 'Pesquise o código da tela azul e confira drivers e memória. Desfaça overclock para testar.' }
    return New-ManutSaude 'kernel41' 'Desligamentos inesperados' $e "$r Sem código de tela azul." 'Costuma ser queda de energia, botão segurado, fonte ou superaquecimento.'
}
function Test-ManutSaudeWhea([int]$n) {
    if (-not $n) { return New-ManutSaude 'whea' 'Erros de hardware' 'ok' 'Nenhum nos últimos 30 dias.' '' }
    return New-ManutSaude 'whea' 'Erros de hardware' $(if ($n -ge 5) { 'problema' } else { 'atencao' }) "$n registros WHEA em 30 dias." 'Comum com memória ou CPU instável. Teste sem XMP e sem overclock.'
}
function Test-ManutSaudeDefender($d) {
    if ($d.TempoReal) {
        if ($d.IdadeAssinatura -gt 7) { return New-ManutSaude 'defender' 'Antivírus' 'atencao' "Defender ligado, mas com definições de $($d.IdadeAssinatura) dias atrás." 'Rode o Windows Update.' }
        return New-ManutSaude 'defender' 'Antivírus' 'ok' 'Defender ligado e atualizado.' ''
    }
    if ($d.Outro) { return New-ManutSaude 'defender' 'Antivírus' 'ok' "Quem protege é $($d.Outro)." '' }
    return New-ManutSaude 'defender' 'Antivírus' 'problema' 'A proteção em tempo real está desligada.' 'Ligue em Segurança do Windows.'
}
function Test-ManutSaudeMemoria($m) {
    if ($m.Automatico) { return New-ManutSaude 'pagefile' 'Memória virtual' 'ok' "Gerenciada pelo Windows. Pico de uso: $($m.PicoMB) MB." '' }
    if (-not $m.TamanhoMB) { return New-ManutSaude 'pagefile' 'Memória virtual' 'atencao' 'Está desligada.' 'Sem ela, jogos podem fechar por falta de memória mesmo com RAM livre. Deixe no automático.' }
    if ($m.PicoMB -ge 0.9 * $m.TamanhoMB) { return New-ManutSaude 'pagefile' 'Memória virtual' 'atencao' "Tamanho fixo de $($m.TamanhoMB) MB, quase cheio no pico." 'Deixe no automático.' }
    return New-ManutSaude 'pagefile' 'Memória virtual' 'ok' "Tamanho fixo de $($m.TamanhoMB) MB. Pico de uso: $($m.PicoMB) MB." ''
}
function Test-ManutSaudeUpdate($u) {
    if ($u.Reinicio) { return New-ManutSaude 'updates' 'Windows Update' 'atencao' 'Há uma atualização esperando reinício.' 'Reinicie antes de jogar.' }
    if (-not $u.Ultima) { return New-ManutSaude 'updates' 'Windows Update' 'desconhecido' 'Não achei a data da última atualização.' '' }
    $d = [int]((Get-Date) - [datetime]$u.Ultima).TotalDays
    if ($d -gt 60) { return New-ManutSaude 'updates' 'Windows Update' 'atencao' "Última atualização há $d dias." 'Procure atualizações.' }
    return New-ManutSaude 'updates' 'Windows Update' 'ok' "Última atualização há $d dias." ''
}

function Read-ManutDiscos {
    return @(Get-PhysicalDisk -ErrorAction Stop | ForEach-Object {
        $c = $_ | Get-StorageReliabilityCounter -ErrorAction SilentlyContinue
        # Desgaste 0 com temperatura 0 é "o disco não informa", não "novo".
        [pscustomobject]@{ Nome = $_.FriendlyName; Saude = "$($_.HealthStatus)"; Desgaste = $(if ($c -and ($c.Wear -or $c.Temperature)) { $c.Wear } else { $null }); Temperatura = $c.Temperature; ErrosLeitura = $c.ReadErrorsUncorrected }
    })
}
function Read-ManutEventos([string]$fonte, [int[]]$ids) {
    $f = @{ LogName = 'System'; ProviderName = $fonte; StartTime = (Get-Date).AddDays(-30) }; if ($ids) { $f.Id = $ids }
    try { return @(Get-WinEvent -FilterHashtable $f -ErrorAction Stop) }
    catch { if ($_.FullyQualifiedErrorId -like 'NoMatchingEventsFound*') { return @() }; throw }
}
function Read-ManutQuedas { return @(Read-ManutEventos 'Microsoft-Windows-Kernel-Power' @(41) | ForEach-Object { [pscustomobject]@{ Data = $_.TimeCreated; Codigo = [long]$_.Properties[0].Value } }) }
function Read-ManutWhea { return @(Read-ManutEventos 'Microsoft-Windows-WHEA-Logger' $null | Where-Object { $_.Level -in 1, 2, 3 }).Count }
function Read-ManutDefender {
    $outro = @(Get-CimInstance -Namespace root\SecurityCenter2 -ClassName AntiVirusProduct -ErrorAction SilentlyContinue | Where-Object { $_.displayName -notmatch 'Defender' -and (([int]$_.productState -shr 12) -band 15) -eq 1 } | ForEach-Object { $_.displayName }) | Select-Object -First 1
    $d = Get-MpComputerStatus -ErrorAction SilentlyContinue
    if (-not $d -and -not $outro) { throw 'sem resposta do Defender' }
    return [pscustomobject]@{ TempoReal = [bool]$d.RealTimeProtectionEnabled; IdadeAssinatura = [int]$d.AntivirusSignatureAge; Outro = $outro }
}
function Read-ManutPagefile {
    $u = @(Get-ManutCim 'Win32_PageFileUsage'); $a = @(Get-ManutCim 'Win32_ComputerSystem')[0]
    return [pscustomobject]@{ Automatico = [bool]$a.AutomaticManagedPagefile; TamanhoMB = [int]($u | Measure-Object AllocatedBaseSize -Sum).Sum; PicoMB = [int]($u | Measure-Object PeakUsage -Sum).Sum }
}
function Read-ManutUpdates {
    $h = @(Get-HotFix -ErrorAction Stop | Where-Object { $_.InstalledOn } | Sort-Object InstalledOn -Descending)
    return [pscustomobject]@{ Reinicio = Test-ManutReinicioPendente; Ultima = $(if ($h.Count) { $h[0].InstalledOn } else { $null }) }
}
function Read-ManutEspaco { return @([IO.DriveInfo]::GetDrives() | Where-Object { $_.DriveType -eq 'Fixed' -and $_.IsReady -and $_.TotalSize } | ForEach-Object { [pscustomobject]@{ Nome = $_.Name.TrimEnd('\'); Livre = $_.AvailableFreeSpace; Total = $_.TotalSize } }) }

function Get-ManutSaude {
    $l = @(
        @{ Id = 'disco'; Nome = 'Discos'; F = { Test-ManutSaudeDisco (Read-ManutDiscos) } }
        @{ Id = 'espaco'; Nome = 'Espaço em disco'; F = { Test-ManutSaudeEspaco (Read-ManutEspaco) } }
        @{ Id = 'kernel41'; Nome = 'Desligamentos inesperados'; F = { Test-ManutSaudeQuedas @(Read-ManutQuedas) } }
        @{ Id = 'whea'; Nome = 'Erros de hardware'; F = { Test-ManutSaudeWhea (Read-ManutWhea) } }
        @{ Id = 'defender'; Nome = 'Antivírus'; F = { Test-ManutSaudeDefender (Read-ManutDefender) } }
        @{ Id = 'pagefile'; Nome = 'Memória virtual'; F = { Test-ManutSaudeMemoria (Read-ManutPagefile) } }
        @{ Id = 'updates'; Nome = 'Windows Update'; F = { Test-ManutSaudeUpdate (Read-ManutUpdates) } }
    )
    return @(foreach ($i in $l) { try { & $i.F } catch { New-ManutSaude $i.Id $i.Nome 'desconhecido' "Não consegui ler: $($_.Exception.Message)" '' } })
}

# ---------- Pontos de restauração ----------
$script:ManutChaveSr = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore'
function Get-ManutPontosBrutos { return @(Get-ComputerRestorePoint -ErrorAction Stop) }
function New-ManutPontoBruto([string]$d) { Checkpoint-Computer -Description $d -RestorePointType 'MODIFY_SETTINGS' -ErrorAction Stop -WarningAction Stop }

function Get-ManutPontos {
    return @(Get-ManutPontosBrutos | Where-Object { $_ } | ForEach-Object {
        $q = $null; try { $q = [Management.ManagementDateTimeConverter]::ToDateTime($_.CreationTime) } catch { $q = $_.CreationTime }
        [pscustomobject]@{ Numero = [int]$_.SequenceNumber; Nome = "$($_.Description)"; Data = $q }
    } | Sort-Object Numero -Descending)
}

# Verdadeiro só quando o registro diz que a proteção está desligada. Serve para a tela oferecer ligar.
function Test-ManutProtecaoDesligada { $v = Read-Reg $script:ManutChaveSr 'RPSessionInterval'; return ($null -eq $v -or $v -eq '0') }

function Enable-ManutProtecao {
    Assert-ManutAdmin
    Enable-ComputerRestore -Drive "$env:SystemDrive\" -ErrorAction Stop
    return "Proteção do sistema ligada em $env:SystemDrive."
}

function New-ManutPontoRestauracao([string]$Nome = 'Grabe Boost') {
    Assert-ManutAdmin
    if ($Nome.Length -gt 200) { $Nome = $Nome.Substring(0, 200) }
    $max = 0; foreach ($p in Get-ManutPontos) { if ($p.Numero -gt $max) { $max = $p.Numero } }
    # O Windows só aceita um ponto a cada 24 horas. O limite é suspenso e volta ao que era.
    $n = 'SystemRestorePointCreationFrequency'; $antes = Read-RegBruto $script:ManutChaveSr $n
    try { Write-RegBruto $script:ManutChaveSr $n 'DWord' 0; New-ManutPontoBruto $Nome }
    finally { if ($null -eq $antes) { Remove-RegBruto $script:ManutChaveSr $n } else { Write-RegBruto $script:ManutChaveSr $n $antes.Tipo $antes.Valor } }
    if (-not @(Get-ManutPontos | Where-Object { $_.Numero -gt $max }).Count) { throw 'O Windows não criou o ponto de restauração. Confira se a Proteção do Sistema está ligada.' }
    return 'Ponto de restauração criado.'
}

# ---------- Catálogo do módulo ----------
$script:ModuloManutencao = @{
    Ajustes = @(
        foreach ($k in $script:ManutDns.Keys) { $d = $script:ManutDns[$k]; New-ManutAjusteDns $k $d.Nome $d.Texto $d.V4 $d.V6 }
        New-ManutAjusteDns 'auto' 'automático' 'O roteador ou o provedor escolhe. É o padrão do Windows.' '' ''
        & { $a = New-ManutAjusteDns 'custom' 'personalizado' 'Os endereços que você informar.' '' ''; $a.Ops[0].V = 'não configurado'; $a.Requisitos = { Update-ManutDnsPersonalizado }; $a }
        @{ Id = 'mn-tcp-cubic'; Icone = 'E839'; Curto = 'TCP CUBIC'; Pagina = 'utilitarios'; Grupo = 'Rede'; Selo = 'funciona'; Rec = $true; Risco = 'seguro'; FechaCs2 = $true; Nome = 'Corrigir TCP BBR2'
            Texto = 'Alguns pacotes de ajustes ligam o BBR2, que tem relatos de falhas na Steam e em conexões locais no Windows 11. Isto volta ao CUBIC. Se já aparece ligado, seu PC não tem o problema.'
            Ops = @(@{ T = 'Func'; P = 'tcp'; N = 'congestionamento'; V = 'sem-bbr'; Ler = { Read-ManutBbr }; Gravar = { param($o, $valor) [void]$o; Write-ManutBbr $valor } }) }
        @{ Id = 'mn-amd-latencia'; Icone = 'E7F4'; Curto = 'Latência AMD'; Pagina = 'drivers'; Grupo = 'Correções'; Selo = 'testar'; Rec = $false; Risco = 'atencao'; Reinicio = $true; Nome = 'Remover ajustes de latência da placa AMD'
            Texto = 'Apaga 17 valores que pacotes de "tweaks" gravam no driver da AMD e que podem causar instabilidade. Só remove os que estão com o valor desses pacotes.'
            Requisitos = { param($pc) $pc.Gpu -match 'AMD|Radeon' }
            Ops = @(@{ T = 'Func'; P = 'amd'; N = 'latencia'; V = 'limpo'; Ler = { Read-ManutAmd }; Gravar = { param($o, $valor) [void]$o; Write-ManutAmd $valor } }) }
    )
    # Previa e PrecisaPrevia são extras desta frente: a tela mostra o que Previa devolve e entrega o mesmo objeto a Executar.
    Acoes = @(
        @{ Id = 'mn-limpar'; Nome = 'Limpar arquivos'; Icone = 'E74D'; Pagina = 'limpeza'; Grupo = 'Arquivos'; Irreversivel = $true; FechaCs2 = $true; PrecisaPrevia = $true
            Texto = 'Libera espaço em disco. Não aumenta o FPS. Mostra tudo antes de apagar.'
            Medir = { (Get-ManutPreviaLimpeza @(Get-ManutLimpeza | Where-Object { $_.Padrao } | ForEach-Object { $_.Id })).Texto }
            Previa = { param([string[]]$ids) Get-ManutPreviaLimpeza $ids }; Executar = { param($previa) (Clear-ManutLimpeza $previa).Texto } }
        @{ Id = 'mn-registro'; Nome = 'Limpar registro'; Icone = 'E74C'; Pagina = 'limpeza'; Grupo = 'Registro'; Irreversivel = $false; FechaCs2 = $false; PrecisaPrevia = $true; Texto = $script:ManutRegAviso
            Previa = { param([string[]]$ids) Get-ManutPreviaRegistro $ids }; Executar = { param($previa) (Clear-ManutRegistro $previa).Texto } }
        @{ Id = 'mn-ponto'; Nome = 'Criar ponto de restauração'; Icone = 'E777'; Pagina = 'backup'; Grupo = 'Pontos de restauração'; Irreversivel = $false; FechaCs2 = $true; Texto = 'Guarda registro, drivers e arquivos do Windows. Não guarda suas fotos e documentos.'; Executar = { New-ManutPontoRestauracao } }
        @{ Id = 'mn-restaurar'; Nome = 'Restaurar o sistema'; Icone = 'E7A7'; Pagina = 'backup'; Grupo = 'Pontos de restauração'; Irreversivel = $false; FechaCs2 = $true; Texto = 'Abre o assistente do Windows para escolher um ponto. O PC reinicia no fim, e programas instalados depois do ponto saem.'; Executar = { Open-ManutJanela (Get-ManutSistema 'rstrui.exe'); 'Escolha o ponto na janela do Windows.' } }
        @{ Id = 'mn-protecao'; Nome = 'Ligar a Proteção do Sistema'; Icone = 'E83D'; Pagina = 'backup'; Grupo = 'Pontos de restauração'; Irreversivel = $false; FechaCs2 = $false; Texto = 'Necessária para criar pontos de restauração. Usa uma parte do disco C:.'; Executar = { Enable-ManutProtecao } }
        @{ Id = 'mn-vcredist'; Nome = 'Atualizar Visual C++'; Icone = 'E896'; Pagina = 'apps'; Grupo = 'Componentes'; Irreversivel = $true; FechaCs2 = $true; Texto = 'Baixa da Microsoft os componentes que muitos jogos pedem, em 64 e 32 bits.'
            Medir = { @(Get-ManutVcRuntime | ForEach-Object { if ($_.Instalado) { "$($_.Arquitetura): $($_.Versao)" } else { "$($_.Arquitetura): não instalado" } }) -join '; ' }; Executar = { Install-ManutVcRuntime } }
        # Utilitários
        @{ Id = 'mn-cleanmgr'; Nome = 'Limpeza de Disco do Windows'; Icone = 'E74D'; Pagina = 'utilitarios'; Grupo = 'Atalhos do Windows'; Irreversivel = $false; FechaCs2 = $false; Texto = 'Abre a ferramenta clássica do Windows.'; Executar = { Open-ManutJanela (Get-ManutSistema 'cleanmgr.exe'); 'Aberta em outra janela.' } }
        @{ Id = 'mn-sensor'; Nome = 'Sensor de Armazenamento'; Icone = 'EDA2'; Pagina = 'utilitarios'; Grupo = 'Atalhos do Windows'; Irreversivel = $false; FechaCs2 = $false; Texto = 'Abre a tela em que o Windows limpa temporários sozinho.'; Executar = { Open-ManutJanela 'ms-settings:storagepolicies'; 'Aberto em Configurações.' } }
        @{ Id = 'mn-info'; Nome = 'Informações do sistema'; Icone = 'E946'; Pagina = 'utilitarios'; Grupo = 'Atalhos do Windows'; Irreversivel = $false; FechaCs2 = $false; Texto = 'Abre o relatório completo de hardware e drivers.'; Executar = { Open-ManutJanela (Get-ManutSistema 'msinfo32.exe'); 'Aberto em outra janela.' } }
        @{ Id = 'mn-energia'; Nome = 'Planos de energia'; Icone = 'E945'; Pagina = 'utilitarios'; Grupo = 'Atalhos do Windows'; Irreversivel = $false; FechaCs2 = $false; Texto = 'Abre a tela de planos do Windows.'; Executar = { Open-ManutJanela (Get-ManutSistema 'control.exe') 'powercfg.cpl'; 'Aberto em outra janela.' } }
        @{ Id = 'mn-video'; Nome = 'Reiniciar driver de vídeo'; Icone = 'E7F4'; Pagina = 'utilitarios'; Grupo = 'Consertos rápidos'; Irreversivel = $false; FechaCs2 = $true; Texto = 'O mesmo que Win+Ctrl+Shift+B. A tela pisca por um instante. Ajuda quando a imagem trava.'; Executar = { Assert-ManutSemJogo; Restart-ManutVideo; 'Pedido enviado. Se a tela piscou, o driver reiniciou.' } }
        @{ Id = 'mn-busca'; Nome = 'Reiniciar a Pesquisa do Windows'; Icone = 'E721'; Pagina = 'utilitarios'; Grupo = 'Consertos rápidos'; Irreversivel = $false; FechaCs2 = $false; Texto = 'Use quando a busca do menu Iniciar não responde. O índice é mantido.'; Executar = { Assert-ManutAdmin; Restart-ManutServicos @('WSearch'); 'Pesquisa reiniciada.' } }
        @{ Id = 'mn-flushdns'; Nome = 'Limpar cache de DNS'; Icone = 'E774'; Pagina = 'utilitarios'; Grupo = 'Rede'; Irreversivel = $false; FechaCs2 = $false; Texto = 'Resolve sites que não abrem depois de trocar o DNS.'; Executar = { [void](Invoke-ManutFerramenta 'ipconfig.exe' @('/flushdns')); 'Cache de DNS limpo.' } }
        @{ Id = 'mn-soltarip'; Nome = 'Soltar IP'; Icone = 'E839'; Pagina = 'utilitarios'; Grupo = 'Rede'; Irreversivel = $false; FechaCs2 = $true; Texto = 'A internet cai até você usar Renovar IP.'; Executar = { Assert-ManutSemJogo; [void](Invoke-ManutFerramenta 'ipconfig.exe' @('/release')); 'IP solto. Use Renovar IP para voltar à internet.' } }
        @{ Id = 'mn-renovarip'; Nome = 'Renovar IP'; Icone = 'E839'; Pagina = 'utilitarios'; Grupo = 'Rede'; Irreversivel = $false; FechaCs2 = $true; Texto = 'Pede um endereço novo ao roteador. A conexão oscila por alguns segundos.'; Executar = { Assert-ManutSemJogo; [void](Invoke-ManutFerramenta 'ipconfig.exe' @('/renew') @(0) 120); 'IP renovado.' } }
        @{ Id = 'mn-bluetooth'; Nome = 'Consertar Bluetooth'; Icone = 'E702'; Pagina = 'utilitarios'; Grupo = 'Consertos rápidos'; Irreversivel = $false; FechaCs2 = $true; Texto = 'Reinicia o serviço e o adaptador. Mouse, teclado e fone Bluetooth desconectam por alguns segundos.'; Executar = { Assert-ManutAdmin; Assert-ManutSemJogo; Repair-ManutBluetooth } }
        @{ Id = 'mn-audio'; Nome = 'Reiniciar áudio'; Icone = 'E767'; Pagina = 'utilitarios'; Grupo = 'Consertos rápidos'; Irreversivel = $false; FechaCs2 = $true; Texto = 'Use quando o som some. Programas abertos podem precisar ser reabertos.'; Executar = { Assert-ManutAdmin; Assert-ManutSemJogo; Restart-ManutServicos @('Audiosrv', 'AudioEndpointBuilder'); 'Áudio reiniciado.' } }
        @{ Id = 'mn-dism'; Nome = 'Reparar imagem do Windows (DISM)'; Icone = 'E90F'; Pagina = 'utilitarios'; Grupo = 'Reparo do Windows'; Irreversivel = $true; FechaCs2 = $true; Texto = 'Baixa peças corrompidas do Windows. Rode antes do verificador de arquivos. Leva de 5 a 30 minutos.'
            Executar = { Assert-ManutAdmin; Assert-ManutSemJogo; $r = Invoke-ManutFerramenta 'dism.exe' @('/Online', '/Cleanup-Image', '/RestoreHealth') @(0, 3010) 5400; if ($r.Codigo -eq 3010) { 'Imagem reparada. Reinicie o PC.' } else { 'Imagem do Windows em ordem. Agora rode o verificador de arquivos.' } } }
        @{ Id = 'mn-sfc'; Nome = 'Verificar arquivos do Windows (SFC)'; Icone = 'E9D5'; Pagina = 'utilitarios'; Grupo = 'Reparo do Windows'; Irreversivel = $true; FechaCs2 = $true; Texto = 'Confere e conserta arquivos do sistema. Leva de 5 a 20 minutos.'; Executar = { Assert-ManutAdmin; Assert-ManutSemJogo; Invoke-ManutSfc } }
        @{ Id = 'mn-chkdsk'; Nome = 'Verificar disco'; Icone = 'EDA2'; Pagina = 'utilitarios'; Grupo = 'Reparo do Windows'; Irreversivel = $false; FechaCs2 = $true; Texto = 'Procura erros no disco C: com o Windows ligado, sem reiniciar.'; Executar = { Assert-ManutAdmin; Assert-ManutSemJogo; Invoke-ManutChkdsk } }
        @{ Id = 'mn-redereset'; Nome = 'Redefinir rede'; Icone = 'E777'; Pagina = 'utilitarios'; Grupo = 'Rede'; Irreversivel = $true; FechaCs2 = $true; Texto = 'Último recurso para internet quebrada. Apaga IP fixo e ajustes de VPN, e pede para reiniciar. A configuração atual é guardada em arquivo.'; Executar = { Assert-ManutAdmin; Assert-ManutSemJogo; Reset-ManutRede } }
    )
}
