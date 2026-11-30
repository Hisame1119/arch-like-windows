# Test helper (desktop session): waits for Local\arch-like-windows-colors-changed like a real listener would,
# then prints what it read from colors.json. Exit 1 on timeout.
param([int]$TimeoutSec = 60)
$e = New-Object Threading.EventWaitHandle($false, 'ManualReset', 'Local\arch-like-windows-colors-changed')
if (-not $e.WaitOne($TimeoutSec * 1000)) { 'timeout'; exit 1 }
Start-Sleep -Milliseconds 100
$c = Get-Content (Join-Path $env:LOCALAPPDATA 'arch-like-windows\colors.json') -Raw | ConvertFrom-Json
'received source={0} primary={1} wallpaper={2} updated={3}' -f $c.source, $c.colors.primary, [IO.Path]::GetFileName($c.wallpaper), $c.updated
exit 0
