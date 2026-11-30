# Checks wallpaper-sync with a real matugen 4.2 (run as administrator over ssh, desktop signed in).
#   -Matugen    path to matugen.exe
#   -Reference  optional JSON made by matugen on Linux: { "wallpapers": { "<file>": { "seed": "image", "<role>": "#rrggbb", ... } } }
#               entries with seed "image" must come out identical on Windows
param([Parameter(Mandatory)][string]$Matugen, [string]$Reference, [string]$Folder, [string]$OwnAgentPattern = '', [string]$OwnTask = '')
$ErrorActionPreference = 'Stop'
$root = Join-Path $PSScriptRoot '..\..'
. (Join-Path $root 'common\backup.ps1')
. (Join-Path $root 'common\service.ps1')
. (Join-Path $root 'wallpaper-sync\service.ps1')
. (Join-Path $PSScriptRoot '..\lib\Invoke-InUserSession.ps1')
Add-Type -Path (Join-Path $root 'common\palette.cs')
$p = Get-WsPaths
if (-not $Folder) { $Folder = Join-Path ([Environment]::GetFolderPath('MyPictures')) 'Wallpapers' }
$failed = 0
function Assert($cond, $msg) { if ($cond) { Write-Host "  ok   $msg" } else { Write-Host "  FAIL $msg" -ForegroundColor Red; $script:failed++ } }
function Wait-Until([scriptblock]$cond, [int]$sec) { $end = (Get-Date).AddSeconds($sec); while ((Get-Date) -lt $end) { if (& $cond) { return $true }; Start-Sleep -Milliseconds 500 }; return [bool](& $cond) }
$names = [ArchLike.Palette]::Names

$v = (& $Matugen --version 2>&1 | Out-String).Trim()
Assert ($v -match '4\.2\.\d') "matugen --version: $v"

if ($Reference) {
  $ref = (Get-Content $Reference -Raw | ConvertFrom-Json).wallpapers
  $checked = 0
  foreach ($prop in $ref.PSObject.Properties) {
    if ($prop.Value.seed -ne 'image') { continue }
    $img = Join-Path $Folder $prop.Name
    if (-not (Test-Path $img)) { continue }
    $out = & $Matugen image $img --source-color-index 0 --dry-run -j hex -t scheme-tonal-spot -m dark | ConvertFrom-Json
    $diff = @($names | Where-Object { $out.colors.$_.dark.color -ne $prop.Value.$_ })
    Assert ($diff.Count -eq 0) "$($prop.Name): same 16 colors as matugen on Linux$(if ($diff) { ' (differs: ' + ($diff -join ', ') + ')' })"
    $checked++
    if ($checked -ge 3) { break }
  }
  Assert ($checked -gt 0) "$checked wallpaper(s) compared with the Linux reference"
}

try {
  if ($OwnAgentPattern) {
    Get-CimInstance Win32_Process -Filter "Name = 'powershell.exe'" | Where-Object { $_.CommandLine -like $OwnAgentPattern -and $_.CommandLine -notlike '*OwnAgentPattern*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
  }
  $r = Invoke-InUserSession -Script (Join-Path $root 'wallpaper-sync\install.ps1') -Arguments @('-Folder', $Folder, '-IntervalSeconds', '15') -Limited
  Assert ($r.ExitCode -eq 0) 'wallpaper-sync installed'
  $c = Get-Content $p.Config -Raw | ConvertFrom-Json
  $c | Add-Member -NotePropertyName matugenPath -NotePropertyValue $Matugen -Force
  ConvertTo-Json $c | Set-Content $p.Config -Encoding UTF8
  Stop-WsAgent; Remove-Item $p.Log -ErrorAction SilentlyContinue; Start-ScheduledTask -TaskName $p.Task
  Assert (Wait-Until { (Test-Path $p.Colors) -and (Get-Content $p.Colors -Raw | ConvertFrom-Json).source -eq 'matugen' } 30) 'colors.json comes from matugen'
  Assert (Wait-Until { @(Get-Content $p.Log | Where-Object { $_ -match '^.{20}wallpaper: ' }).Count -ge 1 } 40) 'a wallpaper change happened with matugen'
  $doc = Get-Content $p.Colors -Raw | ConvertFrom-Json
  Assert (@($names | Where-Object { $doc.colors.$_ -match '^#[0-9a-f]{6}$' }).Count -eq 16) '16 colors'
  foreach ($pair in 'on_surface/surface', 'on_primary/primary', 'on_primary_container/primary_container') {
    $a, $b = $pair -split '/'; $ratio = [ArchLike.Palette]::Contrast($doc.colors.$a, $doc.colors.$b)
    Assert ($ratio -ge 4.5) ("contrast {0} {1:n1} >= 4.5" -f $pair, $ratio)
  }
  $direct = & $Matugen image $doc.wallpaper --source-color-index 0 --dry-run -j hex -t scheme-tonal-spot -m dark | ConvertFrom-Json
  Assert ($direct.colors.primary.dark.color -eq $doc.colors.primary) "colors.json matches matugen for $([IO.Path]::GetFileName($doc.wallpaper))"
  Get-Content $p.Log | Where-Object { $_ -match 'colors:' } | Select-Object -First 3 | ForEach-Object { "    $_" }
  $keep = Join-Path ([IO.Path]::GetTempPath()) 'alw-evidence'; New-Item -ItemType Directory -Force $keep | Out-Null
  Copy-Item $p.Colors (Join-Path $keep 'colors-matugen.json') -Force
} finally {
  $r = Invoke-InUserSession -Script (Join-Path $root 'wallpaper-sync\uninstall.ps1') -Limited
  Assert ($r.ExitCode -eq 0) 'uninstalled'
  if ($OwnTask) { Start-ScheduledTask -TaskName $OwnTask }
}
if ($failed) { Write-Host "$failed test(s) failed" -ForegroundColor Red; exit 1 }
Write-Host 'all tests passed'; exit 0
