# Test helper (desktop session): left-clicks the YASB clock on the primary monitor (a text like 18:35:48) to open
# the calendar; prints whether a popup window appeared.
. (Join-Path $PSScriptRoot 'ui.ps1')
$all = [Windows.Automation.AutomationElement]::RootElement.FindAll([Windows.Automation.TreeScope]::Descendants, [Windows.Automation.Condition]::TrueCondition)
$clock = $null
foreach ($e in $all) {
  try { $n = $e.Current.Name; $r = $e.Current.BoundingRectangle } catch { continue }
  if ($n -match '[0-9]{2}:[0-9]{2}:[0-9]{2}' -and $r.Y -lt 50 -and $r.X -ge 0 -and $r.X -lt 1920 -and $r.Width -gt 0) { $clock = $e; break }
}
if (-not $clock) { 'clock not found'; exit 1 }
$r = $clock.Current.BoundingRectangle
$before = Get-AlwTopWindows
Invoke-AlwClickAt $r
$new = Wait-AlwNewWindow $before 4000
"clicked clock at $($r.X),$($r.Y) $($r.Width)x$($r.Height); new windows: $(@($new | ForEach-Object { $_.Current.ClassName + ' ' + $_.Current.BoundingRectangle }) -join ' / ')"
if ($new) { exit 0 } else { exit 1 }
