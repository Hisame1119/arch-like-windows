# Test helper (desktop session): clicks an empty spot of the desktop on the primary monitor so that no app window is
# in front (the bar's active-window widget then hides itself). Then prints the bar's left side.
param([int]$X = 960, [int]$Y = 700)
. (Join-Path $PSScriptRoot 'ui.ps1')
[AlwUi]::Click($X, $Y, $false)
Start-Sleep -Milliseconds 800
& (Join-Path $PSScriptRoot 'dump-bar.ps1') -From 0 -To 400
