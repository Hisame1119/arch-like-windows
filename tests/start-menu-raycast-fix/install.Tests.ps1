# Tests for start-menu-raycast-fix on a PC with Windhawk + Start Menu Styler. Run as administrator (ssh is fine).
# Checks: settings written as in overrides.json; uninstall gives back a byte-identical export of the settings key;
# clear messages when the mod is missing or when not elevated.
$ErrorActionPreference = 'Stop'
$root = Join-Path $PSScriptRoot '..\..'
. (Join-Path $root 'common\backup.ps1')
. (Join-Path $PSScriptRoot '..\lib\Invoke-InUserSession.ps1')
$comp = Join-Path $root 'start-menu-raycast-fix'
$settings = 'HKLM\SOFTWARE\Windhawk\Engine\Mods\windows-11-start-menu-styler\Settings'
$failed = 0
function Assert($cond, $msg) { if ($cond) { Write-Host "  ok   $msg" } else { Write-Host "  FAIL $msg" -ForegroundColor Red; $script:failed++ } }
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('alw-sms-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory $tmp | Out-Null
try {
  & reg.exe export $settings "$tmp\before.reg" /y /reg:64 | Out-Null

  Write-Host 'install'
  & powershell -NoProfile -ExecutionPolicy Bypass -File "$comp\install.ps1"
  Assert ($LASTEXITCODE -eq 0) 'install exits 0'
  $cfg = [IO.File]::ReadAllText("$comp\overrides.json") | ConvertFrom-Json
  $p = Get-ItemProperty "Registry::HKEY_LOCAL_MACHINE\SOFTWARE\Windhawk\Engine\Mods\windows-11-start-menu-styler\Settings"
  Assert ($p.theme -eq $cfg.theme) "theme is $($cfg.theme)"
  $ok = $true
  for ($i = 0; $i -lt @($cfg.controlStyles).Count; $i++) {
    $e = $cfg.controlStyles[$i]
    if ($p."controlStyles[$i].target" -ne $e.target) { $ok = $false }
    for ($j = 0; $j -lt @($e.styles).Count; $j++) { if ($p."controlStyles[$i].styles[$j]" -ne $e.styles[$j]) { $ok = $false } }
  }
  for ($i = 0; $i -lt @($cfg.webContentStyles).Count; $i++) {
    $e = $cfg.webContentStyles[$i]
    if ($p."webContentStyles[$i].target" -ne $e.target) { $ok = $false }
    for ($j = 0; $j -lt @($e.styles).Count; $j++) { if ($p."webContentStyles[$i].styles[$j]" -ne $e.styles[$j]) { $ok = $false } }
  }
  Assert $ok 'every control and web content style matches overrides.json'
  Assert ($null -ne (Get-AlwLatestManifest -Component 'start-menu-raycast-fix')) 'backup manifest is applied'

  Write-Host 'uninstall'
  & powershell -NoProfile -ExecutionPolicy Bypass -File "$comp\uninstall.ps1"
  Assert ($LASTEXITCODE -eq 0) 'uninstall exits 0'
  & reg.exe export $settings "$tmp\after.reg" /y /reg:64 | Out-Null
  Assert ((Get-FileHash "$tmp\before.reg").Hash -eq (Get-FileHash "$tmp\after.reg").Hash) 'settings key export is identical to the one before install'

  Write-Host 'mod missing'
  $out = & powershell -NoProfile -ExecutionPolicy Bypass -File "$comp\install.ps1" -ModId 'no-such-mod' 2>&1 | Out-String
  Assert ($LASTEXITCODE -eq 1 -and $out -match "Start Menu Styler.*is not installed") 'stops with a clear message'

  Write-Host 'not elevated'
  $r = Invoke-InUserSession -Script "$comp\install.ps1" -Limited
  Assert ($r.ExitCode -eq 1 -and $r.Output -match 'needs administrator rights') "stops with a clear message (exit $($r.ExitCode))"
  & reg.exe export $settings "$tmp\after2.reg" /y /reg:64 | Out-Null
  Assert ((Get-FileHash "$tmp\before.reg").Hash -eq (Get-FileHash "$tmp\after2.reg").Hash) 'nothing changed'
} finally { Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue }
if ($failed) { Write-Host "$failed test(s) failed" -ForegroundColor Red; exit 1 }
Write-Host 'all tests passed'; exit 0
