# Junta os módulos das frentes ao motor. Carregar com ponto depois de Motor.ps1 e Catalogo.ps1, em escopo de script.
# Ordem no app: . Motor; . Catalogo; . Integracao; Initialize-Motor; Start-Integracao; relógio com Invoke-PassoIntegracao; Stop-Integracao.
$MbRaizModulos = @((Join-Path $PSScriptRoot '../modulos'), (Join-Path $PSScriptRoot '../../modulos')) | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
foreach ($MbNome in 'cs2', 'tweaks', 'modojogo', 'gpu', 'manutencao') {
    $MbArquivo = "$MbRaizModulos/$MbNome/$MbNome.ps1"
    if (-not (Test-Path -LiteralPath $MbArquivo)) { continue }
    # Um módulo com defeito não pode impedir o app de abrir, nem de desfazer o que já foi feito.
    try { . $MbArquivo; Add-Modulo $MbNome (Get-Variable "Modulo$MbNome" -Scope Script -ValueOnly) }
    catch { $script:ErrosModulo += "${MbNome}: $($_.Exception.Message)" }
}

# O preset de 1 clique do CS2 ganha os ajustes seguros que vieram de outra frente.
if ($script:Cs2PresetIds) { foreach ($MbNome in 'tw-monitor-max-refresh-rate', 'tw-disable-sticky-keys', 'tw-disable-call-volume-ducking') { if ((Find-Ajuste $MbNome) -and $script:Cs2PresetIds -notcontains $MbNome) { $script:Cs2PresetIds += $MbNome } } }
# Mesmo ajuste em duas frentes: a tela mostra só o da direita.
$script:MbRepetidos = @{ 'tw-enable-hags' = 'gpu-hags'; 'tw-ultimate-performance-plan' = 'gpu-plano'; 'tw-disable-ntfs-last-access' = 'gpu-disco'; 'tw-disable-8dot3-names' = 'gpu-disco' }

function Test-Funcao([string]$nome) { return [bool](Get-Command $nome -CommandType Function -ErrorAction SilentlyContinue) }

# Chame uma vez depois de Initialize-Motor. Devolve os erros em texto, para a tela avisar. -SoDesfazer é o modo "Desfazer tudo".
function Start-Integracao([switch]$SoDesfazer) {
    $erros = @()
    $passos = @('Restore-ModojogoPendente', 'Register-ModojogoJogos', 'Register-GpuMsi')
    if ($SoDesfazer) { $passos = @('Register-ModojogoJogos', 'Register-GpuMsi') }
    foreach ($f in $passos) {
        if (-not (Test-Funcao $f)) { continue }
        try {
            if ($f -eq 'Register-ModojogoJogos') { Register-ModojogoJogos @((Read-ModojogoConfig).JogosExtras) | Out-Null } else { & $f | Out-Null }
        }
        catch { $erros += $_.Exception.Message }
    }
    return $erros
}
# Chame a cada 3 a 5 segundos, sempre no mesmo runspace. Devolve @{ Jogo; Ligados; Falhas; Mudou; Ram }.
function Invoke-PassoIntegracao {
    if (-not (Test-Funcao 'Invoke-ModojogoPasso')) { return @{ Jogo = $null; Ligados = @(); Falhas = @{}; Mudou = $false; Ram = $null } }
    $r = Invoke-ModojogoPasso; $r.Ram = $null
    try { $r.Ram = Invoke-ModojogoRamAgendada } catch { $r.Ram = $_.Exception.Message }
    return $r
}
function Stop-Integracao { if (Test-Funcao 'Stop-Modojogo') { Stop-Modojogo } }

# ---------- O que a tela usa em cada linha ----------
# Ajustes AoVivo (Modo Jogo): a chave mostra a escolha, e o motor só age com o jogo aberto.
function Get-ChaveTela($ajuste) {
    if ($ajuste.AoVivo) {
        if (-not (Test-Requisitos $ajuste)) { return 'indisponivel' }
        if ((Read-ModojogoConfig).Escolhas -contains $ajuste.Id) { return 'ligado' }; return 'desligado'
    }
    return Get-EstadoAjuste $ajuste
}
function Set-ChaveTela($ajuste, [bool]$ligar) {
    if ($ajuste.AoVivo) { Set-ModojogoEscolha $ajuste.Id $ligar } elseif ($ligar) { Enable-Ajuste $ajuste } else { Disable-Ajuste $ajuste }
}
# Pares opostos: aparece só o que faz sentido agora, ou o que já tem backup para desfazer.
function Test-VisivelTela($ajuste) {
    $outro = $script:MbRepetidos[$ajuste.Id]
    if ($outro -and (Find-Ajuste $outro) -and -not (Read-Backup).Contains($ajuste.Id)) { return $false }
    if ($ajuste.Id -notin 'hagsoff', 'gpu-hags' -or -not (Find-Ajuste 'gpu-hags')) { return $true }
    $b = Read-Backup
    foreach ($id in 'hagsoff', 'gpu-hags') { if ($b.Contains($id)) { return $ajuste.Id -eq $id } }
    $ligado = (Read-Reg 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers' 'HwSchMode') -eq '2'
    return ($ajuste.Id -eq 'hagsoff') -eq $ligado
}
