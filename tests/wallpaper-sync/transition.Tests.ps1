# Test for the cross-fade overlay on a Windows PC with a signed-in desktop (run as administrator over ssh).
# While the new wallpaper is painted underneath, the overlay must cover every row of every monitor (the last row too)
# and must not make Windows treat it as a full-screen app.
#   -CsDir/-Namespace/-Prefix: test another copy of the sources (default: this repository).
#   -OwnAgentPattern / -OwnTask: your own wallpaper changer to pause during the test and the task that starts it again.
param([string]$CsDir, [string]$Namespace = 'ArchLike', [string]$Prefix = '', [string]$OwnAgentPattern = '', [string]$OwnTask = '')
$ErrorActionPreference = 'Stop'
$root = Join-Path $PSScriptRoot '..\..'
. (Join-Path $PSScriptRoot '..\lib\Invoke-InUserSession.ps1')
$work = Join-Path ([IO.Path]::GetTempPath()) ('alw-trt-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory $work | Out-Null
if (-not $CsDir) {
  Copy-Item (Join-Path $root 'common\wallpaper.cs'), (Join-Path $root 'wallpaper-sync\transition.cs') $work
  $CsDir = $work
}
$session = Join-Path $work 'session.ps1'
Copy-Item (Join-Path $PSScriptRoot 'transition-session.ps1') $session
$failed = 0
function Assert($cond, $msg) { if ($cond) { Write-Host "  ok   $msg" } else { Write-Host "  FAIL $msg" -ForegroundColor Red; $script:failed++ } }
try {
  if ($OwnAgentPattern) {
    Get-CimInstance Win32_Process -Filter "Name = 'powershell.exe'" | Where-Object { $_.CommandLine -like $OwnAgentPattern -and $_.CommandLine -notlike '*OwnAgentPattern*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
    Write-Host "paused own agent ($OwnAgentPattern)"
  }
  $r = Invoke-InUserSession -Script $session -Arguments @('-CsDir', $CsDir, '-Namespace', $Namespace, '-Prefix', $Prefix) -Limited -TimeoutSec 60
  Write-Host $r.Output.Trim()
  Assert ($r.ExitCode -eq 0) 'the cross-fade runs'
  $mons = @([regex]::Matches($r.Output, 'monitor (\S+) bottom-red=(\d+) bottom-blue=(\d+) middle-blue=(\d+) width=(\d+)'))
  Assert ($mons.Count -ge 1) "measured $($mons.Count) monitor(s)"
  foreach ($m in $mons) {
    $w = [int]$m.Groups[5].Value
    Assert ([int]$m.Groups[4].Value -eq 0) "monitor $($m.Groups[1].Value): the middle row does not show the new picture"
    Assert ([int]$m.Groups[3].Value -eq 0) "monitor $($m.Groups[1].Value): the last row does not show the new picture (blue: $($m.Groups[3].Value) of $w)"
  }
  # 2/3/4 = busy, full-screen Direct3D, presentation. The overlay must not cause one (a state that was already there does not count).
  $s0 = [regex]::Match($r.Output, 'state-before (\d+)').Groups[1].Value; $s1 = [regex]::Match($r.Output, 'state-during (\d+)').Groups[1].Value
  Assert ($s1 -and ($s1 -notin @('2', '3', '4') -or $s1 -eq $s0)) "the overlay does not count as a full-screen app (state $s0 before, $s1 during)"
  # every taskbar must stay above every overlay window (Windows lowers the taskbar when it sees a full-screen app)
  $z = [regex]::Match($r.Output, 'zorder (.*)').Groups[1].Value
  $bars = @([regex]::Matches($z, '(\d+) taskbar') | ForEach-Object { [int]$_.Groups[1].Value })
  $overlays = @([regex]::Matches($z, '(\d+) overlay') | ForEach-Object { [int]$_.Groups[1].Value })
  Assert ($bars.Count -ge 1 -and $overlays.Count -ge 2 -and ($bars | Measure-Object -Maximum).Maximum -lt ($overlays | Measure-Object -Minimum).Minimum) "the taskbars stay above the overlay windows ($z)"
} finally {
  if ($OwnTask) { Start-ScheduledTask -TaskName $OwnTask; Write-Host "restarted $OwnTask" }
  Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue
}
if ($failed) { Write-Host "$failed failure(s)" -ForegroundColor Red; exit 1 }
Write-Host 'all passed'
