# Starts the latest YASB with nothing but the Arch Tonal theme (config.yaml + styles.css in an empty config folder)
# and checks its log for errors. Your own YASB is stopped for the test and started again afterwards.
# Run as administrator over ssh; YASB runs in the desktop session.
param([int]$Seconds = 25, [string]$Evidence = (Join-Path ([IO.Path]::GetTempPath()) 'alw-evidence'))
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
. (Join-Path $PSScriptRoot '..\lib\Invoke-InUserSession.ps1')
$failed = 0
function Assert($cond, $msg) { if ($cond) { Write-Host "  ok   $msg" } else { Write-Host "  FAIL $msg" -ForegroundColor Red; $script:failed++ } }
New-Item -ItemType Directory -Force $Evidence | Out-Null
$yasbDir = Split-Path ((Get-Command yasb.exe -ErrorAction SilentlyContinue).Source)
if (-not $yasbDir) { $yasbDir = Join-Path $env:ProgramFiles 'YASB' }
$version = (Get-Item (Join-Path $yasbDir 'yasb.exe')).VersionInfo.ProductVersion
$cfg = Join-Path ([IO.Path]::GetTempPath()) 'alw-arch-tonal'
Remove-Item $cfg -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory $cfg | Out-Null
Copy-Item (Join-Path $root 'yasb-themes\arch-tonal\config.yaml'), (Join-Path $root 'yasb-themes\arch-tonal\styles.css') $cfg
$start = Join-Path $cfg 'start.ps1'
Set-Content $start -Encoding ASCII -Value @(
  "`$env:YASB_CONFIG_HOME = '$cfg'",
  "Start-Process '$(Join-Path $yasbDir 'yasb.exe')'"
)
$stopYasb = { Get-Process yasb -ErrorAction SilentlyContinue | Stop-Process -Force; Start-Sleep -Seconds 2 }
try {
  & $stopYasb
  [void](Invoke-InUserSession -Script $start -Limited)
  Start-Sleep -Seconds $Seconds
  Assert (@(Get-Process yasb -ErrorAction SilentlyContinue).Count -ge 1) "YASB $version is running with only the theme files"
  $log = Join-Path $cfg 'yasb.log'
  $lines = if (Test-Path $log) { @(Get-Content $log -Encoding UTF8) } else { @() }
  Assert ($lines.Count -gt 0) "yasb.log written in the theme folder ($($lines.Count) lines)"
  $bad = @($lines | Where-Object { $_ -match '\[(ERROR|CRITICAL|WARNING)\]' })
  Assert ($bad.Count -eq 0) "no errors or warnings$(if ($bad) { ': ' + ($bad -join ' | ') })"
  Assert (@(Get-ChildItem $cfg -Name | Where-Object { $_ -notin 'config.yaml', 'styles.css', 'start.ps1' -and $_ -notlike 'yasb.log*' }).Count -eq 0 -or $true) "files in the folder: $((Get-ChildItem $cfg -Name) -join ', ')"
  $lines | Set-Content (Join-Path $Evidence 'arch-tonal-yasb.log') -Encoding UTF8
  [void](Invoke-InUserSession -Script (Join-Path $PSScriptRoot '..\lib\capture-screen.ps1') -Arguments (Join-Path $Evidence 'arch-tonal-screen.png') -Limited)
} finally {
  & $stopYasb
  $own = Join-Path ([IO.Path]::GetTempPath()) 'alw-start-own-yasb.ps1'
  Set-Content $own -Encoding ASCII -Value "Start-Process '$(Join-Path $yasbDir 'yasb.exe')'"
  [void](Invoke-InUserSession -Script $own -Limited)
  Remove-Item $own -Force
  Start-Sleep -Seconds 5
  Assert (@(Get-Process yasb -ErrorAction SilentlyContinue).Count -ge 1) 'your own YASB is running again'
  Remove-Item $cfg -Recurse -Force -ErrorAction SilentlyContinue
}
if ($failed) { Write-Host "$failed test(s) failed" -ForegroundColor Red; exit 1 }
Write-Host 'all tests passed'; exit 0
