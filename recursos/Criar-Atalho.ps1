# Cria o atalho do Grabe Boost na área de trabalho de quem abriu o app, mesmo que outro administrador tenha elevado.
param([string]$Pasta = (Split-Path $PSScriptRoot), [string]$Sid)
$ErrorActionPreference = 'Stop'
$mesa = [Environment]::GetFolderPath('Desktop')
if ($Sid -and $Sid -ne [Security.Principal.WindowsIdentity]::GetCurrent().User.Value) {
    $d = [Microsoft.Win32.Registry]::GetValue("HKEY_USERS\$Sid\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders", 'Desktop', $null)   # já vem expandido, mas com o perfil do administrador
    $perfil = (Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList\$Sid" -ErrorAction SilentlyContinue).ProfileImagePath
    if ($d -and $perfil) { $mesa = $d.Replace($env:USERPROFILE, $perfil) } elseif ($perfil) { $mesa = Join-Path $perfil 'Desktop' }
}
if (-not (Test-Path -LiteralPath $mesa)) { throw "Não achei a área de trabalho: $mesa" }
$arquivo = Join-Path $mesa 'GrabeBoost.lnk'
$l = (New-Object -ComObject WScript.Shell).CreateShortcut($arquivo)
$l.TargetPath = "$env:windir\System32\WindowsPowerShell\v1.0\powershell.exe"
$l.Arguments = "-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File `"$Pasta\GrabeBoost.ps1`""
$l.WorkingDirectory = $Pasta; $l.WindowStyle = 7   # minimizado: a janela do PowerShell não pisca na frente
$l.IconLocation = "$Pasta\recursos\GrabeBoost.ico,0"; $l.Description = 'Otimizador de PC para CS2'
$l.Save()
if (-not (Test-Path -LiteralPath $arquivo)) { throw 'O Windows não gravou o atalho.' }
$arquivo
