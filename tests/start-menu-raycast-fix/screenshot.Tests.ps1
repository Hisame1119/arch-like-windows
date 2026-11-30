# Visual check for start-menu-raycast-fix (desktop session needed; run as administrator over ssh).
# Captures the Start menu search view with the current settings, installs, captures again, uninstalls.
# The two PNGs are left in %TEMP%\alw-shots for the caller to collect.
$ErrorActionPreference = 'Stop'
$root = Join-Path $PSScriptRoot '..\..'
. (Join-Path $PSScriptRoot '..\lib\Invoke-InUserSession.ps1')
$shots = Join-Path ([IO.Path]::GetTempPath()) 'alw-shots'
New-Item -ItemType Directory -Force $shots | Out-Null
$cap = Join-Path $PSScriptRoot '..\lib\capture-start-search.ps1'
$r = Invoke-InUserSession -Script $cap -Arguments (Join-Path $shots 'sms-before.png') -Limited; $r.Output
& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root 'start-menu-raycast-fix\install.ps1')
Start-Sleep -Seconds 3
$r = Invoke-InUserSession -Script $cap -Arguments (Join-Path $shots 'sms-after.png') -Limited; $r.Output
& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root 'start-menu-raycast-fix\uninstall.ps1')
