# Ensaio da interface: clica nos controles reais contra o registro e os dados de mentira de Dados.ps1. Chamado por GrabeBoost.ps1 -Captura ... -Ensaio.
$script:nOk = 0
function Confirm-Que([string]$nome, [bool]$c) { if ($c) { $script:nOk++ } else { $script:CodigoSaida = 1; Write-Host "FALHOU  $nome" } }
function Find-Botao($raizVisual, [string]$id, [string]$tag) {
    for ($i = 0; $i -lt [Windows.Media.VisualTreeHelper]::GetChildrenCount($raizVisual); $i++) {
        $f = [Windows.Media.VisualTreeHelper]::GetChild($raizVisual, $i)
        if ($f -is [Windows.Controls.Primitives.ButtonBase] -and $f.IsVisible -and $f.DataContext.Id -eq $id -and (-not $tag -or $f.Tag -eq $tag)) { return $f }
        $r = Find-Botao $f $id $tag; if ($r) { return $r }
    }
}
function Get-Linha([string]$id) { return @($ui.lstSecoes.ItemsSource | ForEach-Object { $_.Itens } | Where-Object { $_.Id -eq $id }) | Select-Object -First 1 }
function Invoke-Clique($botao) {
    if (-not $botao) { Confirm-Que 'botão existe' $false; return }
    if ($botao -is [Windows.Controls.Primitives.ToggleButton]) { $botao.SetCurrentValue([Windows.Controls.Primitives.ToggleButton]::IsCheckedProperty, [bool](-not $botao.IsChecked)) }
    $botao.RaiseEvent((New-Object Windows.RoutedEventArgs ([Windows.Controls.Primitives.ButtonBase]::ClickEvent, $botao))); Wait-Fila; Invoke-Pausa 60
}
function Step-Pagina([string]$p) { Show-Pagina $p; Wait-Fila; $janela.UpdateLayout(); Invoke-Pausa 60 }
function Invoke-Linha([string]$id, [string]$tag) { $janela.UpdateLayout(); Invoke-Clique (Find-Botao $ui.lstSecoes $id $tag) }
function Test-Ligada([string]$id) { return [bool](Find-Botao $ui.lstSecoes $id).IsChecked }

Confirm-Que 'catálogo dos módulos chegou à tela' ($script:Catalogo.Count -gt 120 -and $script:Acoes.Count -gt 20)
Confirm-Que 'resumo do Início' ($ui.txtResumo.Text -match 'ajuste')
Confirm-Que 'nenhum estado ficou em leitura' (-not @($script:Estados.Values | Where-Object { $_ -eq 'lendo' }).Count)
foreach ($p in $script:Paginas) { Step-Pagina $p.Id; Confirm-Que "página $($p.Id) tem conteúdo" (@($ui.lstSecoes.ItemsSource).Count -gt 0 -and $ui.txtVazio.Visibility -eq 'Collapsed') }
$todas = @(foreach ($p in $script:Paginas) { Step-Pagina $p.Id; $ui.lstSecoes.ItemsSource | ForEach-Object { $_.Itens } | ForEach-Object { $_.Id } })
Confirm-Que 'todo ajuste visível aparece em alguma página' (-not @($script:Estados.Keys | Where-Object { $script:Estados[$_] -and $todas -notcontains $_ }).Count)

# Ponto de restauração: sem ele nada muda; com a proteção desligada, a tela oferece ligar
$desl = Join-Path $script:Motor.Dados 'desligada.txt'; [IO.File]::WriteAllText($desl, '1')
Step-Pagina 'tweaks'; Confirm-Que 'chave começa desligada' (-not (Test-Ligada 'gravacao'))
$script:RespostaDialogo = $false; $script:UltimoDialogo = ''; Invoke-Linha 'gravacao'
Confirm-Que 'sem ponto, nada muda e a tela explica' ($script:UltimoDialogo -match 'Proteção do Sistema' -and $null -eq (Read-Reg 'HKCU:\System\GameConfigStore' 'GameDVR_Enabled') -and -not (Test-Ligada 'gravacao') -and -not $script:Mudando.Count)
$script:RespostaDialogo = $true; Invoke-Linha 'gravacao'
Confirm-Que 'ligar a proteção continua o que foi pedido' (-not (Test-Path -LiteralPath $desl) -and $script:PontoAte -gt (Get-Date))
Step-Pagina 'backup'; Confirm-Que 'um só ponto foi criado' (@((Get-Extra 'pontos').Pontos | Where-Object { $_.Nome -eq 'Antes do Grabe Boost' }).Count -eq 1); Step-Pagina 'tweaks'

# Ligar e desfazer um ajuste
Confirm-Que 'clique grava no registro' ((Read-Reg 'HKCU:\System\GameConfigStore' 'GameDVR_Enabled') -eq '0')
Confirm-Que 'chave ligada só depois de reler' (Test-Ligada 'gravacao')
Step-Pagina 'backup'; Invoke-Linha 'volta:gravacao'
Confirm-Que 'Desfazer remove o valor criado' ($null -eq (Read-Reg 'HKCU:\System\GameConfigStore' 'GameDVR_Enabled'))

# Recomendados e Desfazer tudo
Step-Pagina 'inicio'; Invoke-Clique $ui.btRecomendados; $f = @((Read-Backup).Keys)
Confirm-Que 'recomendados aplicados' ($f -contains 'gravacao' -and $f -contains 'p2p' -and ($f -contains 'janela') -ne [bool]$script:Falso10)   # no Windows 10 este não existe
Confirm-Que 'arriscado nunca entra nos recomendados' (-not @($script:Catalogo | Where-Object { $_.Risco -eq 'arriscado' -and $f -contains $_.Id }).Count)
Confirm-Que 'o que já estava certo não ganha backup' ($f -notcontains 'modojogo')
Step-Pagina 'backup'; Invoke-Linha 'feitos' '1'
Confirm-Que 'Desfazer tudo esvazia o backup' ((Read-Backup).Count -eq 0)

# Arriscado pede confirmação, e Cancelar não aplica
Step-Pagina 'tweaks'; $r = $script:Catalogo | Where-Object { $_.Risco -eq 'arriscado' -and $script:Estados[$_.Id] -eq 'desligado' } | Select-Object -First 1
$script:RespostaDialogo = $false; $script:UltimoDialogo = ''; Invoke-Linha $r.Id
Confirm-Que 'arriscado mostra o aviso' ($script:UltimoDialogo -match 'Ligar mesmo assim' -and $script:UltimoDialogo.Contains($r.Nome))
Confirm-Que 'Cancelar não aplica e a chave volta' ((Read-Backup).Count -eq 0 -and -not (Test-Ligada $r.Id)); $script:RespostaDialogo = $true

# Falha: a chave volta sozinha
$bk = $script:Motor.Backup; Invoke-Linha 'widgets'; Invoke-Linha 'widgets'
$trava = [IO.File]::Open($bk, 'Open', 'Read', 'Read'); Invoke-Linha 'widgets'
Confirm-Que 'sem backup gravado, nada é aplicado' (-not (Test-Ligada 'widgets')); $trava.Close()

# Filtros e busca
$ui.fArriscados.IsChecked = $true; Invoke-Pausa 60; $v = @($ui.lstSecoes.ItemsSource | ForEach-Object { $_.Itens })
Confirm-Que 'filtro Arriscados' ($v.Count -and -not @($v | Where-Object { $_.Selo -notmatch 'Arriscado' }).Count)
$ui.fTodos.IsChecked = $true; $ui.cxBusca.Text = 'mouse'; Invoke-Pausa 400; Confirm-Que 'busca encontra' ([bool](Get-Linha 'mouse') -and -not (Get-Linha 'widgets'))
$ui.cxBusca.Text = 'zzzz'; Invoke-Pausa 400; Confirm-Que 'busca vazia avisa' ($ui.txtVazio.Visibility -eq 'Visible'); $ui.cxBusca.Text = ''; Invoke-Pausa 400

# Início com o Windows: liga na primeira abertura, avisa uma vez e nunca religa o que a pessoa desligou
$script:Tela.bandeja = $false; $falha = Join-Path $script:Motor.Dados 'inicio-falha.txt'; [IO.File]::WriteAllText($falha, '1'); $script:UltimoDialogo = ''
Request-InicioPadrao; Wait-Fila; Confirm-Que 'falha ao ligar o início não trava nem abre diálogo, e tenta na próxima' (-not $script:UltimoDialogo -and -not $script:Tela.inicioDecidido -and $ui.txtStatus.Text -match 'Não consegui' -and -not $script:Mudando.Count); [IO.File]::Delete($falha)
$script:RespostaDialogo = $true; Request-InicioPadrao; Wait-Fila; Step-Pagina 'modojogo'
Confirm-Que 'primeira abertura liga o início e a bandeja, e avisa' ($script:UltimoDialogo -match 'junto com o Windows' -and $script:UltimoDialogo -match 'tarefa agendada' -and $script:UltimoDialogo -match 'Program Files' -and (Test-Ligada 'res:inicio') -and (Read-Tela).bandeja -and (Read-Tela).inicioDecidido)
$script:UltimoDialogo = ''; Request-InicioPadrao; Wait-Fila; Confirm-Que 'o aviso aparece uma vez só' (-not $script:UltimoDialogo)
Invoke-Linha 'res:inicio'; Request-InicioPadrao; Wait-Fila; Confirm-Que 'desligado pela pessoa fica desligado' (-not (Test-Ligada 'res:inicio') -and -not $script:UltimoDialogo)
Set-Tela @{ inicioDecidido = $false }; Request-InicioPadrao; Wait-Fila; Confirm-Que 'quem desligou na versão anterior também não é religado' (-not (Test-Ligada 'res:inicio') -and -not $script:UltimoDialogo -and $script:Tela.inicioDecidido)
Add-Historico 'acao' 'Abrir com o Windows' $true ''; Set-Tela @{ inicioDecidido = $false; bandeja = $false }; $script:RespostaDialogo = $false; Request-InicioPadrao; Wait-Fila
Confirm-Que 'Desligar no aviso desfaz os dois' ($script:UltimoDialogo -match 'junto com o Windows' -and -not (Test-Ligada 'res:inicio') -and -not (Read-Tela).bandeja -and (Read-Tela).inicioDecidido)
$script:UltimoDialogo = ''; Invoke-Linha 'mj:ativo'; Confirm-Que 'Modo Jogo avisa que não volta sozinho depois de reiniciar' ($script:UltimoDialogo -match 'Depois de reiniciar' -and $script:Mj.Ativo -and -not (Test-Ligada 'res:inicio') -and (Get-Linha 'mj:ativo').Aviso -match 'antes de jogar')
$script:RespostaDialogo = $true; Invoke-Linha 'mj:ativo'; Invoke-Linha 'mj:ativo'; Confirm-Que 'e liga o início se a pessoa aceitar' ($script:Mj.Ativo -and (Test-Ligada 'res:inicio') -and -not (Get-Linha 'mj:ativo').Aviso); Invoke-Linha 'mj:ativo'; Invoke-Linha 'res:inicio'

# Modo Jogo: escolha não aplica nada; com jogo aberto liga, com jogo fechado devolve
Step-Pagina 'modojogo'; Invoke-Linha 'mj-gpu'
Confirm-Que 'escolha salva sem mexer no Windows' (-not (Test-Ligada 'mj-gpu') -and (Read-Backup).Count -eq 0); Invoke-Linha 'mj-gpu'
$script:RespostaDialogo = $false; Invoke-Linha 'mj:ativo'; $script:RespostaDialogo = $true; Confirm-Que 'chave geral liga' ($script:Mj.Ativo -and (Test-Ligada 'mj:ativo'))
$jogo = Join-Path $script:Motor.Dados 'jogo.txt'; [IO.File]::WriteAllText($jogo, '1'); Request-Passo; Wait-Fila; Invoke-Pausa 60
Confirm-Que 'jogo abriu: ajustes valendo' ($script:Passo.Jogo -eq 'Counter-Strike 2' -and @($script:Passo.Ligados).Count -gt 2 -and (Get-Linha 'mj-gpu').Valor -eq 'Valendo agora')
Step-Pagina 'backup'; Confirm-Que 'o que o Modo Jogo liga não tem botão de desfazer' ((Get-Linha 'volta:mj-gpu').Tipo -eq 'leitura'); Step-Pagina 'modojogo'
[IO.File]::Delete($jogo); 1..3 | ForEach-Object { Request-Passo; Wait-Fila; Invoke-Pausa 60 }
Confirm-Que 'jogo fechou: tudo voltou' (-not $script:Passo.Jogo -and -not @($script:Passo.Ligados).Count -and (Read-Backup).Count -eq 0)
[IO.File]::WriteAllText($jogo, '1'); Request-Passo; Wait-Fila; Invoke-Pausa 60; $ligou = @($script:Passo.Ligados).Count; $fechou = @{ Sim = $false }; $janela.Add_Closed({ $fechou.Sim = $true }.GetNewClosure())

# CS2: diferença antes de aplicar, conta e checklist
Step-Pagina 'cs2'; $script:UltimoDialogo = ''; Invoke-Linha 'cs2-video-pro'
Confirm-Que 'preset mostra antes e depois' ($script:UltimoDialogo -match '>' -and (Test-Ligada 'cs2-video-pro')); Invoke-Linha 'cs2-video-pro'
Invoke-Linha 'conta:1002'; Confirm-Que 'troca de conta' ((Get-Extra 'cs2').Conta -eq '1002')
$ui.cxVprof.Text = '[VProf] FPS: Avg=200.0, P1=80.0'; Invoke-Clique $ui.btMedir; $ui.cxRotulo.Text = 'Depois'; $ui.cxVprof.Text = '[VProf] FPS: Avg=210.0, P1=88.0'; Invoke-Clique $ui.btMedir
$med = @($ui.lstMedicoes.ItemsSource); Confirm-Que 'medição compara com a primeira' ($med.Count -eq 2 -and $med[1].TextoA -match '\+5[.,]0%' -and $med[1].TextoB -match '\+10[.,]0%')

# Limpeza: mostra a lista antes e entrega a mesma prévia
Step-Pagina 'limpeza'; Invoke-Linha 'limpar:lixeira'; Confirm-Que 'marcar muda a seleção' $script:Marcados['limpar:lixeira']
$script:UltimoDialogo = ''; Invoke-Linha 'arquivos' '1'
Confirm-Que 'limpeza mostra a lista antes' ($script:UltimoDialogo -match 'Lixeira' -and $script:UltimoDialogo -match 'Não dá para recuperar'); Confirm-Que 'limpeza terminou' ($ui.txtStatus.Text -match 'liberados')
Invoke-Linha 'reg:fonts'; $script:UltimoDialogo = ''; Invoke-Linha 'registro' '1'; Confirm-Que 'registro mostra a lista antes' ($script:UltimoDialogo -match 'Fonte antiga')

# Drivers, apps, DNS, jogos e BIOS
Step-Pagina 'drivers'; Invoke-Linha 'novos' '1'; Confirm-Que 'busca de driver lista' ([bool](Get-Linha 'driver:00000000-0000-0000-0000-000000000001|1'))
Step-Pagina 'apps'; $d = @($script:Inicio)[0].Ajuste.Id; Invoke-Linha $d; Confirm-Que 'inicialização desliga' (-not (Test-Ligada $d)); Invoke-Linha $d; Confirm-Que 'inicialização religa' (Test-Ligada $d)
Step-Pagina 'utilitarios'; Invoke-Linha 'g:DNS' '1'; Confirm-Que 'medição de DNS aparece' (@($ui.lstSecoes.ItemsSource | Where-Object { $_.Id -eq 'dnsres' }).Count -eq 1)
$script:RespostaTeste = '9.9.9.9 149.112.112.112'; Invoke-Linha 'g:DNS' '2'; Confirm-Que 'DNS personalizado guardado' (Test-Path -LiteralPath (Join-Path $script:Motor.Dados 'dns-personalizado.json'))
Step-Pagina 'jogos'; $script:RespostaTeste = 'C:\Jogos\outro.exe'; Invoke-Linha 'jogo:novo'; Confirm-Que 'jogo novo aparece' ([bool](Get-Linha 'jogo-dpi:C:\Jogos\outro.exe'))
Step-Pagina 'bios'; $script:UltimoDialogo = ''; Invoke-Linha 'bios' '1'; Confirm-Que 'reinício na BIOS pergunta antes' ($script:UltimoDialogo -match 'Reiniciar na BIOS')
Step-Pagina 'config'; $era = $script:Tela.bandeja; Invoke-Linha 'cfg:bandeja'; Confirm-Que 'preferência salva' ((Read-Tela).bandeja -ne $era); Invoke-Linha 'cfg:bandeja'
$script:UltimoDialogo = ''; Invoke-Linha 'res:inicio'; Confirm-Que 'abrir com o Windows explica, liga e passa a fechar para a bandeja' ($script:UltimoDialogo -match 'Program Files' -and (Test-Ligada 'res:inicio') -and $script:Tela.bandeja)
$janela.Close(); Invoke-Pausa 100; Confirm-Que 'fechar esconde em vez de sair' (-not $janela.IsVisible -and $script:Sinc.Pausa -and -not $script:PodeFechar)
Show-Janela; Invoke-Pausa 200; Confirm-Que 'a janela volta' ($janela.IsVisible -and -not $script:Sinc.Pausa)
Invoke-Linha 'res:inicio'; Confirm-Que 'abrir com o Windows desliga' (-not (Test-Ligada 'res:inicio'))
Step-Pagina 'drivers'; Invoke-Linha 'nvidia' '1'; Confirm-Que 'driver da NVIDIA aparece com botão' ((Get-Linha 'nv:pagina').Nome -match '621.47')
Step-Pagina 'modojogo'; Confirm-Que 'avisa para usar um só Modo Jogo, sem citar marca' (@($ui.lstSecoes.ItemsSource | Where-Object { $_.Id -eq 'geral' })[0].Nota -match 'outro otimizador')
$hist = @(Read-Historico 500); Confirm-Que 'histórico tem ajuste, limpeza e partida' (@($hist | Where-Object { $_.Tipo -eq 'ligar' }).Count -gt 3 -and @($hist | Where-Object { $_.Tipo -eq 'limpeza' }).Count -and @($hist | Where-Object { $_.Nome -match 'abriu' }).Count)
Step-Pagina 'backup'; Confirm-Que 'histórico aparece em Backup' (@(($ui.lstSecoes.ItemsSource | Where-Object { $_.Id -eq 'historico' }).Itens).Count -gt 5); $script:RespostaDialogo = $true; Invoke-Linha 'historico' '1'; Confirm-Que 'limpar o histórico' (-not @(Read-Historico).Count)

# Diálogo de verdade: abre, responde pelo botão e fecha. Um aviso no meio espera a vez.
$guarda = $Captura; $Captura = ''; $clica = { $ui.dlgSim.RaiseEvent((New-Object Windows.RoutedEventArgs ([Windows.Controls.Primitives.ButtonBase]::ClickEvent, $ui.dlgSim))) }
$script:Vistos = @(); $rel = New-Object Windows.Threading.DispatcherTimer; $rel.Interval = [timespan]::FromMilliseconds(120); $script:Passada = 0
$rel.Add_Tick({ $script:Passada++; if ($script:Passada -eq 1) { Show-Aviso 'segundo' 'Segundo' } elseif ($ui.camada.Visibility -eq 'Visible') { $script:Vistos += $ui.dlgTitulo.Text; & $clica } else { $rel.Stop() } }); $rel.Start()
$resp = Show-Dialogo 'Primeiro' 'Texto' 'Sim' 'Não'; Invoke-Pausa 600; $Captura = $guarda
Confirm-Que 'diálogos em fila, um por vez' ($resp -and ($script:Vistos -join ',') -eq 'Primeiro,Segundo' -and $ui.camada.Visibility -eq 'Collapsed')

# Fechar com o jogo aberto devolve tudo antes de sair
$relPasso.Stop(); $script:Tela.bandeja = $true; Close-Tudo; Wait-Fila; Invoke-Pausa 200
Confirm-Que 'fechar devolve o Modo Jogo' ($ligou -gt 2 -and $fechou.Sim -and -not @((Read-Backup).Keys | Where-Object { $_ -like 'mj-*' }).Count)
Write-Host "Ensaio: $script:nOk passaram$(if ($script:CodigoSaida) { ', houve falhas' } else { ', 0 falharam' })"
