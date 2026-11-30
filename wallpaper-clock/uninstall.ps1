# Stops and removes wallpaper-clock, including the fonts it installed (fonts you had before are kept).
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\common\backup.ps1')
. (Join-Path $PSScriptRoot '..\common\service.ps1')
Stop-AlwAgent -Name 'wallpaper-clock' -Script 'clock.ps1'
Invoke-AlwUninstall -Component 'wallpaper-clock' | Out-Null
