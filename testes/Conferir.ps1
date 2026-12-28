# Conferência no Windows de verdade. SÓ LÊ: não chama nenhuma função que aplica, desfaz ou apaga.
# Os testes automáticos usam registro e sistema de mentira. O resultado vai para testes\resultado.txt.
param([switch]$Leitura)
$ErrorActionPreference = 'Stop'
$saida = Join-Path $PSScriptRoot 'resultado.txt'; $leit = Join-Path $PSScriptRoot 'resultado-leitura.txt'
$utf8 = New-Object Text.UTF8Encoding $false

function Hide-Pessoa([string]$t, [string]$conta, [string]$pc) {
    $t = $t -replace '(?i)([a-z]:\\+Users\\+)[^\\/:*?"<>|\r\n]+', '${1}(conta)'
    foreach ($x in @($conta, '(conta)'), @($pc, '(pc)')) { if ($x[0].Length -ge 3) { $t = $t -replace "(?i)(?<![\w])$([regex]::Escape($x[0]))(?![\w])", $x[1] } }
    return $t
}

if (-not $Leitura) {
    Write-Host 'Conferindo o Grabe Boost neste PC. Nada vai ser alterado. Leva alguns minutos.' -ForegroundColor Cyan
    foreach ($f in $saida, $leit) { if (Test-Path -LiteralPath $f) { Remove-Item -LiteralPath $f } }
    [IO.File]::WriteAllText($saida, "INICIO $(Get-Date -Format s) PS $($PSVersionTable.PSVersion) Windows $([Environment]::OSVersion.Version)`r`n", $utf8)
    $mod = Join-Path (Split-Path $PSScriptRoot) 'modulos'
    $lista = @(@{ N = 'motor'; F = (Join-Path $PSScriptRoot 'Testar.ps1') }, @{ N = 'conjunto'; F = (Join-Path $PSScriptRoot 'Integrar.ps1') }, @{ N = 'abrir-com-windows'; F = (Join-Path $PSScriptRoot 'Residente.Tests.ps1') }, @{ N = 'outros-pcs'; F = (Join-Path $PSScriptRoot 'Pcs.Tests.ps1') })
    $app = Split-Path $PSScriptRoot; $extras = @{ cs2 = " -Atual `"$app`""; tweaks = " -App `"$app`"" }
    foreach ($m in 'cs2', 'tweaks', 'modojogo', 'gpu', 'manutencao') { $lista += @{ N = $m; F = "$mod\$m\$m.Tests.ps1"; Extra = $extras[$m] } }
    $lista += @{ N = 'leitura'; F = $PSCommandPath; Extra = ' -Leitura' }
    # A janela de verdade, fora da área visível, com PC e registro de mentira: cliques e fotos das páginas.
    $telas = Join-Path $PSScriptRoot 'telas'
    foreach ($m in @('tela-cliques', ' -Ensaio'), @('tela-fotos', '')) {
        $r = "HKCU:\Software\GrabeBoostConferencia-$($m[0])"; foreach ($c in 'HKCU', 'HKLM') { New-Item -Path "$r\$c" -Force | Out-Null }
        $lista += @{ N = $m[0]; F = "$app\GrabeBoost.ps1"; Raiz = $r; Sta = $true; Extra = " -Captura `"$telas\$($m[0])`" -RaizTeste $r -Preparo `"$PSScriptRoot\Dados.ps1`"$($m[1])" }
    }
    foreach ($t in $lista) {
        $t.Out = [IO.Path]::GetTempFileName(); $t.Err = [IO.Path]::GetTempFileName()
        $t.P = Start-Process powershell.exe -PassThru -WindowStyle Hidden -RedirectStandardOutput $t.Out -RedirectStandardError $t.Err -ArgumentList "-NoProfile$(if ($t.Sta) { ' -STA' }) -ExecutionPolicy Bypass -File `"$($t.F)`"$($t.Extra)"
        $null = $t.P.Handle   # sem isto o ExitCode vem vazio
    }
    foreach ($t in $lista) {
        Write-Host "  $($t.N)..."
        $fim = $t.P.WaitForExit(480000); if (-not $fim) { $t.P.Kill() }
        if ($t.Raiz) { Remove-Item -Path $t.Raiz -Recurse -Force -ErrorAction SilentlyContinue }
        $txt = "`r`n===== $($t.N) | codigo $(if ($fim) { $t.P.ExitCode } else { 'TEMPO ESGOTADO' }) =====`r`n" + ((@(Get-Content -LiteralPath $t.Out) + @(Get-Content -LiteralPath $t.Err)) -join "`r`n")
        [IO.File]::AppendAllText($saida, $txt, $utf8); Remove-Item -LiteralPath $t.Out, $t.Err -ErrorAction SilentlyContinue
    }
    [IO.File]::AppendAllText($saida, "`r`nFIM $(Get-Date -Format s)`r`n", $utf8)
    # O nome da conta e o do PC não ajudam a achar defeito. O resto ainda descreve a máquina.
    foreach ($f in $saida, $leit) {
        if (-not (Test-Path -LiteralPath $f)) { continue }
        [IO.File]::WriteAllText($f, (Hide-Pessoa ([IO.File]::ReadAllText($f)) $env:USERNAME $env:COMPUTERNAME), $utf8)
    }
    Write-Host "`nPronto. Os resultados estão em testes\resultado.txt e testes\resultado-leitura.txt." -ForegroundColor Green
    Write-Host 'Eles descrevem este PC: peças, programas e ajustes. Mande só em conversa particular, nunca em público.' -ForegroundColor Yellow
    return
}

function Add-Log([string]$t) { [IO.File]::AppendAllText($leit, "$t`r`n", $utf8) }
function Invoke-Leitura([string]$nome, [scriptblock]$b) {
    $r = [Diagnostics.Stopwatch]::StartNew()
    try { $v = (& $b | Out-String -Width 220).Trim(); Add-Log "OK    $nome ($($r.ElapsedMilliseconds) ms)`r`n$v" } catch { Add-Log "ERRO  $nome ($($r.ElapsedMilliseconds) ms): $($_.Exception.Message) @ $($_.InvocationInfo.ScriptLineNumber)" }
}
$n = Join-Path (Split-Path $PSScriptRoot) 'nucleo'
. "$n\Motor.ps1"; . "$n\Catalogo.ps1"; . "$n\Integracao.ps1"
Initialize-Motor -Sid ([Security.Principal.WindowsIdentity]::GetCurrent().User.Value)
Add-Log "Admin: $($script:Motor.Admin). Recusados: $($script:ErrosModulo -join '; ')"
Invoke-Leitura 'dados do PC' { Get-DadosPc | Format-List }
Invoke-Leitura 'jogos e MSI' { Start-Integracao -SoDesfazer; "$($script:Catalogo.Count) ajustes, $($script:Acoes.Count) ações" }
Add-Log '--- estado de cada ajuste'
foreach ($a in $script:Catalogo) {
    $r = [Diagnostics.Stopwatch]::StartNew()
    try {
        if (-not (Test-Requisitos $a)) { Add-Log "nao-se-aplica | $($a.Id) | $($r.ElapsedMilliseconds) ms"; continue }
        $ops = @(Expand-Ops $a); $det = @(); $certo = $ops.Count -gt 0
        foreach ($o in $ops) { $v = Read-Op $o; if (-not (Test-Op $o)) { $certo = $false }; $t = [string]$v; if ($t.Length -gt 60) { $t = $t.Substring(0, 60) + '...' }; $det += "$($o.N)=$(if ($null -eq $v) { '(nada)' } else { $t })" }
        if ($det.Count -gt 8) { $det = @($det[0..7]) + '...' }
        Add-Log "$(if ($certo) { 'ligado' } elseif ($ops.Count) { 'desligado' } else { 'sem-operacoes' }) | $($a.Id) | $($r.ElapsedMilliseconds) ms | $($det -join '; ')"
        Get-Avisos $a | Out-Null
    }
    catch { Add-Log "ERRO | $($a.Id) | $($r.ElapsedMilliseconds) ms | $($_.Exception.Message)" }
}
Invoke-Leitura 'outro otimizador' { $s = Get-SinalTogs; "Instalado=$($s.Instalado) Mexeu=$($s.Mexeu) Plano=$($s.Plano)" }
Invoke-Leitura 'atestação do TPM' { "Resultado=$(Get-Cs2TpmAtestacao) Informacao=$(Get-Cs2TpmInformacao)"; $e = Get-Cs2TpmEvento; "Evento: $($e.Data) $($e.Texto)"; Get-Cs2TpmFerramenta }
Invoke-Leitura 'driver no site da NVIDIA' { Get-ManutNvidia | Format-List }
Invoke-Leitura 'proteção do sistema' { "Desligada=$(Test-ManutProtecaoDesligada)" }
Invoke-Leitura 'abrir com o Windows' { $e = Get-ResEstado; "Ligado=$($e.Ligado) OutraConta=$($e.OutraConta)"; "Quem mais grava na pasta de programas: $(@(Get-ResIntrusos ([Environment]::GetFolderPath('ProgramFiles'))) -join ', ')" }
Invoke-Leitura 'nvidia' { Get-GpuNvidiaEmCache | Out-String }
Invoke-Leitura 'bios' { Get-GpuBiosEstado (Get-PcEmCache) | Format-Table -AutoSize }
Invoke-Leitura 'msi' { Get-GpuMsi | Format-Table -AutoSize }
Invoke-Leitura 'volumes' { Get-GpuVolumes | Format-Table -AutoSize }
Invoke-Leitura 'cs2 detecção' { $d = Get-Cs2Deteccao; "Instalado=$($d.Instalado) Aberto=$($d.Cs2Aberto) SteamAberta=$($d.SteamAberta) Contas=$(@($d.Contas).Count) ContaEscolhida=$([bool]$d.Conta)" }
Invoke-Leitura 'cs2 checklist' { Get-Cs2Checklist | Format-Table Nome, Estado, Detalhe -AutoSize }
Invoke-Leitura 'cs2 vídeo' { foreach ($i in 'cs2-video-pro', 'cs2-video-modesto') { Get-Cs2VideoDiff $i | Format-Table -AutoSize } }
Invoke-Leitura 'núcleos' { "$(@(ConvertFrom-ModojogoTopologia (Get-ModojogoTopologia)).Count) núcleos lidos" }
Invoke-Leitura 'wi-fi' { "$(@(Get-ModojogoPlacasWifi).Count) placas" }
Invoke-Leitura 'jogos' { Get-ModojogoInstalados | ForEach-Object { $_.Nome } }
Invoke-Leitura 'saúde' { Get-ManutSaude | Format-Table -AutoSize -Wrap }
Invoke-Leitura 'pontos de restauração' { "$(@(Get-ManutPontos).Count) pontos" }
Invoke-Leitura 'serviços' { "$(@(Get-ManutServicos).Count) serviços" }
Invoke-Leitura 'tarefas' { "$(@(Get-ManutTarefas).Count) tarefas" }
Invoke-Leitura 'drivers' { "$(@(Get-ManutDrivers).Count) drivers" }
Invoke-Leitura 'programas' { "$(@(Get-ManutProgramas).Count) programas" }
Invoke-Leitura 'medição da limpeza' { foreach ($c in Get-CatalogoLimpeza) { "$($c.Id): $([math]::Round((Measure-Limpeza $c.Id) / 1MB)) MB" } }
foreach ($a in $script:Acoes) { if ($a.Medir) { Invoke-Leitura "medir $($a.Id)" $a.Medir } }
Add-Log 'FIM'
'leitura concluída'
