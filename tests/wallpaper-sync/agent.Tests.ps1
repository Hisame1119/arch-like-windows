# Tests for wallpaper-sync on a Windows PC with a signed-in desktop (run as administrator over ssh).
# Install and uninstall run in the desktop session without administrator rights, like a user would.
#   -OwnAgentPattern / -OwnTask: your own wallpaper changer to pause during the test (command line wildcard) and the
#                                task that starts it again afterwards.
param([string]$Folder, [string]$OwnAgentPattern = '', [string]$OwnTask = '')
$ErrorActionPreference = 'Stop'
$root = Join-Path $PSScriptRoot '..\..'
. (Join-Path $root 'common\backup.ps1')
. (Join-Path $root 'common\service.ps1')
. (Join-Path $root 'wallpaper-sync\service.ps1')
. (Join-Path $PSScriptRoot '..\lib\Invoke-InUserSession.ps1')
Add-Type -Path (Join-Path $root 'common\wallpaper.cs'), (Join-Path $root 'common\palette.cs')
$comp = Join-Path $root 'wallpaper-sync'
$p = Get-WsPaths
if (-not $Folder) { $Folder = Join-Path ([Environment]::GetFolderPath('MyPictures')) 'Wallpapers' }
$failed = 0
function Assert($cond, $msg) { if ($cond) { Write-Host "  ok   $msg" } else { Write-Host "  FAIL $msg" -ForegroundColor Red; $script:failed++ } }
function Get-Walls { @([ArchLike.Wallpaper]::GetMonitors() | ForEach-Object Wallpaper) }
function Get-LogLines([string]$pattern) { if (Test-Path $p.Log) { @(Get-Content $p.Log | Where-Object { $_ -match $pattern }) } else { @() } }
function Wait-Until([scriptblock]$cond, [int]$sec) { $end = (Get-Date).AddSeconds($sec); while ((Get-Date) -lt $end) { if (& $cond) { return $true }; Start-Sleep -Milliseconds 500 }; return [bool](& $cond) }
function Set-AgentConfig([hashtable]$changes) {
  $c = Get-Content $p.Config -Raw | ConvertFrom-Json
  foreach ($k in $changes.Keys) { $c | Add-Member -NotePropertyName $k -NotePropertyValue $changes[$k] -Force }
  ConvertTo-Json $c | Set-Content $p.Config -Encoding UTF8
  Stop-WsAgent; Remove-Item $p.Log -ErrorAction SilentlyContinue
  Start-ScheduledTask -TaskName $p.Task
}
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('alw-ws-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory $tmp | Out-Null
$wallsBefore = Get-Walls
$autoBefore = (Get-ItemProperty 'HKCU:\Control Panel\Desktop').AutoColorization
try {
  if ($OwnAgentPattern) {
    Get-CimInstance Win32_Process -Filter "Name = 'powershell.exe'" | Where-Object { $_.CommandLine -like $OwnAgentPattern -and $_.CommandLine -notlike '*OwnAgentPattern*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
    Write-Host "paused own agent ($OwnAgentPattern)"
  }

  Write-Host 'install (accent colors), 10 s interval'
  $r = Invoke-InUserSession -Script "$comp\install.ps1" -Arguments @('-Folder', $Folder, '-IntervalSeconds', '10') -Limited
  Assert ($r.ExitCode -eq 0) "install exits 0 without administrator rights: $($r.Output.Trim())"
  $t = Get-ScheduledTask -TaskName $p.Task
  Assert ($t.Triggers[0].CimClass.CimClassName -eq 'MSFT_TaskLogonTrigger' -and $t.Actions[0].Execute -like '*conhost.exe' -and $t.Settings.Priority -eq 4) 'log-on task (hidden, normal priority)'
  Assert (Wait-Until { (Get-CimInstance Win32_Process -Filter "Name = 'powershell.exe'" | Where-Object { $_.CommandLine -like '*arch-like-windows\wallpaper-sync\agent.ps1*' }) } 15) 'agent started by the task'

  $fade = Invoke-InUserSession -Script (Join-Path $PSScriptRoot '..\lib\watch-crossfade.ps1') -Arguments @('-Seconds', '14') -Limited -TimeoutSec 60
  $frames = @($fade.Output -split "`r?`n" | Where-Object { $_ -match '^\d+ ' } | ForEach-Object { $a = $_ -split ' '; [pscustomobject]@{ Ms = [int]$a[0]; D = [double]$a[1] } })
  $moving = @($frames | Where-Object { $_.D -ge 0.3 })
  $span = if ($moving.Count) { ($moving[-1].Ms - $moving[0].Ms) } else { 0 }
  Assert ($moving.Count -ge 5 -and $span -ge 300) "cross-fade is captured as a gradual change ($($moving.Count) changing frames over $span ms of $($frames.Count))"
  Set-Content (Join-Path $tmp 'crossfade.txt') $fade.Output

  Assert (Wait-Until { @(Get-LogLines 'wallpaper: ').Count -ge 2 } 30) "wallpaper changes every 10 s ($(@(Get-LogLines 'wallpaper: ').Count) changes)"
  $walls = Get-Walls
  Assert ((@($walls | Select-Object -Unique).Count -eq 1) -and $walls[0].StartsWith($Folder)) "every monitor ($($walls.Count)) shows the same picture from the folder"

  $ev = Invoke-InUserSession -Script (Join-Path $PSScriptRoot '..\lib\wait-colors-event.ps1') -Limited -TimeoutSec 90
  Assert ($ev.ExitCode -eq 0) "a listener receives the event: $($ev.Output.Trim())"
  $c = Get-Content $p.Colors -Raw | ConvertFrom-Json
  $names = [ArchLike.Palette]::Names
  Assert (@($names | Where-Object { $c.colors.$_ -match '^#[0-9a-f]{6}$' }).Count -eq 16 -and $c.source -like 'accent:*') "colors.json has 16 colors from the accent ($($c.source))"
  foreach ($pair in @('on_surface/surface', 'on_surface/surface_container_high', 'on_primary/primary', 'on_primary_container/primary_container', 'on_surface_variant/surface_container')) {
    $a, $bb = $pair -split '/'
    $ratio = [ArchLike.Palette]::Contrast($c.colors.$a, $c.colors.$bb)
    Assert ($ratio -ge 4.5) ("contrast {0} {1:n1} >= 4.5" -f $pair, $ratio)
  }
  Copy-Item $p.Colors (Join-Path $tmp 'colors-accent.json')

  Write-Host 'matugen (stand-in that prints the matugen 4.2 JSON format)'
  $fake = Join-Path $tmp 'matugen-ok.cmd'
  $json = '{"colors":{' + (($names | ForEach-Object { '"{0}":{{"dark":{{"color":"#{1}"}},"light":{{"color":"#000000"}}}}' -f $_, $(if ($_ -eq 'primary') { 'a1b2c3' } else { '123456' }) }) -join ',') + '}}'
  Set-Content (Join-Path $tmp 'out.json') $json -Encoding ASCII
  Set-Content $fake -Encoding ASCII -Value @('@echo off', 'if "%1"=="--version" (echo matugen 4.2.0& exit /b 0)', ('type "{0}"' -f (Join-Path $tmp 'out.json')))
  Set-AgentConfig @{ matugenPath = $fake }
  Assert (Wait-Until { (Get-Content $p.Colors -Raw | ConvertFrom-Json).source -eq 'matugen' } 30) 'colors come from matugen'
  Assert ((Get-Content $p.Colors -Raw | ConvertFrom-Json).colors.primary -eq '#a1b2c3') 'matugen colors are used as they are'
  Assert (@(Get-LogLines 'colors: using matugen 4.2.0').Count -ge 1) 'log names the matugen version'

  Write-Host 'matugen failing / wrong version'
  $bad = Join-Path $tmp 'matugen-bad.cmd'
  Set-Content $bad -Encoding ASCII -Value @('@echo off', 'if "%1"=="--version" (echo matugen 4.2.0& exit /b 0)', 'echo boom 1>&2', 'exit /b 3')
  Set-AgentConfig @{ matugenPath = $bad }
  Assert (Wait-Until { @(Get-LogLines 'matugen failed').Count -ge 1 -and (Get-Content $p.Colors -Raw | ConvertFrom-Json).source -like 'accent:*' } 30) 'falls back to the accent color and logs it'
  $old = Join-Path $tmp 'matugen-old.cmd'
  Set-Content $old -Encoding ASCII -Value @('@echo off', 'echo matugen 2.4.1')
  Set-AgentConfig @{ matugenPath = $old }
  Assert (Wait-Until { @(Get-LogLines 'not 4\.2\.x').Count -ge 1 } 20) 'other matugen versions are not used'

  Write-Host 'empty and missing folder'
  $empty = Join-Path $tmp 'empty'; New-Item -ItemType Directory $empty | Out-Null
  foreach ($case in @(@{ n = 'empty'; f = $empty }, @{ n = 'missing'; f = (Join-Path $tmp 'nope') })) {
    $before = Get-Walls
    Set-AgentConfig @{ folder = $case.f; matugenPath = '' }
    Start-Sleep -Seconds 25
    Assert (@(Get-LogLines "folder $($case.n)").Count -eq 1 -and ((Get-Walls) -join '|') -eq ($before -join '|')) "$($case.n) folder: wallpaper kept, logged once"
  }
  Set-AgentConfig @{ folder = $Folder }
} finally {
  Write-Host 'uninstall'
  $r = Invoke-InUserSession -Script "$comp\uninstall.ps1" -Limited
  Assert ($r.ExitCode -eq 0) "uninstall exits 0: $($r.Output.Trim())"
  Assert (-not (Get-CimInstance Win32_Process -Filter "Name = 'powershell.exe'" | Where-Object { $_.CommandLine -like '*arch-like-windows\wallpaper-sync\agent.ps1*' })) 'agent stopped'
  Assert (-not (Get-ScheduledTask -TaskName $p.Task -ErrorAction SilentlyContinue)) 'task removed'
  Assert (-not (Test-Path $p.Dir) -and -not (Test-Path $p.Colors)) 'files and colors.json removed'
  Assert ((Get-ItemProperty 'HKCU:\Control Panel\Desktop').AutoColorization -eq $autoBefore) 'AutoColorization restored'
  Assert (((Get-Walls) -join '|') -eq ($wallsBefore -join '|')) 'wallpaper restored'
  if ($OwnTask) { Start-ScheduledTask -TaskName $OwnTask; Write-Host "restarted own task $OwnTask" }
  $keep = Join-Path ([IO.Path]::GetTempPath()) 'alw-evidence'
  New-Item -ItemType Directory -Force $keep | Out-Null
  Copy-Item (Join-Path $tmp '*.json'), (Join-Path $tmp '*.txt') $keep -Force -ErrorAction SilentlyContinue
  Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
if ($failed) { Write-Host "$failed test(s) failed" -ForegroundColor Red; exit 1 }
Write-Host 'all tests passed'; exit 0
