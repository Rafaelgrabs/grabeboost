# Abrir com o Windows, escondido e sem pedir permissão toda vez.
# A tarefa roda como administrador, então ela NUNCA aponta para a pasta de onde o app foi aberto: qualquer programa comum poderia trocar
# os arquivos dali e ganhar administrador no próximo login. Ela usa uma cópia em Arquivos de Programas, onde só administrador grava.
$script:ResPasta = Split-Path $PSScriptRoot
$script:ResTarefa = 'GrabeBoost'
$script:ResItens = 'GrabeBoost.ps1', 'GrabeBoost.exe', 'GrabeBoost.cmd', 'Desfazer tudo.cmd', 'nucleo', 'modulos', 'recursos'
$script:ResGravar = [int]0x000D0156   # criar, gravar, apagar, mudar atributos, permissões ou dono
$script:ResDonos = 'S-1-5-32-544', 'S-1-5-18', 'S-1-5-80-956008885-3418522649-1831038044-1853292631-2271478464'   # Administradores, Sistema, TrustedInstaller

# ----- Versão -----
# O número fica em nucleo\versao.txt e precisa subir a cada publicação: é ele que diz qual cópia é a mais nova. Sem o arquivo, é uma versão antiga.
function Read-ResVersao([string]$arquivo) {
    try { $v = $null; if ((Test-Path -LiteralPath $arquivo) -and [version]::TryParse([IO.File]::ReadAllText($arquivo).Trim(), [ref]$v)) { return $v } } catch { }
    return [version]'0.0'
}
function Get-ResVersao([string]$pasta) { return Read-ResVersao ([IO.Path]::Combine($pasta, 'nucleo', 'versao.txt')) }

# ----- Acesso ao sistema (trocado nos testes) -----
function Get-ResDestino { return Join-Path ([Environment]::GetFolderPath('ProgramFiles')) 'GrabeBoost' }
function Get-ResSistema { return [Environment]::SystemDirectory }
function Get-ResUsuario { return [Security.Principal.WindowsIdentity]::GetCurrent().User.Value }
function Get-ResTarefa { return Get-ScheduledTask -TaskName $script:ResTarefa -TaskPath '\' -ErrorAction SilentlyContinue }
function Set-ResTarefa([string]$programa, [string]$argumentos, [string]$sid) {
    $a = New-ScheduledTaskAction -Execute $programa -Argument $argumentos
    $g = New-ScheduledTaskTrigger -AtLogOn -User $sid; $g.Delay = 'PT10S'
    $p = New-ScheduledTaskPrincipal -UserId $sid -LogonType Interactive -RunLevel Highest
    # Prioridade 5 é a normal. O padrão das tarefas, 7, deixaria o app sempre no fim da fila.
    $c = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit ([timespan]::Zero) -MultipleInstances IgnoreNew -Priority 5
    Register-ScheduledTask -TaskName $script:ResTarefa -TaskPath '\' -Action $a -Trigger $g -Principal $p -Settings $c -Description 'Abre o Grabe Boost na bandeja ao entrar no Windows.' -Force -ErrorAction Stop | Out-Null
}
function Remove-ResTarefa { Unregister-ScheduledTask -TaskName $script:ResTarefa -TaskPath '\' -Confirm:$false -ErrorAction Stop }
# Devolve quem, além de administradores e do sistema, consegue gravar no caminho.
function Get-ResIntrusos([string]$caminho) {
    $s = [Security.Principal.SecurityIdentifier]; $acl = Get-Acl -LiteralPath $caminho -ErrorAction Stop
    $dono = $acl.GetOwner($s).Value; if ($script:ResDonos -notcontains $dono) { $dono }
    foreach ($r in $acl.GetAccessRules($true, $true, $s)) {
        if ("$($r.AccessControlType)" -ne 'Allow' -or $script:ResDonos -contains $r.IdentityReference.Value) { continue }
        if ($r.IdentityReference.Value -eq 'S-1-3-0') { continue }   # dono criador: só vale para o que ele mesmo criar
        if ([int64]$r.FileSystemRights -band ($script:ResGravar -bor 0x50000000)) { $r.IdentityReference.Value }
    }
}
# Pasta de dados: o app elevado lê as escolhas dali. Só administrador grava, todos leem.
function Protect-ResDados([string]$pasta) {
    if (([IO.File]::GetAttributes($pasta) -band [IO.FileAttributes]::ReparsePoint) -ne 0) { throw "A pasta de dados é um atalho para outro lugar: $pasta" }
    $ic = Join-Path (Get-ResSistema) 'icacls.exe'
    foreach ($a in @($pasta, '/setowner', '*S-1-5-32-544', '/T', '/C', '/L', '/Q'), @("$pasta\*", '/reset', '/T', '/C', '/L', '/Q'), @($pasta, '/inheritance:r', '/grant:r', '*S-1-5-32-544:(OI)(CI)F', '*S-1-5-18:(OI)(CI)F', '*S-1-5-32-545:(OI)(CI)RX', '/Q')) {
        $t = & $ic $a 2>&1
        if ($LASTEXITCODE -and $a[1] -ne '/reset') { throw "Não consegui proteger a pasta de dados: $($t | Select-Object -Last 1)" }   # reset falha quando a pasta está vazia
    }
}

function Set-ResDono([string]$pasta) { $t = & (Join-Path (Get-ResSistema) 'icacls.exe') $pasta '/setowner' '*S-1-5-32-544' '/T' '/C' '/L' '/Q' 2>&1; if ($LASTEXITCODE) { throw "Não consegui proteger a cópia do app: $($t | Select-Object -Last 1)" } }

# ----- Cópia -----
function Get-ResArquivos([string]$raiz) {
    $raiz = [IO.Path]::GetFullPath($raiz).TrimEnd('\', '/')
    foreach ($i in $script:ResItens) {
        $p = Join-Path $raiz $i; if (-not (Test-Path -LiteralPath $p)) { continue }
        foreach ($f in $(if (Test-Path -LiteralPath $p -PathType Container) { Get-ChildItem -LiteralPath $p -Recurse -File } else { Get-Item -LiteralPath $p })) {
            if ($f.Name -like '*.Tests.ps1') { continue }
            $f.FullName.Substring($raiz.Length + 1)
        }
    }
}
function Get-ResResumo([string]$arquivo) {
    $h = [Security.Cryptography.SHA256]::Create(); $s = [IO.File]::OpenRead($arquivo)
    try { return [BitConverter]::ToString($h.ComputeHash($s)) } finally { $s.Close(); $h.Dispose() }
}
function Test-ResIgual([string]$a, [string]$b) {
    if (-not (Test-Path -LiteralPath $b)) { return $false }
    foreach ($f in Get-ResArquivos $a) { $d = Join-Path $b $f; if (-not (Test-Path -LiteralPath $d) -or (Get-ResResumo (Join-Path $a $f)) -ne (Get-ResResumo $d)) { return $false } }
    return $true
}
# O .cmd limpa variáveis do usuário que fariam o .NET ou o PowerShell elevado carregar código de fora. O cmd não usa nenhuma delas.
function Get-ResIniciador {
    $s = Get-ResSistema; $w = Split-Path $s
    return (@(
        '@echo off'
        "set `"ComSpec=$s\cmd.exe`""
        'for %%p in (COR_ CORECLR_ COMPLUS_ DOTNET_ APPDOMAIN_ DEVPATH PSMODULE PSEXEC __PSLOCK) do for /f "delims==" %%v in (''set %%p 2^>nul'') do set "%%v="'
        "set `"windir=$w`""
        "set `"SystemRoot=$w`""
        "set `"TEMP=$w\Temp`""
        "set `"TMP=$w\Temp`""
        "start `"`" `"$s\WindowsPowerShell\v1.0\powershell.exe`" -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File `"%~dp0GrabeBoost.ps1`" -Escondido"
    ) -join "`r`n") + "`r`n"
}
function Copy-ResApp {
    $de = $script:ResPasta; $para = Get-ResDestino
    if ([IO.Path]::GetFullPath($de).TrimEnd('\', '/') -eq [IO.Path]::GetFullPath($para).TrimEnd('\', '/')) { return $para }   # já está rodando da cópia
    $novo = "$para.novo"; $velho = "$para.velho"
    foreach ($p in $novo, $velho) { if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Recurse -Force } }
    [void](New-Item -ItemType Directory -Path $novo)
    try {
        foreach ($f in Get-ResArquivos $de) {
            $d = Join-Path $novo $f; [void][IO.Directory]::CreateDirectory((Split-Path $d)); [IO.File]::Copy((Join-Path $de $f), $d)
        }
        [IO.File]::WriteAllText((Join-Path $novo 'Abrir escondido.cmd'), (Get-ResIniciador), [Text.Encoding]::Default)
        if (-not (Test-ResIgual $de $novo)) { throw 'A cópia saiu diferente do original.' }
        Set-ResDono $novo
        foreach ($p in @($novo) + @(Get-ChildItem -LiteralPath $novo -Recurse | ForEach-Object { $_.FullName })) {
            $x = @(Get-ResIntrusos $p); if ($x.Count) { throw "A pasta $para pode ser alterada sem administrador. Não vou abrir o app sozinho a partir dela." }
        }
        if (Test-Path -LiteralPath $para) { Move-Item -LiteralPath $para -Destination $velho }
        try { Move-Item -LiteralPath $novo -Destination $para } catch { if (Test-Path -LiteralPath $velho) { Move-Item -LiteralPath $velho -Destination $para }; throw }
    }
    finally { foreach ($p in $novo, $velho) { if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Recurse -Force -ErrorAction SilentlyContinue } } }
    return $para
}

# ----- O que a tela usa -----
function Get-ResEstado {
    $t = Get-ResTarefa; $d = Get-ResDestino; $on = $t -and "$($t.State)" -ne 'Disabled'
    # Nova: a cópia é mais nova que este app. Falta: a tarefa existe, mas a cópia sumiu ou é mais antiga.
    $minha = Get-ResVersao $script:ResPasta; $dela = Get-ResVersao $d
    return @{ Ligado = [bool]$on; Existe = [bool]$t; Nova = [bool]($on -and $dela -gt $minha); Falta = [bool]($on -and $dela -lt $minha); Pasta = $d; Desatualizado = [bool]($on -and -not (Test-ResIgual $script:ResPasta $d)); OutraConta = [bool]($script:Motor.Sid -ne (Get-ResUsuario)) }
}
function Enable-ResInicio {
    if (-not $script:Motor.Admin) { throw 'Abra o Grabe Boost como administrador para mudar isto.' }
    if ($script:Motor.Sid -ne (Get-ResUsuario)) { throw 'Sua conta do Windows não é administradora. Abrir sozinho pediria a senha a cada login, então deixei desligado.' }
    if (-not (Test-Path -LiteralPath $script:Motor.Dados)) { [void](New-Item -ItemType Directory -Path $script:Motor.Dados -Force) }
    Protect-ResDados $script:Motor.Dados
    $p = Copy-ResApp
    Set-ResTarefa (Join-Path (Get-ResSistema) 'cmd.exe') "/d /c `"`"$p\Abrir escondido.cmd`"`"" $script:Motor.Sid
    if (-not (Get-ResTarefa)) { throw 'O Windows não guardou a tarefa.' }
    return 'O Grabe Boost vai abrir na bandeja quando você entrar no Windows.'
}
# Roda sempre que o app abre com administrador. Mantém a cópia em dia e, só na primeira vez, liga o início com o Windows.
# $decidido: a pessoa já viu o aviso ou já mexeu na opção. Aí a escolha dela fica como está, em qualquer versão.
function Start-ResPadrao([bool]$decidido) {
    $e = Get-ResEstado
    if ($e.Ligado) {
        $atualizou = $false
        if ($e.Falta -and -not $e.OutraConta) { [void](Enable-ResInicio); $atualizou = $true }
        return @{ Fez = $(if ($decidido) { 'nada' } else { 'ja' }); Atualizou = $atualizou; Pasta = $e.Pasta }
    }
    $fez = if ($decidido -or $e.Existe) { 'nada' } elseif ($e.OutraConta) { 'outra' } else { [void](Enable-ResInicio); 'ligou' }   # Existe e não está ligada: alguém desativou no Agendador
    return @{ Fez = $fez; Atualizou = $false; Pasta = $e.Pasta }
}
function Disable-ResInicio {
    if (-not $script:Motor.Admin) { throw 'Abra o Grabe Boost como administrador para mudar isto.' }
    if (Get-ResTarefa) { Remove-ResTarefa }
    if (Get-ResTarefa) { throw 'O Windows não removeu a tarefa.' }
    $d = Get-ResDestino
    # Rodando da própria cópia, ela fica: apagar agora quebraria o app aberto.
    if ([IO.Path]::GetFullPath($script:ResPasta).TrimEnd('\', '/') -ne [IO.Path]::GetFullPath($d).TrimEnd('\', '/') -and (Test-Path -LiteralPath $d)) { Remove-Item -LiteralPath $d -Recurse -Force -ErrorAction SilentlyContinue }
    return 'O Grabe Boost não abre mais com o Windows.'
}
