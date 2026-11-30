# Shared by install.ps1: writes overrides.json into the Start Menu Styler settings (HKLM) and reloads the Start menu.
function Get-SmsModKey { param([string]$ModId) return "HKLM:\SOFTWARE\Windhawk\Engine\Mods\$ModId" }

function Assert-SmsReady {
  param([string]$ModId)
  if (-not (Test-Path 'HKLM:\SOFTWARE\Windhawk')) {
    Exit-AlwError "[start-menu-raycast-fix] Windhawk is not installed. Install it first:  winget install --id RamenSoftware.Windhawk"
  }
  $mod = Get-SmsModKey $ModId
  if (-not (Test-Path "$mod\Settings")) {
    Exit-AlwError "[start-menu-raycast-fix] The Windhawk mod 'Windows 11 Start Menu Styler' ($ModId) is not installed. Open Windhawk, search for 'Start Menu Styler', install it, then run this script again."
  }
  $version = (Get-ItemProperty $mod).Version
  if ($version -ne '1.8') { Write-Warning "[start-menu-raycast-fix] Tested with Start Menu Styler 1.8; you have $version. The result may differ." }
}

function Set-SmsSettings {
  param([string]$ModId, $Config)
  $k = "$(Get-SmsModKey $ModId)\Settings"
  (Get-Item $k).Property | Where-Object { $_ -like 'controlStyles*' -or $_ -like 'webContentStyles*' -or $_ -like 'styleConstants*' } |
    ForEach-Object { Remove-ItemProperty $k -Name $_ }
  $put = {
    param($prefix, $list)
    if (-not $list -or @($list).Count -eq 0) {
      Set-ItemProperty $k -Name "$prefix[0].target" -Value ''; Set-ItemProperty $k -Name "$prefix[0].styles[0]" -Value ''; return
    }
    $i = 0
    foreach ($e in $list) {
      Set-ItemProperty $k -Name "$prefix[$i].target" -Value $e.target
      $j = 0; foreach ($s in $e.styles) { Set-ItemProperty $k -Name "$prefix[$i].styles[$j]" -Value $s; $j++ }
      $i++
    }
  }
  Set-ItemProperty $k -Name 'theme' -Value $Config.theme
  & $put 'controlStyles' $Config.controlStyles
  & $put 'webContentStyles' $Config.webContentStyles
  $c = @($Config.styleConstants)
  if ($c.Count -eq 0) { Set-ItemProperty $k -Name 'styleConstants[0]' -Value '' }
  else { for ($i = 0; $i -lt $c.Count; $i++) { Set-ItemProperty $k -Name "styleConstants[$i]" -Value $c[$i] } }
}

function Update-SmsMod {
  # Tells Windhawk the settings changed, and restarts the Start menu and search hosts so they load them.
  param([string]$ModId)
  $now = [int][double]::Parse((Get-Date -UFormat %s))
  Set-ItemProperty (Get-SmsModKey $ModId) -Name SettingsChangeTime -Value $now
  Stop-Process -Name SearchHost, StartMenuExperienceHost -Force -ErrorAction SilentlyContinue
}
