# Shows Arch Tonal as shipped (with komorebi) and as set up for people without komorebi (the two komorebi widgets
# replaced by "taskbar", as the theme's Requirements say). Captures the bar, checks yasb.log, restarts your own YASB.
param([string]$Out = (Join-Path ([IO.Path]::GetTempPath()) 'alw-evidence'))
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
. (Join-Path $PSScriptRoot '..\lib\Invoke-InUserSession.ps1')
New-Item -ItemType Directory -Force $Out | Out-Null
$yasbExe = (Get-Command yasb.exe -ErrorAction SilentlyContinue).Source; if (-not $yasbExe) { $yasbExe = Join-Path $env:ProgramFiles 'YASB\yasb.exe' }
function Start-Yasb([string]$dir) {
  $s = Join-Path ([IO.Path]::GetTempPath()) 'alw-start-yasb.ps1'
  $l = @(); if ($dir) { $l += "`$env:YASB_CONFIG_HOME = '$dir'" }; $l += "Start-Process '$yasbExe'"
  Set-Content $s -Encoding ASCII -Value $l; [void](Invoke-InUserSession -Script $s -Limited); Remove-Item $s -Force
}
$lib = Join-Path $PSScriptRoot '..\lib'
try {
  foreach ($variant in 'with', 'taskbar') {
    $cfg = Join-Path ([IO.Path]::GetTempPath()) "alw-tonal-$variant"
    Remove-Item $cfg -Recurse -Force -ErrorAction SilentlyContinue; New-Item -ItemType Directory $cfg | Out-Null
    Copy-Item (Join-Path $root 'yasb-themes\arch-tonal\styles.css') $cfg
    $yaml = [IO.File]::ReadAllText((Join-Path $root 'yasb-themes\arch-tonal\config.yaml'))
    if ($variant -eq 'taskbar') { $yaml = $yaml -replace '(\n\s+)- "komorebi_workspaces"', '$1- "taskbar"' -replace '\n\s+- "komorebi_active_layout"', '' }
    [IO.File]::WriteAllText((Join-Path $cfg 'config.yaml'), $yaml)
    Get-Process yasb -ErrorAction SilentlyContinue | Stop-Process -Force; Start-Sleep -Seconds 2
    Start-Yasb $cfg; Start-Sleep -Seconds 10
    [void](Invoke-InUserSession -Script (Join-Path $lib 'click-desktop.ps1') -Limited)
    $r = Invoke-InUserSession -Script (Join-Path $lib 'capture-screen.ps1') -Arguments (Join-Path $Out "bar-$variant.png") -Limited; $r.Output
    $bad = @(Get-Content (Join-Path $cfg 'yasb.log') -Encoding UTF8 -ErrorAction SilentlyContinue | Where-Object { $_ -match '\[(ERROR|CRITICAL|WARNING)\]' })
    "${variant}: $($bad.Count) error/warning line(s) in yasb.log $($bad -join ' | ')"
  }
} finally {
  Get-Process yasb -ErrorAction SilentlyContinue | Stop-Process -Force; Start-Sleep -Seconds 2
  Start-Yasb ''
  Remove-Item (Join-Path ([IO.Path]::GetTempPath()) 'alw-tonal-*') -Recurse -Force -ErrorAction SilentlyContinue
  'your own YASB started again'
}
