# Lock and sign-in screen closer to the desktop: the sign-in screen shows the lock screen picture without the blur,
# and the lock screen has no Spotlight photos, tips or suggestions. Run as administrator, signed in as the user
# whose lock screen should change (the per-user part goes to that user's HKCU).
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\..\common\backup.ps1')
$component = 'tweaks-lockscreen'
Assert-AlwAdmin $component
# Installing again: undo the earlier install first, so the backup records your original state.
if (Get-AlwLatestManifest -Component $component) { & (Join-Path $PSScriptRoot 'uninstall.ps1') }
$sys = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System'
$cdm = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'
Invoke-AlwInstall -Component $component -Action {
  param($tx)
  Backup-AlwRegistry $tx -Key $sys -Name 'DisableLogonBackgroundImage'
  Backup-AlwRegistry $tx -Key $sys -Name 'DisableAcrylicBackgroundOnLogon'
  foreach ($n in 'RotatingLockScreenEnabled', 'RotatingLockScreenOverlayEnabled', 'SubscribedContent-338387Enabled') { Backup-AlwRegistry $tx -Key $cdm -Name $n }
  if (-not (Test-Path $sys)) { New-Item $sys -Force | Out-Null }
  Remove-ItemProperty $sys -Name DisableLogonBackgroundImage -ErrorAction SilentlyContinue   # absent = show the picture
  New-ItemProperty $sys -Name DisableAcrylicBackgroundOnLogon -Value 1 -PropertyType DWord -Force | Out-Null
  if (-not (Test-Path $cdm)) { New-Item $cdm -Force | Out-Null }
  New-ItemProperty $cdm -Name RotatingLockScreenEnabled -Value 0 -PropertyType DWord -Force | Out-Null         # no Spotlight
  New-ItemProperty $cdm -Name RotatingLockScreenOverlayEnabled -Value 0 -PropertyType DWord -Force | Out-Null  # no tips
  New-ItemProperty $cdm -Name 'SubscribedContent-338387Enabled' -Value 0 -PropertyType DWord -Force | Out-Null # no suggestions
}
Write-Host "[$component] Lock the screen (Win+L) to see it. Set the lock screen picture in Settings > Personalization > Lock screen, or install wallpaper-sync."
