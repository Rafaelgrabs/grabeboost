# Registro em memória para rodar os testes do motor fora do Windows. Carregar DEPOIS de Motor.ps1.
$script:RegF = @{}; $script:ChavesF = @{}
function Initialize-MotorFalso([string]$dados) {
    $script:Motor = @{ Sid = 'S-1-5-21-0'; Perfil = $dados; Local = $dados; Dados = $dados; Backup = Join-Path $dados 'backup.json'; Medicoes = Join-Path $dados 'medicoes.json'
        HKCU = 'HKCU:'; HKLM = 'HKLM:'; Teste = $true; Falso = @{}; VideoCs2 = $null; Pc = $null; Admin = $true }
}
function Get-NoF([string]$p) { return (Resolve-Chave $p).TrimEnd('\').ToLowerInvariant() }
function Read-RegBruto([string]$p, [string]$n) { return $script:RegF["$(Get-NoF $p)|$($n.ToLowerInvariant())"] }
function Write-RegBruto([string]$p, [string]$n, [string]$tipo, $v) {
    $c = Get-NoF $p; $script:RegF["$c|$($n.ToLowerInvariant())"] = @{ Valor = $v; Tipo = $tipo; Nome = $n }
    while ($c.IndexOf('\') -gt 0) { $script:ChavesF[$c] = 1; $c = $c.Substring(0, $c.LastIndexOf('\')) }
}
function Remove-RegBruto([string]$p, [string]$n) { $script:RegF.Remove("$(Get-NoF $p)|$($n.ToLowerInvariant())") }
function Test-ChaveBruto([string]$p) { return $script:ChavesF.ContainsKey((Get-NoF $p)) }
function Get-NomesBruto([string]$p) { $c = "$(Get-NoF $p)|"; return @($script:RegF.Keys | Where-Object { $_.StartsWith($c) } | ForEach-Object { $script:RegF[$_].Nome }) }
function Remove-ChaveBruto([string]$p) {
    $c = Get-NoF $p
    if (-not @($script:RegF.Keys | Where-Object { $_.StartsWith("$c|") }).Count -and -not @($script:ChavesF.Keys | Where-Object { $_.StartsWith("$c\") }).Count) { $script:ChavesF.Remove($c) }
}
function Get-Foto { return (@($script:RegF.Keys | ForEach-Object { $r = $script:RegF[$_]; "$_|$($r.Tipo)|$(@($r.Valor) -join ',')" }) | Sort-Object) -join "`n" }
