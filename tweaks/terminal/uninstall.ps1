# Puts back the Windows Terminal keys changed by install.ps1. Other changes you made since then are kept.
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\..\common\backup.ps1')
. (Join-Path $PSScriptRoot 'terminal.ps1')
$component = 'tweaks-terminal'
if ($PSVersionTable.PSVersion.Major -lt 7) {
  if (-not (Get-Command pwsh -ErrorAction SilentlyContinue)) { Exit-AlwError "[$component] PowerShell 7 is needed." }
  & pwsh -NoProfile -ExecutionPolicy Bypass -File $PSCommandPath; exit $LASTEXITCODE
}
$state = Get-AlwTerminalStatePath
$path = Get-AlwTerminalSettingsPath
if ((Test-Path $state) -and $path -and (Get-AlwLatestManifest -Component $component)) {
  $before = Get-Content $state -Raw | ConvertFrom-Json -AsHashtable -Depth 64
  $settings = Read-AlwTerminalSettings $path
  Set-AlwTerminalValues -Settings $settings -Values $before
  Write-AlwTerminalSettings -Path $path -Settings $settings
}
Invoke-AlwUninstall -Component $component | Out-Null
