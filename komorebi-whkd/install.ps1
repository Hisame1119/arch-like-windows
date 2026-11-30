# Installs the komorebi and whkd configuration, plus a helper that
#  - stops whkd while a game from games.json runs (its hotkeys would reach the game) and starts it again afterwards
#  - colors komorebi's window borders from the wallpaper (focused = primary, others = outline)
# Your current komorebi.json and whkdrc are backed up and come back with uninstall.ps1.
# Needs komorebi and whkd. No administrator rights needed.
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\common\backup.ps1')
. (Join-Path $PSScriptRoot '..\common\service.ps1')
$component = 'komorebi-whkd'
function Find-Exe([string]$name, [string]$fallback) {
  $c = Get-Command $name -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($c) { return $c.Source }
  $p = Join-Path $env:ProgramFiles $fallback
  if (Test-Path $p) { return $p } else { return $null }
}
$komorebic = Find-Exe 'komorebic.exe' 'komorebi\bin\komorebic.exe'
$whkd = Find-Exe 'whkd.exe' 'whkd\bin\whkd.exe'
if (-not $komorebic) { Exit-AlwError "[$component] komorebi is not installed. Install it first:  winget install --id LGUG2Z.komorebi" }
if (-not $whkd) { Exit-AlwError "[$component] whkd is not installed. Install it first:  winget install --id LGUG2Z.whkd" }

# Where komorebi and whkd look for their files (their own defaults when the variables are not set)
$komorebiDir = if ($env:KOMOREBI_CONFIG_HOME) { $env:KOMOREBI_CONFIG_HOME } else { $env:USERPROFILE }
$appsRef = if ($env:KOMOREBI_CONFIG_HOME) { '$Env:KOMOREBI_CONFIG_HOME/applications.json' } else { '$Env:USERPROFILE/applications.json' }
$whkdDir = if ($env:WHKD_CONFIG_HOME) { $env:WHKD_CONFIG_HOME } else { Join-Path $env:USERPROFILE '.config' }
$dir = Join-Path (Get-AlwDataRoot) $component
$task = 'arch-like-windows-komorebi-whkd'
$helper = [ordered]@{ 'watcher.ps1' = 'watcher.ps1'; 'palette.cs' = '..\common\palette.cs'; 'colors-common.ps1' = '..\common\colors.ps1'; 'games.json' = 'games.json' }
$apps = Join-Path $komorebiDir 'applications.json'

# Installing again: undo the earlier install first, so the backup records your original state.
if (Get-AlwLatestManifest -Component $component) { & (Join-Path $PSScriptRoot 'uninstall.ps1') }
Stop-AlwAgent -Name $component -Script 'watcher.ps1'
Invoke-AlwInstall -Component $component -Action {
  param($tx)
  Backup-AlwFile $tx -Path (Join-Path $komorebiDir 'komorebi.json')
  Backup-AlwFile $tx -Path (Join-Path $whkdDir 'whkdrc')
  Backup-AlwFile $tx -Path $apps
  foreach ($f in $helper.Keys) { Backup-AlwFile $tx -Path (Join-Path $dir $f) }
  foreach ($f in 'logs\komorebi-whkd.log', 'logs\komorebi-whkd.log.1') { Backup-AlwFile $tx -Path (Join-Path (Get-AlwDataRoot) $f) }
  Backup-AlwTask $tx -TaskName $task
  New-Item -ItemType Directory -Force $komorebiDir, $whkdDir, $dir | Out-Null
  $json = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'komorebi.json')).Replace('__APPLICATIONS_JSON__', $appsRef)
  [IO.File]::WriteAllText((Join-Path $komorebiDir 'komorebi.json'), $json, (New-Object Text.UTF8Encoding $false))
  Copy-Item (Join-Path $PSScriptRoot 'whkdrc') (Join-Path $whkdDir 'whkdrc') -Force
  foreach ($f in $helper.Keys) { Copy-Item (Join-Path $PSScriptRoot $helper[$f]) (Join-Path $dir $f) -Force }
  if (-not (Test-Path $apps)) {
    # komorebi's community list of application rules; fetched once, like "komorebic fetch-asc"
    try {
      [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
      Invoke-WebRequest -UseBasicParsing -Uri 'https://raw.githubusercontent.com/LGUG2Z/komorebi-application-specific-configuration/master/applications.json' -OutFile $apps
    } catch { Write-Warning "[$component] Could not download applications.json ($($_.Exception.Message)). Run 'komorebic fetch-asc' later." }
  }
  Register-AlwLogonTask -ScriptPath (Join-Path $dir 'watcher.ps1') -TaskName $task -Description 'arch-like-windows: whkd game guard and komorebi border colors'
  Start-ScheduledTask -TaskName $task   # inside the install: if it cannot start, everything is rolled back
}
if (Get-Process komorebi -ErrorAction SilentlyContinue) { & $komorebic reload-configuration | Out-Null; Write-Host "[$component] komorebi reloaded." }
else { Write-Host "[$component] Start komorebi with: komorebic start --whkd   (or use tweaks\autostart)" }
if (Get-Process whkd -ErrorAction SilentlyContinue) { Get-Process whkd | Stop-Process -Force; Start-Process $whkd -WindowStyle Hidden; Write-Host "[$component] whkd restarted." }
Write-Host "[$component] installed. Games list: $dir\games.json"
