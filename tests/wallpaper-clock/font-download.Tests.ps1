# Checks that wallpaper-clock/install.ps1 gets the clock font from the GitHub release (no -FontDir), then uninstalls.
# Fonts you already had are left as they were.
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
. (Join-Path $PSScriptRoot '..\lib\Invoke-InUserSession.ps1')
$failed = 0
function Assert($cond, $msg) { if ($cond) { Write-Host "  ok   $msg" } else { Write-Host "  FAIL $msg" -ForegroundColor Red; $script:failed++ } }
$fonts = Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\Fonts'
$names = 'AdwaitaSans-Regular-static.ttf', 'AdwaitaSans-Bold-static.ttf'
$before = ($names | ForEach-Object { if (Test-Path (Join-Path $fonts $_)) { (Get-FileHash (Join-Path $fonts $_)).Hash } else { 'absent' } }) -join ','
$tmpZip = Join-Path ([IO.Path]::GetTempPath()) 'alw-adwaita-sans.zip'
Remove-Item $tmpZip, (Join-Path ([IO.Path]::GetTempPath()) 'alw-adwaita-sans') -Recurse -Force -ErrorAction SilentlyContinue
try {
  $r = Invoke-InUserSession -Script (Join-Path $root 'wallpaper-clock\install.ps1') -Limited
  Assert ($r.ExitCode -eq 0 -and $r.Output -notmatch 'Could not download') "install downloads the font: $($r.Output.Trim() -replace '\s+', ' ')"
  Assert ((Test-Path $tmpZip) -and (Get-FileHash $tmpZip).Hash.ToLower() -eq 'abf3e55e8f2ddbb7bdc751c080980237eb252870ca249bdf7533e395d6416d6f') 'the downloaded zip is the release asset'
  foreach ($n in $names) { Assert (Test-Path (Join-Path $fonts $n)) "$n installed" }
} finally {
  $r = Invoke-InUserSession -Script (Join-Path $root 'wallpaper-clock\uninstall.ps1') -Limited
  Assert ($r.ExitCode -eq 0) 'uninstall'
  $after = ($names | ForEach-Object { if (Test-Path (Join-Path $fonts $_)) { (Get-FileHash (Join-Path $fonts $_)).Hash } else { 'absent' } }) -join ','
  Assert ($after -eq $before) 'fonts as before'
}
if ($failed) { Write-Host "$failed test(s) failed" -ForegroundColor Red; exit 1 }
Write-Host 'all tests passed'; exit 0
