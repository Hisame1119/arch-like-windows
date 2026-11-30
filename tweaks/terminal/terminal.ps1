# Helpers for the Windows Terminal tweak (PowerShell 7).
function Get-AlwTerminalSchemeName { 'Arch kitty' }
function Get-AlwTerminalStatePath { Join-Path (Get-AlwDataRoot) 'tweaks\terminal.json' }

function Get-AlwTerminalSettingsPath {
  if ($env:ALW_TERMINAL_SETTINGS) { return $env:ALW_TERMINAL_SETTINGS }   # tests use a copy
  $pkg = Get-Item (Join-Path $env:LOCALAPPDATA 'Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe') -ErrorAction SilentlyContinue
  if (-not $pkg) { return $null }
  $p = Join-Path $pkg.FullName 'LocalState\settings.json'
  if (Test-Path $p) { return $p } else { return $null }
}

function Test-AlwFontInstalled {
  param([string]$Face)
  # Fonts are registered under their file name ("ComicShannsMonoNerdFont-Regular (OpenType)") or their face name, so compare without spaces.
  $want = ($Face -replace '\s', '').ToLowerInvariant()
  foreach ($k in 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Fonts', 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Fonts') {
    if ((Test-Path $k) -and ((Get-Item $k).Property | Where-Object { ($_ -replace '\s', '').ToLowerInvariant().StartsWith($want) })) { return $true }
  }
  return $false
}

function Read-AlwTerminalSettings { param([string]$Path) Get-Content $Path -Raw | ConvertFrom-Json -AsHashtable -Depth 64 }

function Write-AlwTerminalSettings {
  param([string]$Path, $Settings)
  $tmp = "$Path.alw-tmp"
  [IO.File]::WriteAllText($tmp, ($Settings | ConvertTo-Json -Depth 64), (New-Object Text.UTF8Encoding $false))
  Move-Item $tmp $Path -Force
}

# The keys this tweak owns: defaultProfile, profiles.defaults.<key>, and one entry in schemes.
$script:AlwTerminalDefaultsKeys = 'font', 'opacity', 'useAcrylic', 'colorScheme', 'cursorShape'

function Get-AlwTerminalValues {
  param($Settings)
  $d = if ($Settings.profiles.ContainsKey('defaults')) { $Settings.profiles.defaults } else { $null }
  $v = [ordered]@{ defaultProfile = @{ present = $Settings.ContainsKey('defaultProfile'); value = $Settings.defaultProfile } }
  foreach ($k in $script:AlwTerminalDefaultsKeys) {
    $has = ($null -ne $d -and $d.ContainsKey($k))
    $v["defaults.$k"] = @{ present = $has; value = $(if ($has) { $d[$k] } else { $null }) }
  }
  $scheme = @($Settings.schemes | Where-Object { $_.name -eq (Get-AlwTerminalSchemeName) }) | Select-Object -First 1
  $v['scheme'] = @{ present = ($null -ne $scheme); value = $scheme }
  return $v
}

function Set-AlwTerminalValues {
  param($Settings, $Values)
  foreach ($key in @($Values.Keys)) {
    $e = $Values[$key]
    if ($key -eq 'defaultProfile') {
      if ($e.present) { $Settings.defaultProfile = $e.value } else { $Settings.Remove('defaultProfile') }
    } elseif ($key -like 'defaults.*') {
      $k = $key.Substring(9)
      if (-not $Settings.profiles.ContainsKey('defaults') -or $null -eq $Settings.profiles.defaults) { $Settings.profiles.defaults = [ordered]@{} }
      if ($e.present) { $Settings.profiles.defaults[$k] = $e.value } else { $Settings.profiles.defaults.Remove($k) }
    } elseif ($key -eq 'scheme') {
      $others = @($Settings.schemes | Where-Object { $_.name -ne (Get-AlwTerminalSchemeName) })
      # Assign inside the branches: an if-expression would unroll a one-element array into a single object.
      if ($e.present) { $Settings.schemes = [object[]]($others + $e.value) } else { $Settings.schemes = [object[]]$others }
    }
  }
}

function Get-AlwTerminalChange {
  param([string]$PwshGuid, [string]$FontFace)
  $scheme = [ordered]@{
    name = Get-AlwTerminalSchemeName
    background = '#282C34'; foreground = '#DCDFE4'; cursorColor = '#FFFFFF'; selectionBackground = '#FFFFFF'
    black = '#001B26'; red = '#E06C75'; green = '#98C379'; yellow = '#E5C07B'; blue = '#61AFEF'; purple = '#C678DD'; cyan = '#56B6C2'; white = '#DCDFE4'
    brightBlack = '#5A6374'; brightRed = '#E06C75'; brightGreen = '#98C379'; brightYellow = '#E5C07B'; brightBlue = '#61AFEF'; brightPurple = '#C678DD'; brightCyan = '#56B6C2'; brightWhite = '#DCDFE4'
  }
  return [ordered]@{
    defaultProfile         = @{ present = $true; value = $PwshGuid }
    'defaults.font'        = @{ present = $true; value = [ordered]@{ face = $FontFace; size = 12 } }
    'defaults.opacity'     = @{ present = $true; value = 70 }
    'defaults.useAcrylic'  = @{ present = $true; value = $true }
    'defaults.colorScheme' = @{ present = $true; value = (Get-AlwTerminalSchemeName) }
    'defaults.cursorShape' = @{ present = $true; value = 'filledBox' }
    scheme                 = @{ present = $true; value = $scheme }
  }
}
