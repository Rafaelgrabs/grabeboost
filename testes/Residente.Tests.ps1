# Testes de abrir com o Windows. Tarefa, permissões e Arquivos de Programas são de mentira: nada do sistema muda.
$ErrorActionPreference = 'Stop'
$nuc = Join-Path $PSScriptRoot '../nucleo'
. "$nuc/Motor.ps1"; . "$PSScriptRoot/RegistroFalso.ps1"; . "$nuc/Residente.ps1"
$script:ok = 0; $script:falhas = 0
function Confirm-Que([string]$nome, $c) { if ($c) { $script:ok++ } else { $script:falhas++; Write-Host "FALHOU  $nome" } }
function Get-Erro([scriptblock]$b) { try { [void](& $b); return '' } catch { return $_.Exception.Message } }
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mr_' + [guid]::NewGuid().ToString('N')); [void][IO.Directory]::CreateDirectory("$tmp/pf"); Initialize-MotorFalso "$tmp/dados"
$script:T = $null; $script:Intruso = @(); $script:Protegeu = 0
function Get-ResDestino { return Join-Path $tmp 'pf/GrabeBoost' }
function Get-ResSistema { return Join-Path $tmp 'Windows/System32' }
function Get-ResUsuario { return 'S-1-5-21-0' }
function Get-ResTarefa { return $script:T }
function Set-ResTarefa([string]$programa, [string]$argumentos, [string]$sid) { $script:T = [pscustomobject]@{ State = 'Ready'; P = $programa; A = $argumentos; S = $sid } }
function Remove-ResTarefa { $script:T = $null }
function Set-ResDono { }
function Get-ResIntrusos([string]$caminho) { if ($script:Intruso.Count -and $caminho -like $script:Intruso[0]) { 'S-1-5-32-545' } }
function Protect-ResDados { $script:Protegeu++ }
try {
    Confirm-Que 'começa desligado' (-not (Get-ResEstado).Ligado)
    $script:Intruso = @('*Motor.ps1'); Confirm-Que 'cópia que usuário comum altera: recusa e não cria tarefa' ((Get-Erro { Enable-ResInicio }) -match 'sem administrador' -and -not $script:T -and -not (Test-Path (Get-ResDestino)) -and -not @(Get-ChildItem "$tmp/pf").Count)
    $script:Intruso = @(); [void](Enable-ResInicio); $d = Get-ResDestino; $e = Get-ResEstado
    Confirm-Que 'liga, com os dados protegidos' ($e.Ligado -and -not $e.Desatualizado -and $script:Protegeu -ge 1)
    Confirm-Que 'a tarefa aponta para a cópia, nunca para a pasta de origem' ($script:T.A.Contains($d) -and -not $script:T.A.Contains($script:ResPasta) -and $script:T.S -eq $script:Motor.Sid)
    Confirm-Que 'a cópia não leva testes' (-not @(Get-ChildItem $d -Recurse -Filter '*.Tests.ps1').Count -and -not (Test-Path "$d/testes"))
    $cmd = [IO.File]::ReadAllText((Join-Path $d 'Abrir escondido.cmd')); Confirm-Que 'o iniciador limpa o que carrega código de fora' ($cmd -match 'COR_' -and $cmd -match 'PSMODULE' -and $cmd -match '-Escondido' -and $cmd -notmatch 'PowerShell\\v1\.0\\powershell\.exe" -File')
    [IO.File]::AppendAllText((Join-Path $d 'nucleo/Paginas.ps1'), "`n#"); Confirm-Que 'cópia diferente é avisada' (Get-ResEstado).Desatualizado
    [void](Enable-ResInicio); Confirm-Que 'atualizar deixa igual, sem sobra' (-not (Get-ResEstado).Desatualizado -and @(Get-ChildItem "$tmp/pf").Count -eq 1)
    $script:Motor.Sid = 'S-1-5-21-9'; Confirm-Que 'conta comum elevada por outra: recusa' ((Get-Erro { Enable-ResInicio }) -match 'não é administradora'); $script:Motor.Sid = 'S-1-5-21-0'
    $guarda = $script:ResPasta; $script:ResPasta = $d; [void](Disable-ResInicio); Confirm-Que 'desligar pela própria cópia não apaga o app aberto' (-not $script:T -and (Test-Path $d)); $script:ResPasta = $guarda
    [void](Enable-ResInicio); [void](Disable-ResInicio); Confirm-Que 'desligar tira a tarefa e a cópia' (-not $script:T -and -not (Test-Path $d))
    # Padrão da primeira abertura e atualização da cópia
    $v = "$d/nucleo/versao.txt"
    Confirm-Que 'o app tem número de versão' ((Get-ResVersao $script:ResPasta) -gt [version]'2026.1')
    Confirm-Que 'quem já decidiu fica desligado' ((Start-ResPadrao $true).Fez -eq 'nada' -and -not $script:T)
    $script:Motor.Sid = 'S-1-5-21-9'; Confirm-Que 'conta comum: não liga e avisa' ((Start-ResPadrao $false).Fez -eq 'outra' -and -not $script:T); $script:Motor.Sid = 'S-1-5-21-0'
    Confirm-Que 'primeira abertura liga' ((Start-ResPadrao $false).Fez -eq 'ligou' -and (Get-ResEstado).Ligado)
    $r = Start-ResPadrao $false; Confirm-Que 'já ligado: só avisa, sem copiar de novo' ($r.Fez -eq 'ja' -and -not $r.Atualizou)
    [IO.File]::Delete($v); $r = Start-ResPadrao $true; Confirm-Que 'cópia da versão publicada antes, sem número: atualiza sozinha' ($r.Atualizou -and $r.Fez -eq 'nada' -and -not (Get-ResEstado).Desatualizado)
    [IO.File]::WriteAllText($v, '2099.1.1.1'); $r = Start-ResPadrao $true; Confirm-Que 'pasta antiga não troca uma cópia mais nova' (-not $r.Atualizou -and [IO.File]::ReadAllText($v) -eq '2099.1.1.1' -and (Get-ResEstado).Nova)
    Remove-Item $d -Recurse -Force; Confirm-Que 'cópia apagada por fora volta' ((Start-ResPadrao $true).Atualizou -and (Test-Path $v))
    $script:T.State = 'Disabled'; Confirm-Que 'tarefa desativada no Agendador não é religada' ((Start-ResPadrao $false).Fez -eq 'nada' -and $script:T.State -eq 'Disabled')
}
finally { Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue }
"$($script:ok) passaram, $($script:falhas) falharam"
if ($script:falhas) { exit 1 }
