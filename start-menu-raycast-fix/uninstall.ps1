# Restores the Start Menu Styler settings saved by install.ps1. Run as administrator.
param([string]$ModId = 'windows-11-start-menu-styler')
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\common\backup.ps1')
. (Join-Path $PSScriptRoot 'apply.ps1')
Assert-AlwAdmin 'start-menu-raycast-fix'
if (Invoke-AlwUninstall -Component 'start-menu-raycast-fix') {
  if (Test-Path (Get-SmsModKey $ModId)) { Update-SmsMod $ModId }
}
