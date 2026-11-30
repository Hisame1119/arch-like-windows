# Windows Terminal like the kitty terminal on the Arch desktop: PowerShell 7 as the default profile,
# ComicShannsMono Nerd Font 12, 70% opacity with acrylic, a fixed One Dark style scheme and a block cursor.
# Only these keys are changed; their old values are saved so uninstall.ps1 can put exactly them back.
# Runs with PowerShell 7 (re-launches itself in pwsh when started from Windows PowerShell). No administrator rights needed.
param([string]$FontFace = 'ComicShannsMono Nerd Font', [switch]$DryRun)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\..\common\backup.ps1')
. (Join-Path $PSScriptRoot 'terminal.ps1')
$component = 'tweaks-terminal'
if ($PSVersionTable.PSVersion.Major -lt 7) {
  if (-not (Get-Command pwsh -ErrorAction SilentlyContinue)) { Exit-AlwError "[$component] PowerShell 7 is needed:  winget install --id Microsoft.PowerShell" }
  $a = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $PSCommandPath, '-FontFace', $FontFace)
  if ($DryRun) { $a += '-DryRun' }
  & pwsh @a; exit $LASTEXITCODE
}
$path = Get-AlwTerminalSettingsPath
if (-not $path) { Exit-AlwError "[$component] Windows Terminal settings not found. Install and open Windows Terminal once:  winget install --id Microsoft.WindowsTerminal" }
if (-not (Test-AlwFontInstalled $FontFace)) {
  Write-Warning "[$component] Font '$FontFace' is not installed; using 'Cascadia Mono'. Get ComicShannsMono from https://www.nerdfonts.com/font-downloads and run again."
  $FontFace = 'Cascadia Mono'
}
# Installing again: undo the earlier install first, so the backup records your original state.
if (Get-AlwLatestManifest -Component $component) { & (Join-Path $PSScriptRoot 'uninstall.ps1') }
$settings = Read-AlwTerminalSettings $path
$pwshProfile = $settings.profiles.list | Where-Object { $_.source -eq 'Windows.Terminal.PowershellCore' } | Select-Object -First 1
if (-not $pwshProfile) { Exit-AlwError "[$component] No PowerShell 7 profile in Windows Terminal. Install PowerShell 7, open Windows Terminal once, then run again." }
$state = Get-AlwTerminalStatePath
if ($DryRun) {
  $plan = Get-AlwTerminalChange -PwshGuid $pwshProfile.guid -FontFace $FontFace
  $plan.Keys | ForEach-Object { "{0} -> {1}" -f $_, ($plan[$_] | ConvertTo-Json -Compress -Depth 8) }
  'dry-run: nothing written'; return
}
Invoke-AlwInstall -Component $component -Action {
  param($tx)
  Backup-AlwFile $tx -Path $state
  Copy-Item $path (Join-Path $tx.Dir 'settings.json.orig')   # safety copy only; uninstall restores the changed keys
  $before = Get-AlwTerminalValues $settings
  New-Item -ItemType Directory -Force (Split-Path $state) | Out-Null
  ConvertTo-Json $before -Depth 16 | Set-Content -Path $state -Encoding UTF8
  $change = Get-AlwTerminalChange -PwshGuid $pwshProfile.guid -FontFace $FontFace
  Set-AlwTerminalValues -Settings $settings -Values $change
  Write-AlwTerminalSettings -Path $path -Settings $settings
}
Write-Host "[$component] default profile: $($pwshProfile.name), font: $FontFace, scheme: $(Get-AlwTerminalSchemeName)"
