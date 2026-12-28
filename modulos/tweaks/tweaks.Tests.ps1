# Testes dos tweaks contra o motor de verdade. O registro e o resto do sistema são de mentira: nada do PC muda.
# Uso: powershell -File tweaks.Tests.ps1 [-App <pasta com nucleo e testes>]
param([string]$App = (Join-Path $PSScriptRoot '../..'))
$ErrorActionPreference = 'Stop'
. (Join-Path $App 'nucleo/Motor.ps1'); . (Join-Path $App 'nucleo/Catalogo.ps1')
$noWindows = [Environment]::OSVersion.Platform -eq 'Win32NT'
if (-not $noWindows) { . (Join-Path $App 'testes/RegistroFalso.ps1') }
$antigos = @($script:Catalogo | ForEach-Object { $_.Id })
. (Join-Path $PSScriptRoot 'tweaks.ps1')
$script:ok = 0; $script:falhas = @()
function Confirm-Que([string]$nome, $c) { if ($c) { $script:ok++ } else { $script:falhas += $nome; Write-Host "FALHOU  $nome" } }
function Test-Erro([scriptblock]$b, [string]$trecho) { try { & $b | Out-Null; return $false } catch { return "$($_.Exception.Message)" -like "*$trecho*" } }

# ---------- Sistema de mentira ----------
$script:Sis = @{}
function Reset-Sistema {
    $script:TwCache.Clear()
    $script:Sis = @{ Pacotes = @('Microsoft.XboxGamingOverlay', 'Microsoft.GamingApp', 'Microsoft.BingNews', 'MSTeams', 'Microsoft.WindowsStore'); SemCopia = @(); FalhaPacote = ''
        Defender = @{ ScanAvgCPULoadFactor = '50'; EnableLowCpuPriority = 'False'; ScanOnlyIfIdleEnabled = 'True'; DisableRealtimeMonitoring = 'False' }; Adulteracao = $false
        Compressao = $true; Reserva = 'Enabled'; Sombra = '18446744073709551615'; Tick = $null; Planos = @('eq'); Ativo = 'eq'
        Monitores = [ordered]@{ '\\.\DISPLAY1' = @(60, 144); '\\.\DISPLAY2' = @(75, 75) }; Login = @{ 'Control Panel\Keyboard|InitialKeyboardIndicators' = '2147483648' }
        Placas = @('{AAA}', '{BBB}'); S0 = $true; Exe = @() }
}
function Get-FotoSistema { $c = $script:Sis.Clone(); $c.Remove('Exe'); $c.Pacotes = @($c.Pacotes | Sort-Object); $c.Defender = @($c.Defender.GetEnumerator() | Sort-Object Name | ForEach-Object { "$($_.Name)=$($_.Value)" }); $c.Login = @($c.Login.GetEnumerator() | ForEach-Object { "$($_.Name)=$($_.Value)" })
    return (@($c.Keys | Sort-Object | ForEach-Object { "$_=$(ConvertTo-Json $c[$_] -Compress -Depth 4)" }) -join "`n") }
function Set-TwServicoRodando([string]$nome, [bool]$rodando) { }
function Get-TwPacotes { return $script:Sis.Pacotes }
function Remove-TwPacote([string]$nome) { if ($script:Sis.FalhaPacote -eq $nome) { throw 'acesso negado' }; $script:Sis.Pacotes = @($script:Sis.Pacotes | Where-Object { $_ -ne $nome }) }
function Add-TwPacote([string]$nome) { if ($script:Sis.SemCopia -contains $nome) { throw "sem cópia de $nome" }; $script:Sis.Pacotes += $nome }
function Get-TwDefender([string]$n) { return $script:Sis.Defender[$n] }
function Set-TwDefender([string]$n, $v) { $script:Sis.Defender[$n] = [string]$v }
function Test-TwProtegidoContraAdulteracao { return $script:Sis.Adulteracao }
function Get-TwCompressao { return $script:Sis.Compressao }
function Set-TwCompressao([bool]$ligar) { $script:Sis.Compressao = $ligar }
function Get-TwReserva { return $script:Sis.Reserva }
function Set-TwReserva([string]$estado) { $script:Sis.Reserva = $estado }
function Get-TwSombra { return $script:Sis.Sombra }
function Get-TwPlacas { return $script:Sis.Placas }
function Read-TwRegLogin([string]$sub, [string]$n) { return $script:Sis.Login["$sub|$n"] }
function Write-TwRegLogin([string]$sub, [string]$n, $v) { if ($null -eq $v) { $script:Sis.Login.Remove("$sub|$n") } else { $script:Sis.Login["$sub|$n"] = $v } }
function Get-TwInstaladorOneDrive { return 'OneDriveSetup.exe' }
function Start-TwOneDriveSetup([string]$exe, [string]$parametros) { if ($parametros -like '/uninstall*') { Remove-RegBruto "HKCU:\$($script:TwUninst)" 'UninstallString' } else { Write-Reg "HKCU:\$($script:TwUninst)" 'UninstallString' 'String' 'x' } }
function Get-TwMonitores { return @($script:Sis.Monitores.Keys | ForEach-Object { "$_=$($script:Sis.Monitores[$_][0])=$($script:Sis.Monitores[$_][1])" }) }
function Set-TwMonitor([string]$dev, [uint32]$hz) { $script:Sis.Monitores[$dev] = @([int]$hz, $script:Sis.Monitores[$dev][1]) }
function Test-TwPlano([string]$g) { return $script:Sis.Planos -contains $g }
function Get-TwPlanoAtivo { return $script:Motor.Falso['Plano|esquema|ativo'] }
function Test-TwEsperaModerna { return $script:Sis.S0 }
function Get-TwRamKB { return '33554432' }
function Invoke-TwExe([string]$exe, [string[]]$parametros) {
    $l = "$exe $($parametros -join ' ')"; $script:Sis.Exe += $l
    if ($l -match '^sc\.exe config (\S+) start= (\S+)$') {
        $c = "HKLM:\SYSTEM\CurrentControlSet\Services\$($Matches[1])"; $m = $Matches[2]
        Write-Reg $c 'Start' 'DWord' (@{ auto = '2'; 'delayed-auto' = '2'; demand = '3'; disabled = '4' }[$m])
        if ($m -eq 'delayed-auto') { Write-Reg $c 'DelayedAutostart' 'DWord' '1' }
    }
    elseif ($l -eq 'bcdedit.exe /enum {current}') { return "Carregador`ndescription  Windows`n$(if ($script:Sis.Tick) { "disabledynamictick      $(if ($script:Sis.Tick -eq 'yes') { 'Sim' } else { 'Não' })" })" }
    elseif ($l -match '^bcdedit\.exe /set \{current\} disabledynamictick (\S+)') { $script:Sis.Tick = $Matches[1] }
    elseif ($l -eq 'bcdedit.exe /deletevalue {current} disabledynamictick') { $script:Sis.Tick = $null }
    elseif ($l -match '^powercfg\.exe /hibernate (on|off)') { Write-Reg $script:TwEnergia 'HibernateEnabled' 'DWord' $(if ($Matches[1] -eq 'on') { '1' } else { '0' }); if ($Matches[1] -eq 'off') { Write-Reg $script:TwEnergia 'HiberFileType' 'DWord' '9' } }
    elseif ($l -match '^powercfg\.exe /duplicatescheme \S+ (\S+)') { $script:Sis.Planos += $Matches[1] }
    elseif ($l -match '^powercfg\.exe /changename ') { }
    elseif ($l -match '^powercfg\.exe /delete (\S+)') { $script:Sis.Planos = @($script:Sis.Planos | Where-Object { $_ -ne $Matches[1] }) }
    elseif ($l -match '^vssadmin\.exe Resize ShadowStorage /For=C: /On=C: /MaxSize=(\S+)') { $script:Sis.Sombra = $(if ($Matches[1] -eq 'UNBOUNDED') { '18446744073709551615' } else { $Matches[1] }) }
    else { throw "comando inesperado: $l" }
}

function New-Pc($mais) { $p = @{ Cpu = 'AMD Ryzen 5 5600'; RamGB = 32; Build = '26200'; Notebook = $true; Faceit = $true }; foreach ($k in $mais.Keys) { $p[$k] = $mais[$k] }; return [pscustomobject]$p }
$raiz = 'HKCU:\Software\GrabeBoostTeste'; $tmp = Join-Path ([IO.Path]::GetTempPath()) ('mbtw_' + [guid]::NewGuid().ToString('N'))
if ($noWindows) { function Get-Foto { if (Test-Path $raiz) { @(Get-ChildItem $raiz -Recurse | ForEach-Object { $k = $_; $k.GetValueNames() | ForEach-Object { "$($k.Name)|$_|$($k.GetValueKind($_))|$(@($k.GetValue($_, $null, 'DoNotExpandEnvironmentNames')) -join ',')" } } | Sort-Object) -join "`n" } } }
$ultimo = @{}
function Get-Aj([string]$lista) { return $script:Catalogo | Where-Object { $_.Lista -eq $lista } }

try {
    New-Item -ItemType Directory "$tmp/dados" -Force | Out-Null
    if ($noWindows) { New-Item $raiz -Force | Out-Null; Initialize-Motor -PastaDados "$tmp\dados" -RaizTeste $raiz } else { Initialize-MotorFalso "$tmp/dados" }
    $script:Motor.Local = $tmp; $script:Motor.Pc = New-Pc @{}
    $term = Get-TwArquivoTerminal; New-Item -ItemType Directory (Split-Path $term) -Force | Out-Null
    $textoTerm = "// comentário`n{ `"defaultProfile`": `"{61c54bbd-c2c6-5271-96e7-009a87ff44bf}`", `"profiles`": { `"list`": [ { `"guid`": `"{574e775e-4f2a-5b96-ac1e-a2962a402336}`", `"name`": `"PowerShell`", `"source`": `"Windows.Terminal.PowershellCore`" }, { `"guid`": `"{61c54bbd-c2c6-5271-96e7-009a87ff44bf}`" } ] } }"
    [IO.File]::WriteAllText($term, $textoTerm); Reset-Sistema

    # ----- Formato do catálogo -----
    $lista = 'enable-game-mode enable-hags enable-optimization-for-windowed-games monitor-max-refresh-rate disable-mouse-acceleration disable-usb-selective-suspend disable-fullscreen-optimizations disable-multiplane-overlay disable-background-capture disable-gamebar remove-gaming-apps disable-call-volume-ducking disable-keyboard-layout-hotkey disable-sticky-keys disable-surprise-update-restarts global-timer-resolution input-queue-size keyboard-repeat-rate ultimate-performance-plan disable-core-parking disable-core-isolation disable-cpu-turbo disable-dynamic-ticking set-win32-priority-separation disable-memory-compression disable-sysmain disable-paging-executive svchost-split-threshold automatic-pagefile set-services-to-manual disable-hibernation disable-fast-startup enable-s3-sleep disable-s0-sleep-network disable-wake-timers disable-ntfs-last-access disable-8dot3-names disable-reserved-storage disable-storage-sense limit-restore-snapshots disable-nic-power-saving disable-delivery-optimization prefer-ipv4-over-ipv6 disable-ipv6 optimize-network-settings disable-teredo debloat-windows remove-onedrive disable-copilot disable-telemetry disable-recall disable-activity-history disable-location-tracking disable-consumer-features disable-windows-suggestions disable-background-ms-store-apps disable-store-search-suggestions remove-ms-bing-integration disable-wifi-sense wpbt lighter-defender-scans disable-defender-rtp optimize-visual-effects disable-transparency menu-show-delay-zero enable-dark-mode align-taskbar-left hide-taskbar-search hide-taskview-and-widgets hide-start-menu-recommendations hide-settings-home-page remove-explorer-home-and-gallery revert-context-menu revert-start-menu-layout disable-notification-center disable-lockscreen disable-lockscreen-tips disable-logon-blur disable-dynamic-lighting disable-window-snapping show-file-extensions show-hidden-files show-seconds-in-system-clock show-battery-percentage 24-hour-clock enable-end-task-right-click enable-numlock-on-startup enable-long-paths enable-verbose-logon detailed-bsod disable-rdp-warnings set-time-utc set-powershell7-default edge-background-off'.Split(' ')
    $aj = $script:ModuloTweaks.Ajustes
    Confirm-Que 'os 94 ajustes da lista, na ordem' ((@($aj | ForEach-Object { $_.Lista }) -join ' ') -eq ($lista -join ' ') -and $lista.Count -eq 94)
    Confirm-Que 'ids únicos' (@($aj | ForEach-Object { $_.Id } | Select-Object -Unique).Count -eq 94)
    foreach ($a in $aj) {
        Confirm-Que "$($a.Id): id novo tem prefixo, id sem prefixo já existia" ($a.Id -like 'tw-*' -or $antigos -contains $a.Id)
        Confirm-Que "$($a.Id): página, grupo e ícone" ($a.Pagina -eq 'tweaks' -and $a.Grupo -and $a.Icone -match '^[0-9A-F]{4}$')
        Confirm-Que "$($a.Id): recomendado só se seguro" (-not $a.Rec -or $a.Risco -eq 'seguro')
        Confirm-Que "$($a.Id): arriscado tem aviso" ($a.Risco -ne 'arriscado' -or @(Get-Avisos $a).Count)
        Confirm-Que "$($a.Id): texto sem código solto" ("$($a.Nome)$($a.Texto)" -notmatch '\$|—')
    }
    Add-Modulo 'tweaks' $script:ModuloTweaks
    Confirm-Que "motor aceita tudo ($($script:ErrosModulo -join '; '))" (-not $script:ErrosModulo.Count)
    Confirm-Que 'ação entrou' (@($script:Acoes).Count -eq 1)

    # ----- Valores de partida -----
    Write-Reg 'HKCU:\Software\Microsoft\GameBar' 'AutoGameModeEnabled' 'DWord' '0'
    Write-Reg 'HKCU:\Control Panel\Mouse' 'MouseSpeed' 'String' '1'
    Write-Reg 'HKCU:\Control Panel\Accessibility\StickyKeys' 'Flags' 'String' '511'
    Write-Reg 'HKCU:\Control Panel\Desktop' 'UserPreferencesMask' 'Binary' ([Convert]::ToBase64String([byte[]](0x9E, 0x1E, 0x07, 0x80, 0x12, 0, 0, 0)))
    Write-Reg 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer' 'SettingsPageVisibility' 'String' 'hide:windowsinsider;sound'
    Write-Reg 'HKLM:\SYSTEM\CurrentControlSet\Control\FileSystem' 'NtfsDisableLastAccessUpdate' 'DWord' '2147483650'
    Write-Reg 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management' 'PagingFiles' 'MultiString' "C:\pagefile.sys 1024 4096`nD:\pagefile.sys 0 0"
    Write-Reg 'HKLM:\SYSTEM\CurrentControlSet\Control' 'SvcHostSplitThresholdInKB' 'DWord' '3670016'
    Write-Reg 'HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip6\Parameters' 'DisabledComponents' 'DWord' '1'
    Write-Reg $script:TwEnergia 'HibernateEnabled' 'DWord' '1'; Write-Reg $script:TwEnergia 'HiberFileType' 'DWord' '2'
    Write-Reg "HKCU:\$($script:TwUninst)" 'UninstallString' 'String' 'x'
    foreach ($s in 'SysMain', 'DiagTrack', 'TrkWks') { Write-Reg "HKLM:\SYSTEM\CurrentControlSet\Services\$s" 'Start' 'DWord' '2' }
    foreach ($s in 'MapsBroker', 'edgeupdate') { Write-Reg "HKLM:\SYSTEM\CurrentControlSet\Services\$s" 'Start' 'DWord' '2'; Write-Reg "HKLM:\SYSTEM\CurrentControlSet\Services\$s" 'DelayedAutostart' 'DWord' '1' }
    Write-Reg 'HKLM:\SYSTEM\CurrentControlSet\Services\Fax' 'Start' 'DWord' '4'
    $cl = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e972-e325-11ce-bfc1-08002be10318}'
    Write-Reg "$cl\0001" 'NetCfgInstanceId' 'String' '{AAA}'; Write-Reg "$cl\0007" 'NetCfgInstanceId' 'String' '{BBB}'; Write-Reg "$cl\0007" 'PnPCapabilities' 'DWord' '16'
    foreach ($a in $script:Catalogo) { foreach ($o in Expand-Ops $a) { if ($o.T -in 'Nic', 'Energia', 'Modo', 'Plano') { $script:Motor.Falso[(Get-ChaveOp $o)] = 'original' } } }
    $falso = { ($script:Motor.Falso.GetEnumerator() | Sort-Object Name | ForEach-Object { "$($_.Name)=$($_.Value)" }) -join ';' }
    $foto = Get-Foto; $fotoSis = Get-FotoSistema; $f0 = & $falso
    function Confirm-Limpo([string]$quando) {
        Confirm-Que "${quando}: registro idêntico" ((Get-Foto) -eq $foto); Confirm-Que "${quando}: sistema idêntico" ((Get-FotoSistema) -eq $fotoSis)
        Confirm-Que "${quando}: energia e rede idênticas" ((& $falso) -eq $f0); Confirm-Que "${quando}: Terminal idêntico" ([IO.File]::ReadAllText($term) -eq $textoTerm)
        Confirm-Que "${quando}: backup vazio" ((Read-Backup).Count -eq 0)
    }

    # ----- Cada um sozinho, aplicado duas vezes, e depois todos juntos -----
    $meus = @($script:Catalogo | Where-Object { $_.Lista })
    foreach ($a in $meus) {
        Confirm-Que "$($a.Id): começa desligado" ((Get-EstadoAjuste $a) -eq 'desligado')
        Enable-Ajuste $a; Enable-Ajuste $a; Confirm-Que "$($a.Id): liga" ((Get-EstadoAjuste $a) -eq 'ligado')
        Disable-Ajuste $a
        Confirm-Que "$($a.Id): volta sem rastro" ((Get-Foto) -eq $foto -and (Get-FotoSistema) -eq $fotoSis -and (& $falso) -eq $f0)
        if ((Get-Foto) -ne $foto) { Compare-Object $foto.Split("`n") (Get-Foto).Split("`n") | Out-String | Write-Host }
    }
    Confirm-Limpo 'um por um'
    foreach ($a in $meus) { Enable-Ajuste $a }; foreach ($a in $meus) { Disable-Ajuste $a }
    Confirm-Limpo 'todos, desfeitos na mesma ordem'
    foreach ($a in $meus) { Enable-Ajuste $a }; for ($i = $meus.Count - 1; $i -ge 0; $i--) { Disable-Ajuste $meus[$i] }
    Confirm-Limpo 'todos, desfeitos ao contrário'

    # ----- Só a parte certa do valor muda -----
    $a = Get-Aj 'disable-sticky-keys'; Enable-Ajuste $a
    Confirm-Que 'aderência: só o atalho sai, o recurso em uso continua' ((Read-Reg 'HKCU:\Control Panel\Accessibility\StickyKeys' 'Flags') -eq '507'); Disable-Ajuste $a
    $a = Get-Aj 'hide-settings-home-page'; Enable-Ajuste $a
    Confirm-Que 'Configurações: preserva páginas já escondidas' ((Read-Reg 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer' 'SettingsPageVisibility') -eq 'hide:windowsinsider;sound;home'); Disable-Ajuste $a
    $a = Get-Aj 'optimize-visual-effects'; Enable-Ajuste $a
    Confirm-Que 'animações: máscara esperada' (([Convert]::FromBase64String((Read-Reg 'HKCU:\Control Panel\Desktop' 'UserPreferencesMask')) -join ',') -eq '144,18,3,128,16,0,0,0'); Disable-Ajuste $a
    $a = Get-Aj 'set-services-to-manual'; Enable-Ajuste $a
    Confirm-Que 'serviços: desativado continua desativado' ((Read-Reg 'HKLM:\SYSTEM\CurrentControlSet\Services\Fax' 'Start') -eq '4')
    Confirm-Que 'serviços: ausente não é criado' ($null -eq (Read-Reg 'HKLM:\SYSTEM\CurrentControlSet\Services\RetailDemo' 'Start')); Disable-Ajuste $a
    Confirm-Que 'serviços: início atrasado volta atrasado' ((Get-TwInicio 'MapsBroker') -eq 'AutomaticDelayedStart')
    $a = Get-Aj 'monitor-max-refresh-rate'; Enable-Ajuste $a; Confirm-Que 'monitor: vai a 144' ($script:Sis.Monitores['\\.\DISPLAY1'][0] -eq 144); Disable-Ajuste $a

    # ----- IPv4 e IPv6 dividem o mesmo valor -----
    $p4 = Get-Aj 'prefer-ipv4-over-ipv6'; $p6 = Get-Aj 'disable-ipv6'
    Enable-Ajuste $p4; Enable-Ajuste $p6; Confirm-Que 'IPv6 ligado mostra o outro desligado' ((Get-EstadoAjuste $p4) -eq 'desligado' -and (Get-EstadoAjuste $p6) -eq 'ligado')
    Disable-Ajuste $p4; Disable-Ajuste $p6; Confirm-Limpo 'IPv4 e IPv6 juntos'

    # ----- Plano de energia: não apaga enquanto outro ajuste guarda valor nele -----
    $pl = Get-Aj 'ultimate-performance-plan'; Enable-Ajuste $pl
    $b = Read-Backup; $b['x'] = [pscustomobject]@{ nome = 'x'; ops = @([pscustomobject]@{ chave = "Energia|a|b|$($script:TwPlanoMaximo)"; existia = $true; valor = '1' }) }; Save-Backup $b
    Disable-Ajuste $pl; Confirm-Que 'plano: mantido se em uso por outro backup' ($script:Sis.Planos -contains $script:TwPlanoMaximo)
    Save-Backup ([ordered]@{}); $script:Sis.Planos = @('eq')

    # ----- Ryzen X3D de dois blocos -----
    foreach ($c in 'AMD Ryzen 9 7900X3D 12-Core Processor', 'AMD Ryzen 9 7950X3D', 'AMD Ryzen 9 9900X3D', 'AMD Ryzen 9 9950X3D', 'AMD Ryzen 9 7945HX3D') { Confirm-Que "X3D duplo: $c" (Test-TwX3dDuplo $c) }
    foreach ($c in 'AMD Ryzen 7 7800X3D', 'AMD Ryzen 7 9800X3D', 'AMD Ryzen 7 5700X3D', 'AMD Ryzen 9 7950X', 'AMD Ryzen 5 5600', 'Intel Core i9-14900K', '') { Confirm-Que "não é X3D duplo: '$c'" (-not (Test-TwX3dDuplo $c)) }
    $script:Motor.Pc = New-Pc @{ Cpu = 'AMD Ryzen 9 7950X3D' }
    Write-Reg 'HKLM:\HARDWARE\DESCRIPTION\System\CentralProcessor\0' 'ProcessorNameString' 'String' 'AMD Ryzen 9 7950X3D'
    foreach ($l in 'disable-gamebar', 'disable-core-parking') { Confirm-Que "X3D: $l bloqueado com aviso" ((Get-EstadoAjuste (Get-Aj $l)) -eq 'indisponivel' -and @(Get-Avisos (Get-Aj $l)).Count -and (Test-Erro { Enable-Ajuste (Get-Aj $l) } 'não se aplica')) }
    $a = Get-Aj 'remove-gaming-apps'; Enable-Ajuste $a
    Confirm-Que 'X3D: Game Bar fica, os outros saem' ($script:Sis.Pacotes -contains 'Microsoft.XboxGamingOverlay' -and $script:Sis.Pacotes -notcontains 'Microsoft.GamingApp'); Disable-Ajuste $a
    $a = Get-Aj 'debloat-windows'; Enable-Ajuste $a; Confirm-Que 'X3D: debloat não toca na Game Bar nem na Loja' ($script:Sis.Pacotes -contains 'Microsoft.XboxGamingOverlay' -and $script:Sis.Pacotes -contains 'Microsoft.WindowsStore'); Disable-Ajuste $a
    foreach ($l in 'remove-gaming-apps', 'debloat-windows', 'disable-background-capture', 'ultimate-performance-plan') { Confirm-Que "X3D: $l avisa" ((@(Get-Avisos (Get-Aj $l)) -join ' ') -match '3D V-Cache') }
    Remove-RegBruto 'HKLM:\HARDWARE\DESCRIPTION\System\CentralProcessor\0' 'ProcessorNameString'

    # ----- Avisos da Fase 2 -----
    $script:Motor.Pc = New-Pc @{ RamGB = 16; Notebook = $false }
    foreach ($l in 'disable-memory-compression', 'disable-sysmain') { Confirm-Que "$l avisa com 16 GB" (@(Get-Avisos (Get-Aj $l)).Count -eq 1) }
    $script:Motor.Pc = New-Pc @{ RamGB = 32; Notebook = $false }
    foreach ($l in 'disable-memory-compression', 'disable-sysmain') { Confirm-Que "$l não avisa com 32 GB" (@(Get-Avisos (Get-Aj $l)).Count -eq 0) }
    Confirm-Que 'fila do mouse cita 8000 Hz' ((Get-Avisos (Get-Aj 'input-queue-size')) -match '8000 Hz')
    Confirm-Que 'integridade da memória cita FACEIT' ((@(Get-Avisos (Get-Aj 'disable-core-isolation')) -join ' ') -match 'FACEIT')
    $script:Motor.Pc = New-Pc @{ Faceit = $false }; Confirm-Que 'sem FACEIT, cita FACEIT e Vanguard' ((@(Get-Avisos (Get-Aj 'disable-core-isolation')) -join ' ') -match 'FACEIT e Vanguard')
    Confirm-Que 'rede cita UDP' ((Get-Avisos (Get-Aj 'optimize-network-settings')) -match 'UDP')
    $script:Motor.Pc = New-Pc @{ Build = '19045'; Notebook = $false }
    foreach ($l in 'align-taskbar-left', 'revert-context-menu', 'disable-recall', 'show-battery-percentage', 'revert-start-menu-layout') { Confirm-Que "Windows 10 de mesa: $l não se aplica" ((Get-EstadoAjuste (Get-Aj $l)) -eq 'indisponivel') }
    $script:Motor.Pc = New-Pc @{}

    # ----- Falhas -----
    $script:Sis.FalhaPacote = 'MSTeams'
    Confirm-Que 'pacote que falha no meio: avisa' (Test-Erro { Enable-Ajuste (Get-Aj 'debloat-windows') } 'Voltei tudo'); $script:Sis.FalhaPacote = ''; Confirm-Limpo 'falha no meio'
    $a = Get-Aj 'debloat-windows'; Enable-Ajuste $a; $script:Sis.SemCopia = @('MSTeams')
    Confirm-Que 'sem cópia do app: diz qual e guarda o backup' ((Test-Erro { Disable-Ajuste $a } 'MSTeams') -and (Read-Backup).Contains($a.Id)); $script:Sis.SemCopia = @(); Disable-Ajuste $a; Confirm-Limpo 'app reinstalado depois'
    $script:Sis.Adulteracao = $true; Confirm-Que 'proteção contra adulterações é respeitada' ((Test-Erro { Enable-Ajuste (Get-Aj 'disable-defender-rtp') } 'Adulterações') -and $script:Sis.Defender.DisableRealtimeMonitoring -eq 'False'); $script:Sis.Adulteracao = $false; Save-Backup ([ordered]@{})
    $usf = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders'; Write-Reg $usf 'Desktop' 'ExpandString' '%USERPROFILE%\OneDrive\Desktop'
    Confirm-Que 'OneDrive com a Área de Trabalho dentro não é removido' ((Test-Erro { Enable-Ajuste (Get-Aj 'remove-onedrive') } 'Área de Trabalho') -and (Read-Reg "HKCU:\$($script:TwUninst)" 'UninstallString')); Remove-RegBruto $usf 'Desktop'; Save-Backup ([ordered]@{})
    $sombra = $script:Sis.Sombra; $script:Sis.Sombra = $null
    Confirm-Que 'sem restauração do sistema, explica' (Test-Erro { Enable-Ajuste (Get-Aj 'limit-restore-snapshots') } 'Restauração do Sistema'); $script:Sis.Sombra = $sombra; Save-Backup ([ordered]@{})

    Remove-RegBruto 'HKLM:\SYSTEM\CurrentControlSet\Services\DiagTrack' 'Start'; $a = Get-Aj 'disable-telemetry'; Enable-Ajuste $a
    Confirm-Que 'telemetria liga mesmo sem o serviço DiagTrack' ((Get-EstadoAjuste $a) -eq 'ligado'); Disable-Ajuste $a

    # ----- Recarregar o módulo original: em teste, nada chega ao Windows -----
    . (Join-Path $PSScriptRoot 'tweaks.ps1')
    foreach ($t in { Invoke-TwExe 'sc.exe' @('query') }, { Remove-TwPacote 'x' }, { Set-TwDefender 'x' 1 }, { Set-TwMonitor 'x' 60 }, { Restart-TwExplorer }) { Confirm-Que "trava de teste:$t" (Test-Erro $t 'modo de teste') }

    # ----- Compatibilidade com o PowerShell 5.1 -----
    $f = Join-Path $PSScriptRoot 'tweaks.ps1'; $by = [IO.File]::ReadAllBytes($f)
    Confirm-Que 'UTF-8 com BOM' ($by[0] -eq 0xEF -and $by[1] -eq 0xBB -and $by[2] -eq 0xBF)
    $tk = $null; $er = $null; [void][Management.Automation.Language.Parser]::ParseFile($f, [ref]$tk, [ref]$er)
    Confirm-Que 'sem erro de sintaxe' (-not $er.Count)
    Confirm-Que 'sem operadores do PowerShell 7' (-not @($tk | Where-Object { "$($_.Kind)" -in 'QuestionQuestion', 'QuestionQuestionEquals', 'QuestionDot', 'QuestionLBracket', 'QuestionMark', 'AndAnd', 'OrOr' }).Count)
}
finally {
    if ($noWindows) { Remove-Item $raiz -Recurse -Force -ErrorAction SilentlyContinue }
    Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
"$($script:ok) passaram, $($script:falhas.Count) falharam"
if ($script:falhas.Count) { exit 1 }
