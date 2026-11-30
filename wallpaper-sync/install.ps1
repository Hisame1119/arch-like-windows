# Installs wallpaper-sync: wallpaper shuffle with cross-fade, the same picture on the lock screen, and the wallpaper's
# colors in %LOCALAPPDATA%\arch-like-windows\colors.json for the other components.
# No administrator rights needed. Run it signed in to the desktop.
#   -Folder           pictures to shuffle (png, jpg, bmp). Default: Pictures\Wallpapers
#   -IntervalSeconds  time between changes. Default: 300
#   -FadeMs           cross-fade length. Default: 1000
#   -NoLockScreen     leave the lock screen picture alone
param(
  [string]$Folder = (Join-Path ([Environment]::GetFolderPath('MyPictures')) 'Wallpapers'),
  [ValidateRange(10, 86400)][int]$IntervalSeconds = 300,
  [ValidateRange(0, 5000)][int]$FadeMs = 1000,
  [switch]$NoLockScreen
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\common\backup.ps1')
. (Join-Path $PSScriptRoot '..\common\service.ps1')
. (Join-Path $PSScriptRoot 'service.ps1')
$component = 'wallpaper-sync'
$p = Get-WsPaths
if (-not (Test-Path -LiteralPath $Folder)) { Write-Warning "[$component] '$Folder' does not exist yet. The wallpaper stays as it is until you put pictures there." }

# Installing again: undo the earlier install first, so the backup records your original state.
if (Get-AlwLatestManifest -Component $component) { & (Join-Path $PSScriptRoot 'uninstall.ps1') }
Stop-WsAgent   # an older copy may be running
Add-Type -Path (Join-Path $PSScriptRoot '..\common\wallpaper.cs')
$monitors = @([ArchLike.Wallpaper]::GetMonitors())
$original = [ordered]@{
  position = [ArchLike.Wallpaper]::GetPosition()
  monitors = @($monitors | ForEach-Object { [ordered]@{ id = $_.DevicePath; wallpaper = $_.Wallpaper } })
  lockScreen = (Get-WsLockScreenOriginal)
}

$config = [ordered]@{ folder = $Folder; intervalSeconds = $IntervalSeconds; fadeMs = $FadeMs; lockScreen = (-not $NoLockScreen) }

Invoke-AlwInstall -Component $component -Action {
  param($tx)
  foreach ($f in $p.Files) { Backup-AlwFile $tx -Path (Join-Path $p.Dir $f) }
  foreach ($f in $p.Config, $p.State, $p.Colors, $p.Log, "$($p.Log).1") { Backup-AlwFile $tx -Path $f }
  Backup-AlwRegistry $tx -Key 'HKCU:\Control Panel\Desktop' -Name 'AutoColorization'
  Backup-AlwTask $tx -TaskName $p.Task

  New-Item -ItemType Directory -Force $p.Dir | Out-Null
  foreach ($f in $p.Files) {
    $src = Join-Path $PSScriptRoot $f
    if (-not (Test-Path $src)) { $src = Join-Path $PSScriptRoot "..\common\$f" }
    Copy-Item $src (Join-Path $p.Dir $f) -Force
  }
  ConvertTo-Json $config | Set-Content -Path $p.Config -Encoding UTF8
  ConvertTo-Json $original -Depth 5 | Set-Content -Path $p.State -Encoding UTF8
  # Windows picks the accent color from the wallpaper; the colors without matugen come from it.
  Set-ItemProperty 'HKCU:\Control Panel\Desktop' -Name AutoColorization -Value 1 -Type DWord
  Register-AlwLogonTask -ScriptPath (Join-Path $p.Dir 'agent.ps1') -TaskName $p.Task -Description 'arch-like-windows: wallpaper shuffle and colors'
  Start-ScheduledTask -TaskName $p.Task   # inside the install: if it cannot start, everything is rolled back
}
Write-Host "[$component] running. Pictures: $Folder, every $IntervalSeconds s. Log: $($p.Log)"
