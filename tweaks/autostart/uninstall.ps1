# Removes the sign-in task and its script (or restores them as they were before install.ps1).
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\..\common\backup.ps1')
Invoke-AlwUninstall -Component 'tweaks-autostart' | Out-Null
