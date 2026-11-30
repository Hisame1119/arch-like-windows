# Removes the prompt block from your PowerShell 7 profile and the copied theme. The rest of your profile is kept.
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\..\common\backup.ps1')
. (Join-Path $PSScriptRoot 'prompt.ps1')
$component = 'tweaks-prompt'
$p = Get-AlwPromptPaths
if (Get-AlwLatestManifest -Component $component) {
  $existed = $true; $added = $null
  if (Test-Path $p.State) { $st = Get-Content $p.State -Raw | ConvertFrom-Json; $existed = [bool]$st.profileExisted; $added = $st.added }
  Remove-AlwPromptBlock -ProfilePath $p.Profile -ProfileExisted $existed -Added $added
}
Invoke-AlwUninstall -Component $component | Out-Null
