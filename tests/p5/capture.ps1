# Takes the Arch Tonal submission images on the desktop (run as administrator over ssh, with the user's consent):
# your own wallpaper changer and clock are paused, the wallpaper is set to -Wallpaper, every monitor shows an empty
# komorebi workspace, and YASB runs with only the theme. Afterwards everything is put back.
#   -Wallpaper  a redistributable photo
#   -OwnPattern / -OwnTask  your own resident scripts to pause ('|' separated) and the task that restarts them
param([Parameter(Mandatory)][string]$Wallpaper, [string]$OwnPattern = '', [string]$OwnTask = '', [string]$Out = (Join-Path ([IO.Path]::GetTempPath()) 'alw-evidence'))
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
. (Join-Path $PSScriptRoot '..\lib\Invoke-InUserSession.ps1')
Add-Type -Path (Join-Path $root 'common\wallpaper.cs')
$lib = Join-Path $PSScriptRoot '..\lib'
New-Item -ItemType Directory -Force $Out | Out-Null
$yasbExe = (Get-Command yasb.exe -ErrorAction SilentlyContinue).Source
if (-not $yasbExe) { $yasbExe = Join-Path $env:ProgramFiles 'YASB\yasb.exe' }
$cfg = Join-Path ([IO.Path]::GetTempPath()) 'alw-arch-tonal'
function Start-Yasb([string]$configDir) {
  $s = Join-Path ([IO.Path]::GetTempPath()) 'alw-start-yasb.ps1'
  $lines = @(); if ($configDir) { $lines += "`$env:YASB_CONFIG_HOME = '$configDir'" }; $lines += "Start-Process '$yasbExe'"
  Set-Content $s -Encoding ASCII -Value $lines
  [void](Invoke-InUserSession -Script $s -Limited); Remove-Item $s -Force
}
$walls = @([ArchLike.Wallpaper]::GetMonitors() | ForEach-Object { [pscustomobject]@{ Id = $_.DevicePath; Wall = $_.Wallpaper } })
$state = & komorebic state | ConvertFrom-Json
$focusedMonitor = $state.monitors.focused
$focusedWs = @($state.monitors.elements | ForEach-Object { $_.workspaces.focused })
try {
  if ($OwnPattern) {
    foreach ($pat in $OwnPattern -split '\|') {
      Get-CimInstance Win32_Process -Filter "Name = 'powershell.exe'" | Where-Object { $_.CommandLine -like $pat -and $_.CommandLine -notlike '*OwnPattern*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
    }
  }
  $copy = Join-Path ([IO.Path]::GetTempPath()) ('alw-preview' + [IO.Path]::GetExtension($Wallpaper))
  Copy-Item $Wallpaper $copy -Force
  [ArchLike.Wallpaper]::SetAll($copy)
  # an empty workspace on every monitor
  for ($m = 0; $m -lt @($state.monitors.elements).Count; $m++) {
    $wss = @($state.monitors.elements[$m].workspaces.elements)
    $empty = -1
    for ($w = $wss.Count - 1; $w -ge 0; $w--) { if (@($wss[$w].containers.elements).Count -eq 0 -and -not $wss[$w].monocle_container -and @($wss[$w].floating_windows.elements).Count -eq 0) { $empty = $w; break } }
    if ($empty -ge 0) { & komorebic focus-monitor-workspace $m $empty | Out-Null }
  }
  Get-Process yasb -ErrorAction SilentlyContinue | Stop-Process -Force; Start-Sleep -Seconds 2
  Remove-Item $cfg -Recurse -Force -ErrorAction SilentlyContinue; New-Item -ItemType Directory $cfg | Out-Null
  Copy-Item (Join-Path $root 'yasb-themes\arch-tonal\config.yaml'), (Join-Path $root 'yasb-themes\arch-tonal\styles.css') $cfg
  # gallery images in English: the calendar follows the Windows language unless the clock has a locale
  $yaml = Join-Path $cfg 'config.yaml'
  [IO.File]::WriteAllText($yaml, ([IO.File]::ReadAllText($yaml) -replace '(\n\s+locale: )""', '$1"en-US"'))
  Start-Yasb $cfg
  Start-Sleep -Seconds 12
  # nothing in front, so the active-window widget is hidden (otherwise a hidden helper window can show up there)
  $r = Invoke-InUserSession -Script (Join-Path $lib 'click-desktop.ps1') -Limited; $r.Output | Set-Content (Join-Path $Out 'bar-left.txt'); $r.Output
  $r = Invoke-InUserSession -Script (Join-Path $lib 'capture-screen.ps1') -Arguments (Join-Path $Out 'preview-desktop.png') -Limited; $r.Output
  [void](Invoke-InUserSession -Script (Join-Path $lib 'click-desktop.ps1') -Limited)
  $r = Invoke-InUserSession -Script (Join-Path $lib 'yasb-screenshot.ps1') -Limited; "yasb screenshot: $($r.Output.Trim())"
  if ($r.Output -match 'saved (.+\.png)') { Copy-Item $Matches[1].Trim() (Join-Path $Out 'theme-screenshot.png') -Force; Remove-Item $Matches[1].Trim() -Force }
  $r = Invoke-InUserSession -Script (Join-Path $lib 'click-clock.ps1') -Limited; "calendar: $($r.Output.Trim())"
  Start-Sleep -Seconds 2
  $r = Invoke-InUserSession -Script (Join-Path $lib 'capture-screen.ps1') -Arguments (Join-Path $Out 'preview-calendar.png') -Limited; $r.Output
  [void](Invoke-InUserSession -Script (Join-Path $lib 'click-clock.ps1') -Limited)   # close it
  # the setup for people without komorebi: running apps in place of the workspace widgets
  Get-Process yasb -ErrorAction SilentlyContinue | Stop-Process -Force; Start-Sleep -Seconds 2
  [IO.File]::WriteAllText($yaml, ([IO.File]::ReadAllText($yaml) -replace '(\n\s+)- "komorebi_workspaces"', '$1- "taskbar"' -replace '\n\s+- "komorebi_active_layout"', ''))
  Start-Yasb $cfg
  Start-Sleep -Seconds 10
  [void](Invoke-InUserSession -Script (Join-Path $lib 'click-desktop.ps1') -Limited)
  $r = Invoke-InUserSession -Script (Join-Path $lib 'capture-screen.ps1') -Arguments (Join-Path $Out 'preview-taskbar.png') -Limited; $r.Output
} finally {
  Get-Process yasb -ErrorAction SilentlyContinue | Stop-Process -Force; Start-Sleep -Seconds 2
  Start-Yasb ''
  for ($m = 0; $m -lt $focusedWs.Count; $m++) { & komorebic focus-monitor-workspace $m $focusedWs[$m] | Out-Null }
  & komorebic focus-monitor $focusedMonitor | Out-Null
  foreach ($w in $walls) { if ($w.Wall -and (Test-Path -LiteralPath $w.Wall)) { [ArchLike.Wallpaper]::SetFor($w.Id, $w.Wall) } }
  if ($OwnTask) { Start-ScheduledTask -TaskName $OwnTask }
  Remove-Item $cfg -Recurse -Force -ErrorAction SilentlyContinue
  Write-Host 'restored: YASB, komorebi workspaces, wallpaper, own task'
}
