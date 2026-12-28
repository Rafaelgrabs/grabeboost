# Só desenvolvimento. Abre a janela real fora da área visível, sem tomar o foco, e salva uma imagem de cada página.
# Chamado por GrabeBoost.ps1 -Captura <pasta>. Com -Ensaio, clica nos controles em vez de fotografar.
$script:CodigoSaida = 0; $ui.pagina.Background = '#11161B'
[void][IO.Directory]::CreateDirectory($Captura)
$script:Motor.Admin = $true   # só para as chaves aparecerem ativas na imagem; sem -RaizTeste nada é clicado

function Invoke-Pausa([int]$ms) {
    $q = New-Object Windows.Threading.DispatcherFrame; $r = New-Object Windows.Threading.DispatcherTimer
    $r.Interval = [timespan]::FromMilliseconds($ms); $r.Tag = $q; $r.Add_Tick({ param($s, $e) $s.Stop(); $s.Tag.Continue = $false }); $r.Start()
    [Windows.Threading.Dispatcher]::PushFrame($q)
}
function Wait-Fila { do { Invoke-Pausa 60 } while ($script:Atual -or $script:Fila.Count -or $script:Fins) }
function Save-Imagem([string]$nome, $elem = $ui.raiz) {
    $elem.UpdateLayout(); $w = [int]$elem.ActualWidth; $h = [int]$elem.ActualHeight
    $bmp = New-Object Windows.Media.Imaging.RenderTargetBitmap $w, $h, 96, 96, ([Windows.Media.PixelFormats]::Pbgra32); $bmp.Render($elem)
    $enc = New-Object Windows.Media.Imaging.PngBitmapEncoder; $enc.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($bmp))
    $fs = [IO.File]::Create((Join-Path $Captura "$nome.png")); $enc.Save($fs); $fs.Close()
}

$janela.WindowStartupLocation = 'Manual'; $janela.Left = -6000; $janela.Top = 0; $janela.ShowActivated = $false; $janela.ShowInTaskbar = $false
$janela.Show(); Invoke-Pausa 200; Save-Imagem 'abrindo'; $tempo = [Diagnostics.Stopwatch]::StartNew(); Wait-Fila; "leitura inicial: $($tempo.ElapsedMilliseconds) ms"; Invoke-Pausa 200

if ($Ensaio) { . "$Pasta\testes\Ensaio.ps1"; $script:PodeFechar = $true; $janela.Close(); return }

for ($i = 0; $i -lt 60; $i++) { Update-Uso; Invoke-Pausa 25 }   # amostras reais, só que mais juntas que no uso normal
foreach ($p in $script:Paginas) {
    $tempo.Restart(); Show-Pagina $p.Id; $janela.UpdateLayout(); $ms = $tempo.ElapsedMilliseconds; Wait-Fila; $ui.aviso.Visibility = 'Collapsed'; Invoke-Pausa 80; Save-Imagem $p.Id
    "$($p.Id): $ms ms, $(@($ui.lstSecoes.ItemsSource | ForEach-Object { $_.Itens }).Count) linhas"
    if ($ui.rolagem.ScrollableHeight -gt 40) { Save-Imagem "$($p.Id)-inteira" $ui.pagina }
}
Show-Pagina 'inicio'
Set-Dialogo 'Aplicar 5 ajustes?' "Desligar gravação do Game Bar`nNão enviar atualizações para outros PCs`nOtimizações para jogos em janela`n`nTudo pode ser desfeito em Backup." 'Aplicar' 'Cancelar'; Invoke-Pausa 60; Save-Imagem 'dialogo'
$ui.camada.Visibility = 'Collapsed'; Set-Status 'Recomendados aplicados e conferidos.'; Invoke-Pausa 60; Save-Imagem 'aviso'
"Capturas em $Captura"
$script:PodeFechar = $true; $janela.Close()
