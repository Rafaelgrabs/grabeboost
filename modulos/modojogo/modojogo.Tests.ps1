# Testes do Modo Jogo. Registro, processos, serviços e driver são de mentira: rodar isto não muda nada no PC.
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
. (Join-Path $PSScriptRoot 'modojogo.ps1')

# ----- Sistema de mentira -----
$script:F = @{ Procs = @(); Serv = @{}; Afin = @{}; Topo = $null; Wifi = @{}; Timer = $false; Mem = @(); Uso = 90; Livre = 1GB; Agora = [datetime]'2026-01-01T12:00:00'; TravaServico = '' }
function New-ProcF([int]$i, [string]$n, [string]$pri, [int]$s) { return [pscustomobject]@{ Id = $i; Nome = $n; Sessao = $s; Inicio = [long](1000 + $i); Prioridade = $pri } }
function Get-ModojogoProcessos { return $script:F.Procs }
function Get-ModojogoNomesProcessos { return @($script:F.Procs | ForEach-Object { $_.Nome }) }
function Get-ModojogoSessaoId { return 1 }
function Set-ModojogoPrioridade([int]$id, [long]$inicio, [string]$prioridade) { foreach ($p in $script:F.Procs) { if ($p.Id -eq $id -and $p.Inicio -eq $inicio) { $p.Prioridade = $prioridade; return $true } }; return $false }
function Get-ModojogoServico([string]$nome) { if ($script:F.Serv.ContainsKey($nome)) { return [pscustomobject]@{ Nome = $nome; Rodando = $script:F.Serv[$nome]; Desativado = $false; Dependentes = 0 } } }
function Stop-ModojogoServico([string]$nome) { if ($nome -eq $script:F.TravaServico) { throw 'recusado' }; $script:F.Serv[$nome] = $false }
function Start-ModojogoServico([string]$nome) { if ($nome -eq $script:F.TravaServico) { throw 'recusado' }; $script:F.Serv[$nome] = $true }
function Get-ModojogoAfinidade([int]$id) { if (-not $script:F.Afin.ContainsKey($id)) { throw 'processo fechado' }; return @{ Inicio = [long](1000 + $id); Mascara = [uint64]$script:F.Afin[$id] } }
function Set-ModojogoAfinidade([int]$id, [uint64]$mascara) { $script:F.Afin[$id] = $mascara }
function Get-ModojogoTopologia { return , $script:F.Topo }
function Get-ModojogoPlacasWifi { return @($script:F.Wifi.Keys) }
function Get-ModojogoVarredura([string]$placa) { return $script:F.Wifi[$placa] }
function Set-ModojogoVarredura([string]$placa, [bool]$ligada) { $script:F.Wifi[$placa] = $ligada }
function Test-ModojogoTimerPreso { return $script:F.Timer }
function Set-ModojogoTimer([bool]$prender) { $script:F.Timer = $prender }
function Invoke-ModojogoMemoria([int]$comando) { $script:F.Mem += $comando }
function Get-ModojogoRamLivre { return $script:F.Livre }
function Get-ModojogoRamUso { return $script:F.Uso }
function Get-ModojogoAgora { return $script:F.Agora }

# Monta os bytes que o Windows devolveria: um registro de 48 bytes por núcleo físico.
function New-TopologiaF($nucleos) {
    $l = New-Object Collections.Generic.List[byte]
    foreach ($n in $nucleos) {
        $r = New-Object byte[] 48
        [BitConverter]::GetBytes([int]48).CopyTo($r, 4); $r[9] = [byte]$n.C; [BitConverter]::GetBytes([uint16]1).CopyTo($r, 30)
        [BitConverter]::GetBytes([uint64]$n.M).CopyTo($r, 32); [BitConverter]::GetBytes([uint16]$n.G).CopyTo($r, 40); $l.AddRange($r)
    }
    return , $l.ToArray()
}
function Get-MascaraF($nucleos) { return Get-ModojogoMascaraP @(ConvertFrom-ModojogoTopologia (New-TopologiaF $nucleos)) }
function Get-FotoF { return (Get-Foto) + "`n" + (@($script:F.Procs | ForEach-Object { "$($_.Id)=$($_.Prioridade)" }) -join ';') + (@($script:F.Serv.Keys | Sort-Object | ForEach-Object { "$_=$($script:F.Serv[$_])" }) -join ';') + (@($script:Motor.Falso.Keys | Sort-Object | ForEach-Object { "$_=$($script:Motor.Falso[$_])" }) -join ';') + $script:F.Timer + (@($script:F.Wifi.Values) -join ';') }

try {
    # ----- Topologia -----
    $ht = @(0..7 | ForEach-Object { @{ C = 1; M = [uint64]3 -shl (2 * $_); G = 0 } }) + @(16..23 | ForEach-Object { @{ C = 0; M = [uint64]1 -shl $_; G = 0 } })
    Confirm-Que 'P com HT (i7-13700): threads 0 a 15' ((Get-MascaraF $ht) -eq 0xFFFF)
    # Core Ultra 200S: 8 P sem HT, com os E intercalados. A conta antiga (P x 2) daria 0xFFFF e invadiria os E.
    $p = 0, 1, 10, 11, 12, 13, 22, 23
    $arl = @(0..23 | ForEach-Object { @{ C = [int]($p -contains $_); M = [uint64]1 -shl $_; G = 0 } })
    Confirm-Que 'P sem HT (Core Ultra 200S): só os 8 P' ((Get-MascaraF $arl) -eq 0xC03C03)
    Confirm-Que 'três classes: fica a mais alta' ((Get-MascaraF @(@{ C = 0; M = 1; G = 0 }, @{ C = 1; M = 2; G = 0 }, @{ C = 2; M = 4; G = 0 })) -eq 4)
    Confirm-Que 'thread 63 cabe na máscara de 64 bits' ((Get-MascaraF @(@{ C = 1; M = [uint64]1 -shl 63; G = 0 }, @{ C = 0; M = 1; G = 0 })) -eq ([uint64]1 -shl 63))
    $ryzen = @(0..5 | ForEach-Object { @{ C = 0; M = [uint64]3 -shl (2 * $_); G = 0 } })
    Confirm-Que 'Ryzen 5 5600 não é híbrido' ($null -eq (Get-MascaraF $ryzen))
    Confirm-Que 'mais de um grupo de CPUs: não se aplica' ($null -eq (Get-MascaraF @(@{ C = 1; M = 1; G = 0 }, @{ C = 0; M = 1; G = 1 })))
    $script:F.Topo = New-TopologiaF $ryzen

    # ----- Contrato -----
    Add-Modulo 'modojogo' $script:ModuloModojogo
    Confirm-Que "motor aceita o módulo: $($script:ErrosModulo -join '; ')" (-not $script:ErrosModulo.Count)
    Confirm-Que 'nenhum ajuste ao vivo entra nos recomendados' (-not @($script:ModojogoAjustes | Where-Object { $_.Rec }).Count)
    Confirm-Que '17 serviços, sem repetição' (@($script:ModojogoServicos | Select-Object -Unique).Count -eq 17)
    foreach ($n in 'steam', 'FACEIT', 'faceitservice', 'vgc', 'Discord', 'obs64', 'cs2', 'lghub_agent') { Confirm-Que "protegido: $n" (Test-ModojogoProtegido $n @()) }
    Confirm-Que 'P-Cores indisponível no Ryzen' ((Get-EstadoAjuste (Find-Ajuste 'mj-nucleosp')) -eq 'indisponivel')
    Confirm-Que 'Wi-Fi indisponível sem placa' ((Get-EstadoAjuste (Find-Ajuste 'mj-wifi')) -eq 'indisponivel')

    # ----- Cada ajuste liga e volta ao que era -----
    Write-Reg $script:ModojogoSistema 'SystemResponsiveness' 'DWord' '20'
    Write-Reg $script:ModojogoSistema 'NetworkThrottlingIndex' 'DWord' '10'
    Write-Reg "$script:ModojogoSistema\Tasks\Games" 'Scheduling Category' 'String' 'Medium'
    $script:Motor.Falso['Energia|501a4d13-42af-4429-9fd1-a8218c268e20|ee12f906-d277-404b-b6da-e5fa1a576df5|plano-teste'] = '2'
    $script:F.Serv = @{ WSearch = $true; SysMain = $true; BITS = $false; Audiosrv = $true }; $script:F.Wifi = @{ 'aaaa' = $true }
    $jogo = New-ProcF 50 'cs2' 'Normal' 1
    $script:F.Procs = @((New-ProcF 10 'chrome' 'Normal' 1), (New-ProcF 11 'steam' 'Normal' 1), (New-ProcF 12 'outro' 'High' 1), (New-ProcF 13 'svc' 'Normal' 0), $jogo)
    $antes = Get-FotoF
    foreach ($a in $script:ModojogoAjustes) {
        if ($a.Id -eq 'mj-nucleosp') { continue }
        Enable-Ajuste $a; Confirm-Que "$($a.Id): liga" ((Get-EstadoAjuste $a) -eq 'ligado')
        Enable-Ajuste $a; Disable-Ajuste $a; Confirm-Que "$($a.Id): volta sem rastro" ((Get-FotoF) -eq $antes)
    }
    $sp = Find-Ajuste 'mj-segundoplano'; Enable-Ajuste $sp
    Confirm-Que 'só o programa comum da sessão baixa' (($script:F.Procs | ForEach-Object { $_.Prioridade }) -join ',' -eq 'BelowNormal,Normal,High,Normal,Normal')
    Confirm-Que 'só serviço da lista para' (-not $script:F.Serv.WSearch -and $script:F.Serv.Audiosrv)
    # Queda do app: a memória some, o backup em disco fica
    $script:ModojogoSessao.Baixados = $null; $script:ModojogoSessao.Parados = $null
    Restore-ModojogoPendente; Confirm-Que 'queda no meio: volta tudo pelo backup' ((Get-FotoF) -eq $antes)
    # PID reaproveitado por outro programa não é tocado
    Enable-Ajuste $sp; $script:F.Procs[0].Inicio = 9999; $script:F.Procs[0].Prioridade = 'Idle'; Disable-Ajuste $sp
    Confirm-Que 'número de processo reaproveitado fica intacto' ($script:F.Procs[0].Prioridade -eq 'Idle')
    $script:F.Procs[0].Inicio = 1010; $script:F.Procs[0].Prioridade = 'Normal'
    # Serviço que recusa
    $script:F.TravaServico = 'WSearch'; Enable-Ajuste $sp
    Confirm-Que 'um serviço recusado não derruba o resto' ($script:F.Serv.WSearch -and -not $script:F.Serv.SysMain)
    Disable-Ajuste $sp; Confirm-Que 'e volta igual' ((Get-FotoF) -eq $antes)
    $script:F.TravaServico = ''; Enable-Ajuste $sp; $script:F.TravaServico = 'SysMain'
    Confirm-Que 'serviço que não volta mantém o backup' ((Get-Erro { Disable-Ajuste $sp }) -match 'SysMain' -and (Read-Backup).Contains('mj-segundoplano'))
    $script:F.TravaServico = ''; Disable-Ajuste $sp; Confirm-Que 'segunda tentativa conclui' ((Get-FotoF) -eq $antes)

    # ----- P-Cores -----
    $script:F.Topo = New-TopologiaF $arl; $script:ModojogoSessao.Remove('MascaraP'); $script:F.Afin[50] = [uint64]0xFFFFFF
    $np = Find-Ajuste 'mj-nucleosp'; Enable-Ajuste $np; Confirm-Que 'afinidade vai para os P' ($script:F.Afin[50] -eq 0xC03C03)
    Disable-Ajuste $np; Confirm-Que 'afinidade volta' ($script:F.Afin[50] -eq 0xFFFFFF)
    Enable-Ajuste $np; $script:F.Afin.Remove(50); Confirm-Que 'jogo já fechado: desfazer não falha' ((Get-Erro { Disable-Ajuste $np }) -eq ''); $script:F.Afin[50] = [uint64]0xFFFFFF
    $script:F.Procs += New-ProcF 60 'faceitservice' 'Normal' 0
    Confirm-Que 'com anti-cheat aberto não toca no jogo' ((Get-Erro { Enable-Ajuste $np }) -match 'Anti-cheat' -and $script:F.Afin[50] -eq 0xFFFFFF -and -not (Read-Backup).Contains('mj-nucleosp'))
    $script:F.Procs = @($script:F.Procs | Where-Object { $_.Nome -ne 'faceitservice' })
    $script:F.Topo = New-TopologiaF $ryzen; $script:ModojogoSessao.Remove('MascaraP')

    # ----- Ciclo com o jogo -----
    $semJogo = @($script:F.Procs | Where-Object { $_.Nome -ne 'cs2' }); $comJogo = $script:F.Procs
    $r = Invoke-ModojogoPasso; Confirm-Que 'desativado: não faz nada com jogo aberto' (-not $r.Jogo -and -not $r.Ligados.Count)
    Set-ModojogoAtivo $true; $r = Invoke-ModojogoPasso
    Confirm-Que "jogo aberto: liga os escolhidos ($(@($r.Falhas.Values) -join '; '))" ($r.Jogo -eq 'Counter-Strike 2' -and $r.Ligados.Count -eq 5 -and -not $r.Falhas.Count)
    Confirm-Que 'Wi-Fi e timer começam fora' ($r.Ligados -notcontains 'mj-wifi' -and $r.Ligados -notcontains 'mj-timer')
    Confirm-Que 'passo sem novidade não repete trabalho' (-not (Invoke-ModojogoPasso).Mudou)
    Set-ModojogoEscolha 'mj-timer' $true; Confirm-Que 'escolher com jogo aberto vale na hora' ((Invoke-ModojogoPasso).Ligados -contains 'mj-timer')
    Set-ModojogoEscolha 'mj-timer' $false; Confirm-Que 'tirar também' ((Invoke-ModojogoPasso).Ligados -notcontains 'mj-timer' -and -not $script:F.Timer)
    $script:F.Procs = $semJogo; Confirm-Que 'jogo reabrindo: espera um passo' ((Invoke-ModojogoPasso).Ligados.Count -eq 5)
    $r = Invoke-ModojogoPasso; $script:F.Procs = $comJogo
    Confirm-Que 'jogo fechado: tudo volta' (-not $r.Ligados.Count -and (Get-FotoF) -eq $antes -and -not (Get-ModojogoPendentes).Count)
    $c = Read-ModojogoConfig; $c.JogosExtras = @('meujogo'); Save-ModojogoConfig $c; $script:F.Procs = @((New-ProcF 70 'meujogo' 'Normal' 1))
    Confirm-Que 'jogo adicionado à mão é detectado e protegido' ((Get-ModojogoJogoAberto).Exe -eq 'meujogo' -and -not @(Get-ModojogoParaBaixar).Count)
    $script:F.Procs = $comJogo

    # ----- RAM -----
    Confirm-Que 'limpeza recusada com CS2 aberto' ((Get-Erro { Clear-ModojogoRam @('StandbyList') }) -match 'pausada' -and -not $script:F.Mem.Count)
    $c = Read-ModojogoConfig; $c.RamAgendada = $true; Save-ModojogoConfig $c
    Invoke-ModojogoRamAgendada | Out-Null; Confirm-Que 'agendada pausa durante o jogo' (-not $script:F.Mem.Count)
    $script:F.Procs = $semJogo; Invoke-ModojogoRamAgendada | Out-Null; Confirm-Que 'agendada roda sem jogo' (($script:F.Mem -join ',') -eq '2,5')
    Invoke-ModojogoRamAgendada | Out-Null; Confirm-Que 'respeita o intervalo' ($script:F.Mem.Count -eq 2)
    $script:F.Agora = $script:F.Agora.AddMinutes(31); $script:F.Uso = 40; Invoke-ModojogoRamAgendada | Out-Null; Confirm-Que 'não roda com pouca memória em uso' ($script:F.Mem.Count -eq 2)
    $script:F.Mem = @(); & (@($script:Acoes | Where-Object { $_.Id -eq 'ram-completa' })[0].Executar) | Out-Null; Confirm-Que 'completa usa os cinco comandos' (($script:F.Mem -join ',') -eq '2,0,3,5,4')

    # ----- Ajustes por jogo -----
    $exe = 'C:\Jogos [novo]\game\bin\win64\cs2.exe'; Add-Modulo 'modojogo' @{ Ajustes = @(Get-ModojogoAjustesDoExe $exe 'Counter-Strike 2'); Acoes = @() }
    Confirm-Que "motor aceita os ajustes do jogo: $($script:ErrosModulo -join '; ')" (-not $script:ErrosModulo.Count)
    $tc = Find-Ajuste "jogo-telacheia:$exe"; $dpi = Find-Ajuste "jogo-dpi:$exe"; $gpu = Find-Ajuste "jogo-gpu:$exe"
    $f0 = Get-Foto
    Enable-Ajuste $tc; Enable-Ajuste $dpi; Enable-Ajuste $gpu
    Confirm-Que 'as duas opções convivem no mesmo valor' ((Read-Reg $script:ModojogoCamadas $exe) -eq '~ DISABLEDXMAXIMIZEDWINDOWEDMODE HIGHDPIAWARE')
    Disable-Ajuste $tc; Confirm-Que 'desfazer uma mantém a outra' ((Read-Reg $script:ModojogoCamadas $exe) -eq '~ HIGHDPIAWARE')
    Disable-Ajuste $dpi; Disable-Ajuste $gpu; Confirm-Que 'valor que não existia some' ((Get-Foto) -eq $f0)
    Write-Reg $script:ModojogoCamadas $exe 'String' '~ RUNASADMIN GDIDPISCALING DPIUNAWARE WIN8RTM'; Write-Reg $script:ModojogoPrefGpu $exe 'String' 'SwapEffectUpgradeEnable=1;GpuPreference=1;X=2;'; $f0 = Get-Foto
    Enable-Ajuste $dpi; Enable-Ajuste $gpu; Enable-Ajuste $tc
    Confirm-Que 'preserva o que o usuário já tinha' ((Read-Reg $script:ModojogoCamadas $exe) -match 'RUNASADMIN HIGHDPIAWARE WIN8RTM' -and (Read-Reg $script:ModojogoPrefGpu $exe) -eq 'SwapEffectUpgradeEnable=1;GpuPreference=2;X=2;')
    Disable-Ajuste $dpi; Disable-Ajuste $tc; Disable-Ajuste $gpu; Confirm-Que 'volta ao texto exato, fora de ordem' ((Get-Foto) -eq $f0)

    # ----- Achar jogos -----
    $env:ProgramData = $tmp; $st = Join-Path $tmp 'Steam'; $bin = [IO.Path]::Combine($st, 'steamapps', 'common', 'Counter-Strike Global Offensive', 'game'); New-Item -ItemType Directory $bin -Force | Out-Null
    [IO.File]::WriteAllText([IO.Path]::Combine($st, 'steamapps', 'appmanifest_730.acf'), "`"AppState`"`n{`n`t`"installdir`"`t`t`"Counter-Strike Global Offensive`"`n}")
    foreach ($n in 'cs2.exe', 'outro.exe') { [IO.File]::WriteAllText((Join-Path $bin $n), '') }
    function Get-ModojogoPastasSteam { return $st }
    $i = @(Get-ModojogoInstalados | Where-Object { $_.Nome -eq 'Counter-Strike 2' }); Confirm-Que 'acha o cs2.exe pela Steam' ($i.Count -eq 1 -and $i[0].Caminho -like '*cs2.exe')
    $script:F.Procs = $semJogo; Enable-Ajuste $gpu; $script:Catalogo = @($script:Catalogo | Where-Object { $_.Id -notlike 'jogo-*' }); Register-ModojogoJogos | Out-Null
    Confirm-Que 'jogo desinstalado com backup continua desfazível' ((Find-Ajuste "jogo-gpu:$exe") -and (Get-Erro { Disable-Ajuste (Find-Ajuste "jogo-gpu:$exe") }) -eq '' -and (Get-Foto) -eq $f0)
    Confirm-Que 'backup vazio no fim' ((Read-Backup).Count -eq 0)
}
finally { Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue }
"$($script:ok) passaram, $($script:falhas.Count) falharam"
if ($script:falhas.Count) { exit 1 }
