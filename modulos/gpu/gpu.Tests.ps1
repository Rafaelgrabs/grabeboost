# Testes do módulo de GPU e hardware. Registro, processos, serviços e driver são de mentira: rodar isto não muda nada no PC.
$ErrorActionPreference = 'Stop'
$raizApp = @((Join-Path $PSScriptRoot '../..'), (Join-Path $PSScriptRoot '../../atual')) | Where-Object { Test-Path (Join-Path $_ 'nucleo/Motor.ps1') } | Select-Object -First 1
if (-not $raizApp) { throw 'Não achei nucleo/Motor.ps1 ao lado da pasta modulos.' }
. (Join-Path $raizApp 'nucleo/Motor.ps1'); . (Join-Path $raizApp 'nucleo/Catalogo.ps1'); . (Join-Path $raizApp 'testes/RegistroFalso.ps1')
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mb_' + [guid]::NewGuid().ToString('N'))
Initialize-MotorFalso $tmp
$script:Motor.Pc = [pscustomobject]@{ Cpu = 'AMD Ryzen 5 5600'; Gpu = 'NVIDIA GeForce RTX 4060'; Notebook = $false; Placa = 'B550M'; Bios = 'FG'; BiosData = $null; Uefi = $true; SecureBoot = $true; RamVel = 3200; RamNominal = 3200; Bar1 = 256 }
$script:ok = 0; $script:falhas = @()
function Confirm-Que([string]$nome, $c) { if ($c) { $script:ok++ } else { $script:falhas += $nome; Write-Host "FALHOU  $nome" } }
function Get-Erro([scriptblock]$b) { try { & $b | Out-Null; return '' } catch { return $_.Exception.Message } }
. (Join-Path $PSScriptRoot 'gpu.ps1')
$mj = Join-Path $PSScriptRoot '../modojogo/modojogo.ps1'; $temMj = Test-Path $mj; if ($temMj) { . $mj }

# ----- Sistema de mentira -----
$script:F = @{ Perfil = @{}; Fabrica = @{}; Planos = @('bal'); Cim = @{}; Acpi = @(); Pci = @(); Vol = @(); Feito = @(); Jogo = $null; Recusa = 0; Leituras = 0 }
function Test-GpuNvidia { return $true }
function Read-GpuNvidia([uint32[]]$ids) {
    $script:F.Leituras++; $d = New-Object 'Collections.Generic.Dictionary[uint32,uint32]'
    foreach ($i in $ids) { if ($script:F.Perfil.ContainsKey($i)) { $d[$i] = $script:F.Perfil[$i] } }
    return , $d
}
function Write-GpuNvidia([uint32]$id, [uint32]$valor) { if ($id -eq $script:F.Recusa) { throw 'recusado' }; $script:F.Perfil[$id] = $valor }
function Remove-GpuNvidia([uint32]$id) { $script:F.Perfil.Remove($id) }
function Invoke-GpuPowercfg([string[]]$argumentos) {
    switch ($argumentos[0]) {
        '/list' { return ($script:F.Planos -join "`n") }
        '-duplicatescheme' { $script:F.Planos += $argumentos[2] }
        '/delete' { $script:F.Planos = @($script:F.Planos | Where-Object { $_ -ne $argumentos[1] }) }
    }
}
function Get-GpuCim([string]$classe, [string]$espaco) { return @($script:F.Cim[$classe] | Where-Object { $_ }) }
function Get-GpuTabelasAcpi { return $script:F.Acpi }
function Get-GpuDispositivosPci { return $script:F.Pci }
function Get-GpuVolumes { return $script:F.Vol }
function Optimize-GpuVolume([string]$letra, [string]$modo) { $script:F.Feito += "$letra=$modo" }
function Get-GpuJogoAberto { return $script:F.Jogo }
function Get-PerfilF { return (@($script:F.Perfil.Keys | Sort-Object | ForEach-Object { "$_=$($script:F.Perfil[$_])" }) -join ';') }
function Get-FotoF { $script:GpuNvCache.Dados = $null; return (Get-Foto) + "`n" + (Get-PerfilF) + "`n" + (@($script:Motor.Falso.Keys | Sort-Object | ForEach-Object { "$_=$($script:Motor.Falso[$_])" }) -join ';') }
function Find-LinhaF([string]$id) { return @(Get-GpuBiosEstado $script:Motor.Pc | Where-Object { $_.Id -eq $id })[0] }

try {
    Add-Modulo 'gpu' $script:ModuloGpu
    Confirm-Que "motor aceita o módulo: $($script:ErrosModulo -join '; ')" (-not $script:ErrosModulo.Count)
    $vs = [uint32]0x00A879CF
    $script:F.Perfil[[uint32]0x1057EB71] = [uint32]0; $script:F.Perfil[[uint32]0x0064B541] = [uint32]0; $script:F.Perfil[$vs] = [uint32]0x47814940; $script:F.Perfil[[uint32]0x10115C8A] = [uint32]0x10000000
    $script:Motor.Falso['Plano|esquema|ativo'] = 'bal'
    Write-Reg $script:GpuSistema 'SystemResponsiveness' 'DWord' '20'; Write-Reg $script:GpuNtfs 'NtfsDisableLastAccessUpdate' 'DWord' '2147483650'; Write-Reg $script:GpuDriver 'HwSchMode' 'DWord' '1'
    $antes = Get-FotoF
    foreach ($a in $script:GpuAjustes) {
        Enable-Ajuste $a; Confirm-Que "$($a.Id): liga" ((Get-EstadoAjuste $a) -eq 'ligado')
        Enable-Ajuste $a; Disable-Ajuste $a; Confirm-Que "$($a.Id): volta sem rastro" ((Get-FotoF) -eq $antes)
    }
    Confirm-Que '20 chaves de latência distintas' (@($script:GpuLatencias | Select-Object -Unique).Count -eq 20)
    Confirm-Que 'DontVerifyRandomDrivers ficou de fora' (-not @($script:GpuAjustes | ForEach-Object { $_.Ops } | Where-Object { $_.N -eq 'DontVerifyRandomDrivers' }).Count)

    # ----- Plano: o original é o plano do usuário e a cópia não fica para trás -----
    $pl = Find-Ajuste 'gpu-plano'; $script:F.Planos = @('bal'); Enable-Ajuste $pl
    Confirm-Que 'plano criado e ativo' ($script:F.Planos -contains $script:GpuPlano -and $script:Motor.Falso['Plano|esquema|ativo'] -eq $script:GpuPlano)
    Disable-Ajuste $pl; Confirm-Que 'volta ao plano do usuário' ($script:Motor.Falso['Plano|esquema|ativo'] -eq 'bal'); $script:F.Planos = @('bal')

    # ----- NVIDIA -----
    $livre = Find-Ajuste 'gpu-nvidia-livre'; $gs = Find-Ajuste 'gpu-nvidia-gsync'
    Enable-Ajuste $gs; Confirm-Que 'G-SYNC não toca no V-Sync' ($script:F.Perfil[$vs] -eq 0x47814940)
    Confirm-Que 'taxa de atualização: a mais alta (1)' ($script:F.Perfil[[uint32]0x0064B541] -eq 1)
    Enable-Ajuste $livre; Confirm-Que 'sem G-SYNC força V-Sync desligado' ($script:F.Perfil[$vs] -eq 0x08416747)
    Confirm-Que 'avisa quando os dois perfis estão ligados' (@(Get-Avisos $gs) -match 'também está ligado')
    Disable-Ajuste $livre; Confirm-Que 'V-Sync volta, o resto do G-SYNC fica' ($script:F.Perfil[$vs] -eq 0x47814940 -and (Get-EstadoAjuste $gs) -eq 'ligado')
    Disable-Ajuste $gs; Confirm-Que 'trocar de perfil não perde o original' ((Get-FotoF) -eq $antes)
    Enable-Ajuste $livre; Enable-Ajuste $gs; Disable-Ajuste $livre; Disable-Ajuste $gs; Confirm-Que 'nem na outra ordem' ((Get-FotoF) -eq $antes)
    $script:F.Recusa = $vs; $e = Get-Erro { Enable-Ajuste $livre }; $script:F.Recusa = 0
    Confirm-Que 'driver recusa no meio: volta tudo' ($e -match 'Voltei tudo' -and (Get-FotoF) -eq $antes)
    $script:GpuNvCache.Dados = $null; $script:F.Leituras = 0; Get-EstadoAjuste $livre | Out-Null; Get-EstadoAjuste $gs | Out-Null; Confirm-Que 'um só acesso ao driver para mostrar a tela' ($script:F.Leituras -eq 1)
    Confirm-Que 'sem opção repetida' (@($livre.Ops.N | Select-Object -Unique).Count -eq 14 -and $gs.Ops.Count -eq 13)

    # ----- Conflito MMCSS com o Modo Jogo -----
    if ($temMj) {
        $script:ModojogoSessao.MascaraP = $null; Add-Modulo 'modojogo' $script:ModuloModojogo
        $fixo = Find-Ajuste 'gpu-multimidia'; $vivos = 'mj-rede', 'mj-gpu', 'mj-disco' | ForEach-Object { Find-Ajuste $_ }
        $chaves = @{}; foreach ($o in $fixo.Ops) { $chaves[(Get-ChaveOp $o)] = "$($o.V)" }
        Confirm-Que 'GPU e Modo Jogo usam os mesmos valores' (-not @($vivos | ForEach-Object { $_.Ops } | Where-Object { $chaves[(Get-ChaveOp $_)] -ne "$($_.V)" }).Count)
        Enable-Ajuste $fixo; $vivos | ForEach-Object { Enable-Ajuste $_ }; $vivos | ForEach-Object { Disable-Ajuste $_ }
        Confirm-Que 'fechar o jogo não derruba o ajuste fixo' ((Get-EstadoAjuste $fixo) -eq 'ligado')
        Disable-Ajuste $fixo; Confirm-Que 'e o original volta' ((Get-FotoF) -eq $antes)
        $vivos | ForEach-Object { Enable-Ajuste $_ }; Enable-Ajuste $fixo; $vivos | ForEach-Object { Disable-Ajuste $_ }; Disable-Ajuste $fixo
        Confirm-Que 'ligar o fixo durante o jogo guarda o original certo' ((Get-FotoF) -eq $antes)
    }

    # ----- Avisos e requisitos -----
    $lat = Find-Ajuste 'gpu-latencia'; $script:Motor.Pc.Notebook = $true
    Confirm-Que 'notebook: desaconselha a latência' (@(Get-Avisos $lat) -match 'notebook'); $script:Motor.Pc.Notebook = $false
    Confirm-Que 'desktop: sem aviso de notebook' (-not (@(Get-Avisos $lat) -match 'notebook'))
    $script:Motor.Pc.Gpu = 'AMD Radeon RX 7600'; Confirm-Que 'latência não se aplica a AMD' ((Get-EstadoAjuste $lat) -eq 'indisponivel'); $script:Motor.Pc.Gpu = 'NVIDIA GeForce RTX 4060'

    # ----- MSI -----
    $g1 = 'PCI\VEN_10DE&DEV_1\4&1'; $g2 = 'PCI\VEN_10EC&DEV_2\4&2'; $g3 = 'PCI\VEN_1022&DEV_3\4&3'
    $script:F.Pci = @(
        [pscustomobject]@{ Name = 'RTX'; ClassGuid = '{4d36e968-e325-11ce-bfc1-08002be10318}'; PNPDeviceID = $g1 }
        [pscustomobject]@{ Name = 'Realtek'; ClassGuid = '{4d36e972-e325-11ce-bfc1-08002be10318}'; PNPDeviceID = $g2 }
        [pscustomobject]@{ Name = 'xHCI'; ClassGuid = '{36fc9e60-c465-11cf-8056-444553540000}'; PNPDeviceID = $g3 }
        [pscustomobject]@{ Name = 'Ponte'; ClassGuid = '{4d36e97d-e325-11ce-bfc1-08002be10318}'; PNPDeviceID = 'PCI\X\1' })
    Write-Reg (Get-GpuChaveMsi $g1) 'MSISupported' 'DWord' '1'; Write-Reg (Get-GpuChaveMsi $g2) 'MSISupported' 'DWord' '0'; $f0 = Get-Foto
    $l = @(Register-GpuMsi); Confirm-Que 'MSI: estados certos, ponte ignorada' ((@($l | ForEach-Object { $_.Estado }) -join ',') -eq 'ligado,desligado,sem suporte')
    Confirm-Que 'MSI: só oferece o que está desligado' ((Find-Ajuste "gpu-msi:$g2") -and -not (Find-Ajuste "gpu-msi:$g1") -and -not (Find-Ajuste "gpu-msi:$g3"))
    Enable-Ajuste (Find-Ajuste "gpu-msi:$g2"); $script:Catalogo = @($script:Catalogo | Where-Object { $_.Id -notlike 'gpu-msi:*' }); $script:F.Pci = @(); Register-GpuMsi | Out-Null
    $a = Find-Ajuste "gpu-msi:$g2"; Confirm-Que 'MSI: desfazível depois de reabrir o app' ($a -and $a.Nome -eq 'MSI Mode: Realtek'); Disable-Ajuste $a; Confirm-Que 'MSI: volta sem rastro' ((Get-Foto) -eq $f0)
    Confirm-Que "sem erros de formato: $($script:ErrosModulo -join '; ')" (-not $script:ErrosModulo.Count)

    # ----- Discos -----
    $script:F.Vol = @([pscustomobject]@{ Letra = 'C'; Tipo = 'SSD' }, [pscustomobject]@{ Letra = 'D'; Tipo = 'HDD' }, [pscustomobject]@{ Letra = 'E'; Tipo = 'Unspecified' })
    $t = Invoke-GpuDiscos; Confirm-Que 'TRIM no SSD, desfragmentar só no HD' (($script:F.Feito -join ',') -eq 'C=ReTrim,D=Defrag' -and $t -match 'E: pulado')
    $script:F.Feito = @(); $script:F.Jogo = 'Counter-Strike 2'; Confirm-Que 'discos: recusa com jogo aberto' ((Get-Erro { Invoke-GpuDiscos }) -match 'aberto' -and -not $script:F.Feito.Count); $script:F.Jogo = $null

    # ----- BIOS -----
    Confirm-Que 'BIOS sem nenhuma leitura não quebra' (@(Get-GpuBiosEstado $script:Motor.Pc).Count -ge 10 -and (Find-LinhaF 'bitlocker').Situacao -eq 'desconhecido')
    $script:F.Cim = @{
        Win32_Tpm = [pscustomobject]@{ SpecVersion = '2.0, 0, 1.59'; IsEnabled_InitialValue = $true }
        Win32_DeviceGuard = [pscustomobject]@{ VirtualizationBasedSecurityStatus = 2; SecurityServicesRunning = @(2) }
        Win32_Processor = [pscustomobject]@{ VirtualizationFirmwareEnabled = $false }; Win32_ComputerSystem = [pscustomobject]@{ HypervisorPresent = $true }
        Win32_EncryptableVolume = @([pscustomobject]@{ DriveLetter = 'C:'; ProtectionStatus = 1 }, [pscustomobject]@{ DriveLetter = 'D:'; ProtectionStatus = 0 })
    }; $script:F.Acpi = @('APIC', 'IVRS', 'WPBT')
    Confirm-Que 'TPM 2.0' ((Find-LinhaF 'tpm').Situacao -eq 'ok'); Confirm-Que 'VBS' ((Find-LinhaF 'vbs').Valor -eq 'Ligada')
    Confirm-Que 'SVM: hipervisor rodando conta como ligada' ((Find-LinhaF 'svm').Situacao -eq 'ok')
    Confirm-Que 'IOMMU da AMD pela tabela IVRS' ((Find-LinhaF 'iommu').Situacao -eq 'ok'); Confirm-Que 'WPBT avisado' ((Find-LinhaF 'acpi').Texto -match 'WPBT')
    Confirm-Que 'BitLocker ligado pede a chave' ((Find-LinhaF 'bitlocker').Situacao -eq 'atencao' -and (Find-LinhaF 'bitlocker').Valor -eq 'Ligado em C:')
    Confirm-Que 'Resizable BAR desligado' ((Find-LinhaF 'rebar').Valor -eq 'Desligado')
    $gu = @(Get-GpuBiosGuia); Confirm-Que '38 itens no guia, sem repetição' ($gu.Count -eq 38 -and @($gu.Id | Select-Object -Unique).Count -eq 38)
    $risco = @($gu | Where-Object { $_.Conselho -eq 'evite' } | ForEach-Object { $_.Id }); Confirm-Que '8 prefetchers e 4 críticos marcados como evite' (@($risco | Where-Object { $_ -like 'prefetch*' }).Count -eq 8 -and @('gearDownMode', 'powerDownEnable', 'ln2Mode', 'prochotVrm' | Where-Object { $risco -notcontains $_ }).Count -eq 0)
    Confirm-Que 'backup vazio no fim' ((Read-Backup).Count -eq 0)
}
finally { Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue }
"$($script:ok) passaram, $($script:falhas.Count) falharam"
if ($script:falhas.Count) { exit 1 }
