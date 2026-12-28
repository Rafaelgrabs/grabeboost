# Testes do motor. Usam um registro de mentira (HKCU\Software\Grabe BoostTeste) e pastas temporárias: nada do sistema muda.
$ErrorActionPreference = 'Stop'
$base = Split-Path $PSScriptRoot
. "$base\nucleo\Motor.ps1"; . "$base\nucleo\Catalogo.ps1"
$raiz = "HKCU:\Software\GrabeBoostTeste$PID"; $tmp = Join-Path ([IO.Path]::GetTempPath()) ("mb_" + [guid]::NewGuid().ToString('N'))
$noWindows = [Environment]::OSVersion.Platform -eq 'Win32NT'
if (-not $noWindows) { . "$PSScriptRoot\RegistroFalso.ps1" }
$script:ok = 0; $script:falhas = @()
function Confirm-Que([string]$nome, [bool]$c) { if ($c) { $script:ok++ } else { $script:falhas += $nome; Write-Host "FALHOU  $nome" } }
if ($noWindows) { function Get-Foto { if (Test-Path $raiz) { @(Get-ChildItem $raiz -Recurse | ForEach-Object { $k = $_; $k.GetValueNames() | ForEach-Object { "$($k.Name)|$_|$($k.GetValueKind($_))|$(@($k.GetValue($_)) -join ',')" } } | Sort-Object) -join "`n" } } }

try {
    New-Item -ItemType Directory $tmp | Out-Null; if ($noWindows) { New-Item $raiz -Force | Out-Null }
    if ($noWindows) { Initialize-Motor -PastaDados "$tmp\dados" -RaizTeste $raiz } else { Initialize-MotorFalso "$tmp/dados" }
    $video = [IO.Path]::Combine($tmp, 'userdata', '1', '730', 'local', 'cfg', 'cs2_video.txt'); New-Item -ItemType Directory (Split-Path $video) -Force | Out-Null
    $textoVideo = "`"video.cfg`"`n{`n`t`"setting.videocfg_fsr_detail`"`t`t`"2`"`n`t`"setting.msaa_samples`"`t`t`"0`"`n`t`"setting.r_low_latency`"`t`t`"2`"`n}`n"
    [IO.File]::WriteAllText($video, $textoVideo); $script:Motor.VideoCs2 = $video

    $script:Motor.Pc = [pscustomobject]@{ Build = '26100'; Notebook = $false; Cpu = 'AMD Ryzen 5 5600'; Gpu = 'NVIDIA GeForce RTX 4060' }

    # Valores de partida variados: uns existem, outros não
    Write-Reg 'HKCU:\System\GameConfigStore' 'GameDVR_Enabled' 'DWord' '1'
    Write-Reg 'HKCU:\Control Panel\Mouse' 'MouseSpeed' 'String' '1'
    Write-Reg 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences' 'DirectXUserGlobalSettings' 'String' 'VRROptimizeEnable=0;SwapEffectUpgradeEnable=0;'
    foreach ($a in $script:Catalogo) { foreach ($o in Expand-Ops $a) { if ($o.T -in 'Nic', 'Energia', 'Modo', 'Plano') { $script:Motor.Falso[(Get-ChaveOp $o)] = 'original' } } }
    $antes = Get-Foto; $falsoAntes = ($script:Motor.Falso.GetEnumerator() | Sort-Object Name | ForEach-Object { "$($_.Name)=$($_.Value)" }) -join ';'

    Confirm-Que 'ids únicos' (@($script:Catalogo.Id | Select-Object -Unique).Count -eq $script:Catalogo.Count)
    foreach ($a in $script:Catalogo) {
        Confirm-Que "$($a.Id): selo e textos" ([bool]($script:Selos[$a.Selo] -and $a.Nome -and $a.Texto))
        $e0 = Get-EstadoAjuste $a
        Enable-Ajuste $a; Confirm-Que "$($a.Id): liga" ((Get-EstadoAjuste $a) -eq 'ligado')
        Enable-Ajuste $a
        Disable-Ajuste $a; Confirm-Que "$($a.Id): volta ao estado inicial mesmo aplicado duas vezes" ((Get-EstadoAjuste $a) -eq $e0)
    }
    Confirm-Que 'registro idêntico após ligar e desfazer tudo' ((Get-Foto) -eq $antes)
    Confirm-Que 'rede e energia idênticas' ((($script:Motor.Falso.GetEnumerator() | Sort-Object Name | ForEach-Object { "$($_.Name)=$($_.Value)" }) -join ';') -eq $falsoAntes)
    Confirm-Que 'cs2_video.txt idêntico' ([IO.File]::ReadAllText($video) -eq $textoVideo)
    [IO.File]::SetAttributes($video, 'ReadOnly'); $fsr = Find-Ajuste 'cs2fsr'; Enable-Ajuste $fsr
    Confirm-Que 'cs2_video.txt somente leitura: grava e continua travado' ((Get-EstadoAjuste $fsr) -eq 'ligado' -and (([IO.File]::GetAttributes($video) -band [IO.FileAttributes]::ReadOnly) -ne 0))
    Disable-Ajuste $fsr; [IO.File]::SetAttributes($video, 'Normal')
    Confirm-Que 'backup vazio no fim' ((Read-Backup).Count -eq 0)
    Confirm-Que 'desfazer sem backup dá erro' $(try { Disable-Ajuste $script:Catalogo[0]; $false } catch { $true })

    $dx = Find-Ajuste 'janela'; Enable-Ajuste $dx
    Confirm-Que 'preferência DirectX preserva as vizinhas' ((Read-Reg 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences' 'DirectXUserGlobalSettings') -match 'VRROptimizeEnable=0')
    Disable-Ajuste $dx

    # Trocar de plano entre aplicar e desfazer precisa devolver o valor ao plano certo
    $usb = Find-Ajuste 'usb'; $k = Get-ChaveOp @(Expand-Ops $usb)[0]
    $k2 = $k.Substring(0, $k.LastIndexOf('|')) + '|outro-plano'
    $o2 = Find-OpDoBackup $usb @(Expand-Ops $usb) $k2
    Confirm-Que 'energia: desfazer mira o plano do backup' ($o2.Plano -eq 'outro-plano')
    Confirm-Que 'backup adulterado não vira escrita' ($null -eq (Find-OpDoBackup $usb @(Expand-Ops $usb) 'Reg|HKLM:\SOFTWARE\Qualquer|X'))

    # ----- Casos do motor com ajustes inventados -----
    function New-AjTeste($id, $ops) { @{ Id = $id; Nome = $id; Texto = 't'; Pagina = 'windows'; Selo = 'testar'; Ops = @($ops) } }
    $fotoM = Get-Foto; $m = 'HKLM:\SOFTWARE\MbTeste'
    $script:Mem = @{ svc = 'Automatic' }; $script:Recusa = $false; $script:Depois = 0
    $ler = { param($o) $script:Mem[$o.N] }; $gravar = { param($o, $valor) if ($script:Recusa -and $valor -eq 'Disabled') { throw 'acesso negado' }; if ($null -eq $valor) { $script:Mem.Remove($o.N) } else { $script:Mem[$o.N] = $valor } }
    $t1 = New-AjTeste 't1' @(@{ T = 'Reg'; P = "$m\Perfil"; N = 'Rede'; K = 'DWord'; V = 4294967295 }, @{ T = 'Reg'; P = "$m\Perfil"; N = 'Prio'; K = 'DWord'; V = 6 })
    $t2 = New-AjTeste 't2' @(@{ T = 'Reg'; P = "$m\Perfil"; N = 'Rede'; K = 'DWord'; V = 4294967295 })
    $t3 = New-AjTeste 't3' @(@{ T = 'Reg'; P = "$m\Perfil"; N = 'Prio'; K = 'DWord'; V = 8 })
    $t4 = New-AjTeste 't4' @(@{ T = 'Reg'; P = "$m\Fundo\A\B"; N = ''; K = 'String'; V = '' })
    $t5 = New-AjTeste 't5' @(@{ T = 'Reg'; P = "$m\Perfil"; N = 'Rede'; K = 'DWord'; V = 1 }, @{ T = 'Func'; P = 'servico'; N = 'svc'; V = 'Disabled'; Ler = $ler; Gravar = $gravar }); $t5.Depois = { $script:Depois++ }
    $t6 = New-AjTeste 't6' @(@{ T = 'Reg'; P = "$m\Perfil"; N = 'Rede'; V = $null })
    $t7 = New-AjTeste 't7' @(@{ T = 'Reg'; P = "$m\Tipos"; N = 'Multi'; K = 'MultiString'; V = "a`nb" }, @{ T = 'Reg'; P = "$m\Tipos"; N = 'Exp'; K = 'String'; V = 'x' })
    Add-Modulo 'teste' @{ Ajustes = @($t1, $t2, $t3, $t4, $t5, $t6, $t7, @{ Id = 'ruim'; Nome = 'x' }, (New-AjTeste 'ruim2' @(@{ T = 'Reg'; P = 'HKCR:\x'; N = 'a'; K = 'DWord'; V = 1 }))); Acoes = @(@{ Id = 'ac'; Nome = 'ac'; Executar = { 'ok' } }, @{ Id = 'ac'; Nome = 'ac'; Executar = { 'ok' } }) }
    Confirm-Que 'módulo: malformados e repetidos ficam de fora' ($script:ErrosModulo.Count -eq 3 -and -not (Find-Ajuste 'ruim') -and -not (Find-Ajuste 'ruim2') -and $script:Acoes.Count -eq 1)

    Write-Reg "$m\Perfil" 'Rede' 'DWord' '10'; $foto1 = Get-Foto
    Enable-Ajuste $t1; Confirm-Que 'DWord FFFFFFFF grava e confere' ((Read-Reg "$m\Perfil" 'Rede') -eq '4294967295')
    Enable-Ajuste $t2; Disable-Ajuste $t1
    Confirm-Que 'chave dividida: desfazer um mantém o outro ligado' ((Get-EstadoAjuste $t2) -eq 'ligado')
    Disable-Ajuste $t2; Confirm-Que 'chave dividida: no fim volta o original do usuário' ((Get-Foto) -eq $foto1)
    Enable-Ajuste $t1; Enable-Ajuste $t3; Disable-Ajuste $t3
    Confirm-Que 'valores em conflito: desfazer o segundo devolve o do primeiro' ((Get-EstadoAjuste $t1) -eq 'ligado')
    Enable-Ajuste $t3; Disable-Ajuste $t1; Disable-Ajuste $t3; Confirm-Que 'valores em conflito: original no fim' ((Get-Foto) -eq $foto1)

    Enable-Ajuste $t4; Confirm-Que 'valor padrão vazio é aplicado' ((Get-EstadoAjuste $t4) -eq 'ligado')
    Disable-Ajuste $t4; Confirm-Que 'chaves criadas somem ao desfazer' (-not (Test-ChaveBruto "$m\Fundo"))

    Enable-Ajuste $t5; Confirm-Que 'Func: aplica' ($script:Mem.svc -eq 'Disabled' -and (Get-EstadoAjuste $t5) -eq 'ligado')
    Disable-Ajuste $t5; Confirm-Que 'Func: volta' ($script:Mem.svc -eq 'Automatic' -and (Get-Foto) -eq $foto1)
    $script:Recusa = $true; $erro = try { Enable-Ajuste $t5; '' } catch { "$_" }; $script:Recusa = $false
    Confirm-Que 'falha no meio: volta tudo sozinho e avisa' ($erro -match 'acesso negado' -and $erro -match 'Voltei tudo' -and (Get-Foto) -eq $foto1 -and -not (Read-Backup).Contains('t5'))
    Enable-Ajuste $t6; Confirm-Que 'V nulo apaga o valor' ($null -eq (Read-Reg "$m\Perfil" 'Rede')); Disable-Ajuste $t6; Confirm-Que 'V nulo: volta' ((Get-Foto) -eq $foto1)

    Write-Reg "$m\Tipos" 'Multi' 'MultiString' "um`ndois`ntrês"; Write-Reg "$m\Tipos" 'Exp' 'ExpandString' '%TEMP%\x'; $foto7 = Get-Foto
    Enable-Ajuste $t7; Disable-Ajuste $t7; Confirm-Que 'tipos: MultiString e ExpandString voltam com o tipo original' ((Get-Foto) -eq $foto7)
    $t2.Requisitos = { param($pc) $pc.Ok }; $script:Motor.Pc = @{ Ok = $false }
    Confirm-Que 'requisito não atendido: indisponível' ((Get-EstadoAjuste $t2) -eq 'indisponivel' -and $(try { Enable-Ajuste $t2; $false } catch { $true }))
    Confirm-Que 'nada sobra no backup' ((Read-Backup).Count -eq 0)
    foreach ($v in 'Rede') { Remove-RegBruto "$m\Perfil" $v }; foreach ($v in 'Multi', 'Exp') { Remove-RegBruto "$m\Tipos" $v }
    Confirm-Que 'casos do motor não deixam rastro' ((Get-Foto) -eq $fotoM)

    # Inicialização
    Write-Reg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' 'Programa X' 'String' 'C:\x.exe'
    $foto = Get-Foto; $i = @(Get-Inicializacao)[0]; Confirm-Que 'inicialização: começa ativa' $i.Ativo
    Set-Inicializacao $i $false; Confirm-Que 'inicialização: desliga' (-not @(Get-Inicializacao)[0].Ativo)
    Confirm-Que 'inicialização: achável pelo backup' ([bool](Find-Ajuste $i.Ajuste.Id))
    Set-Inicializacao @(Get-Inicializacao)[0] $true; Confirm-Que 'inicialização: volta' ((Get-Foto) -eq $foto)

    if ($noWindows) {
    # Limpeza: respeita idade e nunca atravessa junções
    $lixo = "$tmp\lixo"; $fora = "$tmp\fora"; New-Item -ItemType Directory $lixo, $fora, "$lixo\sub" | Out-Null
    foreach ($f in "$lixo\velho.tmp", "$lixo\sub\velho2.tmp", "$lixo\novo.tmp", "$fora\importante.txt") { Set-Content $f 'x' }
    foreach ($f in "$lixo\velho.tmp", "$lixo\sub\velho2.tmp", "$fora\importante.txt") { $x = Get-Item $f; $x.CreationTime = $x.LastWriteTime = (Get-Date).AddDays(-30) }
    New-Item -ItemType Junction -Path "$lixo\atalho" -Target $fora | Out-Null
    $nomes = @(Get-ArquivosLimpeza $lixo 2 | ForEach-Object { $_.Name } | Sort-Object)
    Confirm-Que 'limpeza: só arquivos velhos' (($nomes -join ',') -eq 'velho.tmp,velho2.tmp')
    Confirm-Que 'limpeza: junção na raiz é ignorada' (@(Get-ArquivosLimpeza "$lixo\atalho" 2).Count -eq 0)
    [IO.Directory]::Delete("$lixo\atalho")
    }

    # ----- Ponto de restauração obrigatório -----
    $script:Pts = @(); $script:Desl = $false; $script:Fez = 0; $gr = Find-Ajuste 'gravacao'; $f0 = Get-Foto
    function Get-ManutPontos { return $script:Pts }
    function Test-ManutProtecaoDesligada { return $script:Desl }
    function New-ManutPontoRestauracao([string]$Nome) { if ($script:Desl) { throw 'proteção desligada' }; $script:Fez++; $script:Pts = @([pscustomobject]@{ Numero = 9; Nome = $Nome; Data = (Get-Date) }) }
    $script:Motor.ExigePonto = $true; $erro = ''; try { Enable-Ajuste $gr } catch { $erro = $_.Exception.Message }
    Confirm-Que 'sem ponto, nada é mudado' ($erro -match 'ponto de restauração' -and (Get-Foto) -eq $f0 -and (Read-Backup).Count -eq 0)
    $script:Desl = $true; $r = Confirm-PontoSessao; Confirm-Que 'proteção desligada é dita' (-not $r.Ok -and $r.Desligada)
    $script:Desl = $false; $script:Pts = @([pscustomobject]@{ Numero = 1; Nome = 'velho'; Data = (Get-Date).AddHours(-30) }); $r = Confirm-PontoSessao; Confirm-Que 'ponto velho não vale: cria outro' ($r.Ok -and $r.Criado -and $script:Fez -eq 1)
    $r = Confirm-PontoSessao; Confirm-Que 'ponto de hoje vale, sem criar outro' ($r.Ok -and -not $r.Criado -and $script:Fez -eq 1)
    Enable-Ajuste $gr; Confirm-Que 'com ponto, aplica' ((Get-EstadoAjuste $gr) -eq 'ligado')
    $script:Motor.PontoAte = (Get-Date).AddMinutes(-1); Disable-Ajuste $gr; Confirm-Que 'desfazer nunca depende do ponto' ((Get-Foto) -eq $f0)
    $script:Motor.ExigePonto = $false

    # ----- Histórico -----
    Clear-Historico; Enable-Ajuste $gr; Disable-Ajuste $gr; try { Disable-Ajuste $gr } catch { }
    $h = @(Read-Historico); Confirm-Que 'histórico: ligar, desfazer e falha, o mais novo primeiro' ($h.Count -eq 3 -and -not $h[0].Ok -and $h[0].Detalhe -match 'backup' -and $h[1].Tipo -eq 'desfazer' -and $h[2].Tipo -eq 'ligar' -and $h[2].Nome -eq $gr.Nome)
    $arq = Get-ArquivoHistorico; $velha = '{"data":"' + (Get-Date).AddDays(-31).ToString('s') + '","tipo":"acao","nome":"velha","ok":true,"detalhe":""}'
    [IO.File]::WriteAllText($arq, "$velha`nlixo`n" + [IO.File]::ReadAllText($arq)); Confirm-Que 'histórico: linha velha ou estragada não aparece' (@(Read-Historico).Count -eq 3)
    Add-Historico 'acao' 'ação "com" aspas'; $h = @(Read-Historico); Confirm-Que 'histórico: guarda só 30 dias' ($h.Count -eq 4 -and $h[0].Nome -eq 'ação "com" aspas' -and -not ([IO.File]::ReadAllText($arq) -match 'velha|lixo'))
    $trava = [IO.File]::Open($arq, 'Open', 'Read', 'None'); Enable-Ajuste $gr; $foi = (Get-EstadoAjuste $gr) -eq 'ligado'; Disable-Ajuste $gr; $trava.Close(); Confirm-Que 'histórico travado não impede ligar nem desfazer' ($foi -and (Get-Foto) -eq $f0)

    # ----- Plano de energia criado por outro programa -----
    $guarda = $script:Motor.Falso['Plano|esquema|ativo']; $alheio = '12345678-0000-0000-0000-000000000001'; $script:Motor.Falso['Plano|esquema|ativo'] = $alheio
    $nome = "HKLM:\SYSTEM\CurrentControlSet\Control\Power\User\PowerSchemes\$alheio"; Write-Reg $nome 'FriendlyName' 'String' '@%SystemRoot%\system32\powrprof.dll,-15,Balanced'; Confirm-Que 'cópia do Equilibrado não conta como plano de desempenho' (-not (Test-PlanoForte))
    Write-Reg $nome 'FriendlyName' 'String' '@%SystemRoot%\system32\powrprof.dll,-19,Ultimate Performance'
    Confirm-Que 'modo de energia não é oferecido num plano de desempenho' ((Get-EstadoAjuste (Find-Ajuste 'modoenergia')) -eq 'indisponivel'); $script:Motor.Falso['Plano|esquema|ativo'] = $guarda

    $v = ConvertFrom-Vprof '[VProf] FPS: Avg=251.3, P1=98.2'
    Confirm-Que 'medição: lê média e P1' ($v.Media -eq 251.3 -and $v.P1 -eq 98.2)
    Confirm-Que 'medição: recusa texto solto' ($null -eq (ConvertFrom-Vprof 'nada aqui'))
    Add-Medicao 'a' $v; Add-Medicao 'b' $v; Confirm-Que 'medição: guarda as duas' (@(Read-Medicoes).Count -eq 2)
}
finally {
    if ($noWindows) { Remove-Item $raiz -Recurse -Force -ErrorAction SilentlyContinue }
    Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
"$($script:ok) passaram, $($script:falhas.Count) falharam"
if ($script:falhas.Count) { exit 1 }
