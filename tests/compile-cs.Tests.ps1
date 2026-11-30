# Compiles every C# group the way the scripts load them (Add-Type, Windows PowerShell 5.1). Each group in its own process.
$ErrorActionPreference = 'Stop'
$root = Join-Path $PSScriptRoot '..'
$groups = [ordered]@{
  'wallpaper-sync' = @('common\wallpaper.cs', 'wallpaper-sync\transition.cs', 'common\palette.cs')
  'wallpaper-clock' = @('wallpaper-clock\clock.cs', 'wallpaper-clock\placer.cs', 'common\wallpaper.cs', 'common\palette.cs')
}
$failed = 0
foreach ($g in $groups.Keys) {
  $paths = ($groups[$g] | ForEach-Object { "'" + (Join-Path $root $_) + "'" }) -join ','
  $cmd = "Add-Type -Path $paths -ReferencedAssemblies System.Windows.Forms, System.Drawing, System.Web.Extensions"
  $out = & powershell -NoProfile -Command $cmd 2>&1 | Out-String
  if ($LASTEXITCODE -eq 0 -and -not $out.Trim()) { Write-Host "  ok   $g compiles" } else { Write-Host "  FAIL $g`n$out" -ForegroundColor Red; $failed++ }
}
if ($failed) { exit 1 }
Write-Host 'all tests passed'; exit 0
