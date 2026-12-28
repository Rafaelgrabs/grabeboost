# Testes da frente CS2 contra o motor real, com registro e pastas de mentira. Nada do sistema muda.
# Windows: powershell -NoProfile -ExecutionPolicy Bypass -File cs2.Tests.ps1
param([string]$Atual)
$ErrorActionPreference = 'Stop'
if (-not $Atual) { $Atual = [IO.Path]::GetFullPath([IO.Path]::Combine($PSScriptRoot, '..', '..')) }
. ([IO.Path]::Combine($Atual, 'nucleo', 'Motor.ps1'))
. ([IO.Path]::Combine($Atual, 'nucleo', 'Catalogo.ps1'))
. ([IO.Path]::Combine($Atual, 'testes', 'RegistroFalso.ps1'))
. ([IO.Path]::Combine($PSScriptRoot, 'cs2.ps1'))
Add-Modulo 'cs2' $script:ModuloCs2

$script:Certos = 0; $script:Erros = 0
function Teste([string]$Nome, [scriptblock]$Bloco) {
    try { Reiniciar; & $Bloco; $script:Certos++ }
    catch { $script:Erros++; Write-Host "FALHOU  $Nome -> $($_.Exception.Message)" -ForegroundColor Red }
}
function Igual($Veio, $Esperado) { if ("$Veio" -cne "$Esperado") { throw "esperado [$Esperado], veio [$Veio]" } }
function Verdade($Valor) { if (-not $Valor) { throw 'esperado verdadeiro' } }
function DaErro([scriptblock]$Bloco, [string]$Trecho) {
    try { & $Bloco | Out-Null } catch { if ($_.Exception.Message -notmatch $Trecho) { throw "erro diferente: $($_.Exception.Message)" }; return }
    throw "não deu erro ($Trecho)"
}
function Gravar([string]$Caminho, [string]$Texto) {
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Caminho))
    if ([IO.File]::Exists($Caminho)) { [IO.File]::SetAttributes($Caminho, 'Normal') }
    [IO.File]::WriteAllText($Caminho, $Texto, (New-Object Text.UTF8Encoding($false)))
}
function Texto([string]$Caminho) { [IO.File]::ReadAllText($Caminho) }

# ---------- sistema de mentira
$Raiz = [IO.Path]::Combine([IO.Path]::GetTempPath(), 'grabeboost-cs2-' + [Guid]::NewGuid().ToString('N'))
$Steam = [IO.Path]::Combine($Raiz, 'Steam'); $Bib2 = [IO.Path]::Combine($Raiz, 'Jogos'); $Perfil = [IO.Path]::Combine($Raiz, 'Perfil')
$ProgramDataReal = $env:ProgramData
$env:ProgramData = [IO.Path]::Combine($Raiz, 'Dados')
function Test-Cs2Aberto { $script:TCs2 }
function Test-Cs2SteamAberta { $script:TSteam }
function Get-Cs2Cim([string]$Classe, [string]$Espaco) { if ($script:TCim[$Classe] -is [string]) { throw $script:TCim[$Classe] }; return @($script:TCim[$Classe]) }
function Get-Cs2TpmEvento { return $script:TEvento }
function Get-Cs2TpmFerramenta { return $script:TFerramenta }
function Get-Cs2TpmInformacao { return $script:TInfo }
function Get-Cs2TcpModelos { return $script:TTcp }
function Test-Cs2GameBarInstalada { return $script:TGameBar }
function Get-Cs2MonitorHz { [pscustomobject]@{ Atual = $script:THz; Maximo = 144; Largura = 1920; Altura = 1080 } }

$VideoTexto = @'
"video.cfg"
{
	"setting.defaultres"		"1280"
	"setting.defaultresheight"		"960"
	"setting.refreshrate_numerator"		"144001"
	"setting.fullscreen"		"1"
	"setting.mat_vsync"		"1"
	"Version"		"16"
	"VendorID"		"4318"
	"setting.videocfg_shadow_quality"		"0"
	"setting.videocfg_dynamic_shadows"		"0"
	"setting.videocfg_texture_detail"		"2"
	"setting.videocfg_ao_detail"		"2"
	"setting.videocfg_particle_detail"		"3"
	"setting.videocfg_fsr_detail"		"2"
	"setting.videocfg_hdr_detail"		"3"
	"setting.r_texturefilteringquality"		"0"
	"setting.r_low_latency"		"0"
	"setting.r_csgo_cmaa_enable"		"1"
	"setting.shaderquality"		"1"
	"setting.msaa_samples"		"0"
	"setting.aspectratiomode"		"0"
	"setting.chave_futura"		"abc"
}
'@ -replace "`r?`n", "`r`n"

function LocalTexto([string]$Launch) {
    $linha = ''
    if ($Launch -ne '<nenhuma>') { $linha = "`n`t`t`t`t`t`t`"LaunchOptions`"`t`t`"$Launch`"" }
    return @"
"UserLocalConfigStore"
{
	"friends"
	{
		"PersonaName"		"Nome \"Local\" ção"
	}
	"Software"
	{
		"Valve"
		{
			"Steam"
			{
				"apps"
				{
					"570"
					{
						"LaunchOptions"		"-high -novid"
					}
					"730"
					{$linha
						"LastPlayed"		"1766890000"
					}
				}
			}
		}
	}
}
"@ -replace "`r`n", "`n"
}

$Video = [IO.Path]::Combine($Steam, 'userdata', '111', '730', 'local', 'cfg', 'cs2_video.txt')
$Video2 = [IO.Path]::Combine($Steam, 'userdata', '222', '730', 'local', 'cfg', 'cs2_video.txt')
$Local = [IO.Path]::Combine($Steam, 'userdata', '111', 'config', 'localconfig.vdf')
$Local2 = [IO.Path]::Combine($Steam, 'userdata', '222', 'config', 'localconfig.vdf')
$LaunchSujo = '-high +exec \"meu cfg\" -novid'
function Reiniciar {
    if ([IO.Directory]::Exists($Raiz)) {
        foreach ($f in [IO.Directory]::GetFiles($Raiz, '*', 'AllDirectories')) { [IO.File]::SetAttributes($f, 'Normal') }
        [IO.Directory]::Delete($Raiz, $true)
    }
    $script:RegF = @{}; $script:ChavesF = @{}
    Initialize-MotorFalso ([IO.Path]::Combine($Raiz, 'app'))
    $script:Motor.Perfil = $Perfil; $script:Motor.Local = [IO.Path]::Combine($Perfil, 'AppData', 'Local')
    $script:Motor.Pc = [pscustomobject]@{ Gpu = 'NVIDIA GeForce RTX 4060'; Cpu = 'AMD Ryzen 5 5600' }
    $script:Motor.VideoCs2 = $Video; $script:Cs2ContaEscolhida = ''
    foreach ($a in $script:Catalogo) { foreach ($o in Expand-Ops $a) { if ($o.T -in 'Nic', 'Energia', 'Modo', 'Plano') { $script:Motor.Falso[(Get-ChaveOp $o)] = 'original' } } }
    Write-Reg 'HKCU:\Software\Valve\Steam' 'SteamPath' 'String' $Steam
    $script:TEvento = $null; $script:TFerramenta = "-TPM Present: True`n-Ready For Attestation: True`n-Is Capable For Attestation: True"; $script:TInfo = [long]0
    $script:TCs2 = $false; $script:TSteam = $false; $script:THz = 143; $script:TGameBar = $true
    $script:TTcp = @([pscustomobject]@{ Nome = 'Internet'; Provedor = 'CUBIC' }, [pscustomobject]@{ Nome = 'Compat'; Provedor = 'NewReno' })
    $script:TCim = @{
        Win32_Processor   = @([pscustomobject]@{ Name = 'AMD Ryzen 5 5600' })
        Win32_Tpm         = @([pscustomobject]@{ IsEnabled_InitialValue = $true; SpecVersion = '2.0, 0, 1.59'; ManufacturerVersion = '6.32.0.6' })
        Win32_DeviceGuard = @([pscustomobject]@{ VirtualizationBasedSecurityStatus = 2; AvailableSecurityProperties = @(1, 2, 3); SecurityServicesRunning = @(2) })
    }
    Write-Reg 'HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot\State' 'UEFISecureBootEnabled' 'DWord' '1'
    Write-Reg 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' 'CurrentBuildNumber' 'String' '26300'
    Write-Reg 'HKCU:\Control Panel\Mouse' 'MouseSpeed' 'String' '0'
    $b = $Bib2.Replace('\', '\\')
    Gravar "$Steam/steamapps/libraryfolders.vdf" "`"libraryfolders`"`n{`n`t`"1`"`n`t{`n`t`t`"path`"`t`"$b`"`n`t`t`"apps`"`n`t`t{`n`t`t`t`"730`"`t`"1`"`n`t`t}`n`t}`n}"
    Gravar "$Bib2/steamapps/appmanifest_730.acf" "`"AppState`"`n{`n`t`"installdir`"`t`"Counter-Strike Global Offensive`"`n}"
    Gravar "$Bib2/steamapps/common/Counter-Strike Global Offensive/game/bin/win64/cs2.exe" 'x'
    # 76561197960265839 = 76561197960265728 + 111
    Gravar "$Steam/config/loginusers.vdf" "`"users`"`n{`n`t`"76561197960265839`"`n`t{`n`t`t`"PersonaName`"`t`"Jogador`"`n`t`t`"MostRecent`"`t`"1`"`n`t}`n}"
    foreach ($p in '0', 'anonymous') { [void][IO.Directory]::CreateDirectory("$Steam/userdata/$p") }
    Gravar $Video $VideoTexto; Gravar $Video2 $VideoTexto
    Gravar $Local (LocalTexto $LaunchSujo); Gravar $Local2 (LocalTexto '-high -console')
}
function Estado([string]$Id) { Get-EstadoAjuste (Find-Ajuste $Id) }
function Acao([string]$Id) { & (@($script:Acoes | Where-Object { $_.Id -eq $Id })[0].Executar) }

try {
    # ---------- módulo no motor
    Teste 'o motor aceita o módulo inteiro' { Igual ($script:ErrosModulo -join ';') ''; foreach ($a in $script:ModuloCs2.Ajustes) { Verdade (Find-Ajuste $a.Id) }; Igual $script:Acoes.Count 4 }
    Teste 'carregar o módulo não mexe em resolução, Hz nem tela' {
        foreach ($a in $script:ModuloCs2.Ajustes) { foreach ($o in $a.Ops) { Verdade ($o.N -notmatch 'defaultres|refreshrate|aspectratio|fullscreen|border|monitor|dpi') } }
    }
    foreach ($id in 'cs2reflex', 'cs2-video-pro', 'cs2-video-modesto', 'cs2-launch-options') {
        Teste "${id}: liga duas vezes e desfaz sem rastro" {
            $a = Find-Ajuste $id; $v = Texto $Video; $l = Texto $Local; $r = Get-Foto; $e = Get-EstadoAjuste $a; Igual $e 'desligado'
            Enable-Ajuste $a; Igual (Get-EstadoAjuste $a) 'ligado'; Verdade (((Texto $Video) + (Texto $Local)) -cne ($v + $l)); Enable-Ajuste $a
            Disable-Ajuste $a; Igual (Texto $Video) $v; Igual (Texto $Local) $l; Igual (Get-Foto) $r; Igual (Read-Backup).Count 0
        }
    }

    # ---------- detector
    Teste 'acha o CS2 em outra biblioteca' { $d = Get-Cs2Deteccao; Verdade $d.Instalado; Verdade ($d.Exe -like '*Jogos*cs2.exe'); Igual $d.Conta '111' }
    Teste 'lista contas com nome e ignora pastas que não são conta' { $c = @(Get-Cs2Contas); Igual $c.Count 2; Igual $c[0].PersonaName 'Jogador'; Igual $c[1].PersonaName 'Nome "Local" ção' }
    Teste 'sem Steam não quebra' { $script:RegF = @{}; $d = Get-Cs2Deteccao; Verdade (-not $d.Instalado); Igual @($d.Contas).Count 0 }
    Teste 'várias contas e nenhuma pista: pede para escolher' {
        $script:Motor.VideoCs2 = $null; Gravar "$Steam/config/loginusers.vdf" '"users" { }'; DaErro { Get-Cs2ContaAlvo } 'Escolha a conta'; Igual (Get-Cs2Deteccao).Conta ''
    }
    Teste 'conta inexistente dá erro' { DaErro { Set-Cs2Conta '999' } 'não encontrada' }

    # ---------- vídeo
    Teste 'trocar de conta muda o arquivo, e desfazer volta na conta certa' {
        $a = Find-Ajuste 'cs2-video-pro'; Enable-Ajuste $a; Set-Cs2Conta '222'; Igual (Estado 'cs2-video-pro') 'desligado'
        if ([IO.Path]::DirectorySeparatorChar -eq '\') { Disable-Ajuste $a; Igual (Texto $Video) $VideoTexto }
        Igual (Texto $Video2) $VideoTexto
    }
    Teste 'Modesto por cima do Pro: desfazer um volta ao outro, e no fim ao original' {
        Enable-Ajuste (Find-Ajuste 'cs2-video-pro'); $pro = Texto $Video; Enable-Ajuste (Find-Ajuste 'cs2-video-modesto'); Igual (Estado 'cs2-video-modesto') 'ligado'
        Disable-Ajuste (Find-Ajuste 'cs2-video-modesto'); Igual (Texto $Video) $pro
        Disable-Ajuste (Find-Ajuste 'cs2-video-pro'); Igual (Texto $Video) $VideoTexto
    }
    Teste 'restaurar vídeo desfaz tudo e mantém a resolução nova' {
        foreach ($i in 'cs2fsr', 'cs2reflex', 'cs2-video-pro', 'cs2-video-modesto') { Enable-Ajuste (Find-Ajuste $i) }
        Gravar $Video (Texto $Video).Replace('"1280"', '"1920"'); Verdade ((Acao 'cs2-video-restaurar') -match 'de volta')
        Igual (Texto $Video) $VideoTexto.Replace('"1280"', '"1920"'); Igual (Read-Backup).Count 0; Verdade ((Acao 'cs2-video-restaurar') -match 'nenhuma')
    }
    Teste 'opção faltando no arquivo: preset indisponível e nada muda' {
        $t = $VideoTexto.Replace('setting.shaderquality', 'setting.outra'); Gravar $Video $t; Igual (Estado 'cs2-video-pro') 'indisponivel'; DaErro { Enable-Ajuste (Find-Ajuste 'cs2-video-pro') } 'não se aplica'; Igual (Texto $Video) $t
    }
    Teste 'arquivo somente leitura: aplica, desfaz e continua somente leitura' {
        [IO.File]::SetAttributes($Video, 'ReadOnly'); $a = Find-Ajuste 'cs2-video-pro'; Enable-Ajuste $a; Igual (Get-EstadoAjuste $a) 'ligado'
        Verdade ([IO.File]::GetAttributes($Video) -band [IO.FileAttributes]::ReadOnly); Disable-Ajuste $a; Igual (Texto $Video) $VideoTexto
        Verdade ([IO.File]::GetAttributes($Video) -band [IO.FileAttributes]::ReadOnly)
    }
    Teste 'Reflex: não aparece em AMD e respeita o Boost' {
        $script:Motor.Pc.Gpu = 'AMD Radeon RX 7600'; Igual (Estado 'cs2reflex') 'indisponivel'
        $script:Motor.Pc.Gpu = 'NVIDIA GeForce RTX 4060'; Gravar $Video $VideoTexto.Replace("r_low_latency`"`t`t`"0`"", "r_low_latency`"`t`t`"2`""); Igual (Estado 'cs2reflex') 'ligado'
    }
    Teste 'diff mostra antes e depois em português' {
        $l = @(Get-Cs2VideoDiff 'cs2-video-pro'); Igual $l.Count 12; foreach ($x in $l) { Verdade $x.Nome }
        $s = @($l | Where-Object { $_.Chave -like '*shadow_quality' })[0]; Igual "$($s.Antes)>$($s.Depois)>$($s.Mudou)" 'Baixa>Alta>True'
        Gravar $Video $VideoTexto.Replace("msaa_samples`"`t`t`"0`"", "msaa_samples`"`t`t`"8`""); $s = @(Get-Cs2VideoDiff 'cs2-video-pro' | Where-Object { $_.Chave -like '*msaa*' })[0]; Igual "$($s.Antes)>$($s.Depois)>$($s.Mudou)" '8x>8x>False'
    }

    # ---------- Launch Options
    $Casos = @(
        @('-high -threads 6 -tickrate 128 -d3d9ex -novid +mat_queue_mode 2', ''),
        @('-novid -console +fps_max 0', '-console +fps_max 0'),
        @('+exec "meu cfg.cfg" -HIGH  -language english', '+exec "meu cfg.cfg" -language english'),
        @('-threads -console', '-console'),
        @('"C:\Meu App\x.exe" %command% -novid', '"C:\Meu App\x.exe" %command%'),
        @('+mat_queue_mode -1 -vulkan', '-vulkan'),
        @('-highres  -console', '-highres  -console'),
        @('-allow_third_party_software -novid', '-allow_third_party_software'),
        @('', '')
    )
    foreach ($c in $Casos) { Teste "limpa [$($c[0])]" { Igual (Get-Cs2LaunchAuditoria $c[0]).Limpo $c[1] } }
    Teste 'limpa só o CS2 e mantém o resto do arquivo' { Enable-Ajuste (Find-Ajuste 'cs2-launch-options'); Igual (Texto $Local) (LocalTexto '+exec \"meu cfg\"') }
    Teste 'desfazer recria a linha se a Steam a apagou' {
        $a = Find-Ajuste 'cs2-launch-options'; Enable-Ajuste $a; Gravar $Local (LocalTexto '<nenhuma>'); Disable-Ajuste $a; Igual (Texto $Local) (LocalTexto $LaunchSujo)
    }
    Teste 'desfazer com outra conta escolhida grava na conta original' {
        $a = Find-Ajuste 'cs2-launch-options'; $l2 = Texto $Local2; Enable-Ajuste $a; Set-Cs2Conta '222'
        DaErro { Enable-Ajuste $a } 'outra conta'; Igual (Texto $Local2) $l2
        Disable-Ajuste $a; Igual (Texto $Local) (LocalTexto $LaunchSujo); Igual (Texto $Local2) $l2
    }
    Teste 'com a Steam aberta recusa, volta tudo e não deixa backup' {
        $script:TSteam = $true; DaErro { Enable-Ajuste (Find-Ajuste 'cs2-launch-options') } 'Feche a Steam'; Igual (Texto $Local) (LocalTexto $LaunchSujo); Igual (Read-Backup).Count 0
    }
    Teste 'arquivo cortado: indisponível ou erro, sem gravar' { $r = (LocalTexto $LaunchSujo).Substring(0, 120); Gravar $Local $r; DaErro { Enable-Ajuste (Find-Ajuste 'cs2-launch-options') } 'inválido'; Igual (Texto $Local) $r }
    Teste 'sem Launch Options já conta como limpo' { Gravar $Local (LocalTexto '<nenhuma>'); Igual (Estado 'cs2-launch-options') 'ligado' }

    # ---------- shader cache
    Teste 'mede e limpa só as pastas de cache, sem seguir atalho' {
        $l = $script:Motor.Local
        foreach ($f in "$l/D3DSCache/a/1.bin", "$l/NVIDIA/DXCache/2.bin", "$l/AMD/VkCache/3.bin", "$Perfil/AppData/LocalLow/NVIDIA/PerDriverVersion/DXCache/4.bin", "$($env:ProgramData)/NVIDIA Corporation/NV_Cache/5.bin", "$Bib2/steamapps/shadercache/730/6.bin") { Gravar $f 'x' }
        $ficam = "$l/NVIDIA/outro.txt", "$Bib2/steamapps/shadercache/570/7.bin", "$Raiz/fora/importante.txt"; foreach ($f in $ficam) { Gravar $f 'fica' }
        $tipo = 'SymbolicLink'; if ([IO.Path]::DirectorySeparatorChar -eq '\') { $tipo = 'Junction' }
        [void](New-Item -ItemType $tipo -Path "$l/D3DSCache/atalho" -Target "$Raiz/fora")
        Start-Sleep -Milliseconds 30
        Igual (Measure-Cs2Shader) 6; $script:TCs2 = $true; DaErro { Acao 'cs2-shader' } 'Feche o CS2'; Igual (Measure-Cs2Shader) 6
        $script:TCs2 = $false; Verdade ((Acao 'cs2-shader') -match 'Liberados'); Igual (Measure-Cs2Shader) 0; foreach ($f in $ficam) { Verdade ([IO.File]::Exists($f)) }
        [IO.Directory]::Delete("$l/D3DSCache/atalho")
    }

    # ---------- checklist
    function Item([string]$Id) { @(Get-Cs2Checklist | Where-Object { $_.Id -eq $Id })[0].Estado }
    Teste 'PC certo passa em tudo' { Gravar $Local (LocalTexto '-console'); foreach ($i in @(Get-Cs2Checklist)) { if ($i.Estado -ne 'ok' -and $i.Id -ne 'gamebar-x3d') { throw "$($i.Id): $($i.Detalhe)" } }; Igual (Item 'gamebar-x3d') 'nao-se-aplica'; Verdade ((Acao 'cs2-checklist') -match '\[OK\] TPM 2.0') }
    Teste 'checklist não muda nada' { $r = Get-Foto; $v = (Texto $Video) + (Texto $Local); [void]@(Get-Cs2Checklist); Igual (Get-Foto) $r; Igual ((Texto $Video) + (Texto $Local)) $v }
    Teste 'leitura que falha vira desconhecido, nunca ok' { $script:TCim['Win32_Tpm'] = 'Acesso negado'; Igual (Item 'tpm') 'desconhecido' }
    Teste 'TPM 1.2 e sem TPM falham' { $script:TCim['Win32_Tpm'] = @([pscustomobject]@{ IsEnabled_InitialValue = $true; SpecVersion = '1.2, 2, 3' }); Igual (Item 'tpm') 'falha'; $script:TCim['Win32_Tpm'] = @(); Igual (Item 'tpm') 'falha' }
    Teste 'atestação: só um sim claro vira ok' {
        Igual (Item 'tpm-atestacao') 'ok'
        $script:TFerramenta = '-Pronto para atestado: Verdadeiro'; Igual (Item 'tpm-atestacao') 'desconhecido'
        $script:TFerramenta = $null; $script:TInfo = $null; Igual (Item 'tpm-atestacao') 'desconhecido'
        $script:TEvento = [pscustomobject]@{ Data = (Get-Date); Texto = 'Boot attestation readiness: Attestable.' }; Igual (Item 'tpm-atestacao') 'ok'
        $script:TEvento.Texto = 'Not attestable'; Igual (Item 'tpm-atestacao') 'falha'; $script:TEvento.Texto = 'Possibly attestable'; Igual (Item 'tpm-atestacao') 'atencao'
        $script:TEvento.Texto = 'Attestable'; $script:Motor.Pc | Add-Member Boot (Get-Date) -Force; $script:TEvento.Data = (Get-Date).AddDays(-3); Igual (Item 'tpm-atestacao') 'desconhecido'
    }
    Teste 'atestação: um não vence o sim, e o firmware aparece' {
        $script:TInfo = [long]0x01000000; Igual (Item 'tpm-atestacao') 'falha'; $script:TInfo = [long]0x00040000; Igual (Item 'tpm-atestacao') 'atencao'; $script:TInfo = [long]0
        $script:TFerramenta = "-Ready For Attestation: False"; $script:TCim['Win32_Tpm'][0].ManufacturerVersion = '3.58.0.5'
        $i = @(Get-Cs2Checklist | Where-Object { $_.Id -eq 'tpm-atestacao' })[0]; Igual $i.Estado 'falha'; Verdade ($i.Detalhe -match '3\.58\.0\.5' -and $i.Detalhe -match 'BIOS mais nova')
    }
    Teste 'problemas aparecem' {
        Write-Reg 'HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot\State' 'UEFISecureBootEnabled' 'DWord' '0'; Igual (Item 'secure-boot') 'falha'
        $script:THz = 60; Igual (Item 'monitor') 'falha'; Write-Reg 'HKCU:\Control Panel\Mouse' 'MouseSpeed' 'String' '1'; Igual (Item 'mouse') 'atencao'
        $script:TTcp = @([pscustomobject]@{ Nome = 'Internet'; Provedor = 'BBR2' }); Igual (Item 'tcp') 'falha'; Igual (Item 'launch-options') 'atencao'
    }
    Teste 'Game Bar só importa em X3D de dois CCDs' {
        $script:TGameBar = $false; Igual (Item 'gamebar-x3d') 'nao-se-aplica'; $script:TCim['Win32_Processor'] = @([pscustomobject]@{ Name = 'AMD Ryzen 9 7950X3D 16-Core Processor' }); Igual (Item 'gamebar-x3d') 'falha'
        foreach ($n in '7800X3D', '9800X3D', '5700X3D') { Verdade (-not (Test-Cs2X3dDuplo "AMD Ryzen 7 $n 8-Core")) }
    }

    # ---------- preset
    Teste 'todo Id do preset existe no catálogo e nenhum é arriscado' { foreach ($i in $script:Cs2PresetIds) { $a = Find-Ajuste $i; Verdade $a; Verdade ($a.Risco -ne 'arriscado') } }
    Teste 'preset liga tudo, e desfazer um por um não deixa rastro' {
        $r = Get-Foto; $v = Texto $Video; $l = Texto $Local; Verdade ((Acao 'cs2-preset-seguro') -match 'Ligado agora'); foreach ($i in $script:Cs2PresetIds) { Igual "$i $(Estado $i)" "$i ligado" }
        foreach ($i in @((Read-Backup).Keys)) { Disable-Ajuste (Find-Ajuste $i) }; Igual (Get-Foto) $r; Igual (Texto $Video) $v; Igual (Texto $Local) $l
    }
    Teste 'com a Steam aberta, o resto do preset entra e o motivo aparece' { $script:TSteam = $true; $t = Acao 'cs2-preset-seguro'; Verdade ($t -match 'Não entraram' -and $t -match 'Feche a Steam'); Igual (Estado 'cs2fsr') 'ligado' }
    Teste 'X3D de dois CCDs ou CPU desconhecida: tira o que depende da Game Bar' {
        Verdade ((Get-Cs2PresetSeguro) -contains 'gravacao'); $script:TCim['Win32_Processor'] = @([pscustomobject]@{ Name = 'AMD Ryzen 9 9950X3D' }); Verdade ((Get-Cs2PresetSeguro) -notcontains 'gravacao')
        $script:TCim['Win32_Processor'] = 'erro'; Verdade ((Get-Cs2PresetSeguro) -notcontains 'gravacao')
    }
}
finally {
    $env:ProgramData = $ProgramDataReal
    if ([IO.Directory]::Exists($Raiz)) { foreach ($f in [IO.Directory]::GetFiles($Raiz, '*', 'AllDirectories')) { [IO.File]::SetAttributes($f, 'Normal') }; [IO.Directory]::Delete($Raiz, $true) }
}
"$($script:Certos) passaram, $($script:Erros) falharam"
if ($script:Erros) { exit 1 }
