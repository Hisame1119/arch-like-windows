# Tests for common/backup.ps1. Windows only (registry, scheduled tasks, fonts). No Pester needed.
# Everything happens in a temp folder, HKCU:\Software\arch-like-windows-test and the task \arch-like-windows-test\.
# Usage: powershell -NoProfile -ExecutionPolicy Bypass -File tests\common\backup.Tests.ps1
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\..\common\backup.ps1')

$script:failed = 0
function Assert($cond, [string]$msg) {
  if ($cond) { Write-Host "  ok   $msg" } else { Write-Host "  FAIL $msg" -ForegroundColor Red; $script:failed++ }
}
function Get-RegState($key, $name) {
  if (-not (Test-Path $key)) { return 'no-key' }
  $i = Get-Item $key
  if ($i.GetValueNames() -notcontains $name) { return 'absent' }
  $v = $i.GetValue($name, $null, 'DoNotExpandEnvironmentNames')
  if ($v -is [array]) { $v = ($v | ForEach-Object { $_ }) -join ',' }
  return ('{0}:{1}' -f $i.GetValueKind($name), $v)
}

$tmp = Join-Path ([IO.Path]::GetTempPath()) ('alw-test-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Path $tmp | Out-Null
$env:ALW_DATA_ROOT = Join-Path $tmp 'data'
$regKey = 'HKCU:\Software\arch-like-windows-test'
$taskPath = '\arch-like-windows-test\'
$fontFile = 'alw-test-dummy.ttf'
$fontReg = 'ALW Test Dummy (TrueType)'

try {
  # --- setup: original state ---
  New-Item -Path $regKey -Force | Out-Null
  New-ItemProperty -Path $regKey -Name 'Dw' -Value -1 -PropertyType DWord -Force | Out-Null          # 0xFFFFFFFF
  New-ItemProperty -Path $regKey -Name 'Qw' -Value ([int64]-2) -PropertyType QWord -Force | Out-Null
  New-ItemProperty -Path $regKey -Name 'Str' -Value 'hello' -PropertyType String -Force | Out-Null
  New-ItemProperty -Path $regKey -Name 'Exp' -Value '%TEMP%\x' -PropertyType ExpandString -Force | Out-Null
  New-ItemProperty -Path $regKey -Name 'Multi' -Value @('a', 'b') -PropertyType MultiString -Force | Out-Null
  New-ItemProperty -Path $regKey -Name 'Bin' -Value ([byte[]](1, 2, 255)) -PropertyType Binary -Force | Out-Null
  $existing = Join-Path $tmp 'existing.txt'; Set-Content -Path $existing -Value 'original' -NoNewline
  $newFile = Join-Path $tmp 'newdir\new.txt'
  $taskAction = New-ScheduledTaskAction -Execute 'cmd.exe' -Argument '/c exit 0'
  Register-ScheduledTask -TaskName 'kept' -TaskPath $taskPath -Action $taskAction -Description 'original' | Out-Null
  $before = @{}
  foreach ($n in 'Dw', 'Qw', 'Str', 'Exp', 'Multi', 'Bin', 'New') { $before[$n] = Get-RegState $regKey $n }
  $before['SubKey'] = Get-RegState "$regKey\Sub" 'X'

  Write-Host 'case 1: install succeeds, uninstall restores everything'
  Invoke-AlwInstall -Component 'test' -Action {
    param($tx)
    foreach ($n in 'Dw', 'Qw', 'Str', 'Exp', 'Multi', 'Bin', 'New') { Backup-AlwRegistry $tx -Key $regKey -Name $n }
    Backup-AlwRegistry $tx -Key "$regKey\Sub" -Name 'X'
    Set-ItemProperty $regKey -Name 'Dw' -Value 5; Set-ItemProperty $regKey -Name 'Str' -Value 'changed'
    Remove-ItemProperty $regKey -Name 'Bin'; New-ItemProperty $regKey -Name 'New' -Value 1 -PropertyType DWord | Out-Null
    New-Item "$regKey\Sub" -Force | Out-Null; New-ItemProperty "$regKey\Sub" -Name 'X' -Value 'y' | Out-Null
    Backup-AlwFile $tx -Path $existing; Backup-AlwFile $tx -Path $newFile
    Backup-AlwRegistry $tx -Key $regKey -Name 'Str'   # duplicate record must be ignored
    Set-Content $existing 'changed'; New-Item -ItemType Directory (Split-Path $newFile) | Out-Null; Set-Content $newFile 'x'
    Backup-AlwTask $tx -TaskName 'kept' -TaskPath $taskPath; Backup-AlwTask $tx -TaskName 'added' -TaskPath $taskPath
    Set-ScheduledTask -TaskName 'kept' -TaskPath $taskPath -Action (New-ScheduledTaskAction -Execute 'notepad.exe') | Out-Null
    Register-ScheduledTask -TaskName 'added' -TaskPath $taskPath -Action $taskAction | Out-Null
    Backup-AlwFont $tx -FileName $fontFile -RegName $fontReg
    $p = Get-AlwUserFontPaths $fontFile
    New-Item -ItemType Directory -Force $p.Dir | Out-Null
    Set-Content -Path $p.File -Value 'not a real font'
    Set-ItemProperty $p.RegKey -Name $fontReg -Value $p.File
  }
  $m = Get-AlwLatestManifest -Component 'test'
  Assert ($null -ne $m) 'manifest is marked complete'
  $mj = Read-AlwManifest $m
  Assert (@($mj.entries).Count -eq 13) "13 entries recorded, duplicate ignored (got $(@($mj.entries).Count))"
  Assert ((Get-RegState $regKey 'Dw') -eq 'DWord:5') 'change applied'
  Invoke-AlwUninstall -Component 'test' | Out-Null
  foreach ($n in $before.Keys) {
    $now = if ($n -eq 'SubKey') { Get-RegState "$regKey\Sub" 'X' } else { Get-RegState $regKey $n }
    Assert ($now -eq $before[$n]) "registry $n restored ($($before[$n]) / now $now)"
  }
  Assert ((Get-Content $existing -Raw) -eq 'original') 'existing file restored'
  Assert (-not (Test-Path (Split-Path $newFile))) 'created file and its new folder removed'
  $kept = Get-ScheduledTask -TaskName 'kept' -TaskPath $taskPath -ErrorAction SilentlyContinue
  Assert ($kept -and $kept.Actions[0].Execute -eq 'cmd.exe' -and $kept.Description -eq 'original') 'existing task restored'
  Assert (-not (Get-ScheduledTask -TaskName 'added' -TaskPath $taskPath -ErrorAction SilentlyContinue)) 'added task removed'
  $p = Get-AlwUserFontPaths $fontFile
  Assert (-not (Test-Path $p.File)) 'added font file removed'
  Assert ((Get-RegState $p.RegKey $fontReg) -eq 'absent') 'added font registration removed'
  Assert ((Read-AlwManifest $m).state -eq 'undone') 'manifest marked undone'
  Assert ($null -eq (Get-AlwLatestManifest -Component 'test')) 'no applied manifest left'

  Write-Host 'case 2: failure in the middle rolls back what was changed'
  $threw = $false
  try {
    Invoke-AlwInstall -Component 'test' -Action {
      param($tx)
      Backup-AlwRegistry $tx -Key $regKey -Name 'Str'; Set-ItemProperty $regKey -Name 'Str' -Value 'half'
      Backup-AlwFile $tx -Path $existing; Set-Content $existing 'half'
      throw 'simulated failure'
    } 3>$null
  } catch { $threw = ($_.Exception.Message -eq 'simulated failure') }
  Assert $threw 'original error is rethrown'
  Assert ((Get-RegState $regKey 'Str') -eq $before['Str']) 'registry rolled back'
  Assert ((Get-Content $existing -Raw) -eq 'original') 'file rolled back'
  Assert ($null -eq (Get-AlwLatestManifest -Component 'test')) 'failed install is not uninstallable'

  Write-Host 'case 3: installing twice keeps the true original'
  foreach ($v in 'first', 'second') {
    Invoke-AlwInstall -Component 'test' -Action { param($tx) Backup-AlwRegistry $tx -Key $regKey -Name 'Str'; Set-ItemProperty $regKey -Name 'Str' -Value $v } | Out-Null
  }
  Assert ((Get-RegState $regKey 'Str') -eq 'String:second') 'second install applied'
  Invoke-AlwUninstall -Component 'test' | Out-Null
  Assert ((Get-RegState $regKey 'Str') -eq $before['Str']) 'one uninstall returns to the original'
  Assert ($null -eq (Get-AlwLatestManifest -Component 'test')) 'nothing left to uninstall'

  Write-Host 'case 4: a whole registry key (values and subkeys) comes back exactly'
  $tree = "$regKey\Tree"
  New-Item "$tree\Child" -Force | Out-Null
  New-ItemProperty $tree -Name 'a[0].b' -Value 'x' | Out-Null
  New-ItemProperty "$tree\Child" -Name 'n' -Value 7 -PropertyType DWord | Out-Null
  $exportBefore = Join-Path $tmp 'before.reg'; $exportAfter = Join-Path $tmp 'after.reg'
  & reg.exe export ($tree -replace '^HKCU:', 'HKCU') $exportBefore /y | Out-Null
  Invoke-AlwInstall -Component 'test' -Action {
    param($tx)
    Backup-AlwRegistryKey $tx -Key $tree
    Backup-AlwRegistryKey $tx -Key "$regKey\NewTree"
    Remove-ItemProperty $tree -Name 'a[0].b'; New-ItemProperty $tree -Name 'added' -Value 'y' | Out-Null
    Remove-Item "$tree\Child" -Recurse; New-Item "$tree\Other" | Out-Null
    New-Item "$regKey\NewTree" | Out-Null
  } | Out-Null
  Invoke-AlwUninstall -Component 'test' | Out-Null
  & reg.exe export ($tree -replace '^HKCU:', 'HKCU') $exportAfter /y | Out-Null
  Assert ((Get-Content $exportBefore -Raw) -eq (Get-Content $exportAfter -Raw)) 'key export identical after uninstall'
  Assert (-not (Test-Path "$regKey\NewTree")) 'key that did not exist is removed'
  Assert (@(Get-ChildItem (Split-Path (Get-ChildItem (Join-Path $env:ALW_DATA_ROOT 'backup\test') -Recurse -Filter manifest.json | Sort-Object FullName | Select-Object -Last 1).FullName) -Recurse -Filter 'before-restore-*.reg').Count -ge 1) 'the key as it was before the restore is kept as a .reg'

  Write-Host 'case 5: uninstall with nothing installed'
  Assert ($null -eq (Invoke-AlwUninstall -Component 'never-installed')) 'returns without error'
} finally {
  Get-ScheduledTask -TaskPath $taskPath -ErrorAction SilentlyContinue | Unregister-ScheduledTask -Confirm:$false
  $sched = New-Object -ComObject Schedule.Service; $sched.Connect()
  try { $sched.GetFolder('\').DeleteFolder('arch-like-windows-test', 0) } catch { Write-Verbose 'task folder already gone' }
  Remove-Item $regKey -Recurse -Force -ErrorAction SilentlyContinue
  $p = Get-AlwUserFontPaths $fontFile
  Remove-Item $p.File -Force -ErrorAction SilentlyContinue
  Remove-ItemProperty $p.RegKey -Name $fontReg -ErrorAction SilentlyContinue
  Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
  Remove-Item Env:\ALW_DATA_ROOT -ErrorAction SilentlyContinue
}

if ($script:failed) { Write-Host "$script:failed test(s) failed" -ForegroundColor Red; exit 1 }
Write-Host 'all tests passed'; exit 0
