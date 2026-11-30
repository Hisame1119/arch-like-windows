# Tests for wallpaper-clock on a Windows PC with a signed-in desktop (run as administrator over ssh).
# 1. the clock alone (colors from Windows), fonts from -FontDir, on every monitor
# 2. together with wallpaper-sync: follows colors.json and moves with the wallpaper
# 3. uninstall gives back the fonts and removes everything
#   -OwnPattern / -OwnTask: your own clock and wallpaper changer to pause (command line wildcard, '|' separated) and restart.
param([string]$OwnPattern = '', [string]$OwnTask = '', [string]$Evidence = (Join-Path ([IO.Path]::GetTempPath()) 'alw-evidence'))
$ErrorActionPreference = 'Stop'
$root = Join-Path $PSScriptRoot '..\..'
. (Join-Path $root 'common\backup.ps1')
. (Join-Path $root 'common\service.ps1')
. (Join-Path $PSScriptRoot '..\lib\Invoke-InUserSession.ps1')
$lib = Join-Path $PSScriptRoot '..\lib'
$failed = 0
function Assert($cond, $msg) { if ($cond) { Write-Host "  ok   $msg" } else { Write-Host "  FAIL $msg" -ForegroundColor Red; $script:failed++ } }
function Wait-Until([scriptblock]$cond, [int]$sec) { $end = (Get-Date).AddSeconds($sec); while ((Get-Date) -lt $end) { if (& $cond) { return $true }; Start-Sleep -Milliseconds 500 }; return [bool](& $cond) }
$log = Join-Path (Get-AlwDataRoot) 'logs\wallpaper-clock.log'
function Get-LogLines([string]$pattern) { if (Test-Path $log) { @(Get-Content $log | Where-Object { $_ -match $pattern }) } else { @() } }
function Get-ClockWindows { @((Invoke-InUserSession -Script (Join-Path $lib 'list-windows.ps1') -Arguments 'arch-like-windows-clock' -Limited).Output -split "`r?`n" | Where-Object { $_ -match '^arch-like-windows-clock ' }) }
New-Item -ItemType Directory -Force $Evidence | Out-Null
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('alw-clock-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory $tmp | Out-Null
$fontDir = Join-Path $tmp 'fonts'; New-Item -ItemType Directory $fontDir | Out-Null
$userFonts = Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\Fonts'
$fontsBefore = @{}
foreach ($f in 'AdwaitaSans-Regular-static.ttf', 'AdwaitaSans-Bold-static.ttf') {
  $src = Join-Path $userFonts $f
  if (Test-Path $src) { Copy-Item $src $fontDir; $fontsBefore[$f] = (Get-FileHash $src).Hash } else { $fontsBefore[$f] = '' }
}
$fontRegBefore = (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Fonts' | Out-String)
try {
  if ($OwnPattern) {
    foreach ($pat in $OwnPattern -split '\|') {
      Get-CimInstance Win32_Process -Filter "Name = 'powershell.exe'" | Where-Object { $_.CommandLine -like $pat -and $_.CommandLine -notlike '*OwnPattern*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
    }
    Write-Host "paused own processes ($OwnPattern)"
  }
  if (-not (Test-Path (Join-Path $fontDir 'AdwaitaSans-Bold-static.ttf'))) { Write-Host '  (no Adwaita Sans on this PC: font steps are skipped)' }

  Write-Host '1. clock alone'
  $args1 = if (Test-Path (Join-Path $fontDir 'AdwaitaSans-Bold-static.ttf')) { @('-FontDir', $fontDir) } else { @('-NoFont') }
  $r = Invoke-InUserSession -Script (Join-Path $root 'wallpaper-clock\install.ps1') -Arguments $args1 -Limited
  Assert ($r.ExitCode -eq 0) "install exits 0 without administrator rights: $($r.Output.Trim())"
  $t = Get-ScheduledTask -TaskName 'arch-like-windows-wallpaper-clock'
  Assert ($t.Triggers[0].CimClass.CimClassName -eq 'MSFT_TaskLogonTrigger') 'log-on task registered and started'
  Assert (Wait-Until { @(Get-LogLines 'started: font').Count -ge 1 } 30) "clock started: $((Get-LogLines 'started: font') -join '')"
  Assert (@(Get-LogLines 'started: font Adwaita Sans').Count -ge 1 -or $args1[0] -eq '-NoFont') 'uses Adwaita Sans'
  Assert (Wait-Until { @(Get-LogLines 'monitor .* -> x=').Count -ge 1 } 20) "position chosen: $((Get-LogLines 'monitor .* -> x=') -join ' / ')"
  Assert (@(Get-LogLines 'colors accent').Count -ge 1) 'colors from the Windows accent without wallpaper-sync'
  Start-Sleep -Seconds 2
  $wins = Get-ClockWindows
  Add-Type -Path (Join-Path $root 'common\wallpaper.cs')   # the ssh session itself sees only one screen
  $monitors = @([ArchLike.Wallpaper]::GetMonitors()).Count
  Assert ($wins.Count -eq $monitors) "one clock window per monitor ($($wins.Count) of $monitors): $($wins -join ' / ')"
  [void](Invoke-InUserSession -Script (Join-Path $lib 'capture-screen.ps1') -Arguments (Join-Path $Evidence 'clock-alone.png') -Limited)

  Write-Host '2. with wallpaper-sync'
  $r = Invoke-InUserSession -Script (Join-Path $root 'wallpaper-sync\install.ps1') -Arguments @('-IntervalSeconds', '15') -Limited
  Assert ($r.ExitCode -eq 0) 'wallpaper-sync installed'
  Assert (Wait-Until { @(Get-LogLines 'reload \(colors\).*colors\.json').Count -ge 2 } 60) "clock reloads on the colors event: $((Get-LogLines 'reload \(colors\)') | Select-Object -Last 1)"
  $c = Get-Content (Join-Path (Get-AlwDataRoot) 'colors.json') -Raw | ConvertFrom-Json
  Assert (@(Get-LogLines "primary=$($c.colors.primary)").Count -ge 1) "clock uses primary from colors.json ($($c.colors.primary))"
  $moves = @(Get-LogLines 'monitor .* -> x=')
  Assert ($moves.Count -ge 3) "new position for the new wallpaper ($($moves.Count) placements)"
  Assert (Wait-Until { @(Get-LogLines '\(cache\)').Count -ge 1 -or @(Get-LogLines '\(computed').Count -ge 2 } 40) 'placements are computed once and cached'
  [void](Invoke-InUserSession -Script (Join-Path $lib 'capture-screen.ps1') -Arguments (Join-Path $Evidence 'clock-with-sync.png') -Limited)
  Copy-Item $log (Join-Path $Evidence 'wallpaper-clock.log') -Force
} finally {
  Write-Host '3. uninstall'
  $r1 = Invoke-InUserSession -Script (Join-Path $root 'wallpaper-sync\uninstall.ps1') -Limited
  $r2 = Invoke-InUserSession -Script (Join-Path $root 'wallpaper-clock\uninstall.ps1') -Limited
  Assert ($r1.ExitCode -eq 0 -and $r2.ExitCode -eq 0) 'both uninstall'
  Assert (-not (Get-CimInstance Win32_Process -Filter "Name = 'powershell.exe'" | Where-Object { $_.CommandLine -like '*arch-like-windows\wallpaper-clock\clock.ps1*' })) 'clock stopped'
  Assert (@(Get-ClockWindows).Count -eq 0) 'no clock windows left'
  Assert (-not (Get-ScheduledTask -TaskName 'arch-like-windows-wallpaper-clock' -ErrorAction SilentlyContinue) -and -not (Test-Path (Join-Path (Get-AlwDataRoot) 'wallpaper-clock'))) 'task and files removed'
  $same = $true; foreach ($f in $fontsBefore.Keys) { $now = if (Test-Path (Join-Path $userFonts $f)) { (Get-FileHash (Join-Path $userFonts $f)).Hash } else { '' }; if ($now -ne $fontsBefore[$f]) { $same = $false } }
  Assert ($same -and ((Get-ItemProperty 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Fonts' | Out-String) -eq $fontRegBefore)) 'fonts and their registration as before'
  if ($OwnTask) { Start-ScheduledTask -TaskName $OwnTask; Write-Host "restarted own task $OwnTask" }
  Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
if ($failed) { Write-Host "$failed test(s) failed" -ForegroundColor Red; exit 1 }
Write-Host 'all tests passed'; exit 0
