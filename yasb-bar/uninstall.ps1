# Removes the YASB setup and the color helper, and puts back the YASB files you had before install.ps1.
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\common\backup.ps1')
. (Join-Path $PSScriptRoot '..\common\service.ps1')
Stop-AlwAgent -Name 'yasb-bar' -Script 'colors.ps1'
if (Invoke-AlwUninstall -Component 'yasb-bar') {
  $yasb = Get-Command yasbc.exe -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty Source
  if (-not $yasb) { $yasb = Join-Path $env:ProgramFiles 'YASB\yasbc.exe' }
  if ((Get-Process yasb -ErrorAction SilentlyContinue) -and (Test-Path $yasb)) { & $yasb reload | Out-Null }
}
