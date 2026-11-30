# Restores the lock and sign-in screen settings saved by install.ps1. Run as administrator.
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\..\common\backup.ps1')
Assert-AlwAdmin 'tweaks-lockscreen'
Invoke-AlwUninstall -Component 'tweaks-lockscreen' | Out-Null
