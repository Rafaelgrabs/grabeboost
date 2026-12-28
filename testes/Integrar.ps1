# Carrega o app inteiro (motor, catálogo e módulos) com registro de mentira e confere o conjunto. Nada do sistema muda.
$ErrorActionPreference = 'Stop'
$n = Join-Path $PSScriptRoot '../nucleo'
. "$n/Motor.ps1"; . "$n/Catalogo.ps1"; . "$PSScriptRoot/RegistroFalso.ps1"; . "$n/Integracao.ps1"
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mb_' + [guid]::NewGuid().ToString('N')); Initialize-MotorFalso $tmp
$script:Motor.Pc = [pscustomobject]@{ Cpu = 'AMD Ryzen 5 5600'; Nucleos = ''; Gpu = 'NVIDIA GeForce RTX 4060'; Notebook = $false; Placa = 'B550M'; Bios = 'F1'; BiosData = (Get-Date); Uefi = $true; SecureBoot = $true; Tpm = $true; Hvci = $true; RamGB = 32; RamPentes = 2; RamVel = 3200; RamNominal = 3200; Bar1 = 256; Hz = 144; HzMax = 144; Build = '26100'; So = 'Windows 11 Pro'; Faceit = $true; Trim = $true; LivrePct = 40; LivreGB = 400 }
$script:ok = 0; $script:falhas = 0
function Confirm-Que([string]$nome, $c) { if ($c) { $script:ok++ } else { $script:falhas++; Write-Host "FALHOU  $nome" } }
Confirm-Que "nenhum item recusado: $($script:ErrosModulo -join '; ')" (-not $script:ErrosModulo.Count)
$ids = @($script:Catalogo | ForEach-Object { $_.Id }); Confirm-Que 'ids únicos' (@($ids | Select-Object -Unique).Count -eq $ids.Count)
Confirm-Que 'recomendado nunca é arriscado' (-not @($script:Catalogo | Where-Object { $_.Rec -and $_.Risco -eq 'arriscado' }).Count)
# A mesma chave com valores diferentes em dois ajustes: um desliga o outro, então quero saber quais são.
$mapa = @{}
foreach ($a in $script:Catalogo) { foreach ($o in $a.Ops) { if ($o.T -eq 'Reg') { $k = "$($o.P)|$($o.N)".ToLowerInvariant(); $mapa[$k] = @($mapa[$k] | Where-Object { $_ }) + "$($a.Id)=$($o.V)" } } }
foreach ($k in $mapa.Keys) { if (@($mapa[$k]).Count -gt 1) { $v = @($mapa[$k] | ForEach-Object { $_.Substring($_.LastIndexOf('=') + 1) } | Select-Object -Unique); "$(if ($v.Count -gt 1) { 'CONFLITO' } else { 'dividida' })  $k  $($mapa[$k] -join ', ')" } }
# Só os ajustes feitos apenas de registro: ligar todos juntos, desfazer em ordem embaralhada, e nada pode sobrar.
$foto = Get-Foto; $ligou = @()
foreach ($a in $script:Catalogo) {
    if (@($a.Ops | Where-Object { $_.T -notin 'Reg', 'Dx' }).Count -or $a.Depois) { continue }
    if ((Get-EstadoAjuste $a) -ne 'desligado') { continue }
    try { Enable-Ajuste $a; $ligou += $a } catch { Confirm-Que "$($a.Id): $_" $false }
}
foreach ($a in $ligou | Get-Random -Count $ligou.Count) { try { Disable-Ajuste $a } catch { Confirm-Que "desfazer $($a.Id): $_" $false } }
Confirm-Que "$($ligou.Count) ajustes juntos voltam sem rastro" ((Get-Foto) -eq $foto -and $script:ChavesF.Count -eq 0 -and (Read-Backup).Count -eq 0)
Confirm-Que 'hags: só um dos dois opostos aparece' (@('hagsoff', 'gpu-hags' | ForEach-Object { Find-Ajuste $_ } | Where-Object { $_ -and (Test-VisivelTela $_) }).Count -eq 1)
Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
"$($script:Catalogo.Count) ajustes, $($script:Acoes.Count) ações"
"$($script:ok) passaram, $($script:falhas) falharam"
if ($script:falhas) { exit 1 }
