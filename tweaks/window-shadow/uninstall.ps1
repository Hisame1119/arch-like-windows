# Puts the window shadow setting back to what it was before install.ps1.
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\..\common\backup.ps1')
. (Join-Path $PSScriptRoot 'shadow.ps1')
$component = 'tweaks-window-shadow'
$state = Join-Path (Get-AlwDataRoot) 'tweaks\window-shadow.json'
$before = $null
if (Test-Path $state) { $before = [bool](Get-Content $state -Raw | ConvertFrom-Json).shadowBefore }
if (Invoke-AlwUninstall -Component $component) {
  if ($null -ne $before) { Set-AlwWindowShadow $before; Write-Host "[$component] window shadows: $(if ($before) { 'on' } else { 'off' })" }
}
