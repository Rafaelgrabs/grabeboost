# Só desenvolvimento: PC de mentira para ver e ensaiar a tela. Carregado no trabalhador por GrabeBoost.ps1 -Captura <pasta> -RaizTeste <chave> -Preparo <este arquivo>.
if (-not $script:Motor.Teste) { throw 'Dados.ps1 só serve com -RaizTeste.' }
$script:Motor.Admin = $true; $script:FuncFalso = @{}
foreach ($a in $script:Catalogo) { foreach ($o in $a.Ops) { if ($o.T -eq 'Func') { $o.Ler = { param($o) $script:FuncFalso["$($o.P)|$($o.N)"] }; $o.Gravar = { param($o, $valor) $script:FuncFalso["$($o.P)|$($o.N)"] = $valor } } }; if ($a.Id -like 'mn-*' -or $a.Id -like 'cs2-*') { $a.Requisitos = $null } }
$script:FuncFalso['tcp|congestionamento'] = 'sem-bbr'; $script:FuncFalso['dns|placas'] = 'v4=;v6='; $script:FuncFalso['steam-localconfig|LaunchOptions do CS2'] = '-high -threads 9 +fps_max 0'
# windows10.txt na pasta de dados simula um Windows 10 22H2
$script:Falso10 = Test-Path -LiteralPath (Join-Path $script:Motor.Dados 'windows10.txt')
function Get-DadosPc {
    $script:Motor.Pc = [pscustomobject]@{ Notebook = $false; Cpu = 'AMD Ryzen 5 5600'; Nucleos = '6 núcleos, 12 threads'; Gpu = 'NVIDIA GeForce RTX 4060'; Driver = '596.21'; Hz = 144; HzMax = 144; Tela = '1920 x 1080'; RamGB = 32; RamPentes = 2; RamVel = 3200; RamNominal = 3200
        Placa = 'B550M'; PlacaMarca = 'Gigabyte'; Bios = 'F1'; BiosData = [datetime]'2025-06-10'; So = $(if ($script:Falso10) { 'Windows 10 Pro' } else { 'Windows 11 Pro' }); Build = $(if ($script:Falso10) { '19045' } else { '26300' }); Boot = (Get-Date).AddHours(-3); Hvci = $true; SecureBoot = $true; Tpm = $true; Bar1 = 256; Uefi = $true; Trim = $true; LivrePct = 41; LivreGB = 382; Faceit = $true
        Pesados = @([pscustomobject]@{ Nome = 'chrome'; MB = 1840 }, [pscustomobject]@{ Nome = 'Discord'; MB = 512 }); Disco = 'SSD NVMe 1 TB' }
    return $script:Motor.Pc
}
function Test-Cs2Aberto { return $false }
$video = Join-Path $script:Motor.Dados 'cs2_video.txt'; [void][IO.Directory]::CreateDirectory($script:Motor.Dados)
$ops = @($script:Catalogo | ForEach-Object { $_.Ops } | Where-Object { $_.T -eq 'Cs2' } | ForEach-Object { $_.N } | Select-Object -Unique)
[IO.File]::WriteAllText($video, "`"video.cfg`"`n{`n" + (($ops | ForEach-Object { "`t`"$_`"`t`t`"$(if ($_ -match 'fsr|low_latency') { 0 } else { 1 })`"`n" }) -join '') + "}`n"); $script:Motor.VideoCs2 = $video
function Get-Cs2Deteccao { [pscustomobject]@{ Contas = @([pscustomobject]@{ Id = '1001'; Nome = 'conta principal'; TemVideo = $true }, [pscustomobject]@{ Id = '1002'; Nome = 'conta 2'; TemVideo = $false }); Conta = $(if ($script:Cs2ContaEscolhida) { $script:Cs2ContaEscolhida } else { '1001' }) } }
function Set-Cs2Conta([string]$Id) { $script:Cs2ContaEscolhida = $Id }
function Get-Cs2LaunchOptions { Get-Cs2LaunchAuditoria $script:FuncFalso['steam-localconfig|LaunchOptions do CS2'] }
function Get-Cs2Checklist {
    foreach ($i in @('TPM 2.0', 'ok', 'Versão 2.0, ligado.'), @('Secure Boot', 'ok', 'Ligado.'), @('VBS e IOMMU', 'ok', 'Ativos.'), @('Integridade da Memória (HVCI)', 'ok', 'Ligada.'), @('Monitor no Hz máximo', 'ok', '144 Hz.'), @('Aceleração do mouse desligada', 'atencao', 'Está ligada. O ajuste do mouse em Tweaks resolve.'), @('TCP sem BBR2', 'nao-se-aplica', 'Este Windows não usa BBR2.'), @('Launch Options limpas', 'atencao', '2 opções antigas.')) { [pscustomobject]@{ Id = $i[0]; Nome = $i[0]; Estado = $i[1]; Detalhe = $i[2] } }
}
function Get-GpuPerifericos { foreach ($i in @('Mouse', 'Mouse compatível com HID', 'Logitech', ''), @('Teclado', 'Teclado HID', '', ''), @('Rede', 'Realtek PCIe GbE', 'Realtek', '1000 Mbps')) { [pscustomobject]@{ Tipo = $i[0]; Nome = $i[1]; Fabricante = $i[2]; Detalhe = $i[3] } } }
function Get-GpuCim([string]$classe, [string]$espaco) { if ($classe -eq 'Win32_Tpm') { return @([pscustomobject]@{ SpecVersion = '2.0, 0, 1.59'; IsEnabled_InitialValue = $true }) }; return @() }
function Get-GpuVolumes { [pscustomobject]@{ Letra = 'C'; Tipo = 'SSD' } }
function Get-ManutSaude { foreach ($i in @('Discos', 'ok', 'Todos saudáveis.', ''), @('Desligamentos inesperados', 'atencao', '2 em 30 dias.', 'Se não faltou luz, confira a fonte.'), @('Erros de hardware', 'ok', 'Nenhum em 30 dias.', ''), @('Antivírus', 'ok', 'Defender ligado e atualizado.', ''), @('Windows Update', 'desconhecido', 'Não consegui ler: acesso negado.', '')) { New-ManutSaude $i[0] $i[0] $i[1] $i[2] $i[3] } }
function Get-ManutPreviaLimpeza([string[]]$Ids) {
    $g = @(foreach ($c in Get-ManutLimpeza) { if ($Ids -contains $c.Id) { $n = 10 * $c.Id.Length; [pscustomobject]@{ Id = $c.Id; Nome = $c.Nome; Quantidade = $n; Bytes = 37MB * $n; Originais = @() } } }); $t = 0L; foreach ($i in $g) { $t += $i.Bytes }
    [pscustomobject]@{ Tipo = 'limpeza'; Grupos = $g; Itens = @(1..5); Bytes = $t; Texto = "5 arquivos, $(Format-ManutTamanho $t)" }
}
function Clear-ManutLimpeza($Previa) { $script:LimpouComPrevia = $Previa.Tipo; [pscustomobject]@{ Texto = "$(Format-ManutTamanho $Previa.Bytes) liberados em 5 arquivos." } }
function Get-ManutPreviaRegistro([string[]]$Ids) { [pscustomobject]@{ Tipo = 'registro'; Itens = @([pscustomobject]@{ Mostra = 'Fonte antiga.ttf'; Motivo = 'O arquivo não existe.' }); Texto = '1 itens' } }
function Clear-ManutRegistro($Previa) { [pscustomobject]@{ Texto = '1 item removido.' } }
function Get-ManutDrivers { foreach ($i in @('NVIDIA GeForce RTX 4060', 'NVIDIA', '32.0.15.9621'), @('Realtek PCIe GbE Family Controller', 'Realtek', '10.77.1003.2025'), @('AMD SMBus', 'Advanced Micro Devices', '5.12.0.44')) { [pscustomobject]@{ Dispositivo = $i[0]; Fabricante = $i[1]; Versao = $i[2]; Data = [datetime]'2026-09-02'; Assinado = $true; Terceiros = $true } } }
function Get-ManutHistoricoDrivers { @() }
function Find-ManutDriverNovo { [pscustomobject]@{ Id = '00000000-0000-0000-0000-000000000001'; Revisao = 1; Titulo = 'Realtek - Net - 10.80.0.0'; Classe = 'Net'; Fabricante = 'Realtek'; Data = [datetime]'2026-11-20'; Ignorado = $false; PedeLicenca = $false; Licenca = '' } }
function Get-ManutServicos { [pscustomobject]@{ Tipo = 'servico'; Nome = 'Serviço de atualização do Google'; Fabricante = 'Google LLC'; Rodando = $true; Ativo = $true; Ajuste = @{ Id = 'mn-servico:gupdate' } } }
function Get-ManutTarefas { [pscustomobject]@{ Tipo = 'tarefa'; Nome = 'OneDrive Standalone Update'; Fabricante = 'Microsoft'; Rodando = $false; Ativo = $true; Ajuste = @{ Id = 'mn-tarefa:\OneDrive' } } }
function Get-ManutPastaInicializar { @() }
function Get-ManutProgramas { foreach ($i in @('Discord', 'Discord Inc.', '1.0.9190', 310MB), @('Google Chrome', 'Google LLC', '143.0', 0), @('Steam', 'Valve Corporation', '2.10', 0)) { [pscustomobject]@{ Nome = $i[0]; Fabricante = $i[1]; Versao = $i[2]; Bytes = $i[3]; Chave = "HKLM:\falso\$($i[0])" } } }
function Get-ManutQuarentena { @() }
function Get-ManutVcRuntime { foreach ($a in 'x64', 'x86') { [pscustomobject]@{ Arquitetura = $a; Instalado = $true; Versao = 'v14.44' } } }
$script:PontosFalsos = @([pscustomobject]@{ Numero = 1; Nome = 'Windows Update'; Data = (Get-Date).AddDays(-8) })
function Get-ManutPontos { return $script:PontosFalsos }
# desligada.txt na pasta de dados simula a Proteção do Sistema desligada
function Test-ManutProtecaoDesligada { return Test-Path -LiteralPath (Join-Path $script:Motor.Dados 'desligada.txt') }
function New-ManutPontoRestauracao([string]$Nome) { if (Test-ManutProtecaoDesligada) { throw 'A proteção está desligada.' }; $script:PontosFalsos = @([pscustomobject]@{ Numero = $script:PontosFalsos.Count + 1; Nome = $Nome; Data = (Get-Date) }) + $script:PontosFalsos }
function Enable-ManutProtecao { [IO.File]::Delete((Join-Path $script:Motor.Dados 'desligada.txt')); 'Proteção do sistema ligada.' }
$script:ResFalso = $false; $script:ResFalta = $false
function Get-ResEstado { @{ Ligado = $script:ResFalso; Existe = $script:ResFalso; Nova = $false; Falta = $script:ResFalta; Pasta = 'C:\Program Files\GrabeBoost'; Desatualizado = $false; OutraConta = $false } }
function Enable-ResInicio { if (Test-Path -LiteralPath (Join-Path $script:Motor.Dados 'inicio-falha.txt')) { throw 'Falha de mentira.' }; $script:ResFalso = $true; $script:ResFalta = $false; 'O Grabe Boost vai abrir na bandeja quando você entrar no Windows.' }
function Disable-ResInicio { $script:ResFalso = $false; 'O Grabe Boost não abre mais com o Windows.' }
function Get-ManutNvidia { [pscustomobject]@{ Estado = 'novo'; Placa = 'NVIDIA GeForce RTX 4060'; Instalada = '596.21'; Nova = '621.47'; Data = [datetime]'2026-12-01'; Texto = 'Há a versão 621.47. Você usa a 596.21.'; Pagina = 'https://www.nvidia.com/Download/index.aspx' } }
function Get-SinalTogs { @{ Instalado = $true; Mexeu = $true; Plano = $false } }
function Get-ManutRegBackups { @() }
function Test-ManutDnsLatencia { [pscustomobject]@{ Id = 'cloudflare'; Nome = 'Cloudflare'; Servidor = '1.1.1.1'; Ms = 8.4; Falhas = 0 } }
function Get-ModojogoRamUso { 47 }
function Get-ModojogoInstalados { @(@{ Nome = 'Counter-Strike 2'; Caminho = 'C:\Steam\cs2.exe' }, @{ Nome = 'Rocket League'; Caminho = 'C:\Steam\RocketLeague.exe' }) }
$script:JogoFalso = $null
function Get-ModojogoJogoAberto { if (Test-Path -LiteralPath (Join-Path $script:Motor.Dados 'jogo.txt')) { return @{ Nome = 'Counter-Strike 2' } } }
Write-Reg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' 'Discord' 'String' 'C:\Apps\Discord.exe'
Write-Reg 'HKCU:\Software\Microsoft\GameBar' 'AutoGameModeEnabled' 'DWord' '1'
