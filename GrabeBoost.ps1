# Grabe Boost: janela. O motor fica em nucleo\Motor.ps1, os ajustes em nucleo\Catalogo.ps1 e modulos\, as páginas em nucleo\Paginas.ps1,
# o que cada página mostra em nucleo\Secoes.ps1 e o desenho em nucleo\Tela.xaml. Nenhum ajuste é escrito aqui.
param(
    [string]$Sid,            # usuário que abriu o app, preenchido na elevação
    [switch]$DesfazerTudo,   # desfaz tudo sem abrir a interface
    [switch]$Escondido,      # aberto pela tarefa do Windows: começa na bandeja, sem janela
    [string]$Captura,        # só desenvolvimento: salva imagens das páginas nesta pasta, com a janela fora da tela
    [string]$RaizTeste,      # só desenvolvimento, com -Captura: usa este registro de mentira
    [switch]$Ensaio,         # só desenvolvimento, com -RaizTeste: ensaia os cliques em vez de fotografar
    [string]$Preparo         # só desenvolvimento, com -Captura: script carregado depois do motor (dados e módulos de mentira)
)
# Aberto sozinho e como administrador: só carrega módulos das pastas do Windows, nunca das do usuário.
if ($Escondido) { $env:PSModulePath = [Environment]::SystemDirectory + '\WindowsPowerShell\v1.0\Modules;' + [Environment]::GetFolderPath('ProgramFiles') + '\WindowsPowerShell\Modules' }
$ErrorActionPreference = 'Stop'
$NomeApp = 'Grabe Boost'
$Pasta = $PSScriptRoot
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms, System.Drawing

$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $Sid) { $Sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value }
if ($Escondido -and -not $admin) { exit }   # sozinho, nunca pede permissão
# Se o app já está aberto como administrador, talvez escondido na bandeja, este só pede para ele aparecer. Assim o atalho não pede permissão à toa.
$NomeAviso = 'Local\GrabeBoost.Mostrar'
function Send-Mostrar {
    $e = $null
    try { if ([Threading.EventWaitHandle]::TryOpenExisting($NomeAviso, [ref]$e)) { [void]$e.Set(); $e.Close(); return $true } }
    catch {
        # Um usuário comum só tem direito de avisar, e o .NET Framework precisa que isso seja dito.
        try { $e = [Threading.EventWaitHandle]::OpenExisting($NomeAviso, [Security.AccessControl.EventWaitHandleRights]::Modify); [void]$e.Set(); $e.Close(); return $true } catch { }
    }
    return $false
}
# A versão nova não pode só mostrar a antiga que ficou na bandeja: ela pede para a antiga sair. Esse pedido só administrador consegue fazer.
. "$Pasta\nucleo\Residente.ps1"
$NomeSair = 'Local\GrabeBoost.Sair'
$Versao = Get-ResVersao $Pasta
function Test-AbertaAntiga {
    $d = 'MeuBoost', 'GrabeBoost' | ForEach-Object { Join-Path $env:ProgramData $_ } | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1   # a mesma escolha de Initialize-Motor
    return -not $d -or (Read-ResVersao (Join-Path $d 'aberta.txt')) -lt $Versao
}
function Send-Sair { $e = $null; try { if ([Threading.EventWaitHandle]::TryOpenExisting($NomeSair, [ref]$e)) { [void]$e.Set(); $e.Close(); return $true } } catch { }; return $false }
if (-not $admin -and -not $Captura -and -not $DesfazerTudo -and -not (Test-AbertaAntiga) -and (Send-Mostrar)) { exit }
if (-not $admin -and -not $Captura) {
    $a = "-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File `"$PSCommandPath`" -Sid $Sid"
    if ($DesfazerTudo) { $a += ' -DesfazerTudo' }
    try { Start-Process powershell.exe -Verb RunAs -WindowStyle Hidden -ArgumentList $a; exit }
    catch {
        if ($DesfazerTudo) { [Windows.MessageBox]::Show('Preciso de permissão de administrador para desfazer os ajustes.', $NomeApp) | Out-Null; exit 1 }
        # UAC recusado: segue em modo leitura
    }
}

. "$Pasta\nucleo\Motor.ps1"
. "$Pasta\nucleo\Catalogo.ps1"
. "$Pasta\nucleo\Paginas.ps1"
if (($RaizTeste -or $Preparo) -and -not $Captura) { throw '-RaizTeste e -Preparo só funcionam junto com -Captura.' }
$DadosTeste = if ($RaizTeste) { Join-Path $Captura 'dados' } else { '' }
Initialize-Motor -Sid $Sid -PastaDados $DadosTeste -RaizTeste $RaizTeste
if ($Preparo) { . $Preparo }
# Windows antigo demais: não abre. Desfazer continua permitido.
if (-not $Captura -and -not $DesfazerTudo) {
    $motivo = Get-MotivoWindows ([int](Read-Reg 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' 'CurrentBuildNumber'))
    if ($motivo) { if (-not $Escondido) { [Windows.MessageBox]::Show($motivo, $NomeApp) | Out-Null }; exit }
}

# A janela é uma só, e "Desfazer tudo" não pode gravar junto com ela.
# Mesmo nome da versão antiga (MeuBoost), de propósito: as duas usam o mesmo backup e não podem ficar abertas juntas.
$mutex = New-Object Threading.Mutex $false, 'Local\MeuBoost'
if (-not $Captura) {
    $livre = $false; try { $livre = $mutex.WaitOne(0) } catch [Threading.AbandonedMutexException] { $livre = $true }
    if (-not $livre -and ($Escondido -or (-not $DesfazerTudo -and -not (Test-AbertaAntiga) -and (Send-Mostrar)))) { exit }
    if (-not $livre -and $admin -and (Send-Sair)) { try { $livre = $mutex.WaitOne(30000) } catch [Threading.AbandonedMutexException] { $livre = $true } }
    if (-not $livre) { [Windows.MessageBox]::Show("O Grabe Boost já está aberto$(if (-not $DesfazerTudo) { ', talvez em outra versão' }). Se ele está na bandeja, ao lado do relógio, clique no ícone com o botão direito e escolha Sair. Depois abra de novo.", $NomeApp) | Out-Null; exit }
    if ($admin -and -not $DesfazerTudo) { try { [void][IO.Directory]::CreateDirectory($script:Motor.Dados); [IO.File]::WriteAllText((Join-Path $script:Motor.Dados 'aberta.txt'), "$Versao") } catch { } }
}
if ($DesfazerTudo) {
    . "$Pasta\nucleo\Integracao.ps1"
    $falhas = @(Start-Integracao -SoDesfazer)
    foreach ($id in @((Read-Backup).Keys)) { try { $a = Find-Ajuste $id; if (-not $a) { throw 'este ajuste não existe mais no app.' }; Disable-Ajuste $a } catch { $falhas += "$id`: $($_.Exception.Message)" } }
    $msg = if ($falhas) { "Alguns itens não voltaram:`n`n" + ($falhas -join "`n") } else { 'Tudo voltou ao que era antes do Grabe Boost. Reinicie o PC para concluir.' }
    [Windows.MessageBox]::Show($msg, $NomeApp) | Out-Null; exit
}

# ---------- Peças da tela ----------
if (-not ('MBTela.Peca' -as [type])) {
    $refs = @([Windows.Controls.Panel], [Windows.UIElement], [Windows.DependencyObject], [Xaml.XamlReader] | ForEach-Object { $_.Assembly.Location })
    if ($PSVersionTable.PSVersion.Major -ge 6) { $refs += 'System.Runtime', 'System.ObjectModel', 'System.Collections', 'netstandard' | ForEach-Object { [Reflection.Assembly]::Load($_).Location } }   # só nos testes
    Add-Type -ReferencedAssemblies $refs -TypeDefinition @'
using System;
using System.ComponentModel;
using System.Windows;
using System.Windows.Controls;
namespace MBTela {
    public class Aviso : INotifyPropertyChanged {
        public event PropertyChangedEventHandler PropertyChanged;
        protected void Avisar(string n) { if (PropertyChanged != null) PropertyChanged(this, new PropertyChangedEventArgs(n)); }
        public void Copiar(object o) { foreach (var p in GetType().GetProperties()) p.SetValue(this, p.GetValue(o, null), null); Avisar(null); }
    }
    // Uma linha de qualquer página
    public class Peca : Aviso {
        public Peca() { Tipo = "leitura"; Texto = ""; Aviso = ""; Extra = ""; Selo = ""; Acao = ""; Acao2 = ""; Marca = ""; Valor = ""; Pode = true; }
        public string Id { get; set; }
        public string Tipo { get; set; }
        public string Nome { get; set; }
        public string Texto { get; set; }
        public string Aviso { get; set; }
        public string Extra { get; set; }
        public string Selo { get; set; }
        public string SeloCor { get; set; }
        public string Valor { get; set; }
        public string ValorCor { get; set; }
        public string Acao { get; set; }
        public string Acao2 { get; set; }
        public string Marca { get; set; }
        public string TextoA { get; set; }
        public string TextoB { get; set; }
        public double A { get; set; }
        public double B { get; set; }
        public object Imagem { get; set; }
        public bool Ligado { get; set; }
        public bool Pode { get; set; }
        public bool Ocupado { get; set; }
        // Mostra "conferindo" sem fingir que o ajuste já valeu: Ligado só muda quando o motor relê.
        public void Conferir() { Ocupado = true; Avisar("Ocupado"); Avisar("Ligado"); }
        public void Mudou() { Avisar(null); }
    }
    public class Secao : Aviso {
        public Secao() { Nota = ""; Acao = ""; Acao2 = ""; Pode = true; Minimo = 400; }
        public string Id { get; set; }
        public string Nome { get; set; }
        public string Nota { get; set; }
        public string Acao { get; set; }
        public string Acao2 { get; set; }
        public bool Pode { get; set; }
        public double Minimo { get; set; }
        public Peca[] Itens { get; set; }
    }
    public class Medidor : Aviso {
        public string Nome { get; set; }
        public string Valor { get; set; }
        public string Dica { get; set; }
        public object Pontos { get; set; }
        public void Mudou() { Avisar(null); }
    }
    // Grade que decide quantas colunas cabem. Cada fileira tem a altura da peça mais alta dela, e não da página toda.
    public class Grade : Panel {
        const double Vao = 8;
        public static void Instalar(ResourceDictionary r) { r["PainelGrade"] = new ItemsPanelTemplate(new FrameworkElementFactory(typeof(Grade))); }
        int cols = 1; double larg; double[] alt = new double[0];
        double Minimo() { var s = DataContext as Secao; return s == null ? 400 : s.Minimo; }
        protected override Size MeasureOverride(Size d) {
            double w = double.IsInfinity(d.Width) ? 1000 : d.Width; int n = InternalChildren.Count;
            cols = Math.Max(1, (int)((w + Vao) / (Minimo() + Vao))); larg = Math.Max(0, (w - Vao * (cols - 1)) / cols);
            alt = new double[(n + cols - 1) / cols]; double h = 0;
            for (int i = 0; i < n; i++) { InternalChildren[i].Measure(new Size(larg, double.PositiveInfinity)); alt[i / cols] = Math.Max(alt[i / cols], InternalChildren[i].DesiredSize.Height); }
            for (int i = 0; i < alt.Length; i++) h += alt[i] + (i > 0 ? Vao : 0);
            return new Size(w, h);
        }
        protected override Size ArrangeOverride(Size f) {
            double y = 0;
            for (int i = 0; i < InternalChildren.Count; i++) { int c = i % cols; if (i > 0 && c == 0) y += alt[i / cols - 1] + Vao; InternalChildren[i].Arrange(new Rect(c * (larg + Vao), y, larg, alt[i / cols])); }
            return f;
        }
    }
}
'@
}

[MB.Nativo]::Identidade('GrabeBoost.App')   # ícone próprio na barra de tarefas, separado do PowerShell
$xaml = [IO.File]::ReadAllText("$Pasta\nucleo\Tela.xaml")
$janela = [Windows.Markup.XamlReader]::Parse($xaml)
[MBTela.Grade]::Instalar($janela.Resources)
$ui = @{}
foreach ($achado in [regex]::Matches($xaml, 'x:Name="(\w+)"')) { $n = $achado.Groups[1].Value; $elem = $janela.FindName($n); if ($elem) { $ui[$n] = $elem } }
$janela.Title = $NomeApp; $ui.txtMarca.Text = $NomeApp
if (Test-Path "$Pasta\recursos\GrabeBoost.ico") { $janela.Icon = [Windows.Media.Imaging.BitmapFrame]::Create([uri]"$Pasta\recursos\GrabeBoost.ico") }
# ToString de Geometry usa a vírgula do idioma: os desenhos entram como texto invariável
foreach ($n in 'btMin', 'btMax', 'btFechar') { $ui[$n].Tag = [Windows.Media.Geometry]::Parse([string]$ui[$n].Tag) }

$script:Pag = 'inicio'; $script:Dados = $null; $script:Estados = @{}; $script:Avisos = @{}; $script:Inicio = @(); $script:Tamanhos = @{}; $script:Marcados = @{}
$script:Mudando = @{}      # id -> fila | reler: a chave fica em "conferindo" até o motor reler
$script:Medidas = @{}      # id da ação -> texto de Medir
$script:Extra = @{}        # leitura feita ao abrir a página -> @{ Estado = lendo | ok | erro; Dados; Erro }
$script:Listas = @{ Limpeza = @() }; $script:Mj = @{ Ativo = $false }; $script:Passo = @{ Jogo = $null; Ligados = @(); Falhas = @{} }; $script:Sobras = $null; $script:DnsMedido = $null; $script:Togs = $null
$Menta = '#4FE0B8'; $Ambar = '#FFC95C'; $Gelo = '#8FD6E4'; $Risco = '#FF9AA8'; $Fraco = '#A9B9C5'
$Anima = -not $Captura -and [Windows.SystemParameters]::ClientAreaAnimation

function New-Peca($h) { $p = New-Object MBTela.Peca; foreach ($k in $h.Keys) { $p.$k = $h[$k] }; if ($p.Selo) { $p.Selo = "  $($p.Selo.Replace(' ', [string][char]0xA0))" }; return $p }
function New-Secao([string]$id, [string]$nome, $itens, $h = @{}) {
    $s = New-Object MBTela.Secao; $s.Id = $id; $s.Nome = $nome; $s.Itens = [MBTela.Peca[]]@($itens | Where-Object { $_ }); foreach ($k in $h.Keys) { $s.$k = $h[$k] }; return $s
}
$script:Icones = @{}
function Get-IconeExe([string]$comando) {
    $exe = if ($comando -match '^\s*"([^"]+)"') { $Matches[1] } elseif ($comando -match '^(.+?\.exe)') { $Matches[1] } else { return $null }
    if ($script:Icones.ContainsKey($exe)) { return $script:Icones[$exe] }
    $img = $null
    try {
        $ic = [Drawing.Icon]::ExtractAssociatedIcon($exe)
        $img = [Windows.Interop.Imaging]::CreateBitmapSourceFromHIcon($ic.Handle, [Windows.Int32Rect]::Empty, [Windows.Media.Imaging.BitmapSizeOptions]::FromEmptyOptions()); $img.Freeze(); $ic.Dispose()
    } catch { }
    $script:Icones[$exe] = $img; return $img
}


# Desenho da placa em perspectiva, feito por código para não depender de imagem.
function New-Arte {
    $cv = $ui.arte; $cv.Children.Clear()
    $iso = { param([double]$x, [double]$y, [double]$z) New-Object Windows.Point (210 + ($x - $y) * 1.18), (150 + ($x + $y) * 0.66 - $z * 1.3) }
    $face = { param($pts, $cor) $p = New-Object Windows.Shapes.Polygon; foreach ($q in $pts) { $p.Points.Add($q) }; $p.Fill = $cor; [void]$cv.Children.Add($p) }
    $caixa = { param([double]$x0, [double]$x1, [double]$y0, [double]$y1, [double]$z0, [double]$z1, $topo, $esq, $dir)
        & $face @((& $iso $x0 $y1 $z1), (& $iso $x1 $y1 $z1), (& $iso $x1 $y1 $z0), (& $iso $x0 $y1 $z0)) $esq
        & $face @((& $iso $x1 $y1 $z1), (& $iso $x1 $y0 $z1), (& $iso $x1 $y0 $z0), (& $iso $x1 $y1 $z0)) $dir
        & $face @((& $iso $x0 $y0 $z1), (& $iso $x1 $y0 $z1), (& $iso $x1 $y1 $z1), (& $iso $x0 $y1 $z1)) $topo }
    $disco = { param([double]$cx, [double]$cy, [double]$rx, [double]$ry, [double]$z, $cor) & $face @(foreach ($a in 0..23) { & $iso ($cx + $rx * [math]::Cos($a * [math]::PI / 12)) ($cy + $ry * [math]::Sin($a * [math]::PI / 12)) $z }) $cor }
    & $caixa -84 84 -84 84 -9 0 '#143640' '#0B1F26' '#0E2930'
    for ($y = -50; $y -lt 34; $y += 11) { & $caixa -76 -60 $y ($y + 7) 0 20 '#DFE9EC' '#8BA0A8' '#6B8089' }
    for ($x = -44; $x -lt 34; $x += 11) { & $caixa $x ($x + 7) -76 -62 0 16 '#DFE9EC' '#8BA0A8' '#6B8089' }
    & $caixa -38 34 -40 32 0 5 '#8FD6E4' '#4B8F9C' '#397682'; & $caixa -28 24 -30 22 5 15 '#F7FAFB' '#A9B9C5' '#8799A5'
    foreach ($d in 0, 13) { & $face @(foreach ($q in @(-20, -21), @(14, -21), @(14, -14), @(-13, -14), @(-13, 13), @(-20, 13)) { & $iso ($q[0] + $d) ($q[1] + $d) 15 }) '#FF5A3C' }
    foreach ($x in 46, 58, 70) { & $caixa $x ($x + 5) -58 34 0 30 '#FFD9B8' '#C98D63' '#1A0904' }
    & $caixa -70 40 46 72 2 26 '#22303A' '#11161B' '#1A0904'
    foreach ($x in -42, 8) { & $disco $x 59 13 10 26 '#8FD6E4'; & $disco $x 59 5 4 26 '#143640' }
}

# Medidores do Início: últimos 2 minutos, escala fixa de 0 a 100
$script:Medidores = [ordered]@{}
foreach ($m in @('Cpu', 'Processador'), @('Gpu', 'Placa de vídeo'), @('Ram', 'Memória'), @('Temp', 'Temperatura da GPU')) {
    $o = New-Object MBTela.Medidor; $o.Nome = $m[1]; $o.Valor = '--'; $script:Medidores[$m[0]] = @{ O = $o; H = New-Object Collections.Generic.List[int] }
}
$ui.lstMedidores.ItemsSource = [MBTela.Medidor[]]@($script:Medidores.Values | ForEach-Object { $_.O })
function Add-Amostra([string]$nome, [int]$valor, [string]$unidade) {
    $s = $script:Medidores[$nome]; $s.H.Add($valor); while ($s.H.Count -gt 60) { $s.H.RemoveAt(0) }
    $pl = New-Object Windows.Media.PointCollection; $n = $s.H.Count
    for ($i = 0; $i -lt $n; $i++) { $pl.Add((New-Object Windows.Point (120 * (59 - ($n - 1 - $i)) / 59), (34 - 32 * [math]::Min(100, $s.H[$i]) / 100))) }
    $x = $s.H | Measure-Object -Minimum -Maximum
    $s.O.Valor = "$valor$unidade"; $s.O.Pontos = $pl; $s.O.Dica = "Últimos 2 minutos: mínimo $($x.Minimum)$unidade, máximo $($x.Maximum)$unidade"; $s.O.Mudou()
}

# ---------- Avisos e diálogos dentro da janela ----------
$relAviso = New-Object Windows.Threading.DispatcherTimer; $relAviso.Interval = [timespan]::FromSeconds(4)
$relAviso.Add_Tick({ $relAviso.Stop(); $ui.aviso.Visibility = 'Collapsed' })
$Sinais = @{ ok = [Windows.Media.Geometry]::Parse('M 1,7 L 6,12 L 15,2'); erro = [Windows.Media.Geometry]::Parse('M 3,1 L 3,9 M 3,14 L 3.01,14') }
function Set-Status([string]$t, [string]$tipo = 'ok') {
    $relAviso.Stop(); $ui.txtStatus.Text = $t; $ui.aviso.Visibility = 'Visible'; $ocupado = $tipo -eq 'ocupado'
    $ui.giro.Visibility = $(if ($ocupado) { 'Visible' } else { 'Collapsed' }); $ui.avisoIcone.Visibility = $(if ($ocupado) { 'Collapsed' } else { 'Visible' })
    $gira = $null
    if ($ocupado -and $Anima) { $gira = New-Object Windows.Media.Animation.DoubleAnimation 0, 360, ([Windows.Duration][timespan]::FromSeconds(0.9)); $gira.RepeatBehavior = [Windows.Media.Animation.RepeatBehavior]::Forever }
    $ui.giro.RenderTransform.BeginAnimation([Windows.Media.RotateTransform]::AngleProperty, $gira)
    if (-not $ocupado) { $ui.avisoIcone.Data = $Sinais[$tipo]; $ui.avisoIcone.Stroke = $(if ($tipo -eq 'erro') { '#B3261E' } else { '#0B6B52' }); $relAviso.Start() }
}
$script:DlgResp = $false; $script:DlgQuadro = $null; $script:RespostaDialogo = $true
[Windows.Input.KeyboardNavigation]::SetTabNavigation($ui.camada, 'Cycle')
function Set-Dialogo([string]$titulo, [string]$texto, [string]$sim, [string]$nao) {
    $ui.dlgTitulo.Text = $titulo; $ui.dlgTexto.Text = $texto; $ui.dlgSim.Content = $sim; $ui.dlgNao.Content = $nao
    $ui.dlgNao.Visibility = $(if ($nao) { 'Visible' } else { 'Collapsed' }); $ui.camada.Visibility = 'Visible'
}
function Close-Dialogo([bool]$r) { $script:DlgResp = $r; if ($script:DlgQuadro) { $script:DlgQuadro.Continue = $false } }
$script:AvisosNaVez = New-Object Collections.Queue
function Show-Dialogo([string]$titulo, [string]$texto, [string]$sim, [string]$nao, [switch]$Cuidado, [switch]$Campo) {
    # Um diálogo por vez: aviso espera a vez, e pergunta que chega no meio de outra vale como Cancelar.
    if ($script:DlgQuadro) { if (-not $nao) { $script:AvisosNaVez.Enqueue(@($titulo, $texto)) }; return $false }
    if ($Captura) { Write-Host "DIALOGO: $titulo / $($texto -replace '\s*\n\s*', ' / ')"; $script:UltimoDialogo = "$titulo`n$texto"; return [bool]($nao -and $RaizTeste -and $script:RespostaDialogo) }
    if (-not $janela.IsVisible) { Show-Janela }   # na bandeja ninguém veria a pergunta
    Set-Dialogo $titulo $texto $sim $nao; $ui.dlgCampo.Visibility = $(if ($Campo) { 'Visible' } else { 'Collapsed' })
    # Em ação sem volta, Enter cai em Cancelar.
    [void]$(if ($Campo) { $ui.dlgCampo.Focus() } elseif ($Cuidado) { $ui.dlgNao.Focus() } else { $ui.dlgSim.Focus() })
    $script:DlgResp = $false; $script:DlgQuadro = New-Object Windows.Threading.DispatcherFrame
    [Windows.Threading.Dispatcher]::PushFrame($script:DlgQuadro)
    $script:DlgQuadro = $null; $ui.camada.Visibility = 'Collapsed'
    $ui.dlgCampo.Visibility = 'Collapsed'; $resp = $script:DlgResp
    if ($script:AvisosNaVez.Count) { $v = $script:AvisosNaVez.Dequeue(); [void]$janela.Dispatcher.BeginInvoke([Action[object]] { param($v) Show-Aviso $v[1] $v[0] }, [object[]]@(, $v)) }
    return $resp
}
function Show-Aviso([string]$t, [string]$titulo = 'Atenção') { [void](Show-Dialogo $titulo $t 'Entendi' '') }
# Pergunta com um campo de texto. Devolve o texto, ou nada se a pessoa cancelou.
function Show-Pergunta([string]$titulo, [string]$texto, [string]$sim) {
    if ($Captura) { [void](Show-Dialogo $titulo $texto $sim 'Cancelar'); return $script:RespostaTeste }
    $ui.dlgCampo.Text = ''; if (Show-Dialogo $titulo $texto $sim 'Cancelar' -Campo) { return $ui.dlgCampo.Text.Trim() }
}
function Format-Tamanho([long]$b) { if ($b -ge 1GB) { return '{0:N1} GB' -f ($b / 1GB) }; return '{0:N0} MB' -f ($b / 1MB) }
function Format-Plural([int]$n, [string]$um, [string]$varios) { if ($n -eq 1) { return "1 $um" }; return "$n $varios" }


# ---------- Preferências da tela ----------
$script:ArquivoTela = Join-Path $script:Motor.Dados 'tela.json'
function Read-Tela {
    $c = @{ bandeja = $false; arriscados = $true; inicioDecidido = $false }   # inicioDecidido: já viu o aviso de abrir com o Windows, ou já mexeu na opção
    try { if (Test-Path -LiteralPath $script:ArquivoTela) { $j = [IO.File]::ReadAllText($script:ArquivoTela) | ConvertFrom-Json; foreach ($k in @($c.Keys)) { if ($null -ne $j.$k) { $c[$k] = [bool]$j.$k } } } } catch { }
    return $c
}
function Save-Tela($c) {
    if (-not (Test-Path -LiteralPath $script:Motor.Dados)) { New-Item -ItemType Directory -Path $script:Motor.Dados -Force | Out-Null }
    [IO.File]::WriteAllText($script:ArquivoTela, (ConvertTo-Json $c), (New-Object Text.UTF8Encoding $false))
}
$script:Tela = Read-Tela

# ---------- Trabalho em segundo plano: uma fila única, então dois ajustes nunca gravam o backup ao mesmo tempo ----------
# Ordem: primeiro o que grava, depois a releitura das chaves, por último medições e consultas.
$script:Fila = New-Object Collections.ArrayList; $script:Atual = $null; $script:Rs = $null; $script:Fins = 0
function Start-Fundo([string]$codigo, $arg, [scriptblock]$fim, [switch]$Grava, [int]$Vez = 0, $Ctx) {
    if ($Grava) { $Vez = 2 }
    $i = 0; while ($i -lt $script:Fila.Count -and $script:Fila[$i].Vez -ge $Vez) { $i++ }
    $script:Fila.Insert($i, @{ Codigo = $codigo; Arg = $arg; Fim = $fim; Grava = [bool]$Grava; Vez = $Vez; Ctx = $Ctx })
}
function Step-Fila {
    if ($script:Atual) {
        $t = $script:Atual
        if (-not $t.Espera.IsCompleted) { return }
        $script:Atual = $null; $t.R = $null; $t.Erro = $null
        try { $t.R = $t.Ps.EndInvoke($t.Espera) } catch { $x = $_.Exception; while ($x.InnerException) { $x = $x.InnerException }; $t.Erro = $x.Message }
        $t.Ps.Dispose()
        # Fora do relógio da fila: um diálogo aberto no fim de uma tarefa não pode parar as próximas.
        $script:Fins++; [void]$janela.Dispatcher.BeginInvoke([Action[object]] { param($t) try { & $t.Fim $t.R $t.Erro $t.Ctx } finally { $script:Fins-- } }, [object[]]@(, $t))
    }
    if (-not $script:Atual -and $script:Fila.Count) {
        $t = $script:Fila[0]; $script:Fila.RemoveAt(0)
        $t.Ps = [powershell]::Create(); $t.Ps.Runspace = $script:Rs
        [void]$t.Ps.AddScript($t.Codigo).AddArgument($t.Arg)
        $t.Espera = $t.Ps.BeginInvoke(); $script:Atual = $t
    }
}
# Os módulos são carregados só no trabalhador, para a janela abrir na hora. Ele devolve o catálogo pronto.
$CodInicio = {
    param($x)
    $global:ErrorActionPreference = 'Stop'; Add-Type -AssemblyName System.Windows.Forms, System.Drawing
    . "$($x.Pasta)\nucleo\Motor.ps1"; . "$($x.Pasta)\nucleo\Catalogo.ps1"; . "$($x.Pasta)\nucleo\Integracao.ps1"
    Initialize-Motor -Sid $x.Sid -PastaDados $x.Dados -RaizTeste $x.Raiz
    if ($x.Preparo) { . $x.Preparo }
    # Sem administrador nada é desfeito nem registrado de novo: só leitura.
    $erros = @(Start-Integracao -SoDesfazer:(-not $script:Motor.Admin))
    if (-not (Test-Funcao 'Read-ModojogoConfig')) { function global:Read-ModojogoConfig { @{ Ativo = $false; Escolhas = @(); JogosExtras = @(); RamAgendada = $false; RamMinutos = 30; RamUsoMinimo = 80 } } }
    @{
        Catalogo = @($script:Catalogo); Acoes = @($script:Acoes); Mj = Read-ModojogoConfig
        Listas = @{
            Limpeza = @(if (Test-Funcao 'Get-ManutLimpeza') { Get-ManutLimpeza }); Registro = $script:ManutRegCategorias; Loja = $script:ManutLoja
            BiosGuia = $script:GpuBiosGuia; BiosPassos = $script:GpuBiosPassos; PresetFora = $script:Cs2PresetFora; Erros = @($script:ErrosModulo) + $erros
            Modulos = @(foreach ($n in 'cs2', 'tweaks', 'modojogo', 'gpu', 'manutencao') { if (Get-Variable "Modulo$n" -Scope Script -ErrorAction SilentlyContinue) { $n } })
        }
    }
}.ToString()
function Start-Trabalhador {
    $script:Rs = [runspacefactory]::CreateRunspace(); $script:Rs.ApartmentState = 'STA'; $script:Rs.Open()   # STA: o Windows Update e as janelas do sistema esperam isso
    $x = @{ Pasta = $Pasta; Sid = $Sid; Dados = $DadosTeste; Raiz = $RaizTeste; Preparo = $Preparo }
    Start-Fundo $CodInicio $x -Vez 9 { param($r, $erro)
        if ($erro) { Set-Status "Falha ao iniciar: $erro" 'erro'; return }
        $v = $r[$r.Count - 1]; $script:Catalogo = $v.Catalogo; $script:Acoes = $v.Acoes; $script:Mj = $v.Mj; $script:Listas = $v.Listas
        if ($v.Listas.Erros.Count) { Set-Status 'Parte do app não carregou. Veja em Configurações.' 'erro' }
        Request-Medidas $script:Pag; Update-Pagina
    }
}
# Lê o estado das chaves em três levas, para a tela aparecer logo: registro, consultas e as lentas (DISM, Defender).
# Depois de uma mudança relê o registro, a página do que mudou e quem divide a mesma chave.
$CodEstados = {
    param($x)
    $e = @{}; $av = @{}; $lista = @()
    $funda = { param($a) $a.Requisitos -or @($a.Ops | Where-Object { $_.T -in 'Func', 'Nic' }).Count }
    if ($x.Ids) {
        $mud = @($script:Catalogo | Where-Object { $x.Ids -contains $_.Id }); $ch = @($mud | ForEach-Object { $_.Ops } | ForEach-Object { "$($_.T)|$($_.P)|$($_.N)" })
        $pg = @($mud | Where-Object { -not $_.Lento } | ForEach-Object { $_.Pagina } | Select-Object -Unique)
        $lista = @($script:Catalogo | Where-Object { $a = $_; $x.Ids -contains $a.Id -or (-not $a.Lento -and (-not (& $funda $a) -or $pg -contains $a.Pagina)) -or @($a.Ops | Where-Object { $ch -contains "$($_.T)|$($_.P)|$($_.N)" }).Count })
    }
    elseif ($x.Leva -eq 1) { foreach ($a in $script:Catalogo) { if ($a.Lento -or (& $funda $a)) { $e[$a.Id] = $(if (Test-VisivelTela $a) { 'lendo' }) } else { $lista += $a } } }
    elseif ($x.Leva -eq 2) { $lista = @($script:Catalogo | Where-Object { -not $_.Lento -and (& $funda $_) }) }
    else { $lista = @($script:Catalogo | Where-Object { $_.Lento }) }
    foreach ($a in $lista) {
        $e[$a.Id] = $null; $v = $true; try { $v = Test-VisivelTela $a } catch { }
        if (-not $v) { continue }
        $e[$a.Id] = Get-ChaveTela $a
        if ($a.Avisos) { try { $av[$a.Id] = @(Get-Avisos $a) -join ' ' } catch { $av[$a.Id] = 'Não consegui conferir os avisos deste ajuste.' } }
    }
    # O registro diz o que foi pedido; o driver diz o que vale agora.
    if (-not $script:Motor.Teste -and ($e.hagsoff -or $e['gpu-hags'])) {
        $h = [MB.Nativo]::Hags([Windows.Forms.Screen]::PrimaryScreen.DeviceName)
        if ($e.hagsoff) { if ($h -eq -1) { $e.hagsoff = 'indisponivel' } elseif ($h -eq 0) { $e.hagsoff = 'ligado' } }
        if ($e['gpu-hags']) { if ($h -eq -1) { $e['gpu-hags'] = 'indisponivel' } elseif ($h -eq 1 -and $null -eq (Read-Reg 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers' 'HwSchMode')) { $e['gpu-hags'] = 'ligado' } }
    }
    @{ Estados = $e; Avisos = $av; Inicio = @(Get-Inicializacao); Togs = Get-SinalTogs }
}.ToString()
# Leituras de cada página. Rodam ao abrir a página, uma vez, e de novo quando algo dela muda.
$CodExtra = @{
    cs2 = 'if (-not (Test-Funcao "Get-Cs2Deteccao")) { throw "O módulo do CS2 não carregou." }; $d = Get-Cs2Deteccao; $l = $null; try { $l = Get-Cs2LaunchOptions } catch { }; $df = @{}; foreach ($i in "cs2-video-pro", "cs2-video-modesto") { try { $df[$i] = @(Get-Cs2VideoDiff $i) } catch { } }; @{ Contas = @($d.Contas); Conta = $d.Conta; Launch = $l; Diff = $df; Checklist = @(Get-Cs2Checklist) }'
    perif = '@{ L = @(Get-GpuPerifericos) }'; bios = '@{ L = @(Get-GpuBiosEstado) }'; saude = '@{ L = @(Get-ManutSaude) }'
    inicio = 'Get-ResEstado'; nvidia = '@{ N = Get-ManutNvidia }'; drivers = '@{ Drivers = @(Get-ManutDrivers | Where-Object { $_.Terceiros }); Historico = @(Get-ManutHistoricoDrivers) }'; novos = '@{ L = @(Find-ManutDriverNovo) }'
    fundo = '@{ L = @(Get-ManutPastaInicializar) + @(Get-ManutServicos) + @(Get-ManutTarefas) }'; programas = '@{ L = @(Get-ManutProgramas) }'; quarentena = '@{ L = @(Get-ManutQuarentena) }'
    pontos = '$p = @(); if ($script:Motor.Admin) { $p = @(Get-ManutPontos) }; @{ Pontos = $p; Registro = @(Get-ManutRegBackups | ForEach-Object { @{ Nome = $_.Name; Caminho = $_.FullName; Data = $_.LastWriteTime.ToString("dd/MM/yyyy HH:mm") } }) }'
}
$ExtrasDaPagina = @{ cs2 = @('cs2'); hardware = @('perif'); bios = @('bios'); analise = @('saude'); drivers = @('drivers'); apps = @('fundo', 'quarentena', 'programas'); backup = @('pontos'); config = @('inicio'); modojogo = @('inicio') }

. "$Pasta\nucleo\Secoes.ps1"

# Redesenha a página aberta. Se as linhas são as mesmas, atualiza no lugar: mantém rolagem e foco do teclado.
function Update-Pagina {
    $p = $script:Pag; $novas = [MBTela.Secao[]]@(Get-Secoes $p | Where-Object { $_ }); $velhas = $ui.lstSecoes.ItemsSource
    $marca = { param($l) @(foreach ($s in $l) { "$($s.Id)#$(@($s.Itens | ForEach-Object { "$($_.Id)/$($_.Nome)" }) -join ',')" }) -join ';' }
    if ($velhas -and $script:PagNaTela -eq $p -and (& $marca $velhas) -eq (& $marca $novas)) {
        for ($i = 0; $i -lt $novas.Count; $i++) {
            for ($j = 0; $j -lt $novas[$i].Itens.Count; $j++) { $velhas[$i].Itens[$j].Copiar($novas[$i].Itens[$j]) }
            $novas[$i].Itens = $velhas[$i].Itens; $velhas[$i].Copiar($novas[$i])
        }
    }
    else { $ui.lstSecoes.ItemsSource = $novas }
    $script:PagNaTela = $p
    $lendo = -not $script:Estados.Count
    $ui.txtVazio.Text = if ($lendo) { 'Lendo o seu PC...' } elseif ($p -eq 'tweaks') { 'Nenhum ajuste com esse filtro.' } else { 'Esta página não tem nada para este PC.' }
    $ui.txtVazio.Visibility = $(if ($novas.Count -or ($p -eq 'inicio' -and -not $lendo)) { 'Collapsed' } else { 'Visible' })
    if ($p -ne 'inicio') { $n = Get-Numero $p; $ui.txtNumero.Text = $n[0]; $ui.txtNumeroSub.Text = $n[1]; return }
    $r = Get-Resumo; if (-not $r) { $ui.btRecomendados.IsEnabled = $false; return }
    $n = $r.Pend.Count
    $ui.txtResumo.Text = if ($n -eq 1) { 'Falta 1 ajuste para o seu PC ficar em dia' } elseif ($n) { "Faltam $n ajustes para o seu PC ficar em dia" } else { 'Seu PC está em dia para jogar' }
    $ui.txtResumoSub.Text = if ($n) { 'São os recomendados: seguros e com volta.' } elseif ($r.Ruins.Count) { "Os recomendados estão ligados. $(Format-Plural $r.Ruins.Count 'item depende' 'itens dependem') de você na análise." } else { 'Todos os recomendados estão ligados e conferidos.' }
    $ui.btRecomendados.Content = if ($n) { 'Otimizar agora' } else { 'Ver o que mudou' }; $ui.btRecomendados.IsEnabled = [bool]($script:Motor.Admin -or -not $n)
}

function Update-Medicoes {
    $l = @(Read-Medicoes); if (-not $l.Count) { return }
    $b = $l[0]; $mostra = @($l | Select-Object -Last 8); $topo = [math]::Max(1, ($mostra | Measure-Object media -Maximum).Maximum)
    $ui.txtSemMedicao.Visibility = 'Collapsed'; $ui.lstMedicoes.Visibility = 'Visible'
    $ui.lstMedicoes.ItemsSource = [MBTela.Peca[]]@($mostra | ForEach-Object {
        $da = ''; $db = ''
        if ($_ -ne $b -and $b.media -and $b.p1) { $da = '   {0:+0.0;-0.0;0.0}%' -f (100 * ($_.media / $b.media - 1)); $db = '   {0:+0.0;-0.0;0.0}%' -f (100 * ($_.p1 / $b.p1 - 1)) }
        New-Peca @{ Nome = $_.rotulo; Texto = $(if ($_ -eq $b) { 'Base da comparação' } else { "Contra $($b.rotulo)" }); A = 420 * $_.media / $topo; B = 420 * $_.p1 / $topo; TextoA = "$($_.media) FPS$da"; TextoB = "$($_.p1) FPS$db" }
    })
}
$script:Cs2 = $null
function Update-Cs2 {
    $on = Test-Cs2Aberto; if ($on -eq $script:Cs2) { return }; $script:Cs2 = $on
    $ui.luzCs2.Fill = $(if ($on) { $Menta } else { '#5D7180' }); $ui.txtLuzCs2.Text = $(if ($on) { 'CS2 aberto' } else { 'CS2 fechado' })
}

# ---------- Ações ----------
function Clear-Mudando { foreach ($k in @($script:Mudando.Keys)) { if ($script:Mudando[$k] -eq 'reler') { $script:Mudando.Remove($k) } } }
function Request-Estados([string[]]$Ids) {
    $fim = { param($r, $erro, $ultima)
        if ($ultima) { Clear-Mudando }
        if ($erro) { Set-Status "Não consegui ler os ajustes: $erro" 'erro'; Update-Pagina; return }
        $v = $r[$r.Count - 1]; foreach ($k in $v.Estados.Keys) { $script:Estados[$k] = $v.Estados[$k] }; foreach ($k in $v.Avisos.Keys) { $script:Avisos[$k] = $v.Avisos[$k] }
        $script:Inicio = @($v.Inicio); if ($v.Togs) { $script:Togs = $v.Togs }; Update-Pagina
    }
    if ($Ids) { Start-Fundo $CodEstados @{ Ids = $Ids } -Vez 1 $fim -Ctx $true; return }
    foreach ($l in 1, 2) { Start-Fundo $CodEstados @{ Leva = $l } -Vez 1 $fim -Ctx ($l -eq 2) }
    Start-Fundo $CodEstados @{ Leva = 3 } $fim -Ctx $true
}
function Request-Dados {
    Start-Fundo '$script:Motor.Pc = Get-DadosPc; Update-Recomendados $script:Motor.Pc; $script:Motor.Pc' $null -Vez 1 { param($r, $erro)
        if ($erro) { Set-Status "Não consegui ler o hardware: $erro" 'erro'; return }
        $script:Dados = $r[$r.Count - 1]; Update-Pagina
    }
}
function Request-Extra([string]$chave, [switch]$DeNovo) {
    if ($script:Extra[$chave] -and -not $DeNovo) { return }
    if ($script:Extra[$chave].Estado -ne 'ok') { $script:Extra[$chave] = @{ Estado = 'lendo' } }
    Start-Fundo $CodExtra[$chave] $null -Ctx $chave { param($r, $erro, $chave)
        if ($erro) { $script:Extra[$chave] = @{ Estado = 'erro'; Erro = $erro } }
        else { $v = $r[$r.Count - 1]; if ($v.ContainsKey('L')) { $v = $v.L }; $script:Extra[$chave] = @{ Estado = 'ok'; Dados = $v } }
        Update-Pagina
    }
}
function Request-Limpeza([switch]$Avisa) {
    Start-Fundo '$h = @{}; if (Test-Funcao "Get-ManutPreviaLimpeza") { foreach ($g in (Get-ManutPreviaLimpeza @(Get-ManutLimpeza | ForEach-Object { $_.Id })).Grupos) { $h[$g.Id] = $g.Bytes } }; $h' $null -Ctx ([bool]$Avisa) { param($r, $erro, $avisa)
        if ($erro) { if ($avisa) { Set-Status $erro 'erro' }; return }
        $script:Tamanhos = $r[$r.Count - 1]; Update-Pagina; if ($avisa) { Set-Status 'Tamanhos calculados. Nada foi apagado.' }
    }
}
# Medir só roda para as ações da página aberta, e uma vez por visita ao app.
function Request-Medidas([string]$pagina) {
    foreach ($a in $script:Acoes) {
        if (-not $a.Medir -or $AcoesFora -contains $a.Id -or $script:Medidas.ContainsKey($a.Id) -or (Get-PaginaDe $a 'utilitarios') -ne $pagina) { continue }
        $script:Medidas[$a.Id] = '...'
        Start-Fundo 'param($id) $a = $script:Acoes | Where-Object { $_.Id -eq $id } | Select-Object -First 1; try { (& $a.Medir) -join " " } catch { "Não medido" }' $a.Id -Ctx $a.Id { param($r, $erro, $id) $script:Medidas[$id] = $(if ($erro) { 'Não medido' } else { [string]$r[$r.Count - 1] }); Update-Pagina }
    }
}
# Tarefa que muda algo: mostra que está rodando, conta o resultado ou o erro, e depois relê o que ela afeta.
function Request-Tarefa([string]$id, [string]$rotulo, [string]$codigo, $arg, [scriptblock]$Depois, [string[]]$Reler, [switch]$Estados, [switch]$Quieto, [string]$Hist, [switch]$SempreDepois, $Ctx2) {
    if ($script:Mudando.ContainsKey($id)) { return }
    $script:Mudando[$id] = 'fila'; Update-Pagina; if (-not $Quieto) { Set-Status "$rotulo..." 'ocupado' }
    Start-Fundo $codigo $arg -Grava -Ctx @{ Id = $id; Rotulo = $rotulo; Depois = $Depois; Reler = $Reler; Estados = [bool]$Estados; Quieto = [bool]$Quieto; Hist = $Hist; SempreDepois = [bool]$SempreDepois; Ctx2 = $Ctx2 } { param($r, $erro, $c)
        $script:Mudando.Remove($c.Id); $script:Medidas.Remove($c.Id)
        foreach ($k in $c.Reler) { Request-Extra $k -DeNovo }; if ($c.Estados) { Request-Estados }; Request-Medidas $script:Pag
        if ($c.Hist) { $d = if ($erro) { $erro } elseif ($c.Depois) { '' } else { (@($r | Where-Object { $_ -is [string] }) -join ' ') }; Add-Historico $c.Hist $c.Rotulo (-not $erro) $d }
        if ($erro) { if ($c.SempreDepois) { & $c.Depois $null $c $erro }; Update-Pagina; Set-Status 'Não terminou.' 'erro'; Show-Aviso $erro $c.Rotulo; return }
        if ($c.Depois) { & $c.Depois $r $c; Update-Pagina; return }
        Update-Pagina; $t = (@($r) -join "`n").Trim()
        if ($t -match "`n" -or $t.Length -gt 110) { Set-Status 'Pronto.'; Show-Aviso $t $c.Rotulo } elseif (-not $c.Quieto) { Set-Status $(if ($t) { $t } else { "Feito: $($c.Rotulo)" }) }
    }
}
# Nada é mudado sem um ponto de restauração das últimas 24 horas. Olhar é livre, e desfazer nunca espera por ele.
# $fn é a função que segue quando o ponto existe; $ids são as linhas que ficam em "conferindo" até lá.
$script:PontoAte = [datetime]::MinValue; $script:PontoFila = New-Object Collections.ArrayList
function Request-ComPonto([string]$fn, [object[]]$com, [string[]]$ids) {
    if ((Get-Date) -lt $script:PontoAte) { & $fn @com; return }
    foreach ($i in $ids) { $script:Mudando[$i] = 'ponto' }
    [void]$script:PontoFila.Add(@{ Fn = $fn; Com = $com; Ids = $ids }); Update-Pagina
    if ($script:PontoFila.Count -gt 1) { return }
    Set-Status 'Conferindo o ponto de restauração. Se precisar criar um, leva até um minuto.' 'ocupado'
    Start-Fundo 'Confirm-PontoSessao' $null -Grava { param($r, $erro)
        $v = if ($erro) { @{ Ok = $false; Motivo = $erro } } else { $r[$r.Count - 1] }
        $espera = @($script:PontoFila); $script:PontoFila.Clear()
        foreach ($e in $espera) { foreach ($i in $e.Ids) { $script:Mudando.Remove($i) } }
        if ($v.Ok) {
            $script:PontoAte = $v.Ate; if ($v.Criado) { Add-Historico 'acao' 'Criar ponto de restauração' $true $v.Nome; if ($script:Extra.pontos) { Request-Extra 'pontos' -DeNovo } }
            foreach ($e in $espera) { $com = $e.Com; & $e.Fn @com }; return
        }
        Add-Historico 'acao' 'Criar ponto de restauração' $false $v.Motivo
        Update-Pagina; Set-Status 'Nada foi mudado.' 'erro'
        if (-not $v.Desligada) { Show-Aviso "Sem um ponto de restauração, o Grabe Boost não muda nada.`n`nO Windows respondeu: $($v.Motivo)" 'Não consegui criar o ponto de restauração'; return }
        if (Show-Dialogo 'Ligar a Proteção do Sistema?' "O Grabe Boost só muda o seu PC depois de criar um ponto de restauração, e a Proteção do Sistema do Windows está desligada.`n`nLigada, ela reserva uma parte do disco $env:SystemDrive para guardar os pontos." 'Ligar e continuar' 'Cancelar') {
            foreach ($e in $espera) { foreach ($i in $e.Ids) { $script:Mudando[$i] = 'ponto' } }; $script:PontoEspera = $espera
            Request-Tarefa 'protecao' 'Ligando a Proteção do Sistema' '$t = Enable-ManutProtecao; if (Test-ManutProtecaoDesligada) { throw "O Windows não ligou a Proteção do Sistema. Pode haver uma regra da sua organização." }; $t' $null -Hist 'acao' { param($r, $c, $erro)
                $espera = $script:PontoEspera; $script:PontoEspera = $null
                foreach ($e in $espera) { foreach ($i in $e.Ids) { $script:Mudando.Remove($i) } }
                if ($erro) { return }; foreach ($e in $espera) { Request-ComPonto $e.Fn $e.Com $e.Ids }
            } -SempreDepois
        }
    }
}
function Request-Mudanca([string]$id, [bool]$ligar) {
    if ($script:Mudando.ContainsKey($id)) { return }
    $a = $script:Catalogo | Where-Object { $_.Id -eq $id } | Select-Object -First 1
    # Na lista do que abre com o Windows, desligar é que é a mudança, e religar o que o app desligou é desfazer.
    $muda = if ($id -like 'inicio:*') { -not $ligar -or -not (Read-Backup).Contains($id) } else { $ligar -and -not $a.AoVivo }
    if ($muda) { Request-ComPonto 'Request-MudancaJa' @($id, $ligar) @($id) } else { Request-MudancaJa $id $ligar }
}
function Request-MudancaJa([string]$id, [bool]$ligar) {
    if ($script:Mudando.ContainsKey($id)) { return }
    $a = $script:Catalogo | Where-Object { $_.Id -eq $id } | Select-Object -First 1; $vivo = [bool]$a.AoVivo
    $script:Mudando[$id] = 'fila'; Set-Status $(if ($vivo) { 'Salvando...' } elseif ($ligar) { 'Aplicando...' } else { 'Desfazendo...' }) 'ocupado'
    $cod = if ($id -like 'inicio:*') { 'param($x) $i = Get-Inicializacao | Where-Object { $_.Ajuste.Id -eq $x.Id } | Select-Object -First 1; if ($i) { Set-Inicializacao $i $x.Ligar | Out-Null; $i.Nome } else { $a = Find-Ajuste $x.Id; if (-not $a) { throw "Este programa não está mais na inicialização." }; Disable-Ajuste $a | Out-Null; $a.Nome }' }
    else { 'param($x) $a = Find-Ajuste $x.Id; if (-not $a) { throw "Este ajuste não existe mais no app." }; Set-ChaveTela $a $x.Ligar | Out-Null; $a.Nome' }
    Start-Fundo $cod @{ Id = $id; Ligar = $ligar } -Grava -Ctx @{ Id = $id; Ligar = $ligar; Vivo = $vivo } { param($r, $erro, $c)
        $script:Mudando[$c.Id] = 'reler'; Request-Estados @($c.Id)
        if ($c.Id -match '^mn-(servico|tarefa|pasta):') { Request-Extra 'fundo' -DeNovo } elseif ($c.Id -like 'cs2*' -or $c.Id -in 'mouse', 'tw-monitor-max-refresh-rate', 'mn-tcp-cubic') { if ($script:Extra.cs2) { Request-Extra 'cs2' -DeNovo } }
        if ($erro) { Set-Status 'Não foi aplicado.' 'erro'; Show-Aviso $erro; return }
        Set-Status $(if ($c.Vivo) { if (-not $c.Ligar) { 'Tirado do Modo Jogo.' } elseif ($script:Mj.Ativo) { 'Vale na próxima vez que um jogo abrir.' } else { 'Escolha salva. Ligue a chave geral para valer.' } } else { "Feito: $($r[$r.Count - 1])" })
    }
}
# Quem liga algo com contrapartida lê antes de confirmar. Os presets de vídeo mostram opção por opção.
function Confirm-Ajuste($a) {
    $c = Get-Extra 'cs2'; $d = if ($c) { @($c.Diff[$a.Id] | Where-Object { $_.Mudou }) } else { @() }
    $aviso = [string]$script:Avisos[$a.Id]
    if ($d.Count) { return Show-Dialogo "Aplicar $($a.Nome)?" ((@($d | ForEach-Object { "$($_.Nome): $($_.Antes) > $($_.Depois)" }) -join "`n") + $(if ($aviso) { "`n`n$aviso" })) 'Aplicar' 'Cancelar' }
    if ($a.Risco -eq 'arriscado') { return Show-Dialogo "Ligar mesmo assim?" ("$($a.Nome)`n`n$($a.Texto)" + $(if ($aviso) { "`n`n$aviso" }) + "`n`nEste ajuste reduz a segurança ou pode piorar o desempenho. Dá para desfazer em Backup.") 'Ligar' 'Cancelar' -Cuidado }
    if (@($a.Ops | Where-Object { $_.T -eq 'Nic' }).Count) { return Show-Dialogo "$($a.Nome)?" 'A internet cai por alguns segundos enquanto a placa de rede reinicia.' 'Aplicar' 'Cancelar' }
    return $true
}
function Request-Acao($a) {
    if ($script:Mudando.ContainsKey($a.Id)) { return }
    if ($a.FechaCs2 -and (Test-Cs2Aberto)) { Show-Aviso 'Feche o CS2 primeiro.'; return }
    if ($a.Irreversivel -and -not (Show-Dialogo "$($a.Nome)?" "$($a.Texto)`n`nIsto não pode ser desfeito pelo Grabe Boost." $(if ($a.Botao) { $a.Botao } else { 'Executar' }) 'Cancelar' -Cuidado)) { return }
    if ($AcoesComPonto -contains $a.Id) { Request-ComPonto 'Request-AcaoJa' @(, $a) @($a.Id) } else { Request-AcaoJa $a }
}
# As que mexem na configuração do Windows ou em programas. Consertos e limpezas de arquivo não: um ponto de restauração não traz arquivo de volta.
$AcoesComPonto = 'cs2-preset-seguro', 'mn-vcredist', 'mn-redereset'
function Request-AcaoJa($a) {
    $rel = @(); if ($a.Id -like 'mn-*' -and $a.Pagina -eq 'backup') { $rel = @('pontos') }
    Request-Tarefa $a.Id $a.Nome -Hist 'acao' 'param($id) $a = $script:Acoes | Where-Object { $_.Id -eq $id } | Select-Object -First 1; (@(& $a.Executar) | ForEach-Object { "$_" }) -join "`n"' $a.Id -Reler $rel -Estados:($a.Id -like 'cs2-*')
}
function Request-Lote([string[]]$ids, [bool]$ligar, [string]$bom, [string]$ruim) {
    if ($ligar) { Request-ComPonto 'Request-LoteJa' @($ids, $ligar, $bom, $ruim) $ids } else { Request-LoteJa $ids $ligar $bom $ruim }
}
function Request-LoteJa([string[]]$ids, [bool]$ligar, [string]$bom, [string]$ruim) {
    Set-Status $(if ($ligar) { 'Aplicando...' } else { 'Desfazendo...' }) 'ocupado'
    foreach ($i in $ids) { $script:Mudando[$i] = 'fila' }; Update-Pagina
    Start-Fundo 'param($x) foreach ($i in $x.Ids) { $a = $null; try { $a = Find-Ajuste $i; if (-not $a) { throw "este ajuste não existe mais no app." }; if ($x.Ligar) { Enable-Ajuste $a | Out-Null } else { Disable-Ajuste $a | Out-Null } } catch { "$(if ($a) { $a.Nome } else { $i }): $($_.Exception.Message)" } }' @{ Ids = $ids; Ligar = $ligar } -Grava -Ctx @{ Ids = $ids; Bom = $bom; Ruim = $ruim } { param($r, $erro, $c)
        foreach ($k in $c.Ids) { $script:Mudando[$k] = 'reler' }; Request-Estados $c.Ids; if ($script:Extra.fundo) { Request-Extra 'fundo' -DeNovo }
        if ($erro -or $r.Count) { Set-Status 'Terminou com avisos.' 'erro'; Show-Aviso $(if ($erro) { $erro } else { @($r) -join "`n" }) $c.Ruim } else { Set-Status $c.Bom }
    }
}
function Invoke-Recomendados {
    $r = Get-Resumo; if (-not $r) { return }
    if (-not $r.Pend.Count) { Show-Pagina 'backup'; return }
    $cs2 = Test-Cs2Aberto; $ja = @($r.Pend | Where-Object { -not ($cs2 -and $_.FechaCs2) }); $depois = @($r.Pend | Where-Object { $cs2 -and $_.FechaCs2 })
    if (-not $ja.Count) { Show-Aviso (@($depois | ForEach-Object { $_.Nome }) -join "`n") 'Feche o CS2 para aplicar o que falta'; return }
    $t = @($ja | ForEach-Object { $_.Nome }) -join "`n"
    if (@($ja | Where-Object { @($_.Ops | Where-Object { $_.T -eq 'Nic' }).Count }).Count) { $t += "`n`nA internet cai por alguns segundos." }
    if ($depois.Count) { $t += "`n`nFicam para quando o CS2 estiver fechado:`n$(@($depois | ForEach-Object { $_.Nome }) -join "`n")" }
    $t += "`n`nTudo pode ser desfeito em Backup."
    if (-not (Show-Dialogo "Aplicar $(Format-Plural $ja.Count 'ajuste' 'ajustes')?" $t 'Aplicar' 'Cancelar')) { return }
    Request-Lote @($ja | ForEach-Object { $_.Id }) $true 'Recomendados aplicados e conferidos.' 'Nem tudo foi aplicado'
}
# Limpeza em dois passos: primeiro a lista, depois a confirmação. O que sai é exatamente o que foi mostrado.
function Invoke-Previa([string]$id, [string]$prefixo) {
    $a = $script:Acoes | Where-Object { $_.Id -eq $id } | Select-Object -First 1; if (-not $a) { return }
    $ids = @($script:Marcados.Keys | Where-Object { $_ -like "${prefixo}:*" -and $script:Marcados[$_] } | ForEach-Object { $_.Substring($prefixo.Length + 1) })
    if (-not $ids.Count) { Show-Aviso 'Marque ao menos um item.'; return }
    if ($a.FechaCs2 -and (Test-Cs2Aberto)) { Show-Aviso 'Feche o CS2 primeiro.'; return }
    Request-Tarefa $id 'Montando a lista' 'param($x) $a = $script:Acoes | Where-Object { $_.Id -eq $x.Id } | Select-Object -First 1; @{ P = (& $a.Previa $x.Ids) }' @{ Id = $id; Ids = $ids } { param($r, $c)
        $v = $r[$r.Count - 1].P; $id = $c.Id
        if (-not $v.Itens.Count) { Set-Status 'Nada para limpar nos itens marcados.'; return }
        if ($id -eq 'mn-limpar') { $t = (@($v.Grupos | Where-Object { $_.Quantidade } | ForEach-Object { "$($_.Nome): $(Format-Plural $_.Quantidade 'arquivo' 'arquivos'), $(Format-Tamanho $_.Bytes)$(if (@($_.Originais).Count) { "`n   " + ((@($_.Originais) | Select-Object -First 5) -join "`n   ") })" }) -join "`n") + "`n`nNão dá para recuperar depois." }
        else { $t = (@($v.Itens | Select-Object -First 30 | ForEach-Object { "$($_.Mostra)`n   $($_.Motivo)" }) -join "`n") + $(if ($v.Itens.Count -gt 30) { "`ne mais $($v.Itens.Count - 30)" }) + "`n`nUm backup .reg é feito antes. Para voltar atrás, vá em Backup." }
        Set-Status $v.Texto
        if (-not (Show-Dialogo $(if ($id -eq 'mn-limpar') { "Apagar $($v.Texto)?" } else { "Limpar $($v.Texto) do registro?" }) $t 'Apagar' 'Cancelar' -Cuidado)) { return }
        if ($id -eq 'mn-registro') { Request-ComPonto 'Request-LimpezaJa' @($id, $v) @($id) } else { Request-LimpezaJa $id $v }
    }
}
function Request-LimpezaJa([string]$id, $v) {
    Request-Tarefa $id $(if ($id -eq 'mn-limpar') { 'Limpar arquivos' } else { 'Limpar o registro' }) 'param($x) $a = $script:Acoes | Where-Object { $_.Id -eq $x.Id } | Select-Object -First 1; (& $a.Executar $x.P) -join "`n"' @{ Id = $id; P = $v } -Hist 'limpeza' -Reler @(if ($id -eq 'mn-registro' -and $script:Extra.pontos) { 'pontos' })
    if ($id -eq 'mn-limpar') { Request-Limpeza }
}
# Tarefa que só pode rodar com ponto de restauração: mesmos argumentos de Request-Tarefa, num só pacote.
function Request-TarefaComPonto([hashtable]$t) { Request-ComPonto 'Start-TarefaPronta' @(, $t) @($t.Id) }
function Start-TarefaPronta([hashtable]$t) { Request-Tarefa @t }
function Invoke-ReinicioBios {
    if (Test-Cs2Aberto) { Show-Aviso 'Feche o CS2 primeiro.'; return }
    if (Show-Dialogo 'Reiniciar na BIOS?' "O PC vai reiniciar agora e abrir a BIOS. Salve seus arquivos antes.`n`nDica: tire uma foto do passo a passo com o celular." 'Reiniciar' 'Cancelar' -Cuidado) {
        if ($Captura) { return }
        & "$env:windir\System32\shutdown.exe" /r /fw /t 3
        if ($LASTEXITCODE) { Show-Aviso 'O Windows recusou o reinício direto. Reinicie e aperte Delete repetidamente ao ligar.' }
    }
}
# O Modo Jogo é conferido a cada 4 segundos, mesmo com a janela minimizada. Desligado, não gasta nada.
function Request-Passo {
    if (-not ($script:Mj.Ativo -or $script:Mj.RamAgendada -or @($script:Passo.Ligados).Count)) { return }
    if (-not $script:Motor.Admin -or @($script:Fila | Where-Object { $_.Passo }).Count -or $script:Atual.Passo) { return }
    Start-Fundo 'Invoke-PassoIntegracao' $null -Vez 1 { param($r, $erro)
        if ($erro) { if ($erro -ne $script:Passo.Erro) { $script:Passo.Erro = $erro; Set-Status "Modo Jogo: $erro" 'erro' }; return }
        $v = $r[$r.Count - 1]; $script:Passo = $v; if ($v.Ram) { Set-Status ([string]$v.Ram) }
        Update-Bandeja; if (-not $v.Mudou) { return }
        if ($v.Jogo) { Set-Status "$($v.Jogo): $(Format-Plural @($v.Ligados).Count 'ajuste valendo' 'ajustes valendo')." } elseif (-not @($v.Ligados).Count) { Set-Status 'Jogo fechado. Tudo voltou ao que era.' }
        Update-Pagina
    }
    foreach ($t in $script:Fila) { if ($t.Codigo -eq 'Invoke-PassoIntegracao') { $t.Passo = $true } }
}
function Add-Jogo {
    $f = $script:RespostaTeste
    if (-not $Captura) {
        $d = New-Object Microsoft.Win32.OpenFileDialog; $d.Title = 'Escolha o executável do jogo'; $d.Filter = 'Programas (*.exe)|*.exe'
        if (-not $d.ShowDialog($janela)) { return }; $f = $d.FileName
    }
    Request-Tarefa 'jogo:novo' 'Adicionando' 'param($f) $c = Read-ModojogoConfig; if (@($c.JogosExtras) -notcontains $f) { $c.JogosExtras = @($c.JogosExtras) + $f; Save-ModojogoConfig $c }; [void](Register-ModojogoJogos @($c.JogosExtras)); @{ Catalogo = @($script:Catalogo) }' $f { param($r) $script:Catalogo = $r[$r.Count - 1].Catalogo; Set-Status 'Jogo adicionado.' } -Estados
}
function Invoke-Chave($p) {
    $quer = -not $p.Ligado
    if ($p.Id -like 'mj:*') {
        $p.Conferir()
        # O Modo Jogo liga e devolve sozinho a cada partida, então o ponto é pedido uma vez, ao ligar a chave geral.
        if ($quer -and $p.Id -eq 'mj:ativo') { Request-ComPonto 'Request-ChaveMj' @($p.Id, $quer) @($p.Id) } else { Request-ChaveMj $p.Id $quer }
        return
    }
    if ($p.Id -eq 'res:inicio') {
        if ($quer -and -not (Show-Dialogo 'Abrir com o Windows?' "O Grabe Boost vai abrir escondido na bandeja, ao lado do relógio, já com permissão de administrador e sem perguntar toda vez.`n`nPara isso ser seguro, uma cópia do app fica em $($script:Extra.inicio.Dados.Pasta), onde só administradores podem mexer. Fechar a janela também passa a mandar o app para a bandeja." 'Ligar' 'Cancelar')) { $p.Mudou(); return }
        $p.Conferir(); Request-Inicio $quer; return
    }
    if ($p.Id -like 'fundo:*') {
        $id = $p.Id.Substring(6); $p.Conferir()
        if ($quer -and -not (Read-Backup).Contains($id)) { $p.Ocupado = $false; Update-Pagina; Show-Aviso 'Este foi desligado por outro programa. Ligue pelo Gerenciador de Tarefas.'; return }
        Request-Mudanca $id (-not $quer); return
    }
    if ($quer -and $p.Id -notlike 'inicio:*') { $a = $script:Catalogo | Where-Object { $_.Id -eq $p.Id } | Select-Object -First 1; if ($a -and -not (Confirm-Ajuste $a)) { $p.Mudou(); return } }
    $p.Conferir(); Request-Mudanca $p.Id $quer
}
function Set-Tela([hashtable]$muda) {
    try { $t = $script:Tela.Clone(); foreach ($k in $muda.Keys) { $t[$k] = $muda[$k] }; Save-Tela $t; $script:Tela = Read-Tela } catch { Set-Status "Não consegui salvar a preferência: $($_.Exception.Message)" 'erro' }
}
# O Modo Jogo só funciona com o app aberto. Por isso, na primeira vez com administrador, o app liga sozinho o início com o Windows
# e conta isso num aviso. Depois do aviso, ou de qualquer clique na opção, a escolha é da pessoa e nenhuma versão muda.
function Request-InicioPadrao {
    if (-not $script:Motor.Admin -or $script:Mudando.ContainsKey('res:inicio')) { return }
    if (-not $script:Tela.inicioDecidido) {
        # Quem desligou na versão anterior, que ainda não guardava a escolha, também não é religado.
        $u = @(Read-Historico 500 | Where-Object { $_.Ok -and $_.Nome -in 'Abrir com o Windows', 'Não abrir mais com o Windows' }) | Select-Object -First 1
        if ($u -and $u.Nome -ne 'Abrir com o Windows') { Set-Tela @{ inicioDecidido = $true } }
    }
    $script:Mudando['res:inicio'] = 'fila'
    Start-Fundo 'param($d) Start-ResPadrao $d' ([bool]$script:Tela.inicioDecidido) -Grava { param($r, $erro)
        $script:Mudando.Remove('res:inicio'); Request-Extra 'inicio' -DeNovo
        if ($erro) { Add-Historico 'acao' 'Preparar o início com o Windows' $false $erro; Update-Pagina; Set-Status 'Não consegui preparar o início com o Windows. O motivo está no histórico, em Backup.' 'erro'; return }
        $v = $r[$r.Count - 1]
        if ($v.Atualizou) { Add-Historico 'acao' 'Atualizar a cópia que abre com o Windows' $true "Versão $Versao"; Set-Status 'A cópia que abre com o Windows foi atualizada para esta versão.' }
        if ($v.Fez -eq 'ligou') { Add-Historico 'acao' 'Abrir com o Windows' $true 'Ligado na primeira abertura'; Set-Tela @{ bandeja = $true } }
        Update-Pagina; if ($v.Fez -ne 'nada') { Show-AvisoInicio $v }
    }
}
function Show-AvisoInicio($v) {
    if ($script:DlgQuadro) {   # outro diálogo aberto: este espera, porque a resposta dele vale uma escolha
        $rel = New-Object Windows.Threading.DispatcherTimer; $rel.Interval = [timespan]::FromSeconds(1); $rel.Tag = $v
        $rel.Add_Tick({ param($s, $e) if (-not $script:DlgQuadro) { $s.Stop(); Show-AvisoInicio $s.Tag } }); $rel.Start(); return
    }
    if ($v.Fez -eq 'outra') {
        Show-Aviso 'O Modo Jogo só funciona com o Grabe Boost aberto. Sua conta do Windows não é administradora, então ele não consegue abrir sozinho quando o PC liga: abra o app antes de jogar.' 'O app não abre sozinho nesta conta'
        Set-Tela @{ inicioDecidido = $true }; return
    }
    $script:DlgFuga = $false
    $t = "$(if ($v.Fez -eq 'ligou') { 'Deixei ligado' } else { 'Está ligado' }): quando você entra no Windows, o app abre escondido na bandeja, ao lado do relógio. O Modo Jogo precisa dele aberto para funcionar.$(if ($script:Tela.bandeja) { ' Fechar a janela também só esconde o app; para sair, clique no ícone com o botão direito.' })`n`nPara isso existe uma tarefa agendada do Windows e uma cópia do app em $($v.Pasta).`n`nVocê pode desligar agora ou depois, em Configurações. Se desligar, eu não ligo de novo."
    $fica = Show-Dialogo 'O Grabe Boost abre junto com o Windows' $t 'Entendi' 'Desligar'
    if ($fica -or $script:DlgFuga) { Set-Tela @{ inicioDecidido = $true }; return }
    Set-Tela @{ bandeja = $false }; Request-Inicio $false
}
function Request-Inicio([bool]$quer) {
    Set-Tela @{ inicioDecidido = $true }
    Request-Tarefa 'res:inicio' $(if ($quer) { 'Abrir com o Windows' } else { 'Não abrir mais com o Windows' }) $(if ($quer) { 'Enable-ResInicio' } else { 'Disable-ResInicio' }) $null -Hist 'acao' -Reler @('inicio') -Ctx2 $quer { param($r, $c)
        if ($c.Ctx2) { Set-Tela @{ bandeja = $true } }
        Set-Status ([string]$r[$r.Count - 1])
    }
}
function Request-ChaveMj([string]$id, [bool]$quer) {
    Request-Tarefa $id 'Salvando' 'param($x) if ($x.Id -eq "mj:ativo") { Set-ModojogoAtivo $x.Ligar } else { $c = Read-ModojogoConfig; $c.RamAgendada = $x.Ligar; Save-ModojogoConfig $c }; @{ Mj = Read-ModojogoConfig }' @{ Id = $id; Ligar = $quer } { param($r, $c) $script:Mj = $r[$r.Count - 1].Mj; Set-Status $(if ($c.Id -eq 'mj:ram') { 'Preferência salva.' } elseif ($script:Mj.Ativo) { 'Modo Jogo ligado. Deixe o app aberto, minimizado ou na bandeja.' } else { 'Modo Jogo desligado.' })
        $i = Get-Extra 'inicio'
        if ($c.Id -eq 'mj:ativo' -and $script:Mj.Ativo -and $i -and -not $i.Ligado) {
            Update-Pagina; $t = 'O Modo Jogo só funciona com o Grabe Boost aberto, e ele não está abrindo com o Windows. Depois de reiniciar o PC, o Modo Jogo só volta a funcionar quando você abrir o app.'
            if ($i.OutraConta) { Show-Aviso $t 'Abra o app antes de jogar' }
            elseif (Show-Dialogo 'Abrir com o Windows?' "$t`n`nPosso deixar o app abrindo sozinho, escondido na bandeja. Uma cópia dele fica em $($i.Pasta)." 'Abrir com o Windows' 'Deixar assim') { Request-Inicio $true }
        }
    }
}
function Invoke-Peca($p, $botao) {
    $dois = [string]$botao.Tag -eq '2'
    if ($p.Tipo -eq 'marcar') { $script:Marcados[$p.Id] = [bool]$p.Ligado; if ($script:Pag -eq 'limpeza') { $n = Get-Numero 'limpeza'; $ui.txtNumero.Text = $n[0] }; return }
    if ($p.Id -like 'cfg:*') {
        $k = $p.Id.Substring(4); $c = $script:Tela.Clone(); $c[$k] = -not $c[$k]
        try { Save-Tela $c; $script:Tela = Read-Tela } catch { Show-Aviso "Não consegui salvar: $($_.Exception.Message)" }
        Update-Pagina; return
    }
    if ($p.Tipo -eq 'chave') { Invoke-Chave $p; return }
    $tipo, $resto = $p.Id.Split([char[]]':', 2)
    switch ($tipo) {
        'res'    { Request-Inicio $true; return }
        'nv'     {
            if ($dois) { Request-Extra 'nvidia' -DeNovo; $script:Extra.nvidia = @{ Estado = 'lendo' }; Update-Pagina } else { Request-Tarefa $p.Id 'Abrindo a página' 'param($u) Open-ManutNvidia $u' ([string]$script:Extra.nvidia.Dados.N.Pagina) }
            return
        }
        'ir'     { Show-Pagina $resto; return }
        'volta'  { if ($resto -like 'inicio:*') { Request-Mudanca $resto $true } else { Request-Mudanca $resto $false }; Update-Pagina; return }
        'jogo'   { Add-Jogo; return }
        'conta'  { Request-Tarefa $p.Id 'Trocando a conta' 'param($id) Set-Cs2Conta $id' $resto -Reler @('cs2') -Estados; return }
        'driver' {
            $i, $rev = $resto.Split('|'); $u = @($script:Extra.novos.Dados | Where-Object { $_.Id -eq $i }) | Select-Object -First 1
            if ($dois -or $u.Ignorado) { Request-Tarefa $p.Id 'Salvando' 'param($x) Set-ManutDriverIgnorado $x.Id $x.Rev $x.Ig' @{ Id = $i; Rev = [int]$rev; Ig = [bool]$dois } -Reler @('novos'); return }
            $t = "$($u.Titulo)`n`nO driver de agora é copiado antes, e um ponto de restauração é criado. A tela pode piscar.$(if ($p.Aviso) { "`n`n$($p.Aviso)" })"
            if ($u.PedeLicenca) { $t += "`n`nAo instalar, você aceita a licença do fabricante:`n$($u.Licenca)" }
            if (Show-Dialogo 'Instalar este driver?' $t 'Instalar' 'Cancelar' -Cuidado) { Request-TarefaComPonto @{ Id = $p.Id; Rotulo = "Instalar $($u.Titulo)"; Codigo = 'param($x) Install-ManutDriver $x.Id $x.Rev -AceitarLicenca:$x.Lic'; Arg = @{ Id = $i; Rev = [int]$rev; Lic = [bool]$u.PedeLicenca }; Hist = 'driver'; Reler = @('drivers', 'novos') } }
            return
        }
        'histdriver' { if (Show-Dialogo 'Voltar o driver anterior?' "$($p.Nome)`n`nA tela pode piscar, e talvez seja preciso reiniciar." 'Voltar' 'Cancelar' -Cuidado) { Request-Tarefa $p.Id "Voltar o driver de $($p.Nome)" 'param($id) Restore-ManutDriver $id' $resto -Hist 'driver' -Reler @('drivers') }; return }
        'loja'   { if (Show-Dialogo "Instalar $($p.Nome)?" "O winget baixa do fabricante. Ao instalar, você aceita a licença do programa." 'Instalar' 'Cancelar') { Request-TarefaComPonto @{ Id = $p.Id; Rotulo = "Instalar $($p.Nome)"; Codigo = 'param($id) Install-ManutApp $id -AceitarTermos'; Arg = $resto; Hist = 'programa'; Reler = @('programas') } }; return }
        'prog'   {
            $x = @($script:Extra.programas.Dados | Where-Object { $_.Chave -eq $resto }) | Select-Object -First 1
            if (Show-Dialogo "Desinstalar $($p.Nome)?" 'Abre o desinstalador do próprio programa. O Grabe Boost não consegue desfazer isto.' 'Abrir desinstalador' 'Cancelar' -Cuidado) {
                Request-TarefaComPonto @{ Id = $p.Id; Rotulo = "Desinstalar $($p.Nome)"; Codigo = 'param($x) $t = Start-ManutDesinstalar $x; @{ T = $t; P = $x }'; Arg = $x; Hist = 'programa'; Depois = { param($r) $v = $r[$r.Count - 1]; $script:Sobras = @{ Programa = $v.P; Previa = $null }; Set-Status $v.T } }
            }
            return
        }
        'quar'   {
            if (-not $dois) { Request-Tarefa $p.Id "Devolver sobras de $($p.Nome)" -Hist 'desfazer' 'param($id) Restore-ManutQuarentena $id' $resto -Reler @('quarentena') }
            elseif (Show-Dialogo 'Apagar de vez?' "As sobras de $($p.Nome) não poderão ser recuperadas." 'Apagar' 'Cancelar' -Cuidado) { Request-Tarefa $p.Id "Apagar sobras de $($p.Nome)" -Hist 'limpeza' 'param($id) Remove-ManutQuarentena $id' $resto -Reler @('quarentena') }
            return
        }
        'regbk'  { if (Show-Dialogo 'Restaurar este backup?' "$($p.Nome)`n`nO que foi limpo naquele dia volta ao registro." 'Restaurar' 'Cancelar') { Request-Tarefa $p.Id 'Restaurar backup do registro' 'param($f) Restore-ManutRegBackup $f' $resto -Hist 'desfazer' }; return }
        'app'    {
            if ($resto -eq 'atalho') { try { $f = & "$Pasta\recursos\Criar-Atalho.ps1" -Pasta $Pasta -Sid $Sid; Set-Status "Atalho criado: $f" } catch { Show-Aviso "Não consegui criar o atalho: $($_.Exception.Message)" } }
            elseif ($resto -eq 'bleach') {
                Request-Tarefa $p.Id 'Baixando o BleachBit' '@{ B = Get-ManutBleachBit }' $null { param($r, $c) $b = $r[$r.Count - 1].B; Set-Status 'Baixado.'
                    if (Show-Dialogo 'Abrir o BleachBit?' "Versão $($b.Versao), assinada por:`n$($b.Assinante)`n`nEle apaga mais do que o Grabe Boost, e o que apagar não volta. Leia cada item antes." 'Abrir' 'Cancelar' -Cuidado) { Request-Tarefa $c.Id 'Abrindo o BleachBit' 'param($b) Start-ManutBleachBit $b $b.Assinante' $b } }
            }
            return
        }
    }
    $a = $script:Acoes | Where-Object { $_.Id -eq $p.Id } | Select-Object -First 1; if ($a) { Request-Acao $a }
}
function Invoke-Secao($s, [string]$qual) {
    switch ("$($s.Id)/$qual") {
        'arquivos/1' { Invoke-Previa 'mn-limpar' 'limpar' }
        'arquivos/2' { Set-Status 'Calculando...' 'ocupado'; Request-Limpeza -Avisa }
        'registro/1' { Invoke-Previa 'mn-registro' 'reg' }
        'bom/2'      { Set-Status 'Analisando...' 'ocupado'; Request-Dados; Request-Estados; Request-Extra 'saude' -DeNovo; Start-Fundo '1' $null { Set-Status 'Análise atualizada.' } }
        'x:cs2/2'    { Set-Status 'Conferindo...' 'ocupado'; Request-Extra 'cs2' -DeNovo; Start-Fundo '1' $null { Set-Status 'Conferido.' } }
        'bios/1'     { Invoke-ReinicioBios }
        'nvidia/1'   { Request-Extra 'nvidia' -DeNovo; $script:Extra.nvidia = @{ Estado = 'lendo' }; Update-Pagina }
        'historico/1' { if (Show-Dialogo 'Limpar o histórico?' 'Só a lista some. Os ajustes e o backup deles continuam como estão.' 'Limpar' 'Cancelar') { try { Clear-Historico } catch { Show-Aviso $_.Exception.Message }; Update-Pagina } }
        'novos/1'    { Request-Extra 'novos' -DeNovo; $script:Extra.novos = @{ Estado = 'lendo' }; Update-Pagina }
        'sobras/1'   {
            if (-not $script:Sobras.Previa) { Request-Tarefa 'sobras' 'Procurando sobras' 'param($p) @{ S = Get-ManutSobras $p }' $script:Sobras.Programa { param($r) $script:Sobras.Previa = $r[$r.Count - 1].S; Set-Status $script:Sobras.Previa.Texto } -Reler @('programas'); return }
            $c = @($script:Sobras.Previa.Itens | Where-Object { $script:Marcados["sobra:$($_.Caminho)"] } | ForEach-Object { $_.Caminho })
            if (-not $c.Count) { Show-Aviso 'Marque o que quer mover.'; return }
            Request-Tarefa 'sobras' "Mover sobras de $($script:Sobras.Programa.Nome) para a quarentena" 'param($x) Move-ManutSobras $x.P $x.C' @{ P = $script:Sobras.Previa; C = $c } -Hist 'limpeza' { param($r) $script:Sobras = $null; Set-Status ([string]$r[$r.Count - 1]) } -Reler @('quarentena')
        }
        'loja/2'     {
            $n = Show-Pergunta 'Buscar um programa' 'Escreva o nome. A busca é feita no winget e não instala nada.' 'Buscar'; if (-not $n) { return }
            Request-Tarefa 'loja' 'Buscando' 'param($n) Find-ManutApp $n' $n { param($r) Set-Status 'Busca pronta.'; $t = (@($r) -join "`n").Trim()
                $id = Show-Pergunta 'Instalar qual?' "$t`n`nPara instalar, escreva o Id exato, como aparece na segunda coluna. Você aceita a licença do programa." 'Instalar'
                if ($id) { Request-TarefaComPonto @{ Id = "loja:$id"; Rotulo = "Instalar $id"; Codigo = 'param($id) Install-ManutApp $id -AceitarTermos'; Arg = $id; Hist = 'programa'; Reler = @('programas') } } }
        }
        'g:DNS/1'    { Request-Tarefa 'dns' 'Medindo os servidores de DNS' '@{ L = @(Test-ManutDnsLatencia) }' $null { param($r) $script:DnsMedido = $r[$r.Count - 1].L; Set-Status 'Medição pronta. Menor é melhor.' } }
        'g:DNS/2'    { $n = Show-Pergunta 'Usar outro DNS' "Escreva um ou mais endereços, separados por espaço. Exemplo: 1.1.1.1 1.0.0.1`n`nIsto só guarda os endereços. Depois ligue a chave DNS personalizado." 'Guardar'; if ($n) { Request-Tarefa 'dns' 'Guardando o DNS' 'param($t) [void](Set-ManutDnsPersonalizado @($t -split "[\s,;]+")); "Guardado. Agora ligue a chave DNS personalizado."' $n -Estados } }
        'feitos/1'   {
            $ids = @((Read-Backup).Keys | Where-Object { $_ -notlike 'mj-*' -or $script:Passo.Ligados -notcontains $_ }); if (-not $ids.Count) { return }
            if (Show-Dialogo 'Desfazer tudo?' 'Todas as mudanças feitas pelo Grabe Boost voltam ao valor que estava antes.' 'Desfazer tudo' 'Cancelar') {
                Request-Lote $ids $false 'Desfeito. Reinicie o PC para concluir.' 'Alguns itens não voltaram'
            }
        }
    }
}

# ---------- Navegação ----------
$grupo = ''
foreach ($p in $script:Paginas) {
    if ($p.Grupo -ne $grupo) {
        $grupo = $p.Grupo; $t = New-Object Windows.Controls.TextBlock; $t.Text = $grupo; $t.FontSize = 13; $t.Foreground = '#8B9CAB'; $t.Margin = '10,11,0,3'; [void]$ui.menu.Children.Add($t)
    }
    $rb = New-Object Windows.Controls.RadioButton; $rb.Style = $janela.FindResource('Menu'); $rb.Content = $p.Nome; $rb.Tag = [Windows.Media.Geometry]::Parse($p.Icone); $rb.Uid = $p.Id
    $rb.Add_Checked({ param($s, $e) Open-Pagina $s.Uid }); [void]$ui.menu.Children.Add($rb); $ui["m$($p.Id)"] = $rb
}
function Show-Pagina([string]$id) { $ui["m$id"].IsChecked = $true }
function Open-Pagina([string]$id) {
    $script:Pag = $id; $p = $script:Paginas | Where-Object { $_.Id -eq $id } | Select-Object -First 1; $ini = $id -eq 'inicio'
    $ui.topoInicio.Visibility = $(if ($ini) { 'Visible' } else { 'Collapsed' }); $ui.topoPagina.Visibility = $(if ($ini) { 'Collapsed' } else { 'Visible' })
    $ui.filtros.Visibility = $(if ($id -eq 'tweaks') { 'Visible' } else { 'Collapsed' }); $ui.medir.Visibility = $(if ($id -eq 'cs2') { 'Visible' } else { 'Collapsed' })
    $ui.txtTitulo.Text = $p.Nome; $ui.txtDescricao.Text = [string]$p.Texto
    if ($script:Estados.Count) { Request-Medidas $id; foreach ($k in $ExtrasDaPagina[$id]) { Request-Extra $k } }; Update-Pagina; $ui.rolagem.ScrollToTop()
    if ($Anima) {
        $o = New-Object Windows.Media.Animation.DoubleAnimation 0.2, 1, ([Windows.Duration][timespan]::FromMilliseconds(160)); $o.FillBehavior = 'Stop'
        $ui.lstSecoes.BeginAnimation([Windows.UIElement]::OpacityProperty, $o)
    }
}

$ui.lstSecoes.AddHandler([Windows.Controls.Primitives.ButtonBase]::ClickEvent, [Windows.RoutedEventHandler] { param($s, $e)
    $b = $e.OriginalSource; $d = $b.DataContext
    if ($d -is [MBTela.Peca]) { Invoke-Peca $d $b } elseif ($d -is [MBTela.Secao]) { Invoke-Secao $d ([string]$b.Tag) }
})
$ui.btRecomendados.Add_Click({ Invoke-Recomendados }); $ui.btIrAnalise.Add_Click({ Show-Pagina 'analise' })
foreach ($n in 'Todos', 'Recomendados', 'Ligados', 'Atencao', 'Arriscados') { $ui["f$n"].Add_Checked({ param($s, $e) $script:Filtro = $s.Name.Substring(1); Update-Pagina }) }
$relBusca = New-Object Windows.Threading.DispatcherTimer; $relBusca.Interval = [timespan]::FromMilliseconds(220); $relBusca.Add_Tick({ $relBusca.Stop(); Update-Pagina })
$ui.cxBusca.Add_TextChanged({ $relBusca.Stop(); $relBusca.Start() })
$ui.btMedir.Add_Click({
    $r = ConvertFrom-Vprof $ui.cxVprof.Text
    if (-not $r) { Show-Aviso 'Cole a linha do console que tem Avg= e P1=.' 'Não achei os números'; return }
    $n = $ui.cxRotulo.Text.Trim(); if (-not $n) { $n = 'Teste' }
    try { Add-Medicao $n $r; $ui.cxVprof.Text = ''; Update-Medicoes; Set-Status 'Medição salva.' } catch { Show-Aviso $_.Exception.Message }
})
$ui.dlgSim.Add_Click({ Close-Dialogo $true }); $ui.dlgNao.Add_Click({ Close-Dialogo $false })
$janela.Add_PreviewKeyDown({ param($s, $e)
    if ($e.Key -eq 'Escape' -and $ui.camada.Visibility -eq 'Visible') { $e.Handled = $true; $script:DlgFuga = $true; Close-Dialogo $false }
    elseif ($e.Key -eq 'F' -and [Windows.Input.Keyboard]::Modifiers -eq 'Control' -and $ui.camada.Visibility -ne 'Visible') { $e.Handled = $true; Show-Pagina 'tweaks'; [void]$ui.cxBusca.Focus() }
})
$ui.btMin.Add_Click({ $janela.WindowState = 'Minimized' }); $ui.btFechar.Add_Click({ $janela.Close() })
$ui.btMax.Add_Click({ $janela.WindowState = $(if ($janela.WindowState -eq 'Maximized') { 'Normal' } else { 'Maximized' }) })
$ui.txtModo.Text = $(if ($script:Motor.Admin) { 'Administrador: pode aplicar' } else { 'Modo leitura. Abra de novo e aceite o pedido de administrador para mudar ajustes.' })
New-Arte; Update-Cs2; Update-Medicoes; $ui.minicio.IsChecked = $true

# ---------- Execução ----------
$script:Sinc = [hashtable]::Synchronized(@{ Gpu = $null; Temp = $null; Pausa = $false; Fim = $false })
$rsGpu = [runspacefactory]::CreateRunspace(); $rsGpu.Open(); $psGpu = [powershell]::Create(); $psGpu.Runspace = $rsGpu
[void]$psGpu.AddScript({ param($s)
    $smi = Join-Path ([Environment]::SystemDirectory) 'nvidia-smi.exe'; if (-not (Test-Path -LiteralPath $smi)) { return }
    while (-not $s.Fim) {
        if (-not $s.Pausa) {
            $l = & $smi --query-gpu=utilization.gpu,temperature.gpu --format=csv,noheader,nounits | Select-Object -First 1
            if ($l -match '(\d+)\s*,\s*(\d+)') { $s.Gpu = [int]$Matches[1]; $s.Temp = [int]$Matches[2] }
        }
        Start-Sleep -Seconds 2
    }
}).AddArgument($script:Sinc)

$janela.Add_SourceInitialized({ [MB.Nativo]::Moldura((New-Object Windows.Interop.WindowInteropHelper $janela).Handle) })
$DesenhoMax = $ui.btMax.Tag; $DesenhoRest = [Windows.Media.Geometry]::Parse('M 0.5,3.5 H 7.5 V 10.5 H 0.5 Z M 3.5,3.5 V 0.5 H 10.5 V 7.5 H 7.5')
function Update-Pausa { $script:Sinc.Pausa = $janela.WindowState -eq 'Minimized' -or -not $janela.IsVisible }
$janela.Add_IsVisibleChanged({ Update-Pausa })
# Minimizado ou na bandeja, o app não mede nem desenha nada, para não gastar processador enquanto você joga.
$janela.Add_StateChanged({
    Update-Pausa; $cheia = $janela.WindowState -eq 'Maximized'
    $ui.raiz.Margin = $(if ($cheia) { 7 } else { 0 }); $ui.btMax.Tag = $(if ($cheia) { $DesenhoRest } else { $DesenhoMax })
})
$relFila = New-Object Windows.Threading.DispatcherTimer; $relFila.Interval = [timespan]::FromMilliseconds(100); $relFila.Add_Tick({ Step-Fila })
$relUso = New-Object Windows.Threading.DispatcherTimer; $relUso.Interval = [timespan]::FromSeconds(2)
function Update-Uso {
    if ($script:Sinc.Pausa) { return }
    Add-Amostra 'Cpu' ([MB.Nativo]::Cpu()) '%'; Add-Amostra 'Ram' ([MB.Nativo]::Memoria()) '%'
    if ($null -ne $script:Sinc.Gpu) { Add-Amostra 'Gpu' $script:Sinc.Gpu '%'; Add-Amostra 'Temp' $script:Sinc.Temp ' °C' }
    Update-Cs2
}
$relUso.Add_Tick({ Update-Uso })
$relPasso = New-Object Windows.Threading.DispatcherTimer; $relPasso.Interval = [timespan]::FromSeconds(4); $relPasso.Add_Tick({ Request-Passo })
# Escondido, só o Modo Jogo roda. As leituras das páginas ficam para quando a janela aparecer.
function Start-Motorzinho { if ($script:Rs) { return }; Start-Trabalhador; $relFila.Start(); $relPasso.Start() }
$script:Leu = $false
$janela.Add_ContentRendered({
    if ($script:Leu) { return }; $script:Leu = $true
    Start-Motorzinho; Request-Dados; Request-Estados; if ($ExtrasDaPagina[$script:Pag]) { foreach ($k in $ExtrasDaPagina[$script:Pag]) { Request-Extra $k } }; Request-Extra 'saude'; Request-Limpeza
    if (-not $Captura -and $script:Icone) { Request-InicioPadrao }
    [void][MB.Nativo]::Cpu(); $relUso.Start(); [void]$psGpu.BeginInvoke()
})

# ---------- Bandeja ----------
$script:Icone = $null; $script:Sair = $false; $script:AvisouBandeja = $false
function Show-Janela {
    if (-not $janela.IsVisible) { $janela.Show() }
    if ($janela.WindowState -eq 'Minimized') { $janela.WindowState = 'Normal' }
    [void]$janela.Activate(); $janela.Topmost = $true; $janela.Topmost = $false   # o Windows nem sempre deixa um programa vir para a frente sozinho
}
function Hide-Janela {
    $janela.Hide()
    if ($script:Icone -and -not $script:AvisouBandeja) { $script:AvisouBandeja = $true; $script:Icone.ShowBalloonTip(5000, $NomeApp, 'Continuo aqui na bandeja. Para fechar de vez, clique com o botão direito e escolha Sair.', 'Info') }
}
function Get-TextoModoJogo { if (-not $script:Mj.Ativo) { return 'Modo Jogo desligado' }; if ($script:Passo.Jogo) { return "Modo Jogo valendo: $($script:Passo.Jogo)" }; return 'Modo Jogo esperando um jogo' }
function Update-Bandeja {
    if (-not $script:Icone) { return }
    $t = Get-TextoModoJogo; $script:ItemEstado.Text = $t; $d = "$NomeApp`n$t"
    if ($d.Length -gt 63) { $d = $d.Substring(0, 62) + [char]0x2026 }; if ($script:Icone.Text -ne $d) { $script:Icone.Text = $d }   # o Windows só aceita 63 letras
}
function New-Bandeja {
    $script:Icone = New-Object Windows.Forms.NotifyIcon; $script:Icone.Icon = New-Object Drawing.Icon "$Pasta\recursos\GrabeBoost.ico", ([Windows.Forms.SystemInformation]::SmallIconSize)
    $m = New-Object Windows.Forms.ContextMenuStrip
    $abrir = $m.Items.Add('Abrir o Grabe Boost'); $abrir.Font = New-Object Drawing.Font $abrir.Font, ([Drawing.FontStyle]::Bold); $abrir.Add_Click({ Show-Janela })
    $script:ItemEstado = $m.Items.Add('Modo Jogo'); $script:ItemEstado.Enabled = $false
    [void]$m.Items.Add('-'); $sair = $m.Items.Add('Sair'); $sair.Add_Click({ Close-Tudo })
    $m.Add_Opening({ Update-Bandeja }); $script:Icone.ContextMenuStrip = $m
    $script:Icone.Add_MouseClick({ param($s, $e) if ($e.Button -eq 'Left') { Show-Janela } }); $script:Icone.Add_BalloonTipClicked({ Show-Janela })
    Update-Bandeja; $script:Icone.Visible = $true
}
function Close-Tudo { $script:Sair = $true; $janela.Close() }
$script:PodeFechar = $false
$janela.Add_Closing({ param($s, $e)
    if ($script:PodeFechar) { return }
    if ($script:Tela.bandeja -and -not $script:Sair) { $e.Cancel = $true; Hide-Janela; return }
    if (($script:Atual -and $script:Atual.Grava) -or @($script:Fila | Where-Object { $_.Grava }).Count) { $e.Cancel = $true; $script:Sair = $false; Show-Janela; Set-Status 'Espere terminar a tarefa atual antes de fechar.' 'erro'; return }
    # O Modo Jogo devolve tudo antes de o app sair.
    if (@($script:Passo.Ligados).Count -or ($script:Atual.Passo)) {
        $e.Cancel = $true; $relPasso.Stop(); Set-Status 'Devolvendo o que o Modo Jogo mudou...' 'ocupado'
        Start-Fundo 'Stop-Integracao' $null -Grava { param($r, $erro)
            if ($erro) { $script:Passo.Ligados = @(); Set-Status 'Nem tudo voltou.' 'erro'; Show-Aviso "$erro`n`nO backup foi mantido. O app tenta de novo na próxima vez que abrir." }
            $script:PodeFechar = $true; $janela.Close()
        }
        return
    }
    Close-Dialogo $false
})

# Um erro inesperado vira aviso na tela em vez de derrubar o app.
$janela.Dispatcher.Add_UnhandledException({ param($s, $e)
    $e.Handled = $true; $x = $e.Exception; while ($x.InnerException) { $x = $x.InnerException }
    if ($Captura) { $script:CodigoSaida = 1; Write-Host "ERRO NA TELA: $($x.Message) $($x.ErrorRecord.InvocationInfo.PositionMessage)" } else { Set-Status "Algo deu errado: $($x.Message)" 'erro' }
})
if ($Captura) { . "$Pasta\testes\Captura.ps1"; [Environment]::Exit($script:CodigoSaida) }
# O aviso que outra abertura do app manda para esta aparecer. O usuário comum pode avisar, e mais nada.
$aviso = $null; $pedeSair = $null
if ($script:Motor.Admin) {
    try {
        $novo = $false; $quem = New-Object Security.AccessControl.EventWaitHandleSecurity
        foreach ($r in @([Security.Principal.WindowsIdentity]::GetCurrent().User.Value, 'FullControl'), @('S-1-5-32-544', 'FullControl'), @($Sid, 'Modify, Synchronize')) { $quem.AddAccessRule((New-Object Security.AccessControl.EventWaitHandleAccessRule (New-Object Security.Principal.SecurityIdentifier $r[0]), $r[1], 'Allow')) }
        $aviso = [Threading.EventWaitHandle]::new($false, 'AutoReset', $NomeAviso, [ref]$novo, $quem)
    } catch { $aviso = $null }
    try {
        $so = New-Object Security.AccessControl.EventWaitHandleSecurity
        $so.AddAccessRule((New-Object Security.AccessControl.EventWaitHandleAccessRule (New-Object Security.Principal.SecurityIdentifier 'S-1-5-32-544'), 'FullControl', 'Allow'))
        $pedeSair = [Threading.EventWaitHandle]::new($false, 'AutoReset', $NomeSair, [ref]$novo, $so)
    } catch { $pedeSair = $null }
}
$relAbrir = New-Object Windows.Threading.DispatcherTimer; $relAbrir.Interval = [timespan]::FromMilliseconds(400); $relAbrir.Add_Tick({ if ($aviso -and $aviso.WaitOne(0)) { Show-Janela }; if ($pedeSair -and $pedeSair.WaitOne(0)) { Close-Tudo } })
$relAbrir.Start()
try { New-Bandeja } catch { $script:Icone = $null }
# Sem ícone na bandeja não haveria como voltar: nesse caso a janela aparece, e fechar fecha mesmo.
if (-not $script:Icone) { $script:Tela.bandeja = $false; $Escondido = $false }
$janela.Add_Closed({ $janela.Dispatcher.InvokeShutdown() })
if ($Escondido) { [void](New-Object Windows.Interop.WindowInteropHelper $janela).EnsureHandle(); $script:Sinc.Pausa = $true; Start-Motorzinho } else { $janela.Show() }
[Windows.Threading.Dispatcher]::Run()
if ($script:Icone) { $script:Icone.Visible = $false; $script:Icone.Dispose() }
$relFila.Stop(); $relUso.Stop(); $relPasso.Stop(); $script:Sinc.Fim = $true
[Environment]::Exit(0)
