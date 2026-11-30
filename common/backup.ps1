# arch-like-windows: shared backup / rollback helpers for every component.
# Dot-source this file from install.ps1 / uninstall.ps1:  . "$PSScriptRoot\..\common\backup.ps1"
# Works on Windows PowerShell 5.1 and PowerShell 7.
#
# Model: before changing anything, record the target's original state in a manifest
#   %LOCALAPPDATA%\arch-like-windows\backup\<component>\<yyyyMMdd-HHmmss>\manifest.json
# Entry kinds: file, registry (one value), regkey (a whole key with its subkeys, via reg.exe export/import),
#   task (scheduled task), font (per-user font).
# Rollback restores entries in reverse order. "absent" targets are removed again.
#
# Typical install.ps1:
#   Invoke-AlwInstall -Component 'tweaks' -Action {
#     param($tx)
#     Backup-AlwRegistry $tx -Key 'HKCU:\Software\Foo' -Name 'Bar'
#     Set-ItemProperty 'HKCU:\Software\Foo' -Name 'Bar' -Value 1 -Type DWord
#   }
# Typical uninstall.ps1:
#   Undo-AlwChange -Manifest (Get-AlwLatestManifest -Component 'tweaks')

Set-StrictMode -Version 2.0

function Get-AlwDataRoot {
  if ($env:ALW_DATA_ROOT) { return $env:ALW_DATA_ROOT }   # tests point this somewhere else
  return (Join-Path $env:LOCALAPPDATA 'arch-like-windows')
}

function Save-AlwManifest {
  param([Parameter(Mandatory)]$Tx)
  $obj = [ordered]@{
    version   = 1
    component = $Tx.Component
    created   = $Tx.Created
    state     = $Tx.State
    entries   = [object[]]$Tx.Entries.ToArray()
  }
  $json = ConvertTo-Json -InputObject $obj -Depth 8
  [IO.File]::WriteAllText($Tx.ManifestPath, $json, (New-Object Text.UTF8Encoding $false))
}

function Start-AlwChange {
  param([Parameter(Mandatory)][ValidatePattern('^[a-z0-9-]+$')][string]$Component)
  $stamp = Get-Date -Format 'yyyyMMdd-HHmmss-fff'
  $dir = Join-Path (Join-Path (Join-Path (Get-AlwDataRoot) 'backup') $Component) $stamp
  New-Item -ItemType Directory -Force -Path (Join-Path $dir 'data') | Out-Null
  $tx = [pscustomobject]@{
    Component    = $Component
    Created      = (Get-Date).ToString('o')
    State        = 'in-progress'
    Dir          = $dir
    ManifestPath = (Join-Path $dir 'manifest.json')
    Entries      = New-Object System.Collections.ArrayList
  }
  Save-AlwManifest $tx
  return $tx
}

function Add-AlwEntry {
  param([Parameter(Mandatory)]$Tx, [Parameter(Mandatory)][hashtable]$Entry)
  # Only the first record of a target counts: a second record would capture an already-changed state.
  foreach ($e in $Tx.Entries) { if ($e.kind -eq $Entry.kind -and $e.id -eq $Entry.id) { return } }
  [void]$Tx.Entries.Add([pscustomobject]$Entry)
  Save-AlwManifest $Tx
}

function New-AlwDataFile {
  param([Parameter(Mandatory)]$Tx, [string]$Extension = '.bin')
  return ('data\{0:D4}{1}' -f $Tx.Entries.Count, $Extension)
}

function Backup-AlwFile {
  param([Parameter(Mandatory)]$Tx, [Parameter(Mandatory)][string]$Path)
  $full = [IO.Path]::GetFullPath($Path)
  $parent = Split-Path $full -Parent
  $entry = @{ kind = 'file'; id = $full.ToLowerInvariant(); path = $full; parentExisted = (Test-Path -LiteralPath $parent -PathType Container) }
  if (Test-Path -LiteralPath $full -PathType Leaf) {
    $rel = New-AlwDataFile $Tx
    Copy-Item -LiteralPath $full -Destination (Join-Path $Tx.Dir $rel) -Force
    $entry.state = 'present'; $entry.copy = $rel
  } elseif (Test-Path -LiteralPath $full) {
    throw "Backup-AlwFile: '$full' is a directory; record files one by one."
  } else {
    $entry.state = 'absent'
  }
  Add-AlwEntry $Tx $entry
}

function ConvertTo-AlwRegData {
  param($Value, [string]$Kind)
  switch ($Kind) {
    'Binary'      { return [Convert]::ToBase64String([byte[]]$Value) }
    'MultiString' { return [object[]]$Value }
    'QWord'       { return [BitConverter]::ToUInt64([BitConverter]::GetBytes([int64]$Value), 0).ToString() }  # string: JSON numbers lose precision above 2^53
    'DWord'       { return [BitConverter]::ToUInt32([BitConverter]::GetBytes([int32]$Value), 0) }
    default       { return [string]$Value }
  }
}

function ConvertFrom-AlwRegData {
  param($Data, [string]$Kind)
  switch ($Kind) {
    'Binary'      { return [byte[]][Convert]::FromBase64String($Data) }
    'MultiString' { return [string[]]@($Data) }
    'QWord'       { return [BitConverter]::ToInt64([BitConverter]::GetBytes([uint64]::Parse([string]$Data)), 0) }
    'DWord'       { return [BitConverter]::ToInt32([BitConverter]::GetBytes([uint32][int64]$Data), 0) }
    default       { return [string]$Data }
  }
}

function Backup-AlwRegistry {
  # Records one value. Use -Name '' for the key's default value.
  param([Parameter(Mandatory)]$Tx, [Parameter(Mandatory)][string]$Key, [Parameter(Mandatory)][AllowEmptyString()][string]$Name)
  $entry = @{ kind = 'registry'; id = ('{0}|{1}' -f $Key, $Name).ToLowerInvariant(); key = $Key; name = $Name; keyExisted = (Test-Path -LiteralPath $Key) }
  $entry.state = 'absent'
  if ($entry.keyExisted) {
    $item = Get-Item -LiteralPath $Key
    if ($item.GetValueNames() -contains $Name) {
      $kind = $item.GetValueKind($Name).ToString()
      $raw = $item.GetValue($Name, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
      $entry.state = 'present'; $entry.valueKind = $kind; $entry.data = ConvertTo-AlwRegData $raw $kind
    }
  }
  Add-AlwEntry $Tx $entry
}

function ConvertTo-AlwRegExePath {
  param([Parameter(Mandatory)][string]$Key)
  $k = $Key -replace '^Registry::', ''
  $k = $k -replace '^HKLM:\\?', 'HKLM\' -replace '^HKCU:\\?', 'HKCU\' -replace '^HKEY_LOCAL_MACHINE\\', 'HKLM\' -replace '^HKEY_CURRENT_USER\\', 'HKCU\'
  if ($k -notmatch '^(HKLM|HKCU)\\') { throw "Unsupported registry key '$Key' (HKLM or HKCU only)" }
  return $k.TrimEnd('\')
}

function Invoke-AlwRegExe {
  param([Parameter(Mandatory)][string[]]$Arguments)
  # reg.exe writes its success message to stderr; with ErrorActionPreference=Stop, PowerShell 5.1 would turn that into an error.
  $ErrorActionPreference = 'Continue'
  $out = (& reg.exe @Arguments 2>&1 | ForEach-Object { "$_" }) -join ' '
  if ($LASTEXITCODE -ne 0) { throw "reg.exe $($Arguments -join ' ') failed: $out" }
}

function Backup-AlwRegistryKey {
  # Records a whole key (values and subkeys). Restore deletes the key and imports the export again.
  param([Parameter(Mandatory)]$Tx, [Parameter(Mandatory)][string]$Key)
  $entry = @{ kind = 'regkey'; id = (ConvertTo-AlwRegExePath $Key).ToLowerInvariant(); key = $Key }
  if (Test-Path -LiteralPath $Key) {
    $rel = New-AlwDataFile $Tx '.reg'
    Invoke-AlwRegExe @('export', (ConvertTo-AlwRegExePath $Key), (Join-Path $Tx.Dir $rel), '/y', '/reg:64')
    $entry.state = 'present'; $entry.export = $rel
  } else {
    $entry.state = 'absent'
  }
  Add-AlwEntry $Tx $entry
}

function Backup-AlwTask {
  param([Parameter(Mandatory)]$Tx, [Parameter(Mandatory)][string]$TaskName, [string]$TaskPath = '\')
  $entry = @{ kind = 'task'; id = ($TaskPath + $TaskName).ToLowerInvariant(); taskName = $TaskName; taskPath = $TaskPath }
  $t = Get-ScheduledTask -TaskName $TaskName -TaskPath $TaskPath -ErrorAction SilentlyContinue
  if ($t) {
    $rel = New-AlwDataFile $Tx '.xml'
    $xml = Export-ScheduledTask -TaskName $TaskName -TaskPath $TaskPath
    [IO.File]::WriteAllText((Join-Path $Tx.Dir $rel), $xml, (New-Object Text.UnicodeEncoding $false, $true))
    $entry.state = 'present'; $entry.xml = $rel; $entry.enabled = ($t.State -ne 'Disabled')
  } else {
    $entry.state = 'absent'
  }
  Add-AlwEntry $Tx $entry
}

function Get-AlwUserFontPaths {
  param([Parameter(Mandatory)][string]$FileName)
  $dir = Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\Fonts'
  return [pscustomobject]@{ Dir = $dir; File = (Join-Path $dir $FileName); RegKey = 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Fonts' }
}

function Backup-AlwFont {
  # Per-user font: the file in %LOCALAPPDATA%\Microsoft\Windows\Fonts and its HKCU registration.
  param([Parameter(Mandatory)]$Tx, [Parameter(Mandatory)][string]$FileName, [Parameter(Mandatory)][string]$RegName)
  $p = Get-AlwUserFontPaths $FileName
  $entry = @{ kind = 'font'; id = $FileName.ToLowerInvariant(); fileName = $FileName; regName = $RegName; file = $p.File }
  if (Test-Path -LiteralPath $p.File -PathType Leaf) {
    $rel = New-AlwDataFile $Tx ([IO.Path]::GetExtension($FileName))
    Copy-Item -LiteralPath $p.File -Destination (Join-Path $Tx.Dir $rel) -Force
    $entry.state = 'present'; $entry.copy = $rel
  } else {
    $entry.state = 'absent'
  }
  $entry.regData = $null
  if (Test-Path -LiteralPath $p.RegKey) {
    $item = Get-Item -LiteralPath $p.RegKey
    if ($item.GetValueNames() -contains $RegName) { $entry.regData = [string]$item.GetValue($RegName) }
  }
  Add-AlwEntry $Tx $entry
}

function Initialize-AlwFontApi {
  if (-not ('AlwFontApi' -as [type])) {
    Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices;
public static class AlwFontApi {
  [DllImport("gdi32.dll", CharSet = CharSet.Unicode)] public static extern int AddFontResource(string path);
  [DllImport("gdi32.dll", CharSet = CharSet.Unicode)] public static extern bool RemoveFontResource(string path);
  [DllImport("user32.dll")] public static extern IntPtr SendMessageTimeout(IntPtr h, uint msg, IntPtr w, IntPtr l, uint flags, uint timeout, out IntPtr result);
  public static void Broadcast() { IntPtr r; SendMessageTimeout((IntPtr)0xffff, 0x001D, IntPtr.Zero, IntPtr.Zero, 2, 2000, out r); }
}
'@
  }
}

function Restore-AlwEntry {
  param([Parameter(Mandatory)]$Entry, [Parameter(Mandatory)][string]$Dir)
  switch ($Entry.kind) {
    'file' {
      if ($Entry.state -eq 'present') {
        $parent = Split-Path $Entry.path -Parent
        if (-not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Force -Path $parent | Out-Null }
        Copy-Item -LiteralPath (Join-Path $Dir $Entry.copy) -Destination $Entry.path -Force
      } else {
        if (Test-Path -LiteralPath $Entry.path) { Remove-Item -LiteralPath $Entry.path -Force }
        $parent = Split-Path $Entry.path -Parent
        if (-not $Entry.parentExisted -and (Test-Path -LiteralPath $parent) -and -not (Get-ChildItem -LiteralPath $parent -Force)) {
          Remove-Item -LiteralPath $parent -Force
        }
      }
    }
    'registry' {
      if ($Entry.state -eq 'present') {
        if (-not (Test-Path -LiteralPath $Entry.key)) { New-Item -Path $Entry.key -Force | Out-Null }
        $value = ConvertFrom-AlwRegData $Entry.data $Entry.valueKind
        New-ItemProperty -LiteralPath $Entry.key -Name $Entry.name -Value $value -PropertyType $Entry.valueKind -Force | Out-Null
      } elseif (Test-Path -LiteralPath $Entry.key) {
        $item = Get-Item -LiteralPath $Entry.key
        if ($item.GetValueNames() -contains $Entry.name) { Remove-ItemProperty -LiteralPath $Entry.key -Name $Entry.name -Force }
        if (-not $Entry.keyExisted) {
          $item = Get-Item -LiteralPath $Entry.key
          if ($item.ValueCount -eq 0 -and $item.SubKeyCount -eq 0) { Remove-Item -LiteralPath $Entry.key -Force }
        }
      }
    }
    'regkey' {
      if (Test-Path -LiteralPath $Entry.key) {
        # Keep the key as it is now (with any later changes) next to the backup before replacing it.
        $now = Join-Path $Dir ('data\before-restore-{0}.reg' -f (Get-Date -Format 'yyyyMMdd-HHmmss'))
        Invoke-AlwRegExe @('export', (ConvertTo-AlwRegExePath $Entry.key), $now, '/y', '/reg:64')
        Write-Host "  settings before the restore saved to $now"
        Remove-Item -LiteralPath $Entry.key -Recurse -Force
      }
      if ($Entry.state -eq 'present') { Invoke-AlwRegExe @('import', (Join-Path $Dir $Entry.export), '/reg:64') }
    }
    'task' {
      $cur = Get-ScheduledTask -TaskName $Entry.taskName -TaskPath $Entry.taskPath -ErrorAction SilentlyContinue
      if ($cur) { Unregister-ScheduledTask -TaskName $Entry.taskName -TaskPath $Entry.taskPath -Confirm:$false }
      if ($Entry.state -eq 'present') {
        $xml = [IO.File]::ReadAllText((Join-Path $Dir $Entry.xml))
        Register-ScheduledTask -TaskName $Entry.taskName -TaskPath $Entry.taskPath -Xml $xml -Force | Out-Null
        if (-not $Entry.enabled) { Disable-ScheduledTask -TaskName $Entry.taskName -TaskPath $Entry.taskPath | Out-Null }
      }
    }
    'font' {
      Initialize-AlwFontApi
      $p = Get-AlwUserFontPaths $Entry.fileName
      $unchanged = $Entry.state -eq 'present' -and (Test-Path -LiteralPath $p.File) -and
        ((Get-FileHash -LiteralPath $p.File).Hash -eq (Get-FileHash -LiteralPath (Join-Path $Dir $Entry.copy)).Hash)
      if ($unchanged) {
        # same file as before: leave it alone (a loaded font file is locked)
      } elseif (Test-Path -LiteralPath $p.File) { [void][AlwFontApi]::RemoveFontResource($p.File) }
      if ($unchanged) {
        Write-Verbose "font $($Entry.fileName) unchanged"
      } elseif ($Entry.state -eq 'present') {
        if (-not (Test-Path -LiteralPath $p.Dir)) { New-Item -ItemType Directory -Force -Path $p.Dir | Out-Null }
        Copy-Item -LiteralPath (Join-Path $Dir $Entry.copy) -Destination $p.File -Force
        [void][AlwFontApi]::AddFontResource($p.File)
      } elseif (Test-Path -LiteralPath $p.File) {
        Remove-Item -LiteralPath $p.File -Force
      }
      if ($null -ne $Entry.regData) {
        if (-not (Test-Path -LiteralPath $p.RegKey)) { New-Item -Path $p.RegKey -Force | Out-Null }
        Set-ItemProperty -LiteralPath $p.RegKey -Name $Entry.regName -Value $Entry.regData
      } elseif ((Test-Path -LiteralPath $p.RegKey) -and ((Get-Item -LiteralPath $p.RegKey).GetValueNames() -contains $Entry.regName)) {
        Remove-ItemProperty -LiteralPath $p.RegKey -Name $Entry.regName -Force
      }
      [AlwFontApi]::Broadcast()
    }
    default { throw "Unknown manifest entry kind '$($Entry.kind)'" }
  }
}

function Read-AlwManifest {
  param([Parameter(Mandatory)][string]$Manifest)
  $m = [IO.File]::ReadAllText($Manifest) | ConvertFrom-Json
  return $m
}

function Set-AlwManifestState {
  param([Parameter(Mandatory)][string]$Manifest, [Parameter(Mandatory)][string]$State)
  $m = Read-AlwManifest $Manifest
  $m.state = $State
  $m.entries = [object[]]@($m.entries)
  [IO.File]::WriteAllText($Manifest, (ConvertTo-Json -InputObject $m -Depth 8), (New-Object Text.UTF8Encoding $false))
}

function Undo-AlwChange {
  # Restores every entry of a manifest in reverse order. Keeps going on errors and throws a summary at the end.
  param([Parameter(Mandatory)][string]$Manifest)
  $m = Read-AlwManifest $Manifest
  $dir = Split-Path $Manifest -Parent
  $entries = @($m.entries)
  $errors = @()
  for ($i = $entries.Count - 1; $i -ge 0; $i--) {
    try { Restore-AlwEntry -Entry $entries[$i] -Dir $dir }
    catch { $errors += ('{0} {1}: {2}' -f $entries[$i].kind, $entries[$i].id, $_.Exception.Message) }
  }
  if ($errors.Count) {
    Set-AlwManifestState $Manifest 'undo-failed'
    throw ("Rollback finished with {0} error(s):`n{1}" -f $errors.Count, ($errors -join "`n"))
  }
  Set-AlwManifestState $Manifest 'undone'
}

function Complete-AlwChange {
  param([Parameter(Mandatory)]$Tx)
  $Tx.State = 'complete'
  Save-AlwManifest $Tx
}

function Get-AlwLatestManifest {
  # Latest manifest of a component that is still applied (state 'complete').
  param([Parameter(Mandatory)][string]$Component)
  $root = Join-Path (Join-Path (Get-AlwDataRoot) 'backup') $Component
  if (-not (Test-Path -LiteralPath $root)) { return $null }
  $dirs = Get-ChildItem -LiteralPath $root -Directory | Sort-Object Name -Descending
  foreach ($d in $dirs) {
    $path = Join-Path $d.FullName 'manifest.json'
    if (-not (Test-Path -LiteralPath $path)) { continue }
    if ((Read-AlwManifest $path).state -eq 'complete') { return $path }
  }
  return $null
}

function Invoke-AlwInstall {
  # Runs the install steps. On any error, rolls back what was recorded so far and rethrows.
  # The action block runs in this function's scope chain: inside it, do not rely on outer variables
  # named $Component or $Action (they resolve to this function's parameters).
  param([Parameter(Mandatory)][string]$Component, [Parameter(Mandatory)][scriptblock]$Action)
  # Installing again: undo the previous install first, so every manifest starts from the original state.
  $alwPrevious = Get-AlwLatestManifest -Component $Component
  if ($alwPrevious) {
    Write-Host "[$Component] already installed; restoring the previous backup first."
    Undo-AlwChange -Manifest $alwPrevious
  }
  $alwTx = Start-AlwChange -Component $Component
  try {
    & $Action $alwTx
    Complete-AlwChange $alwTx
    Write-Host "[$Component] installed. Backup: $($alwTx.ManifestPath)"
  } catch {
    $alwErr = $_
    Write-Warning "[$Component] install failed: $($alwErr.Exception.Message). Rolling back..."
    $alwTx.State = 'failed'; Save-AlwManifest $alwTx
    try { Undo-AlwChange -Manifest $alwTx.ManifestPath; Write-Warning "[$Component] rolled back." }
    catch { Write-Warning "[$Component] rollback incomplete: $($_.Exception.Message)" }
    throw $alwErr
  }
}

function Invoke-AlwUninstall {
  param([Parameter(Mandatory)][string]$Component)
  $manifest = Get-AlwLatestManifest -Component $Component
  if (-not $manifest) { Write-Host "[$Component] nothing to uninstall (no applied backup found)."; return $null }
  Undo-AlwChange -Manifest $manifest
  Write-Host "[$Component] restored from $manifest"
  return $manifest
}

function Test-AlwAdmin {
  $id = [Security.Principal.WindowsIdentity]::GetCurrent()
  return ([Security.Principal.WindowsPrincipal]$id).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Exit-AlwError {
  # Stops the script with a plain message (no stack trace) and exit code 1.
  param([Parameter(Mandatory)][string]$Message)
  Write-Host $Message -ForegroundColor Red
  exit 1
}

function Assert-AlwAdmin {
  param([Parameter(Mandatory)][string]$Component)
  if (-not (Test-AlwAdmin)) {
    Exit-AlwError "[$Component] This script needs administrator rights. Right-click PowerShell, choose 'Run as administrator', and run it again."
  }
}
