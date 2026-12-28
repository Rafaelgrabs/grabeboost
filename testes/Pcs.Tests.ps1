# Confere o que o app diz e recomenda em PCs diferentes, todos de mentira. Nada do sistema muda.
$ErrorActionPreference = 'Stop'
$nuc = Join-Path $PSScriptRoot '../nucleo'
. "$nuc/Motor.ps1"; . "$nuc/Catalogo.ps1"; . "$PSScriptRoot/RegistroFalso.ps1"; . "$nuc/Integracao.ps1"; . "$nuc/Paginas.ps1"
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mp_' + [guid]::NewGuid().ToString('N')); Initialize-MotorFalso $tmp
$Menta = 'm'; $Ambar = 'a'; $Gelo = 'g'; $Risco = 'r'; $Fraco = 'f'; $script:Mudando = @{}; $script:Extra = @{}; $script:Listas = @{}; $script:Dados = $null
function New-Peca($h) { return [pscustomobject]@{ Id = $h.Id; Nome = [string]$h.Nome; Texto = [string]$h.Texto; Extra = [string]$h.Extra; Valor = [string]$h.Valor } }
function New-Secao([string]$id, [string]$nome, $itens, $h) { [void]$h; return [pscustomobject]@{ Id = $id; Nome = $nome; Itens = @($itens | Where-Object { $_ }) } }
function Format-Plural([int]$n, [string]$um, [string]$varios) { if ($n -eq 1) { return "1 $um" }; return "$n $varios" }
function Format-Tamanho([long]$b) { return "$b" }
. "$nuc/Secoes.ps1"
$script:ok = 0; $script:falhas = 0
function Confirm-Que([string]$nome, $c) { if ($c) { $script:ok++ } else { $script:falhas++; Write-Host "FALHOU  $nome" } }
function New-Pc([hashtable]$h) {
    $p = @{ Notebook = $false; Cpu = 'AMD Ryzen 5 5600'; Gpu = 'NVIDIA GeForce RTX 4060'; Driver = '600.00'; Hz = 144; HzMax = 144; Tela = '1920 x 1080'; RamGB = 16; RamPentes = 2; RamVel = 3200; RamNominal = 3200; Placa = 'X'; PlacaMarca = 'ASUSTeK'; Bios = '1'; BiosData = (Get-Date); So = 'Windows 11 Pro'; Build = '26100'; Boot = (Get-Date); Hvci = $true; SecureBoot = $true; Tpm = $true; Bar1 = 8192; Uefi = $true; Trim = $true; LivrePct = 50; LivreGB = 400; Faceit = $false; Pesados = @(); Disco = 'SSD' }
    foreach ($k in $h.Keys) { $p[$k] = $h[$k] }; return [pscustomobject]$p
}
# Tudo que a tela mostraria sobre este PC, num texto só, e os recomendados que valem nele.
function Get-Retrato($pc) {
    $script:Motor.Pc = $pc; $script:Dados = $pc; Update-Recomendados $pc
    $t = @(Get-Analise $pc | ForEach-Object { "$($_.Nome). $($_.Texto)" }) + @(Get-ItensBios $pc | ForEach-Object { "$($_.Nome). $($_.Texto) $($_.Extra) [$($_.Valor)]" })
    foreach ($s in @(Get-SecoesSync) + @(Get-SecoesNvidia) + @(Get-SecoesBios)) { foreach ($i in $s.Itens) { $t += "$($i.Nome). $($i.Texto) $($i.Extra)" } }
    $rec = @($script:Catalogo | Where-Object { $_.Rec -and $_.Id -notlike 'mn-*' -and $(try { Test-Requisitos $_ } catch { $false }) } | ForEach-Object { $_.Id })
    return @{ Texto = $t -join "`n"; Rec = $rec }
}
try {
    $intel = Get-Retrato (New-Pc @{ Cpu = '13th Gen Intel(R) Core(TM) i7-13700K'; Placa = 'Z790'; PlacaMarca = 'Micro-Star'; RamVel = 6000; RamNominal = 6000; Hz = 240; HzMax = 240 })
    Confirm-Que 'Intel: sem termos da AMD' ($intel.Texto -notmatch 'SVM e IOMMU|fTPM ligados|PBO|DOCP|AM4' -and $intel.Texto -match 'VT-x e VT-d' -and $intel.Texto -match 'PTT')
    Confirm-Que 'Intel: teto de FPS acompanha o monitor' ($intel.Texto -match '224 em 240 Hz')
    $amd = Get-Retrato (New-Pc @{ Gpu = 'AMD Radeon RX 7600'; Driver = $null; Bar1 = $null })
    Confirm-Que 'placa AMD: sem Reflex, G-Sync nem painel da NVIDIA' ($amd.Texto -notmatch 'Reflex|G-Sync|painel da NVIDIA|NVIDIA App' -and $amd.Texto -match 'FreeSync' -and $amd.Rec -notcontains 'cs2reflex')
    Confirm-Que 'placa AMD: Resizable BAR sem leitura não vira "Ligar"' ($amd.Texto -match 'Resizable BAR[^\[]*\[Confira\]')
    $note = Get-Retrato (New-Pc @{ Notebook = $true; Cpu = 'Intel(R) Core(TM) i5-12450H'; Gpu = 'NVIDIA GeForce RTX 3050 Laptop GPU'; RamVel = 2666; RamNominal = 3200; Hz = 0; HzMax = 0 })
    Confirm-Que 'notebook: modo de energia não é recomendado' ($note.Rec -notcontains 'modoenergia' -and $note.Texto -match 'tomada')
    Confirm-Que 'notebook: não manda ligar XMP nem fala em 0 Hz' ($note.Texto -notmatch 'XMP|parece desligado| 0 Hz')
    Confirm-Que 'Hz desconhecido: não inventa um número de FPS' ($note.Texto -match 'uns 5% a menos' -and $note.Texto -notmatch 'em 144 Hz')
    $x3d = Get-Retrato (New-Pc @{ Cpu = 'AMD Ryzen 9 7950X3D 16-Core Processor' }); $x1 = Get-Retrato (New-Pc @{ Cpu = 'AMD Ryzen 7 7800X3D 8-Core Processor' })
    Confirm-Que 'X3D de dois blocos: gravação e modo de energia ficam de fora' ($x3d.Rec -notcontains 'gravacao' -and $x3d.Rec -notcontains 'modoenergia' -and $x3d.Texto -match 'Game Bar')
    Confirm-Que 'X3D de um bloco: recomendados normais' ($x1.Rec -contains 'gravacao' -and $x1.Rec -contains 'modoenergia')
    $oito = Get-Retrato (New-Pc @{ RamGB = 8; RamPentes = 1 }); Confirm-Que '8 GB: avisa da memória e do pente único' ($oito.Texto -match '8 GB de memória é pouco' -and $oito.Texto -match 'Só um pente')
    $w10 = Get-Retrato (New-Pc @{ Build = '19045'; So = 'Windows 10 Pro'; Gpu = 'NVIDIA GeForce GTX 1060'; Bar1 = 256 })
    Confirm-Que 'Windows 10: ajuste do 11 some e o FACEIT é explicado' ($w10.Rec -notcontains 'janela' -and $w10.Texto -match 'atualizações estendidas')
    Confirm-Que 'Windows 10: não diz que o ajuste some da tela' ($w10.Texto -match 'Não se aplica' -and $w10.Texto -match 'versão 22H2, a sua')
    Confirm-Que 'Windows 10 antigo: manda atualizar para o FACEIT' ((Get-Retrato (New-Pc @{ Build = '19044'; So = 'Windows 10 Pro' })).Texto -match 'a sua é mais antiga')
    # Todo ajuste do catálogo no Windows 10: o que é só do 11 não se aplica, e nenhum fica com operação do outro Windows.
    $script:Motor.Pc = New-Pc @{ Build = '19045' }; $so11 = @($script:Catalogo | Where-Object { $_.Requisitos -and -not $(try { Test-Requisitos $_ } catch { $false }) } | ForEach-Object { $_.Id })
    foreach ($id in 'janela', 'mj-timer', 'tw-global-timer-resolution', 'tw-align-taskbar-left', 'tw-hide-start-menu-recommendations', 'tw-hide-settings-home-page', 'tw-remove-explorer-home-and-gallery', 'tw-revert-context-menu', 'tw-disable-dynamic-lighting', 'tw-enable-end-task-right-click', 'tw-disable-recall') { Confirm-Que "Windows 10: $id não se aplica" ($so11 -contains $id) }
    foreach ($v in '19045', '26100') {
        $script:Motor.Pc = New-Pc @{ Build = $v }; $outro = $(if ($v -eq '19045') { 11 } else { 10 })
        foreach ($a in $script:Catalogo) { $o = @(Expand-Ops $a); Confirm-Que "$v`: $($a.Id) sem operação do outro Windows" (-not @($o | Where-Object { $_.Win -eq $outro }).Count) }
    }
    # Liga no 10 a chave do 10, desfaz, e desfaz também depois de a pessoa passar para o 11.
    foreach ($x in @('widgets', 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Feeds', 'EnableFeeds', '0', 'HKLM:\SOFTWARE\Policies\Microsoft\Dsh', 'AllowNewsAndInterests'), @('tw-remove-ms-bing-integration', 'HKCU:\Software\Policies\Microsoft\Windows\Explorer', 'DisableSearchBoxSuggestions', '1', 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search', 'BingSearchEnabled')) {
        $a = Find-Ajuste $x[0]; $script:Motor.Pc = New-Pc @{ Build = '19045' }; Enable-Ajuste $a
        Confirm-Que "Windows 10: $($x[0]) usa a chave certa" ((Read-Reg $x[1] $x[2]) -eq $x[3] -and $null -eq (Read-Reg $x[4] $x[5]) -and (Get-EstadoAjuste $a) -eq 'ligado')
        Disable-Ajuste $a; Confirm-Que "Windows 10: $($x[0]) desfaz" ($null -eq (Read-Reg $x[1] $x[2]) -and -not (Read-Backup).Contains($a.Id))
        Enable-Ajuste $a; $script:Motor.Pc = New-Pc @{ Build = '26100' }; Disable-Ajuste $a
        Confirm-Que "$($x[0]): ligado no 10 e desfeito no 11" ($null -eq (Read-Reg $x[1] $x[2]) -and -not (Read-Backup).Contains($a.Id))
        Enable-Ajuste $a; Confirm-Que "Windows 11: $($x[0]) usa a chave certa" ((Read-Reg $x[4] $x[5]) -eq '0' -and $null -eq (Read-Reg $x[1] $x[2])); Disable-Ajuste $a
    }
    # O Bing e as sugestões da Loja dividem uma chave no Windows 10.
    $script:Motor.Pc = New-Pc @{ Build = '19045' }; $bing = Find-Ajuste 'tw-remove-ms-bing-integration'; $loja = Find-Ajuste 'tw-disable-store-search-suggestions'
    Enable-Ajuste $bing; Enable-Ajuste $loja; Disable-Ajuste $bing; Confirm-Que 'Windows 10: desfazer o Bing não desliga o da Loja' ((Get-EstadoAjuste $loja) -eq 'ligado')
    Disable-Ajuste $loja; Confirm-Que 'Windows 10: os dois desfeitos voltam ao original' ($null -eq (Read-Reg 'HKCU:\Software\Policies\Microsoft\Windows\Explorer' 'DisableSearchBoxSuggestions'))
    Confirm-Que 'versão mínima: 2004 abre, 1909 não' (-not (Get-MotivoWindows 19041) -and -not (Get-MotivoWindows 19045) -and -not (Get-MotivoWindows 26100) -and -not (Get-MotivoWindows 0) -and (Get-MotivoWindows 18363) -match '2004')
    # A conferência esconde o nome da conta e o do PC.
    $fonte = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'Conferir.ps1')); if ($fonte -match '(?s)(function Hide-Pessoa.*?\n\})') { . ([scriptblock]::Create($Matches[1])) }
    $h = Hide-Pessoa "C:\Users\Joana Lima\AppData e PC-JOANA, joana" 'joana' 'PC-JOANA'; Confirm-Que 'conferência esconde conta e PC' ($h -notmatch 'joana|Lima' -and $h -match 'AppData')
    Confirm-Que 'placa antiga: não diz que ela aceita Resizable BAR' ($w10.Texto -notmatch 'está desligado|GTX 1060 aceita')
    $leg = Get-Retrato (New-Pc @{ Uefi = $false; SecureBoot = $false }); Confirm-Que 'Legacy: explica o UEFI' ($leg.Texto -match 'modo antigo')
    # Sem CS2: nada do jogo aparece como pendente.
    $script:Motor.VideoCs2 = $null; Confirm-Que 'sem CS2: ajustes de vídeo do jogo não são oferecidos' (-not @($script:Catalogo | Where-Object { @($_.Ops | Where-Object { $_.T -eq 'Cs2' }).Count -and (Get-EstadoAjuste $_) -ne 'indisponivel' }).Count)
    foreach ($r in $intel, $amd, $note, $x3d, $w10) { Confirm-Que 'nenhum texto supõe um PC, uma marca de placa ou outro otimizador' ($r.Texto -notmatch 'B550|Gigabyte|AM4|1280|Settings >|Tweaker') }
    $pobre = [pscustomobject]@{ Cpu = $null; Gpu = $null }; Confirm-Que 'PC que não informa quase nada não derruba a tela' ($(try { [void](Get-Retrato $pobre); $true } catch { Write-Host $_; $false }))
}
finally { Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue }
"$($script:ok) passaram, $($script:falhas) falharam"
if ($script:falhas) { exit 1 }
