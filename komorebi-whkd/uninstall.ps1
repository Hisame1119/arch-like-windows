# Removes the helper and puts back the komorebi.json and whkdrc you had before install.ps1.
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\common\backup.ps1')
. (Join-Path $PSScriptRoot '..\common\service.ps1')
Stop-AlwAgent -Name 'komorebi-whkd' -Script 'watcher.ps1'
if (Invoke-AlwUninstall -Component 'komorebi-whkd') {
  $komorebic = (Get-Command komorebic.exe -ErrorAction SilentlyContinue | Select-Object -First 1).Source
  if (-not $komorebic) { $komorebic = Join-Path $env:ProgramFiles 'komorebi\bin\komorebic.exe' }
  $whkd = (Get-Command whkd.exe -ErrorAction SilentlyContinue | Select-Object -First 1).Source
  if (-not $whkd) { $whkd = Join-Path $env:ProgramFiles 'whkd\bin\whkd.exe' }
  if ((Get-Process komorebi -ErrorAction SilentlyContinue) -and (Test-Path $komorebic)) { & $komorebic reload-configuration | Out-Null }
  if ((Get-Process whkd -ErrorAction SilentlyContinue) -and (Test-Path $whkd)) {
    # restart whkd so it reads the restored whkdrc (the helper itself starts whkd again if it had stopped it for a game)
    Get-Process whkd | Stop-Process -Force
    Start-Process $whkd -WindowStyle Hidden
  }
}
