# Regression test: installing wallpaper-sync twice and uninstalling once gives back the original wallpaper
# (the second install must not record the first install's wallpaper as "original").
param([string]$Folder, [string]$OwnAgentPattern = '', [string]$OwnTask = '')
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
. (Join-Path $PSScriptRoot '..\lib\Invoke-InUserSession.ps1')
Add-Type -Path (Join-Path $root 'common\wallpaper.cs')
if (-not $Folder) { $Folder = Join-Path ([Environment]::GetFolderPath('MyPictures')) 'Wallpapers' }
$failed = 0
function Assert($cond, $msg) { if ($cond) { Write-Host "  ok   $msg" } else { Write-Host "  FAIL $msg" -ForegroundColor Red; $script:failed++ } }
function Get-Walls { (@([ArchLike.Wallpaper]::GetMonitors() | ForEach-Object Wallpaper)) -join '|' }
$original = Get-Walls
try {
  if ($OwnAgentPattern) { Get-CimInstance Win32_Process -Filter "Name = 'powershell.exe'" | Where-Object { $_.CommandLine -like $OwnAgentPattern -and $_.CommandLine -notlike '*OwnAgentPattern*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force } }
  $r = Invoke-InUserSession -Script "$root\wallpaper-sync\install.ps1" -Arguments @('-Folder', $Folder, '-IntervalSeconds', '10') -Limited
  Assert ($r.ExitCode -eq 0) 'first install'
  $end = (Get-Date).AddSeconds(40); while ((Get-Walls) -eq $original -and (Get-Date) -lt $end) { Start-Sleep -Seconds 1 }
  Assert ((Get-Walls) -ne $original) 'the wallpaper changed'
  $r = Invoke-InUserSession -Script "$root\wallpaper-sync\install.ps1" -Arguments @('-Folder', $Folder, '-IntervalSeconds', '10') -Limited
  Assert ($r.ExitCode -eq 0) "second install: $($r.Output.Trim() -replace '\s+', ' ')"
  Start-Sleep -Seconds 15
} finally {
  $r = Invoke-InUserSession -Script "$root\wallpaper-sync\uninstall.ps1" -Limited
  Assert ($r.ExitCode -eq 0) 'uninstall'
  Assert ((Get-Walls) -eq $original) 'back to the wallpaper from before the first install'
  if ($OwnTask) { Start-ScheduledTask -TaskName $OwnTask }
}
if ($failed) { Write-Host "$failed test(s) failed" -ForegroundColor Red; exit 1 }
Write-Host 'all tests passed'; exit 0
