# Turns off "Show shadows under windows". komorebi draws its border behind the window, where the Windows shadow dulls it.
# No administrator rights needed. Run it while signed in to the desktop.
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\..\common\backup.ps1')
. (Join-Path $PSScriptRoot 'shadow.ps1')
$component = 'tweaks-window-shadow'
# Installing again: undo the earlier install first, so the backup records your original state.
if (Get-AlwLatestManifest -Component $component) { & (Join-Path $PSScriptRoot 'uninstall.ps1') }
$state = Join-Path (Get-AlwDataRoot) 'tweaks\window-shadow.json'
Invoke-AlwInstall -Component $component -Action {
  param($tx)
  Backup-AlwRegistry $tx -Key 'HKCU:\Control Panel\Desktop' -Name 'UserPreferencesMask'
  Backup-AlwFile $tx -Path $state
  $before = Get-AlwWindowShadow
  New-Item -ItemType Directory -Force (Split-Path $state) | Out-Null
  ConvertTo-Json @{ shadowBefore = $before } | Set-Content -Path $state -Encoding UTF8
  Set-AlwWindowShadow $false
}
Write-Host "[$component] window shadows: off"
