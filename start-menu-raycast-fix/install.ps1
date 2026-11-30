# Applies the Raycast theme of "Windows 11 Start Menu Styler" with the fixes in overrides.json.
# Needs: Windhawk + the Start Menu Styler mod. Run as administrator (the mod settings are in HKLM).
# The whole mod settings key is exported (.reg) before the change; uninstall.ps1 puts it back.
param([string]$ModId = 'windows-11-start-menu-styler')
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\common\backup.ps1')
. (Join-Path $PSScriptRoot 'apply.ps1')
Assert-AlwAdmin 'start-menu-raycast-fix'
Assert-SmsReady $ModId
# Installing again: undo the earlier install first, so the backup records your original state.
if (Get-AlwLatestManifest -Component 'start-menu-raycast-fix') { & (Join-Path $PSScriptRoot 'uninstall.ps1') }
$config = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'overrides.json')) | ConvertFrom-Json
Invoke-AlwInstall -Component 'start-menu-raycast-fix' -Action {
  param($tx)
  Backup-AlwRegistryKey $tx -Key "$(Get-SmsModKey $ModId)\Settings"
  Set-SmsSettings -ModId $ModId -Config $config
}
Update-SmsMod $ModId
Write-Host ('[start-menu-raycast-fix] theme={0}, {1} control styles, {2} web content styles. Open the Start menu to see it.' -f $config.theme, @($config.controlStyles).Count, @($config.webContentStyles).Count)
