# Installs the full YASB setup (config.yaml, styles) into your YASB config folder and a small helper that keeps the
# bar colors in step with the wallpaper. Your current YASB files are backed up and come back with uninstall.ps1.
# Needs YASB and JetBrainsMono Nerd Font. No administrator rights needed.
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\common\backup.ps1')
. (Join-Path $PSScriptRoot '..\common\service.ps1')
$component = 'yasb-bar'
$yasb = Get-Command yasb.exe -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty Source
if (-not $yasb -and (Test-Path (Join-Path $env:ProgramFiles 'YASB\yasb.exe'))) { $yasb = Join-Path $env:ProgramFiles 'YASB\yasb.exe' }
if (-not $yasb) { Exit-AlwError "[$component] YASB is not installed. Install it first:  winget install --id AmN.yasb" }
$fonts = @(foreach ($k in 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Fonts', 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Fonts') {
    if (Test-Path $k) { (Get-Item $k).Property | Where-Object { ($_ -replace '\s', '') -match '^JetBrainsMono(NerdFont|NF)' } } })
if (-not $fonts) { Write-Warning "[$component] JetBrainsMono Nerd Font is not installed; icons will be missing. Get it from https://www.nerdfonts.com/font-downloads" }

$yasbDir = if ($env:YASB_CONFIG_HOME) { $env:YASB_CONFIG_HOME } else { Join-Path $env:USERPROFILE '.config\yasb' }
$dir = Join-Path (Get-AlwDataRoot) $component
$task = 'arch-like-windows-yasb-bar'
# Order matters: the parts first and styles.css last, so YASB (which reloads on every change) never imports a missing file.
# Uninstall restores in reverse: styles.css first, then the parts.
$configFiles = @(Get-ChildItem (Join-Path $PSScriptRoot 'styles') -Filter *.css | ForEach-Object { "styles\$($_.Name)" }) + @('accent.css', 'config.yaml', 'styles.css')
$helper = @{ 'colors.ps1' = $PSScriptRoot; 'palette.cs' = (Join-Path $PSScriptRoot '..\common'); 'colors-common.ps1' = (Join-Path $PSScriptRoot '..\common') }

# Installing again: undo the earlier install first, so the backup records your original state.
if (Get-AlwLatestManifest -Component $component) { & (Join-Path $PSScriptRoot 'uninstall.ps1') }
Stop-AlwAgent -Name $component -Script 'colors.ps1'
Invoke-AlwInstall -Component $component -Action {
  param($tx)
  foreach ($f in $configFiles) { Backup-AlwFile $tx -Path (Join-Path $yasbDir $f) }
  foreach ($f in $helper.Keys) { Backup-AlwFile $tx -Path (Join-Path $dir $f) }
  foreach ($f in 'logs\yasb-bar.log', 'logs\yasb-bar.log.1') { Backup-AlwFile $tx -Path (Join-Path (Get-AlwDataRoot) $f) }
  Backup-AlwTask $tx -TaskName $task
  New-Item -ItemType Directory -Force (Join-Path $yasbDir 'styles'), $dir | Out-Null
  foreach ($f in $configFiles) { Copy-Item (Join-Path $PSScriptRoot $f) (Join-Path $yasbDir $f) -Force }
  foreach ($f in $helper.Keys) { $src = if ($f -eq 'colors-common.ps1') { 'colors.ps1' } else { $f }; Copy-Item (Join-Path $helper[$f] $src) (Join-Path $dir $f) -Force }
  Register-AlwLogonTask -ScriptPath (Join-Path $dir 'colors.ps1') -TaskName $task -Description 'arch-like-windows: YASB colors from the wallpaper'
  Start-ScheduledTask -TaskName $task   # inside the install: if it cannot start, everything is rolled back
}
$yasbc = Join-Path (Split-Path $yasb) 'yasbc.exe'
if ((Get-Process yasb -ErrorAction SilentlyContinue) -and (Test-Path $yasbc)) { & $yasbc reload | Out-Null; Write-Host "[$component] YASB reloaded." }
else { Write-Host "[$component] Start YASB to see the bar (or use tweaks\autostart)." }
Write-Host "[$component] installed into $yasbDir"
