# Testes da frente manutenção. Tudo com dados falsos e uma pasta temporária: nada do sistema muda.
# Rodar: powershell -File manutencao.Tests.ps1   (ou pwsh, com DOTNET_SYSTEM_GLOBALIZATION_INVARIANT=1 no Linux)
$ErrorActionPreference = 'Stop'
$atual = Join-Path $PSScriptRoot '..' | Join-Path -ChildPath '..' | Join-Path -ChildPath 'atual'
if (-not (Test-Path $atual)) { $atual = Join-Path $PSScriptRoot '..' | Join-Path -ChildPath '..' }
. (Join-Path $atual 'nucleo/Motor.ps1'); . (Join-Path $atual 'nucleo/Catalogo.ps1'); . (Join-Path $atual 'testes/RegistroFalso.ps1')
. (Join-Path $PSScriptRoot 'manutencao.ps1')

$script:ok = 0; $script:falhas = @()
function Confirm-Que([string]$nome, $c) { if ($c) { $script:ok++ } else { $script:falhas += $nome; Write-Host "FALHOU  $nome" } }
function Get-Erro([scriptblock]$b) { try { [void](& $b); return '' } catch { return $_.Exception.Message } }

$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mn_' + [guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($tmp)
$dados = Join-Path $tmp 'dados'; [void][IO.Directory]::CreateDirectory($dados)
Initialize-MotorFalso $dados
if (-not $env:windir) { $env:windir = Join-Path $tmp 'windows'; $env:SystemDrive = 'C:'; $env:ProgramData = Join-Path $tmp 'pd' }
$script:Motor.Pc = [pscustomobject]@{ Gpu = 'AMD Radeon RX 6600'; RamGB = 32 }

# ----- Trocas do sistema por dados falsos -----
$script:Proc = @(); function Get-ManutProcessos { return $script:Proc }
$script:Cmds = New-Object 'Collections.Generic.List[string]'; $script:Codigos = @{}; $script:Gancho = $null
function Invoke-ManutPrograma { param([string]$Arquivo, [string[]]$Argumentos = @(), [int]$LimiteSeg, $Codificacao)
    [void]$LimiteSeg; [void]$Codificacao
    $l = ((($Arquivo -split '[\\/]')[-1]) + ' ' + ($Argumentos -join ' ')).Trim(); $script:Cmds.Add($l)
    if ($script:Gancho) { & $script:Gancho $l $Argumentos }
    $c = 0; foreach ($k in $script:Codigos.Keys) { if ($l -like $k) { $c = $script:Codigos[$k] } }
    return [pscustomobject]@{ Codigo = $c; Saida = 'linha 1 de uma saida longa o bastante para o teste' }
}
$script:Abertos = @(); function Open-ManutJanela([string]$alvo, [string]$argumentos) { $script:Abertos += "$alvo $argumentos".Trim() }
function Get-ManutRegChave([string]$p) {
    $c = Get-NoF $p; if (-not $script:ChavesF.ContainsKey($c)) { return $null }
    $sub = @($script:ChavesF.Keys | Where-Object { $_.StartsWith("$c\") } | ForEach-Object { $_.Substring($c.Length + 1).Split('\')[0] } | Select-Object -Unique | Sort-Object)
    $v = @($script:RegF.Keys | Where-Object { $_.StartsWith("$c|") } | Sort-Object | ForEach-Object { $r = $script:RegF[$_]; [pscustomobject]@{ Nome = $r.Nome; Tipo = $r.Tipo; Valor = $r.Valor } })
    return [pscustomobject]@{ Subchaves = $sub; Valores = $v }
}
function Remove-ManutRegValor([string]$p, [string]$n) { Remove-RegBruto $p $n }
function Remove-ManutRegArvore([string]$p) {
    $c = Get-NoF $p
    foreach ($k in @($script:RegF.Keys)) { if ($k.StartsWith("$c|") -or $k.StartsWith("$c\")) { $script:RegF.Remove($k) } }
    foreach ($k in @($script:ChavesF.Keys)) { if ($k -eq $c -or $k.StartsWith("$c\")) { $script:ChavesF.Remove($k) } }
}
function Set-ManutRegValor([string]$p, [string]$n, [string]$tipo, $valor) { Write-RegBruto $p $n $tipo $valor }

try {
    # ===== Módulo no motor =====
    $n0 = $script:Catalogo.Count; Add-Modulo 'manutencao' $script:ModuloManutencao
    Confirm-Que "motor aceita tudo: $($script:ErrosModulo -join '; ')" ($script:ErrosModulo.Count -eq 0)
    Confirm-Que 'todos os ajustes entraram' ($script:Catalogo.Count -eq $n0 + $script:ModuloManutencao.Ajustes.Count)
    $pag = 'limpeza', 'drivers', 'apps', 'utilitarios', 'analise', 'backup'
    Confirm-Que 'páginas e grupos válidos' (-not @(@($script:ModuloManutencao.Ajustes) + @($script:ModuloManutencao.Acoes) | Where-Object { $pag -notcontains $_.Pagina -or -not $_.Grupo -or -not $_.Texto -or $_.Icone -notmatch '^[0-9A-F]{4}$' }).Count)
    $ids = @($script:Catalogo | ForEach-Object { $_.Id }) + @($script:ModuloManutencao.Acoes | ForEach-Object { $_.Id })
    Confirm-Que '16 utilitários, todos existem' ($script:ManutUtilitarios.Count -eq 16 -and -not @($script:ManutUtilitarios.Values | Where-Object { $ids -notcontains $_ }).Count)

    # ===== DNS =====
    $script:Placas = @([pscustomobject]@{ Name = 'Ethernet'; ifIndex = 3; InterfaceGuid = '{AAA}' }, [pscustomobject]@{ Name = 'Wi-Fi'; ifIndex = 7; InterfaceGuid = '{BBB}' })
    $script:DnsFalha = ''
    function Get-ManutPlacas { return $script:Placas }
    function Set-ManutDnsPlaca($placa, [string[]]$servidores) {
        if ($placa.Name -eq $script:DnsFalha) { throw 'acesso negado' }
        foreach ($t in 'Tcpip', 'Tcpip6') { Write-RegBruto "HKLM:\SYSTEM\CurrentControlSet\Services\$t\Parameters\Interfaces\$($placa.InterfaceGuid)" 'NameServer' 'String' (@($servidores | Where-Object { ($_ -match ':') -eq ($t -eq 'Tcpip6') }) -join ',') }
    }
    Set-ManutDnsPlaca $script:Placas[0] @('192.168.0.10'); Set-ManutDnsPlaca $script:Placas[1] @()
    $foto = Get-Foto; $cf = Find-Ajuste 'mn-dns-cloudflare'; $gg = Find-Ajuste 'mn-dns-google'
    Enable-Ajuste $cf; Confirm-Que 'DNS liga nas duas placas' ((Get-EstadoAjuste $cf) -eq 'ligado')
    Disable-Ajuste $cf; Confirm-Que 'DNS volta: fixo numa placa, automático na outra' ((Get-Foto) -eq $foto)
    Enable-Ajuste $cf; Enable-Ajuste $gg
    Confirm-Que 'trocar de DNS desliga o anterior' ((Get-EstadoAjuste $gg) -eq 'ligado' -and (Get-EstadoAjuste $cf) -eq 'desligado')
    Disable-Ajuste $cf; Confirm-Que 'desfazer o antigo não mexe no atual' ((Get-EstadoAjuste $gg) -eq 'ligado')
    Disable-Ajuste $gg; Confirm-Que 'depois de duas trocas volta ao original' ((Get-Foto) -eq $foto -and (Read-Backup).Count -eq 0)
    $script:DnsFalha = 'Wi-Fi'; $e = Get-Erro { Enable-Ajuste $cf }; $script:DnsFalha = ''
    Confirm-Que 'DNS que falha numa placa avisa' ($e -match 'Wi-Fi')
    if ((Read-Backup).Contains('mn-dns-cloudflare')) { Disable-Ajuste $cf }
    Confirm-Que 'e volta tudo' ((Get-Foto) -eq $foto)
    $cu = Find-Ajuste 'mn-dns-custom'; Confirm-Que 'personalizado começa indisponível' ((Get-EstadoAjuste $cu) -eq 'indisponivel')
    foreach ($ruim in '1.1.1', 'abc', '0.0.0.0', '127.0.0.1', '::1', '1.1.1.1 & calc') { Confirm-Que "recusa DNS '$ruim'" (Get-Erro { Set-ManutDnsPersonalizado @($ruim) }) }
    [void](Set-ManutDnsPersonalizado @('9.9.9.10', '2620:00fe::10')); Enable-Ajuste $cu
    Confirm-Que 'personalizado liga' ((Get-EstadoAjuste $cu) -eq 'ligado'); Disable-Ajuste $cu; Confirm-Que 'personalizado volta' ((Get-Foto) -eq $foto)

    $q = New-ManutConsultaDns 'faceit.com' 258
    Confirm-Que 'consulta DNS bem montada' ((@($q) -join ',') -eq '1,2,1,0,0,1,0,0,0,0,0,0,6,102,97,99,101,105,116,3,99,111,109,0,0,1,0,1')
    Confirm-Que 'mediana' ((Get-ManutMediana @(9, 1, 5)) -eq 5 -and (Get-ManutMediana @(1, 3)) -eq 2 -and $null -eq (Get-ManutMediana @()))
    function Measure-ManutDnsConsulta([string]$servidor, [string]$dominio) { [void]$dominio; if ($servidor -eq '8.8.8.8') { return $null }; if ($servidor -eq '9.9.9.9') { return 5.0 }; return 20.0 }
    $l = @(Test-ManutDnsLatencia); Confirm-Que 'latência: mais rápido primeiro, sem resposta por último' ($l[0].Id -eq 'quad9' -and $l[-1].Id -eq 'google' -and $l[-1].Falhas -eq 8 -and $null -eq $l[-1].Ms)

    # ===== TCP e AMD =====
    $script:Tcp = [ordered]@{ Internet = 'BBR2'; Datacenter = 'BBR2'; Compat = 'NewReno' }
    function Get-ManutTcp { return @($script:Tcp.Keys | ForEach-Object { [pscustomobject]@{ Nome = $_; Provedor = $script:Tcp[$_] } }) }
    function Set-ManutTcp([string]$modelo, [string]$provedor) { $script:Tcp[$modelo] = $provedor.ToUpper() }
    $t = Find-Ajuste 'mn-tcp-cubic'; Enable-Ajuste $t
    Confirm-Que 'BBR2 vira CUBIC e o resto fica' ($script:Tcp.Internet -eq 'CUBIC' -and $script:Tcp.Datacenter -eq 'CUBIC' -and $script:Tcp.Compat -eq 'NewReno')
    Disable-Ajuste $t; Confirm-Que 'TCP volta ao que era' ($script:Tcp.Internet -eq 'BBR2' -and $script:Tcp.Datacenter -eq 'BBR2')
    $v = "$script:ManutClasseVideo\0000"; $g = "$script:ManutClasseVideo\0001"
    Write-RegBruto $v 'ProviderName' 'String' 'Advanced Micro Devices, Inc.'; Write-RegBruto $v 'LTRSnoopL1Latency' 'DWord' 1; Write-RegBruto $v 'DalUrgentLatencyNs' 'DWord' 4000
    Write-RegBruto $g 'ProviderName' 'String' 'NVIDIA'; Write-RegBruto $g 'LTRSnoopL1Latency' 'DWord' 1
    $foto = Get-Foto; $a = Find-Ajuste 'mn-amd-latencia'; Enable-Ajuste $a
    Confirm-Que 'AMD: sai só o valor de pacote, na placa AMD' ($null -eq (Read-Reg $v 'LTRSnoopL1Latency') -and (Read-Reg $v 'DalUrgentLatencyNs') -eq '4000' -and (Read-Reg $g 'LTRSnoopL1Latency') -eq '1')
    Disable-Ajuste $a; Confirm-Que 'AMD volta' ((Get-Foto) -eq $foto)
    $script:Motor.Pc.Gpu = 'NVIDIA GeForce RTX 4060'; Confirm-Que 'AMD não se aplica à RTX 4060' ((Get-EstadoAjuste $a) -eq 'indisponivel')

    # ===== Limpeza de arquivos =====
    $lt = Join-Path $tmp 'lixo'; $lp = Join-Path $tmp 'pf'; $li = Join-Path $tmp 'recicla'; $fora = Join-Path $tmp 'fora'
    foreach ($d in $lt, $lp, $li, $fora, (Join-Path $lt 'sub')) { [void][IO.Directory]::CreateDirectory($d) }
    $cats = @(Get-ManutLimpeza); $script:Motor.Perfil = Join-Path $tmp 'perfil'; $script:Motor.Local = Join-Path $tmp 'perfil/AppData/Local'; [void][IO.Directory]::CreateDirectory($script:Motor.Local)
    Confirm-Que 'Prefetch e lixeira desmarcados' (-not @($cats | Where-Object { $_.Id -in 'prefetch', 'lixeira' -and $_.Padrao }).Count -and @($cats | Where-Object { $_.Id -eq 'prefetch' }).Count -eq 1)
    function Get-ManutLimpeza { return @(
        @{ Id = 'temp'; Nome = 'T'; Dias = 2; Pastas = @($script:Pt); RemoverVazias = $true }
        @{ Id = 'prefetch'; Nome = 'P'; Dias = 0; Pastas = @($script:Pp); Filtro = '*.pf'; SoTopo = $true }
        @{ Id = 'wu'; Nome = 'W'; Dias = 0; Pastas = @($script:Pw); Servicos = @('wuauserv', 'bits') }) }
    $script:Pt = $lt; $script:Pp = $lp; $script:Pw = Join-Path $tmp 'wu'; [void][IO.Directory]::CreateDirectory($script:Pw)
    function New-Velho([string]$f, [int]$dias = 5) { [IO.File]::WriteAllText($f, 'conteudo'); [IO.File]::SetCreationTime($f, (Get-Date).AddDays(-$dias)); [IO.File]::SetLastWriteTime($f, (Get-Date).AddDays(-$dias)) }
    $velho = Join-Path $lt 'sub/velho.tmp'; $novo = Join-Path $lt 'novo.tmp'; $muda = Join-Path $lt 'muda.tmp'; $alheio = Join-Path $fora 'foto.jpg'
    New-Velho $velho; New-Velho $muda; New-Velho $alheio; [IO.File]::WriteAllText($novo, 'x'); New-Velho (Join-Path $lp 'CS2.pf'); New-Velho (Join-Path $lp 'layout.ini')
    $temLink = $true; try { [void](New-Item -ItemType SymbolicLink -Path (Join-Path $lt 'link') -Target $fora) } catch { $temLink = $false }
    $p = Get-ManutPreviaLimpeza @('temp')
    Confirm-Que 'prévia lista só os velhos' ((@($p.Itens | ForEach-Object { [IO.Path]::GetFileName($_.Caminho) } | Sort-Object) -join ',') -eq 'muda.tmp,velho.tmp')
    Confirm-Que 'prévia não apaga' ([IO.File]::Exists($velho))
    Confirm-Que 'sem prévia não limpa' (Get-Erro { Clear-ManutLimpeza $null })
    $script:Proc = @('cs2'); Confirm-Que 'com CS2 aberto não limpa' ((Get-Erro { Clear-ManutLimpeza $p }) -match 'cs2'); $script:Proc = @()
    [IO.File]::WriteAllText($muda, 'alterado'); $r = Clear-ManutLimpeza $p
    Confirm-Que 'apaga o velho e a pasta vazia' (-not [IO.File]::Exists($velho) -and -not [IO.Directory]::Exists((Join-Path $lt 'sub')))
    Confirm-Que 'mantém o que mudou depois da prévia' ([IO.File]::Exists($muda) -and $r.Mudaram -eq 1 -and $r.Apagados -eq 1)
    Confirm-Que 'não toca em novos nem na raiz' ([IO.File]::Exists($novo) -and [IO.Directory]::Exists($lt))
    if ($temLink) { Confirm-Que 'não segue links' ([IO.File]::Exists($alheio)) }
    $p.Itens.Clear(); $p.Itens.Add([pscustomobject]@{ Id = 'temp'; Raiz = $lt; Caminho = $alheio; Bytes = 1; Data = [IO.File]::GetLastWriteTimeUtc($alheio).Ticks })
    Confirm-Que 'recusa prévia adulterada' ((Get-Erro { Clear-ManutLimpeza $p }) -match 'fora' -and [IO.File]::Exists($alheio))
    if ($temLink) {
        $p.Itens.Clear(); $p.Itens.Add([pscustomobject]@{ Id = 'temp'; Raiz = $lt; Caminho = (Join-Path $lt 'link/foto.jpg'); Bytes = 1; Data = [IO.File]::GetLastWriteTimeUtc($alheio).Ticks })
        [void](Clear-ManutLimpeza $p); Confirm-Que 'pasta que virou link é pulada' ([IO.File]::Exists($alheio))
    }
    [void](Clear-ManutLimpeza (Get-ManutPreviaLimpeza @('prefetch'))); Confirm-Que 'filtro do Prefetch' (-not [IO.File]::Exists((Join-Path $lp 'CS2.pf')) -and [IO.File]::Exists((Join-Path $lp 'layout.ini')))

    $script:Serv = @{ wuauserv = 'Running'; bits = 'Stopped' }; $script:ServLog = @()
    function Get-ManutServico([string]$n) { if ($script:Serv.ContainsKey($n)) { return [pscustomobject]@{ Name = $n; Status = $script:Serv[$n] } } }
    function Stop-ManutServico([string]$n) { $script:Serv[$n] = 'Stopped'; $script:ServLog += "-$n" }
    function Start-ManutServico([string]$n) { $script:Serv[$n] = 'Running'; $script:ServLog += "+$n" }
    New-Velho (Join-Path $script:Pw 'a.cab'); [void](Clear-ManutLimpeza (Get-ManutPreviaLimpeza @('wu')))
    Confirm-Que 'Windows Update: para só o que rodava e religa' (($script:ServLog -join ',') -eq '-wuauserv,+wuauserv' -and $script:Serv.bits -eq 'Stopped')
    New-Velho (Join-Path $script:Pw 'b.cab'); $rb = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired'; Write-RegBruto $rb 'x' 'DWord' 1
    Confirm-Que 'com reinício pendente não limpa' ((Get-Erro { Clear-ManutLimpeza (Get-ManutPreviaLimpeza @('wu')) }) -match 'reinício'); Remove-ManutRegArvore $rb

    foreach ($ruim in '', 'relativa', [IO.Path]::GetPathRoot($tmp), $script:Motor.Perfil, $script:Motor.Local, $tmp) { Confirm-Que "raiz perigosa recusada: '$ruim'" (-not (Test-ManutRaizSegura $ruim)) }
    Confirm-Que 'raiz normal aceita' (Test-ManutRaizSegura $lt)
    $nome = 'C:\Users\R\foto antiga.png'; $b = New-Object 'Collections.Generic.List[byte]'
    $b.AddRange([BitConverter]::GetBytes([long]2)); $b.AddRange((New-Object byte[] 16)); $b.AddRange([BitConverter]::GetBytes([int]($nome.Length + 1))); $b.AddRange([Text.Encoding]::Unicode.GetBytes("$nome`0"))
    [IO.File]::WriteAllBytes((Join-Path $li '$IABC.png'), $b.ToArray()); Confirm-Que 'nome original na lixeira' ((Get-ManutNomeLixeira (Join-Path $li '$IABC.png')) -eq $nome)

    # ===== Registro =====
    $script:Existe = @('C:\Bom\bom.exe', 'C:\Program Files\App Um\app.exe'); $script:Negado = @('C:\Seguro\x.exe')
    function Get-ManutDiscosFixos { return @('C:\') }
    function Test-ManutCaminhoBruto([string]$p) { if ($script:Negado -contains $p) { return 'incerto' }; if ($script:Existe -contains $p) { return 'existe' }; return 'faltando' }
    Confirm-Que 'arquivo: disco ausente é incerto' ((Get-ManutEstadoArquivo 'E:\jogo\x.exe') -eq 'incerto')
    Confirm-Que 'arquivo: rede, relativo e curinga são incertos' (-not @('\\srv\x.exe', 'x.exe', 'C:\a*\x.exe', '%NAOEXISTE%\x.exe', 'C:\Program Files\WindowsApps\y\x.exe', '' | Where-Object { (Get-ManutEstadoArquivo $_) -ne 'incerto' }).Count)
    $c = Split-ManutComando 'C:\Program Files\App Um\app.exe /quiet "a b"'; Confirm-Que 'comando sem aspas com espaços' ($c.Exe -eq 'C:\Program Files\App Um\app.exe' -and $c.Args -eq '/quiet "a b"')
    $c = Split-ManutComando '"C:\X Y\u.exe" /S'; Confirm-Que 'comando com aspas' ($c.Exe -eq 'C:\X Y\u.exe' -and $c.Args -eq '/S')
    Confirm-Que 'argumentos com aspas e barra final' ((ConvertTo-ManutArgumento 'C:\a b\') -eq '"C:\a b\\"' -and (ConvertTo-ManutArgumento 'a"b') -eq '"a\"b"' -and (ConvertTo-ManutArgumento '/x') -eq '/x')

    $u = "HKLM:\$script:ManutCv\Uninstall"; $run = "HKCU:\$script:ManutCv\Run"; $rd = "HKCU:\$script:ManutCv\Explorer\RecentDocs"
    function Add-Prog([string]$k, [string]$nome, [string]$cmd, [string]$loc) { Write-RegBruto "$u\$k" 'DisplayName' 'String' $nome; Write-RegBruto "$u\$k" 'UninstallString' 'String' $cmd; if ($loc) { Write-RegBruto "$u\$k" 'InstallLocation' 'String' $loc } }
    Add-Prog 'morto' 'Programa Morto' '"C:\Morto\unins.exe" /S' 'C:\Morto'; Add-Prog 'vivo' 'Programa Vivo' 'C:\Bom\bom.exe' ''; Add-Prog 'negado' 'Negado' 'C:\Seguro\x.exe' ''; Add-Prog 'pasta' 'Tem Pasta' 'C:\Z\u.exe' 'C:\Bom\bom.exe'
    Add-Prog 'msi' 'Msi' 'MsiExec.exe /X{1}' ''; Add-Prog 'steam app 730' 'CS2' 'steam://uninstall/730' ''
    Write-RegBruto $run 'Quebrado' 'String' '"C:\Sumiu\s.exe" -min'; Write-RegBruto $run 'Certo' 'String' 'C:\Bom\bom.exe -x'; Write-RegBruto $run 'Pendrive' 'String' 'E:\p.exe'
    Write-RegBruto $rd '0' 'Binary' ([byte[]](1, 2)); Write-RegBruto "$rd\.txt" '0' 'Binary' ([byte[]](3))
    $dll = "HKLM:\$script:ManutCv\SharedDLLs"; Write-RegBruto $dll 'C:\nada\a.dll' 'DWord' 1
    $foto = Get-Foto; $todas = @($script:ManutRegCategorias | ForEach-Object { $_.Id }); $p = Get-ManutPreviaRegistro $todas
    Confirm-Que '11 categorias' ($todas.Count -eq 11)
    Confirm-Que 'registro acha só o que falta de verdade' ((@($p.Itens | ForEach-Object { "$($_.Categoria):$($_.Mostra)" }) -join '|') -eq 'uninstall:Programa Morto|startup:Quebrado|shared_dlls:C:\nada\a.dll|recent_docs:Documentos recentes')
    Confirm-Que 'prévia do registro não muda nada' ((Get-Foto) -eq $foto)
    $script:Gravou = $null; $orig = ${function:Save-ManutRegBackup}
    function Save-ManutRegBackup { throw 'disco cheio' }; Confirm-Que 'sem backup não apaga' ((Get-Erro { Clear-ManutRegistro $p }) -match 'disco cheio' -and (Get-Foto) -eq $foto); ${function:Save-ManutRegBackup} = $orig
    Write-RegBruto $run 'Quebrado' 'String' 'C:\Bom\bom.exe'; $r = Clear-ManutRegistro $p
    Confirm-Que 'item consertado depois da prévia fica' ((Read-Reg $run 'Quebrado') -eq 'C:\Bom\bom.exe' -and $r.Mudaram -eq 1 -and $r.Apagados -eq 3)
    Confirm-Que 'apagou o previsto e nada mais' ($null -eq (Get-ManutRegChave "$u\morto") -and (Get-ManutRegChave "$u\vivo") -and (Get-ManutRegChave $rd) -and -not (Get-ManutRegChave $rd).Valores.Count -and (Read-Reg $run 'Certo'))
    $txt = [IO.File]::ReadAllText($r.Backup); Confirm-Que 'backup .reg tem o que saiu' ($txt.StartsWith("Windows Registry Editor Version 5.00`r`n") -and $txt -match 'Programa Morto' -and $txt -match '"0"=hex:01,02' -and $txt.Contains('"C:\\nada\\a.dll"=dword:00000001'))
    Confirm-Que 'backup em UTF-16 com BOM' (([IO.File]::ReadAllBytes($r.Backup)[0..1] -join ',') -eq '255,254')
    foreach ($m in @{ Categoria = 'uninstall'; Acao = 'chave'; Caminho = $u; Nome = '' }, @{ Categoria = 'uninstall'; Acao = 'chave'; Caminho = 'HKLM:\SYSTEM\CurrentControlSet'; Nome = '' }, @{ Categoria = 'startup'; Acao = 'chave'; Caminho = "$run\x"; Nome = '' }, @{ Categoria = 'nada'; Acao = 'valor'; Caminho = $run; Nome = 'x' }) {
        Confirm-Que "chave protegida: $($m.Categoria) $($m.Caminho)" ((Get-Erro { Clear-ManutRegistro ([pscustomobject]@{ Tipo = 'registro'; Itens = @([pscustomobject]$m) }) }) -match 'protegida')
    }
    $lin = { param($n, $t, $v) ConvertTo-ManutRegLinha ([pscustomobject]@{ Nome = $n; Tipo = $t; Valor = $v }) }
    Confirm-Que '.reg: tipos' ((& $lin '' 'String' 'a\"b') -eq '@="a\\\"b"' -and (& $lin 'd' 'DWord' (-1)) -eq '"d"=dword:ffffffff' -and (& $lin 'q' 'QWord' ([long]1)) -eq '"q"=hex(b):01,00,00,00,00,00,00,00' -and
        (& $lin 'e' 'ExpandString' '%') -eq '"e"=hex(2):25,00,00,00' -and (& $lin 'm' 'MultiString' @('a', 'b')) -eq '"m"=hex(7):61,00,00,00,62,00,00,00,00,00' -and (& $lin 'l' 'String' "a`n") -eq '"l"=hex(1):61,00,0a,00,00,00')
    Confirm-Que 'só importa backup próprio' (Get-Erro { Restore-ManutRegBackup (Join-Path $fora 'x.reg') })

    # ===== Serviços, tarefas e pasta Inicializar =====
    $sv = 'HKLM:\SYSTEM\CurrentControlSet\Services\AdobeUpd'; Write-RegBruto $sv 'Start' 'DWord' 2; Write-RegBruto $sv 'DelayedAutostart' 'DWord' 1
    $script:Gancho = { param($l) if ($l -match '^sc\.exe config (\S+) start= (\S+)$') { $k = "HKLM:\SYSTEM\CurrentControlSet\Services\$($Matches[1])"; $m = $Matches[2]
            Write-RegBruto $k 'Start' 'DWord' @{ 'auto' = 2; 'delayed-auto' = 2; 'demand' = 3; 'disabled' = 4 }[$m]; if ($m -eq 'delayed-auto') { Write-RegBruto $k 'DelayedAutostart' 'DWord' 1 } elseif ($m -eq 'auto') { Remove-RegBruto $k 'DelayedAutostart' } } }
    $a = Find-ManutAjuste 'mn-servico:AdobeUpd'; Enable-Ajuste $a; Confirm-Que 'serviço vai para manual' ((Read-ManutServico 'AdobeUpd') -eq 'Manual')
    Disable-Ajuste (Find-ManutAjuste 'mn-servico:AdobeUpd'); Confirm-Que 'serviço volta ao automático atrasado' ((Read-ManutServico 'AdobeUpd') -eq 'AutomaticDelayedStart')
    function Get-ManutFabricante([string]$exe) { if ($exe -like '*ms.exe') { return 'Microsoft Corporation' }; return 'Terceiro' }
    function Get-ManutCim([string]$classe) { return @($script:Cim[$classe]) }
    $script:Cim = @{ Win32_Service = @('FACEITService', 'vgc', 'Steam Client Service', 'NVDisplay.ContainerLocalSystem', 'AdobeUpd', 'MsX' | ForEach-Object { [pscustomobject]@{ Name = $_; DisplayName = $_; StartMode = 'Auto'; State = 'Running'; PathName = $(if ($_ -eq 'MsX') { 'C:\p\ms.exe' } else { "C:\p\$_.exe" }) } }) }
    Confirm-Que 'anti-cheat, Steam, vídeo e Microsoft fora da lista' ((@(Get-ManutServicos | ForEach-Object { $_.Nome }) -join ',') -eq 'AdobeUpd')
    $script:Tar = @{ '\Opera\Upd' = 'Ready' }
    function Get-ManutTarefaBruta([string]$c) { if ($script:Tar.ContainsKey($c)) { return [pscustomobject]@{ State = $script:Tar[$c] } } }
    function Set-ManutTarefaBruta([string]$c, [bool]$l) { $script:Tar[$c] = $(if ($l) { 'Ready' } else { 'Disabled' }) }
    $a = Find-ManutAjuste 'mn-tarefa:\Opera\Upd'; Enable-Ajuste $a; $x = $script:Tar['\Opera\Upd']; Disable-Ajuste $a; Confirm-Que 'tarefa desliga e volta' ($x -eq 'Disabled' -and $script:Tar['\Opera\Upd'] -eq 'Ready')
    $sf = "HKCU:\$script:ManutCv\Explorer\StartupApproved\StartupFolder"; $a = Find-ManutAjuste 'mn-pasta:HKCU:App.lnk'; $foto = Get-Foto
    Enable-Ajuste $a; $x = [Convert]::FromBase64String((Read-Reg $sf 'App.lnk'))[0]; Disable-Ajuste (Find-ManutAjuste 'mn-pasta:HKCU:App.lnk'); Confirm-Que 'pasta Inicializar desliga e volta a não existir' ($x -eq 3 -and (Get-Foto) -eq $foto)
    Write-RegBruto $sf 'App.lnk' 'Binary' ([byte[]](2, 0, 0, 0, 9, 9, 9, 9, 9, 9, 9, 9)); $foto = Get-Foto; Enable-Ajuste $a; Disable-Ajuste $a; Confirm-Que 'e volta aos bytes exatos' ((Get-Foto) -eq $foto)
    $script:Gancho = $null

    # ===== Drivers =====
    function New-Drv([string]$inf, [string]$ver) { [pscustomobject]@{ DeviceName = 'Placa de Rede'; DeviceID = 'PCI\VEN_10EC\1'; InfName = $inf; DriverVersion = $ver; DeviceClass = 'NET'; DriverProviderName = 'Realtek'; DriverDate = $null; IsSigned = $true } }
    $script:Cim.Win32_PnPSignedDriver = @(New-Drv 'oem5.inf' '10.1'); $script:Cim.Win32_PnPEntity = @([pscustomobject]@{ DeviceID = 'PCI\VEN_10EC\1'; HardwareID = @('PCI\VEN_10EC&DEV_8168'); CompatibleID = $null })
    $uid = '12345678-1234-1234-1234-123456789012'
    $script:Wu = [pscustomobject]@{ Identity = [pscustomobject]@{ UpdateID = $uid; RevisionNumber = 1 }; Title = 'Realtek 11.0'; DriverHardwareID = 'PCI\VEN_10EC&DEV_8168'; IsHidden = $false; EulaAccepted = $true; EulaText = ''; DriverClass = 'NET'; DriverProvider = 'Realtek'; DriverVerDate = $null; MaxDownloadSize = 5 }
    function Search-ManutWu { return @($script:Wu) }
    $script:Instalou = 0; function Install-ManutWu { $script:Instalou++; $script:Cim.Win32_PnPSignedDriver = @(New-Drv 'oem9.inf' '11.0'); return [pscustomobject]@{ Codigo = 2; Erro = 0; Reiniciar = $false } }
    function New-ManutPontoRestauracao { throw 'desligado no teste' }
    Confirm-Que 'driver: cópia vazia impede instalar' ((Get-Erro { Install-ManutDriver $uid 1 }) -match 'vazia' -and $script:Instalou -eq 0)
    $script:Gancho = { param($l, $ar) if ($l -like 'pnputil.exe /export-driver*') { [IO.File]::WriteAllText((Join-Path $ar[2] 'rt.inf'), 'x') }; if ($l -like 'pnputil.exe /add-driver*') { $script:Cim.Win32_PnPSignedDriver = @(New-Drv 'oem5.inf' '10.1') } }
    $t = Install-ManutDriver $uid 1; Confirm-Que 'driver instala e avisa que ficou sem ponto' ($script:Instalou -eq 1 -and $t -match 'Sem ponto')
    $h = @(Get-ManutHistoricoDrivers | Where-Object { @($_.Depois).Count }); Confirm-Que 'histórico guarda versão antiga e nova' ($h.Count -eq 1 -and @($h[0].Antes)[0].Versao -eq '10.1' -and @($h[0].Depois)[0].Versao -eq '11.0')
    $script:Cmds.Clear(); $t = Restore-ManutDriver $h[0].Id
    Confirm-Que 'rollback remove o novo e recoloca a cópia, nessa ordem' ($script:Cmds[0] -eq 'pnputil.exe /delete-driver oem9.inf /uninstall' -and $script:Cmds[1] -like 'pnputil.exe /add-driver *rt.inf /install' -and $t -match 'de volta')
    Confirm-Que 'rollback só uma vez' (Get-Erro { Restore-ManutDriver $h[0].Id })
    $script:Wu.DriverHardwareID = 'OUTRO'; Confirm-Que 'sem achar o dispositivo não instala' ((Get-Erro { Install-ManutDriver $uid 1 }) -match 'Não achei'); $script:Wu.DriverHardwareID = 'PCI\VEN_10EC&DEV_8168'
    $script:Wu.EulaAccepted = $false; Confirm-Que 'licença pede aceite' ((Get-Erro { Install-ManutDriver $uid 1 }) -match 'licença')
    [void](Set-ManutDriverIgnorado $uid 1 $true); Confirm-Que 'ignorar driver' $script:Wu.IsHidden; $script:Gancho = $null

    # ===== Programas e sobras =====
    ${env:ProgramFiles} = Join-Path $tmp 'pf64'; $prog = @(Get-ManutProgramas | Where-Object { $_.Nome -eq 'Programa Vivo' })[0]
    $pastaApp = Join-Path $script:Motor.Local 'Programa Vivo'; [void][IO.Directory]::CreateDirectory($pastaApp); [IO.File]::WriteAllText((Join-Path $pastaApp 'save.dat'), 'meu save'); Write-RegBruto 'HKCU:\Software\Programa Vivo' 'cfg' 'DWord' 7
    Confirm-Que 'sobras: programa instalado não entra' (Get-Erro { Get-ManutSobras $prog })
    [void](Start-ManutDesinstalar $prog); Confirm-Que 'abre o desinstalador do programa' ($script:Abertos[-1] -eq 'C:\Bom\bom.exe')
    Remove-ManutRegArvore "$u\vivo"
    # O Join-Path do módulo e o "\" do Windows só coincidem no Windows; no Linux a base "Programs" não existe e é ignorada.
    $s = Get-ManutSobras $prog; Confirm-Que 'acha pasta e chave com nome idêntico' (@($s.Itens).Count -eq 2)
    $x = $prog.PSObject.Copy(); $x.Nome = 'Steam'; Confirm-Que 'nomes protegidos nunca viram sobra' (-not @((Get-ManutSobras $x).Itens).Count)
    $x.Nome = '..'; Confirm-Que 'nome malicioso não vira pasta' (-not @((Get-ManutSobras $x).Itens).Count)
    $script:Qr = Join-Path $tmp 'quarentena'; function Get-ManutRaizQuarentena { return $script:Qr }
    [void](Move-ManutSobras $s @($s.Itens | ForEach-Object { $_.Caminho })); $qi = @(Get-ManutQuarentena)[0]
    Confirm-Que 'sobras saem do lugar' (-not [IO.Directory]::Exists($pastaApp) -and $null -eq (Read-Reg 'HKCU:\Software\Programa Vivo' 'cfg') -and [IO.File]::Exists($qi.Reg))
    $script:Cmds.Clear(); [void](Restore-ManutQuarentena $qi.Id); Confirm-Que 'quarentena devolve tudo' ([IO.File]::ReadAllText((Join-Path $pastaApp 'save.dat')) -eq 'meu save' -and $script:Cmds[0] -like 'reg.exe import *sobras.reg')
    [void](Move-ManutSobras $s @($pastaApp)); $qi = @(Get-ManutQuarentena)[0]; [void](Remove-ManutQuarentena $qi.Id); Confirm-Que 'apagar de vez esvazia a quarentena' (-not @(Get-ManutQuarentena).Count -and -not [IO.Directory]::Exists(@($qi.Itens)[0].Para))
    Confirm-Que 'quarentena recusa id estranho' (Get-Erro { Remove-ManutQuarentena '..\..\x' })

    # ===== Instalador e assinaturas =====
    function Get-ManutComando([string]$n) { if ($n -eq 'winget.exe') { return 'winget.exe' } }
    Confirm-Que 'winget exige aceite' (Get-Erro { Install-ManutApp 'Valve.Steam' }); Confirm-Que 'winget recusa id com opção' (Get-Erro { Install-ManutApp '--all' -AceitarTermos })
    Confirm-Que 'winget instala' ((Install-ManutApp 'Valve.Steam' -AceitarTermos) -match 'instalado'); $script:Codigos['winget.exe install*'] = -5; Confirm-Que 'winget: falha vira erro' (Get-Erro { Install-ManutApp 'Valve.Steam' -AceitarTermos }); $script:Codigos.Clear()
    function Save-ManutDownload([string]$url, [string]$destino) { [void]$url; [IO.File]::WriteAllText($destino, 'x') }
    $script:Ass = [pscustomobject]@{ Valida = $true; Assinante = 'CN=Microsoft Corporation Falsa, O=Outra'; Estado = 'Valid' }; function Get-ManutAssinatura { return $script:Ass }
    $script:Cmds.Clear(); Confirm-Que 'Visual C++ com outra assinatura não roda' ((Get-Erro { Install-ManutVcRuntime }) -match 'assinatura' -and -not $script:Cmds.Count)
    $script:Ass.Assinante = 'CN=Microsoft Corporation, O=Microsoft Corporation, L=Redmond'; Confirm-Que 'Visual C++ da Microsoft instala' ((Install-ManutVcRuntime) -match 'em dia')
    Confirm-Que 'BleachBit só abre com o assinante confirmado' ((Get-Erro { Start-ManutBleachBit ([pscustomobject]@{ Exe = 'b.exe' }) 'outro' }) -and (Get-Erro { Start-ManutBleachBit ([pscustomobject]@{ Exe = 'b.exe' }) '' }))
    Add-Type -AssemblyName System.IO.Compression; Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip = Join-Path $tmp 'mau.zip'; $z = [IO.Compression.ZipFile]::Open($zip, 'Create'); $w = New-Object IO.StreamWriter ($z.CreateEntry('../fugiu.txt').Open()); $w.Write('x'); $w.Dispose(); $z.Dispose()
    Confirm-Que 'zip que sai da pasta é recusado' ((Get-Erro { Expand-ManutZip $zip (Join-Path $tmp 'ext') }) -and -not [IO.File]::Exists((Join-Path $tmp 'fugiu.txt')))

    # ===== Utilitários =====
    function Restart-ManutVideo { }; function Repair-ManutBluetooth { return 'ok' }; function Enable-ManutProtecao { return 'ok' }
    foreach ($n in 'WSearch', 'Audiosrv', 'AudioEndpointBuilder') { $script:Serv[$n] = 'Running' }
    foreach ($id in @($script:ManutUtilitarios.Values | Where-Object { $_ -like 'mn-*' })) { $a = $script:Acoes | Where-Object { $_.Id -eq $id }; $e = ''; try { $t = & $a.Executar } catch { $e = $_.Exception.Message }; Confirm-Que "${id}: roda e devolve texto ($e)" ($t -is [string] -and $t -and -not $e) }
    Confirm-Que 'reset de rede guarda a configuração antes' (@(Get-ChildItem (Join-Path $dados 'rede')).Count -eq 1)
    $script:Proc = @('cs2'); foreach ($id in 'mn-redereset', 'mn-soltarip', 'mn-sfc', 'mn-audio', 'mn-video') { $a = $script:Acoes | Where-Object { $_.Id -eq $id }; Confirm-Que "${id}: não roda com jogo aberto" ((Get-Erro $a.Executar) -match 'jogo') }; $script:Proc = @()
    $script:Codigos['dism.exe*'] = 5; Confirm-Que 'DISM com falha vira erro' (Get-Erro ($script:Acoes | Where-Object { $_.Id -eq 'mn-dism' }).Executar); $script:Codigos.Clear()

    # ===== Saúde =====
    Confirm-Que 'saúde: disco sem leitura não é ok' ((Test-ManutSaudeDisco @()).Estado -eq 'desconhecido' -and (Test-ManutSaudeDisco @([pscustomobject]@{ Nome = 'S'; Saude = 'Warning' })).Estado -eq 'problema')
    $ql = @([pscustomobject]@{ Data = (Get-Date); Codigo = 0x116 }); Confirm-Que 'saúde: tela azul' ((Test-ManutSaudeQuedas $ql).Estado -eq 'problema' -and (Test-ManutSaudeQuedas $ql).Resumo -match '0x116' -and (Test-ManutSaudeQuedas @()).Estado -eq 'ok')
    Confirm-Que 'saúde: antivírus' ((Test-ManutSaudeDefender ([pscustomobject]@{ TempoReal = $false })).Estado -eq 'problema' -and (Test-ManutSaudeDefender ([pscustomobject]@{ TempoReal = $false; Outro = 'X' })).Estado -eq 'ok')
    Confirm-Que 'saúde: memória virtual desligada' ((Test-ManutSaudeMemoria ([pscustomobject]@{ Automatico = $false; TamanhoMB = 0 })).Estado -eq 'atencao')
    foreach ($n in 'Discos', 'Quedas', 'Whea', 'Defender', 'Pagefile', 'Updates', 'Espaco') { Set-Item "function:Read-Manut$n" { throw 'sem acesso' } }
    $l = @(Get-ManutSaude); Confirm-Que 'saúde: tudo que falha vira desconhecido' ($l.Count -eq 7 -and -not @($l | Where-Object { $_.Estado -ne 'desconhecido' }).Count)
}
finally { [IO.Directory]::Delete($tmp, $true) }

# ===== Driver direto da NVIDIA (respostas no formato do site) =====
$tmpNv = Join-Path ([IO.Path]::GetTempPath()) ('mn_' + [guid]::NewGuid().ToString('N')); Initialize-MotorFalso $tmpNv
$script:NvLista = '<?xml version="1.0" encoding="UTF-8"?><LookupValueSearch><LookupValues><LookupValue ParentID="131"><Name>NVIDIA GeForce RTX 4060 Ti</Name><Value>1076</Value></LookupValue><LookupValue ParentID="131"><Name>NVIDIA GeForce RTX 4060</Name><Value>1078</Value></LookupValue><LookupValue ParentID="1"><Name>GeForce GTX 1650</Name><Value>5</Value></LookupValue><LookupValue ParentID="2"><Name>GeForce GTX 1650</Name><Value>6</Value></LookupValue></LookupValues></LookupValueSearch>'
$script:NvResp = '{"Success":"1","IDS":[{"downloadInfo":{"Version":"621.47","ReleaseDateTime":"Tue Dec 01, 2026","DetailsURL":"https://www.nvidia.com/en-us/drivers/details/288950/","Name":"x"}}]}'; $script:NvUrls = @()
function Get-ManutTextoWeb([string]$url) { $script:NvUrls += $url; if ($url -match 'lookupValueSearch') { return $script:NvLista }; if (-not $script:NvResp) { throw 'sem rede' }; return $script:NvResp }
$script:Motor.Pc = [pscustomobject]@{ Gpu = 'NVIDIA GeForce RTX 4060'; Driver = '610.10'; Build = '26100' }
$n = Get-ManutNvidia; Confirm-Que 'NVIDIA: versão nova, com data e página' ($n.Estado -eq 'novo' -and $n.Nova -eq '621.47' -and $n.Data.Month -eq 12 -and $n.Pagina -like '*288950*'); Confirm-Que 'NVIDIA: placa e Windows certos na consulta' ($script:NvUrls[-1] -match 'psid=131&pfid=1078&osID=135')
$script:Motor.Pc.Driver = '621.47'; Confirm-Que 'NVIDIA: em dia' ((Get-ManutNvidia).Estado -eq 'emdia'); $script:Motor.Pc.Driver = '622.00'; Confirm-Que 'NVIDIA: mais nova que a do site não vira aviso' ((Get-ManutNvidia).Estado -eq 'emdia')
$certa = $script:NvResp; $script:NvResp = $certa.Replace('https://www.nvidia.com/en-us', 'https://nvidia.com.golpe.example'); Confirm-Que 'NVIDIA: endereço estranho é trocado pelo oficial' ((Get-ManutNvidia).Pagina -eq $script:ManutNvPagina)
foreach ($x in '', '<html>', '{"Success":"0","IDS":[]}', '{"Success":"1","IDS":[{"downloadInfo":{"Version":"nova"}}]}') { $script:NvResp = $x; Confirm-Que "NVIDIA: resposta estranha vira desconhecido ($x)" ((Get-ManutNvidia).Estado -eq 'desconhecido') }
$script:NvResp = $certa; $script:Motor.Pc.Gpu = 'NVIDIA GeForce GTX 1650'; Confirm-Que 'NVIDIA: nome repetido não é chute' ((Get-ManutNvidia).Estado -eq 'desconhecido')
$script:Motor.Pc.Gpu = 'AMD Radeon RX 7600'; $q = $script:NvUrls.Count; Confirm-Que 'NVIDIA: placa AMD nem consulta a rede' ((Get-ManutNvidia).Estado -eq 'nao-se-aplica' -and $script:NvUrls.Count -eq $q)
$script:Abertos = @(); [void](Open-ManutNvidia 'file:///C:/x.exe'); Confirm-Que 'NVIDIA: só abre página da NVIDIA' ("$($script:Abertos)" -match 'explorer\.exe "https://www\.nvidia\.com/')
Remove-Item $tmpNv -Recurse -Force -ErrorAction SilentlyContinue

# ===== Ponto de restauração (precisa da função original) =====
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mn_' + [guid]::NewGuid().ToString('N')); [void][IO.Directory]::CreateDirectory($tmp)
try {
    . (Join-Path $PSScriptRoot 'manutencao.ps1'); Initialize-MotorFalso $tmp
    $script:Pontos = @([pscustomobject]@{ SequenceNumber = 4; Description = 'x'; CreationTime = '20261201120000.000000-000' }); $script:Freq = $null
    function Get-ManutPontosBrutos { return $script:Pontos }
    function New-ManutPontoBruto([string]$d) { $script:Freq = Read-Reg $script:ManutChaveSr 'SystemRestorePointCreationFrequency'; if ($d -eq 'falha') { throw 'x' }; if ($d -ne 'mudo') { $script:Pontos += [pscustomobject]@{ SequenceNumber = 5; Description = $d; CreationTime = '20261228120000.000000-000' } } }
    Confirm-Que 'ponto que o Windows ignora vira erro' (Get-Erro { New-ManutPontoRestauracao 'mudo' })
    Confirm-Que 'ponto criado' ((New-ManutPontoRestauracao 'a') -match 'criado' -and $script:Freq -eq '0'); Confirm-Que 'limite de 24 h volta a não existir' ($null -eq (Read-Reg $script:ManutChaveSr 'SystemRestorePointCreationFrequency'))
    Write-RegBruto $script:ManutChaveSr 'SystemRestorePointCreationFrequency' 'DWord' 720; [void](Get-Erro { New-ManutPontoRestauracao 'falha' }); Confirm-Que 'mesmo com falha, volta ao valor anterior' ((Read-Reg $script:ManutChaveSr 'SystemRestorePointCreationFrequency') -eq '720')
}
finally { [IO.Directory]::Delete($tmp, $true) }

Write-Host "$script:ok passaram, $($script:falhas.Count) falharam."
if ($script:falhas.Count) { exit 1 }
