# PowerShell 7 prompt with oh-my-posh (theme arch-like.omp.json, based on the oh-my-posh "atomic" theme).
# Copies the theme to %LOCALAPPDATA%\arch-like-windows\prompt\ and adds a marked block to your PowerShell 7 profile.
# Needs oh-my-posh (winget install --id JanDeDobbeleer.OhMyPosh) and a Nerd Font in your terminal. No administrator rights needed.
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\..\common\backup.ps1')
. (Join-Path $PSScriptRoot 'prompt.ps1')
$component = 'tweaks-prompt'
if (-not (Get-Command oh-my-posh -ErrorAction SilentlyContinue)) {
  Exit-AlwError "[$component] oh-my-posh is not installed:  winget install --id JanDeDobbeleer.OhMyPosh   (then open a new terminal and run this again)"
}
$p = Get-AlwPromptPaths
# Installing again: undo the earlier install first, so the backup records your original state.
if (Get-AlwLatestManifest -Component $component) { & (Join-Path $PSScriptRoot 'uninstall.ps1') }
Invoke-AlwInstall -Component $component -Action {
  param($tx)
  Backup-AlwFile $tx -Path $p.Theme
  Backup-AlwFile $tx -Path $p.State
  New-Item -ItemType Directory -Force (Split-Path $p.Theme) | Out-Null
  Copy-Item (Join-Path $PSScriptRoot 'arch-like.omp.json') $p.Theme -Force
  $existed = Test-Path $p.Profile
  $added = Add-AlwPromptBlock -ProfilePath $p.Profile
  ConvertTo-Json @{ profileExisted = $existed; added = $added } | Set-Content -Path $p.State -Encoding UTF8
}
Write-Host "[$component] added to $($p.Profile). Open a new PowerShell 7 window to see it."
