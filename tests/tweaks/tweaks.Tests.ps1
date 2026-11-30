# Tests for tweaks/* on a Windows PC. Run as administrator over ssh; parts that need the desktop session
# (window shadow, not elevated) go through Invoke-InUserSession. Every tweak is installed and uninstalled,
# and the values afterwards must equal the values before.
$ErrorActionPreference = 'Stop'
$root = Join-Path $PSScriptRoot '..\..'
. (Join-Path $root 'common\backup.ps1')
. (Join-Path $PSScriptRoot '..\lib\Invoke-InUserSession.ps1')
$tw = Join-Path $root 'tweaks'
$failed = 0
function Assert($cond, $msg) { if ($cond) { Write-Host "  ok   $msg" } else { Write-Host "  FAIL $msg" -ForegroundColor Red; $script:failed++ } }
function Invoke-Ps([string]$file, [string[]]$a = @()) { $ErrorActionPreference = 'Continue'; $o = & powershell -NoProfile -ExecutionPolicy Bypass -File $file @a 2>&1 | Out-String; [pscustomobject]@{ Code = $LASTEXITCODE; Out = $o } }
function Get-Values([string]$key, [string[]]$names) {
  ($names | ForEach-Object {
    $v = if (Test-Path $key) { (Get-Item $key).GetValue($_, '<absent>') } else { '<no key>' }
    "$_=$v"
  }) -join ';'
}
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('alw-tweaks-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory $tmp | Out-Null
try {
  Write-Host 'lockscreen'
  $sys = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System'; $sysNames = 'DisableLogonBackgroundImage', 'DisableAcrylicBackgroundOnLogon'
  $cdm = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; $cdmNames = 'RotatingLockScreenEnabled', 'RotatingLockScreenOverlayEnabled', 'SubscribedContent-338387Enabled'
  $before = (Get-Values $sys $sysNames) + '|' + (Get-Values $cdm $cdmNames)
  $r = Invoke-Ps "$tw\lockscreen\install.ps1"
  Assert ($r.Code -eq 0) 'install exits 0'
  Assert ((Get-Values $sys $sysNames) -eq 'DisableLogonBackgroundImage=<absent>;DisableAcrylicBackgroundOnLogon=1') 'sign-in values set'
  Assert ((Get-Values $cdm $cdmNames) -eq 'RotatingLockScreenEnabled=0;RotatingLockScreenOverlayEnabled=0;SubscribedContent-338387Enabled=0') 'lock screen values set'
  $r = Invoke-Ps "$tw\lockscreen\uninstall.ps1"
  Assert ($r.Code -eq 0 -and ((Get-Values $sys $sysNames) + '|' + (Get-Values $cdm $cdmNames)) -eq $before) "uninstall restores ($before)"
  $r = Invoke-InUserSession -Script "$tw\lockscreen\install.ps1" -Limited
  Assert ($r.ExitCode -eq 1 -and $r.Output -match 'needs administrator rights') 'not elevated: clear message'
  Assert (((Get-Values $sys $sysNames) + '|' + (Get-Values $cdm $cdmNames)) -eq $before) 'not elevated: nothing changed'

  Write-Host 'window-shadow (desktop session, not elevated)'
  $probe = Join-Path $tmp 'shadow-probe.ps1'
  Set-Content $probe -Value @(". '$tw\window-shadow\shadow.ps1'", 'if ($args[0] -eq ''on'') { Set-AlwWindowShadow $true } elseif ($args[0] -eq ''off'') { Set-AlwWindowShadow $false }', 'Write-Output ("shadow=" + (Get-AlwWindowShadow))')
  $orig = (Invoke-InUserSession -Script $probe -Limited).Output.Trim()
  [void](Invoke-InUserSession -Script $probe -Arguments 'on' -Limited)
  $r = Invoke-InUserSession -Script "$tw\window-shadow\install.ps1" -Limited
  Assert ($r.ExitCode -eq 0) 'install exits 0 without administrator rights'
  Assert ((Invoke-InUserSession -Script $probe -Limited).Output.Trim() -eq 'shadow=False') 'shadow is off'
  $r = Invoke-InUserSession -Script "$tw\window-shadow\install.ps1" -Limited
  Assert ($r.ExitCode -eq 0 -and (Invoke-InUserSession -Script $probe -Limited).Output.Trim() -eq 'shadow=False') 'installing again works'
  $r = Invoke-InUserSession -Script "$tw\window-shadow\uninstall.ps1" -Limited
  Assert ($r.ExitCode -eq 0 -and (Invoke-InUserSession -Script $probe -Limited).Output.Trim() -eq 'shadow=True') 'uninstall turns it back on (also after installing twice)'
  [void](Invoke-InUserSession -Script $probe -Arguments $(if ($orig -eq 'shadow=True') { 'on' } else { 'off' }) -Limited)
  Assert ((Invoke-InUserSession -Script $probe -Limited).Output.Trim() -eq $orig) "original setting kept ($orig)"

  Write-Host 'terminal (on a copy of settings.json)'
  $copy = Join-Path $tmp 'settings.json'
  Set-Content $copy -Encoding UTF8 -Value @(
    '// comment kept by the parser test',
    '{ "defaultProfile": "{61c54bbd-c2c6-5271-96e7-009a87ff44bf}",',
    '  "profiles": { "defaults": { "opacity": 90 },',
    '    "list": [ { "guid": "{574e775e-4f2a-5b96-ac1e-a2962a402336}", "name": "PowerShell", "source": "Windows.Terminal.PowershellCore" } ] },',
    '  "schemes": [ { "name": "Mine", "background": "#000000" } ] }'
  )
  $env:ALW_TERMINAL_SETTINGS = $copy
  $semantic = { pwsh -NoProfile -Command "(Get-Content '$copy' -Raw | ConvertFrom-Json -AsHashtable -Depth 64 | ConvertTo-Json -Depth 64 -Compress)" }
  $before = & $semantic
  $r = Invoke-Ps "$tw\terminal\install.ps1"
  Assert ($r.Code -eq 0) "install exits 0 (font fallback is fine: $([bool]($r.Out -match 'Cascadia')))"
  $after = pwsh -NoProfile -Command "Get-Content '$copy' -Raw | ConvertFrom-Json | ConvertTo-Json -Depth 8 -Compress"
  Assert ($after -match '"defaultProfile":"\{574e775e' -and $after -match '"opacity":70' -and $after -match '"name":"Arch kitty"' -and $after -match '"name":"Mine"') 'keys changed, other scheme kept'
  $r = Invoke-Ps "$tw\terminal\install.ps1"
  Assert ($r.Code -eq 0) 'installing again works'
  pwsh -NoProfile -Command "`$s = Get-Content '$copy' -Raw | ConvertFrom-Json -AsHashtable; `$s.newSetting = 1; `$s | ConvertTo-Json -Depth 64 | Set-Content '$copy'"
  $r = Invoke-Ps "$tw\terminal\uninstall.ps1"
  $restored = pwsh -NoProfile -Command "`$s = Get-Content '$copy' -Raw | ConvertFrom-Json -AsHashtable -Depth 64; `$keep = `$s.newSetting; `$s.Remove('newSetting'); (`$s | ConvertTo-Json -Depth 64 -Compress) + '|' + `$keep"
  Assert ($r.Code -eq 0 -and $restored -eq ($before + '|1')) "uninstall restores the owned keys and keeps a later change`n    before:   $before`n    restored: $restored`n    $($r.Out)"
  Remove-Item Env:\ALW_TERMINAL_SETTINGS

  Write-Host 'prompt (real profile; byte-identical after uninstall)'
  . (Join-Path $tw 'prompt\prompt.ps1')
  $pp = Get-AlwPromptPaths
  $hadProfile = Test-Path $pp.Profile
  $bytesBefore = if ($hadProfile) { (Get-FileHash $pp.Profile).Hash } else { '' }
  $r = Invoke-Ps "$tw\prompt\install.ps1"
  Assert ($r.Code -eq 0 -and (Get-Content $pp.Profile -Raw).Contains('arch-like-windows prompt') -and (Test-Path $pp.Theme)) 'block added and theme copied'
  $r2 = Invoke-Ps "$tw\prompt\install.ps1"
  Assert ($r2.Code -eq 0 -and ([regex]::Matches((Get-Content $pp.Profile -Raw), '>>> arch-like-windows prompt').Count -eq 1)) 'installing twice adds one block'
  $r = Invoke-Ps "$tw\prompt\uninstall.ps1"
  $bytesAfter = if (Test-Path $pp.Profile) { (Get-FileHash $pp.Profile).Hash } else { '' }
  Assert ($r.Code -eq 0 -and $bytesAfter -eq $bytesBefore -and -not (Test-Path $pp.Theme)) "profile byte-identical, theme removed (code $($r.Code), same $($bytesAfter -eq $bytesBefore), theme $(Test-Path $pp.Theme))`n    $($r.Out)"

  Write-Host 'autostart'
  $taskName = 'arch-like-windows-autostart'
  $hadTask = [bool](Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue)
  $r = Invoke-Ps "$tw\autostart\install.ps1"
  $t = Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
  Assert ($r.Code -eq 0 -and $t -and $t.Triggers[0].CimClass.CimClassName -eq 'MSFT_TaskLogonTrigger' -and $t.Settings.Priority -eq 4 -and $t.Principal.RunLevel -eq 'Limited') 'log-on task registered (normal priority, not elevated)'
  $vbs = Join-Path (Get-AlwDataRoot) 'autostart\autostart.vbs'
  Assert ((Get-Content $vbs -Raw) -match 'komorebic\.exe"" start --whkd' -and (Get-Content $vbs -Raw) -match 'yasb\.exe') 'script starts komorebi with whkd and YASB'
  $countBefore = @(Get-Process komorebi, yasb -ErrorAction SilentlyContinue).Count
  Start-ScheduledTask -TaskName $taskName; Start-Sleep -Seconds 5
  Assert (@(Get-Process komorebi, yasb -ErrorAction SilentlyContinue).Count -eq $countBefore) "running apps are not started twice ($countBefore processes)"
  $r = Invoke-Ps "$tw\autostart\uninstall.ps1"
  Assert ($r.Code -eq 0 -and [bool](Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue) -eq $hadTask -and -not (Test-Path $vbs)) 'uninstall removes task and script'
} finally {
  Remove-Item Env:\ALW_TERMINAL_SETTINGS -ErrorAction SilentlyContinue
  Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
if ($failed) { Write-Host "$failed test(s) failed" -ForegroundColor Red; exit 1 }
Write-Host 'all tests passed'; exit 0
