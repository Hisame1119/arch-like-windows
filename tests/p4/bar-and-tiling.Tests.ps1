# Tests for yasb-bar and komorebi-whkd on a Windows PC with YASB, komorebi and whkd (run as administrator over ssh;
# install and uninstall run in the desktop session without administrator rights).
#   -OwnPattern / -OwnTask: your own color/guard script to pause (command line wildcard) and the task that restarts it.
param([string]$OwnPattern = '', [string]$OwnTask = '', [string]$Evidence = (Join-Path ([IO.Path]::GetTempPath()) 'alw-evidence'))
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
. (Join-Path $root 'common\backup.ps1')
. (Join-Path $PSScriptRoot '..\lib\Invoke-InUserSession.ps1')
$lib = Join-Path $PSScriptRoot '..\lib'
$failed = 0
function Assert($cond, $msg) { if ($cond) { Write-Host "  ok   $msg" } else { Write-Host "  FAIL $msg" -ForegroundColor Red; $script:failed++ } }
function Wait-Until([scriptblock]$cond, [int]$sec) { $end = (Get-Date).AddSeconds($sec); while ((Get-Date) -lt $end) { if (& $cond) { return $true }; Start-Sleep -Milliseconds 500 }; return [bool](& $cond) }
function Install-InSession([string]$comp, [string[]]$a = @()) { Invoke-InUserSession -Script (Join-Path $root "$comp\install.ps1") -Arguments $a -Limited }
function Uninstall-InSession([string]$comp) { Invoke-InUserSession -Script (Join-Path $root "$comp\uninstall.ps1") -Limited }
function Get-Hashes([string[]]$paths) { ($paths | ForEach-Object { if (Test-Path $_) { (Get-FileHash $_).Hash } else { 'absent' } }) -join ',' }
New-Item -ItemType Directory -Force $Evidence | Out-Null
$data = Get-AlwDataRoot
$yasbDir = if ($env:YASB_CONFIG_HOME) { $env:YASB_CONFIG_HOME } else { Join-Path $env:USERPROFILE '.config\yasb' }
$komorebiDir = [Environment]::GetEnvironmentVariable('KOMOREBI_CONFIG_HOME', 'User'); if (-not $komorebiDir) { $komorebiDir = $env:USERPROFILE }
$whkdDir = [Environment]::GetEnvironmentVariable('WHKD_CONFIG_HOME', 'User'); if (-not $whkdDir) { $whkdDir = Join-Path $env:USERPROFILE '.config' }
$watched = @('config.yaml', 'styles.css', 'accent.css' | ForEach-Object { Join-Path $yasbDir $_ }) + @((Join-Path $komorebiDir 'komorebi.json'), (Join-Path $whkdDir 'whkdrc'), (Join-Path $komorebiDir 'applications.json'))
$before = Get-Hashes $watched
$yasbLog = Join-Path $yasbDir 'yasb.log'
$fake = Join-Path ([IO.Path]::GetTempPath()) 'alwfakegame.exe'
$since = $null
try {
  if ($OwnPattern) {
    Get-CimInstance Win32_Process -Filter "Name = 'powershell.exe'" | Where-Object { $_.CommandLine -like $OwnPattern -and $_.CommandLine -notlike '*OwnPattern*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
    Write-Host "paused own process ($OwnPattern)"
  }

  Write-Host 'missing apps: clear messages'
  $empty = Join-Path ([IO.Path]::GetTempPath()) 'alw-empty-pf'; New-Item -ItemType Directory -Force $empty | Out-Null
  foreach ($comp in 'yasb-bar', 'komorebi-whkd') {
    $cmd = "`$env:ProgramFiles = '$empty'; `$env:PATH = '$env:WINDIR\System32;$env:WINDIR\System32\WindowsPowerShell\v1.0'; & '$(Join-Path $root "$comp\install.ps1")'"
    $out = & powershell -NoProfile -ExecutionPolicy Bypass -Command $cmd 2>&1 | Out-String
    Assert ($LASTEXITCODE -eq 1 -and $out -match 'is not installed\. Install it first:\s+winget install') "$comp stops with the winget hint"
  }
  Assert ((Get-Hashes $watched) -eq $before) 'nothing changed'

  Write-Host 'yasb-bar'
  $since = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
  function Get-YasbLogSince { if (Test-Path $yasbLog) { @(Get-Content $yasbLog -Encoding UTF8 | Where-Object { $_.Length -ge 19 -and $_.Substring(0, 19) -ge $since }) } else { @() } }
  $r = Install-InSession 'yasb-bar'
  Assert ($r.ExitCode -eq 0 -and $r.Output -match 'YASB reloaded') "install exits 0 and reloads YASB: $($r.Output.Trim() -replace '\s+', ' ')"
  $same = @(Get-ChildItem (Join-Path $root 'yasb-bar') -Recurse -Filter *.css | Where-Object { $_.Name -ne 'accent.css' } | Where-Object {
      $rel = $_.FullName.Substring((Join-Path $root 'yasb-bar').Length + 1); (Get-FileHash $_.FullName).Hash -ne (Get-FileHash (Join-Path $yasbDir $rel)).Hash })
  Assert ($same.Count -eq 0 -and (Get-FileHash (Join-Path $root 'yasb-bar\config.yaml')).Hash -eq (Get-FileHash (Join-Path $yasbDir 'config.yaml')).Hash) 'config and styles in place'
  Assert (Wait-Until { (Get-Content (Join-Path $yasbDir 'accent.css') -Raw) -match 'from the wallpaper \(accent\)' } 20) 'accent.css written from the Windows accent color (no wallpaper-sync yet)'
  Start-Sleep -Seconds 8
  Assert (@(Get-Process yasb -ErrorAction SilentlyContinue).Count -ge 1) 'YASB is running after the reload'
  $newLog = Get-YasbLogSince
  $errors = @($newLog | Where-Object { $_ -match '\[(ERROR|CRITICAL)\]' })
  Assert ($errors.Count -eq 0) "no errors in yasb.log since the reload ($($newLog.Count) new lines)$(if ($errors) { ': ' + ($errors -join ' | ') })"
  $newLog | Set-Content (Join-Path $Evidence 'yasb-after-install.log')
  [void](Invoke-InUserSession -Script (Join-Path $lib 'capture-screen.ps1') -Arguments (Join-Path $Evidence 'bar-accent.png') -Limited)

  Write-Host 'komorebi-whkd'
  $r = Install-InSession 'komorebi-whkd'
  Assert ($r.ExitCode -eq 0 -and $r.Output -match 'komorebi reloaded') "install exits 0 and reloads komorebi: $($r.Output.Trim() -replace '\s+', ' ')"
  $kj = Get-Content (Join-Path $komorebiDir 'komorebi.json') -Raw -Encoding UTF8
  Assert ($kj -notmatch '__APPLICATIONS_JSON__' -and ($kj | ConvertFrom-Json).border) 'komorebi.json in place'
  $klog = Join-Path $data 'logs\komorebi-whkd.log'
  Assert (Wait-Until { (Test-Path $klog) -and (Get-Content $klog -Raw) -match 'colors: accent primary=' } 20) 'borders colored from the accent color'

  Write-Host 'colors follow the wallpaper (wallpaper-sync)'
  $r = Install-InSession 'wallpaper-sync' @('-IntervalSeconds', '15')
  Assert ($r.ExitCode -eq 0) 'wallpaper-sync installed'
  $colorsPath = Join-Path $data 'colors.json'
  Assert (Wait-Until { (Test-Path $colorsPath) -and (Get-Content (Join-Path $yasbDir 'accent.css') -Raw) -match 'colors\.json' } 30) 'accent.css switches to colors.json'
  $p1 = (Get-Content $colorsPath -Raw | ConvertFrom-Json).colors.primary
  Assert (Wait-Until { (Get-Content $colorsPath -Raw | ConvertFrom-Json).colors.primary -ne $p1 } 60) 'the wallpaper changed and so did primary'
  $p2 = (Get-Content $colorsPath -Raw | ConvertFrom-Json).colors.primary
  Assert (Wait-Until { (Get-Content (Join-Path $yasbDir 'accent.css') -Raw) -match "--accent: $p2;" } 15) "YASB accent.css follows ($p1 -> $p2)"
  Assert (Wait-Until { (Get-Content $klog -Raw) -match "colors: colors\.json .*primary=$p2" } 15) 'komorebi borders follow'
  Start-Sleep -Seconds 3
  $newLog = Get-YasbLogSince
  Assert (@($newLog | Where-Object { $_ -match '\[(ERROR|CRITICAL)\]' }).Count -eq 0) 'still no errors in yasb.log'
  [void](Invoke-InUserSession -Script (Join-Path $lib 'capture-screen.ps1') -Arguments (Join-Path $Evidence 'bar-wallpaper.png') -Limited)

  Write-Host 'game guard'
  Assert (@(Get-Process whkd -ErrorAction SilentlyContinue).Count -ge 1) 'whkd running before the game'
  $games = Join-Path $data 'komorebi-whkd\games.json'
  $g = Get-Content $games -Raw | ConvertFrom-Json; $g.processes = @($g.processes) + 'alwfakegame'; ConvertTo-Json $g | Set-Content $games -Encoding UTF8
  Copy-Item (Join-Path $env:WINDIR 'System32\PING.EXE') $fake -Force
  $game = Start-Process $fake -ArgumentList '-n', '60', '127.0.0.1' -WindowStyle Hidden -PassThru
  Assert (Wait-Until { -not (Get-Process whkd -ErrorAction SilentlyContinue) } 10) 'whkd stopped while the game runs'
  Stop-Process -Id $game.Id -Force
  Assert (Wait-Until { @(Get-Process whkd -ErrorAction SilentlyContinue).Count -ge 1 } 10) 'whkd back after the game'
  Assert ((Get-Content $klog -Raw) -match 'game started \(alwfakegame\): whkd stopped' -and (Get-Content $klog -Raw) -match 'game ended: whkd started') 'logged'
  # whkd stopped by you before a game: it must stay stopped after the game
  Get-Process whkd | Stop-Process -Force; Start-Sleep -Seconds 1
  $game = Start-Process $fake -ArgumentList '-n', '60', '127.0.0.1' -WindowStyle Hidden -PassThru
  Assert (Wait-Until { (Get-Content $klog -Raw) -match 'whkd was not running, nothing to do' } 10) 'game while whkd is off: nothing stopped'
  Stop-Process -Id $game.Id -Force
  Start-Sleep -Seconds 6
  Assert (-not (Get-Process whkd -ErrorAction SilentlyContinue)) 'whkd stays off after the game (not started on its own)'
  $whkdExe = (Get-Command whkd.exe -ErrorAction SilentlyContinue).Source; if (-not $whkdExe) { $whkdExe = Join-Path $env:ProgramFiles 'whkd\bin\whkd.exe' }
  $s = Join-Path ([IO.Path]::GetTempPath()) 'alw-start-whkd.ps1'; Set-Content $s "Start-Process '$whkdExe' -WindowStyle Hidden" -Encoding ASCII
  [void](Invoke-InUserSession -Script $s -Limited); Remove-Item $s
  Assert (Wait-Until { @(Get-Process whkd -ErrorAction SilentlyContinue).Count -ge 1 } 10) 'whkd started again by the test'
  Copy-Item $klog (Join-Path $Evidence 'komorebi-whkd.log') -Force
} finally {
  Write-Host 'uninstall'
  foreach ($comp in 'wallpaper-sync', 'komorebi-whkd', 'yasb-bar') { $r = Uninstall-InSession $comp; Assert ($r.ExitCode -eq 0) "$comp uninstalled" }
  Remove-Item $fake -Force -ErrorAction SilentlyContinue
  Assert ((Get-Hashes $watched) -eq $before) 'YASB, komorebi and whkd files are byte-identical to before'
  Start-Sleep -Seconds 5
  if ($since) { Assert (@(Get-YasbLogSince | Where-Object { $_ -match '\[(ERROR|CRITICAL)\]' }).Count -eq 0) 'no YASB errors during the whole test, including uninstall' }
  Assert (-not (Test-Path (Join-Path $yasbDir 'styles'))) 'styles folder removed'
  Assert (@(Get-Process whkd -ErrorAction SilentlyContinue).Count -ge 1 -and @(Get-Process yasb -ErrorAction SilentlyContinue).Count -ge 1) 'whkd and YASB still running'
  if ($OwnTask) { Start-ScheduledTask -TaskName $OwnTask; Write-Host "restarted own task $OwnTask" }
}
if ($failed) { Write-Host "$failed test(s) failed" -ForegroundColor Red; exit 1 }
Write-Host 'all tests passed'; exit 0
