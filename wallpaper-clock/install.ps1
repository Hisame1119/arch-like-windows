# Installs wallpaper-clock: a large clock on the wallpaper of every monitor.
# No administrator rights needed. Run it signed in to the desktop.
#   -FontDir  folder with AdwaitaSans-Regular-static.ttf and AdwaitaSans-Bold-static.ttf to install for this user.
#             Without it the fonts are downloaded from this repository's release; if that fails the clock uses Segoe UI.
#   -NoFont   do not install fonts
param([string]$FontDir, [switch]$NoFont)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\common\backup.ps1')
. (Join-Path $PSScriptRoot '..\common\service.ps1')
$component = 'wallpaper-clock'
$dir = Join-Path (Get-AlwDataRoot) $component
$task = 'arch-like-windows-wallpaper-clock'
$files = @{ 'clock.ps1' = $PSScriptRoot; 'clock.cs' = $PSScriptRoot; 'placer.cs' = $PSScriptRoot; 'wallpaper.cs' = (Join-Path $PSScriptRoot '..\common'); 'palette.cs' = (Join-Path $PSScriptRoot '..\common') }
$fontRelease = 'https://github.com/Hisame1119/arch-like-windows/releases/download/fonts-1/adwaita-sans-static.zip'
$fontNames = @{ 'AdwaitaSans-Regular-static.ttf' = 'Adwaita Sans Text Regular (TrueType)'; 'AdwaitaSans-Bold-static.ttf' = 'Adwaita Sans Text Bold (TrueType)' }

$fontSource = $null
if (-not $NoFont) {
  if ($FontDir) {
    $fontSource = $FontDir
  } else {
    try {
      $tmpZip = Join-Path ([IO.Path]::GetTempPath()) 'alw-adwaita-sans.zip'
      $fontSource = Join-Path ([IO.Path]::GetTempPath()) 'alw-adwaita-sans'
      [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
      Invoke-WebRequest -Uri $fontRelease -OutFile $tmpZip -UseBasicParsing
      Expand-Archive -Path $tmpZip -DestinationPath $fontSource -Force
    } catch {
      Write-Warning "[$component] Could not download the clock font ($($_.Exception.Message)). The clock uses Segoe UI; run again with -FontDir to add Adwaita Sans."
      $fontSource = $null
    }
  }
  if ($fontSource) {
    $missing = @($fontNames.Keys | Where-Object { -not (Test-Path (Join-Path $fontSource $_)) })
    if ($missing) { Write-Warning "[$component] Not found in ${fontSource}: $($missing -join ', '). The clock uses Segoe UI."; $fontSource = $null }
  }
}

# Installing again: undo the earlier install first, so the backup records your original state.
if (Get-AlwLatestManifest -Component $component) { & (Join-Path $PSScriptRoot 'uninstall.ps1') }
Stop-AlwAgent -Name $component -Script 'clock.ps1'
Invoke-AlwInstall -Component $component -Action {
  param($tx)
  foreach ($f in $files.Keys) { Backup-AlwFile $tx -Path (Join-Path $dir $f) }
  foreach ($f in 'config.json', 'positions.json') { Backup-AlwFile $tx -Path (Join-Path $dir $f) }
  $data = Get-AlwDataRoot
  foreach ($f in 'clock-cache.json', 'logs\wallpaper-clock.log', 'logs\wallpaper-clock.log.1') { Backup-AlwFile $tx -Path (Join-Path $data $f) }
  Backup-AlwTask $tx -TaskName $task
  New-Item -ItemType Directory -Force $dir | Out-Null
  foreach ($f in $files.Keys) { Copy-Item (Join-Path $files[$f] $f) (Join-Path $dir $f) -Force }
  foreach ($f in 'config.json', 'positions.json') { Copy-Item (Join-Path $PSScriptRoot $f) (Join-Path $dir $f) -Force }
  if ($fontSource) { foreach ($f in $fontNames.Keys) { Install-AlwUserFont $tx -Path (Join-Path $fontSource $f) -RegName $fontNames[$f] } }
  Register-AlwLogonTask -ScriptPath (Join-Path $dir 'clock.ps1') -TaskName $task -Description 'arch-like-windows: clock on the wallpaper'
  Start-ScheduledTask -TaskName $task   # inside the install: if it cannot start, everything is rolled back
}
Write-Host "[$component] running. Settings: $dir\config.json (formats), $dir\positions.json (fixed positions). Log: $(Join-Path (Get-AlwDataRoot) 'logs\wallpaper-clock.log')"
