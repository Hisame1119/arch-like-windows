# arch-like-windows wallpaper-sync: the resident part. Started at sign-in by the task "arch-like-windows-wallpaper-sync".
# - every <intervalSeconds>, picks the next picture from <folder> (shuffled; no repeats until every picture was shown)
#   and cross-fades to it on every monitor; pauses while a full-screen app or game is in front
# - uses the same picture for the lock screen (optional)
# - writes the 16 Material color roles of the wallpaper to %LOCALAPPDATA%\arch-like-windows\colors.json and signals
#   the event Local\arch-like-windows-colors-changed. Colors come from matugen 4.2.x when it is on PATH, otherwise from
#   the Windows accent color (which Windows picks from the wallpaper).
param([string]$ConfigPath = (Join-Path $env:LOCALAPPDATA 'arch-like-windows\wallpaper-sync\config.json'))
$ErrorActionPreference = 'Continue'

$mutex = New-Object Threading.Mutex($false, 'Local\arch-like-windows-wallpaper-sync')
if (-not $mutex.WaitOne(0)) { exit 0 }   # already running

$dataRoot = Join-Path $env:LOCALAPPDATA 'arch-like-windows'
$logDir = Join-Path $dataRoot 'logs'
New-Item -ItemType Directory -Force $logDir | Out-Null
$logPath = Join-Path $logDir 'wallpaper-sync.log'
function Write-WsLog([string]$msg) {
  try {
    if ((Test-Path $logPath) -and (Get-Item $logPath).Length -gt 1MB) { Move-Item $logPath "$logPath.1" -Force }
    Add-Content -Path $logPath -Value ('{0} {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $msg) -Encoding UTF8
  } catch { Write-Verbose "log failed: $_" }
}

$cfg = [IO.File]::ReadAllText($ConfigPath) | ConvertFrom-Json
$folder = [Environment]::ExpandEnvironmentVariables([string]$cfg.folder)
$interval = [TimeSpan]::FromSeconds([Math]::Max(10, [int]$cfg.intervalSeconds))
$fadeMs = [int]$cfg.fadeMs
$useLock = [bool]$cfg.lockScreen

$here = $PSScriptRoot
Add-Type -Path (Join-Path $here 'wallpaper.cs'), (Join-Path $here 'transition.cs'), (Join-Path $here 'palette.cs') -ReferencedAssemblies System.Windows.Forms, System.Drawing
Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices;
namespace ArchLike {
  public static class Session {
    [DllImport("shell32.dll")] static extern int SHQueryUserNotificationState(out int state);
    // 2 busy (full-screen app), 3 Direct3D full screen (games), 4 presentation mode
    public static bool IsBusy() { int s; if (SHQueryUserNotificationState(out s) != 0) return false; return s == 2 || s == 3 || s == 4; }
  }
  public static class RegWatch {
    [DllImport("advapi32.dll", CharSet = CharSet.Unicode)] static extern int RegOpenKeyEx(UIntPtr hKey, string subKey, int options, int sam, out IntPtr result);
    [DllImport("advapi32.dll")] static extern int RegNotifyChangeKeyValue(IntPtr hKey, bool subtree, int filter, IntPtr hEvent, bool async);
    public static IntPtr Open(string subKey) { IntPtr h; int rc = RegOpenKeyEx(new UIntPtr(0x80000001u), subKey, 0, 0x0010, out h); if (rc != 0) throw new System.ComponentModel.Win32Exception(rc); return h; }
    public static void Arm(IntPtr key, IntPtr evt) { int rc = RegNotifyChangeKeyValue(key, false, 0x4, evt, true); if (rc != 0) throw new System.ComponentModel.Win32Exception(rc); }
  }
}
'@

# ---- colors ----
$colorsPath = Join-Path $dataRoot 'colors.json'
$colorsEvent = New-Object Threading.EventWaitHandle($false, 'ManualReset', 'Local\arch-like-windows-colors-changed')
$stopEvent = New-Object Threading.EventWaitHandle($false, 'ManualReset', 'Local\arch-like-windows-wallpaper-sync-stop')

function Test-Matugen {
  # config.json "matugenPath" (optional) points at a matugen outside PATH
  $cmd = if ($cfg.PSObject.Properties['matugenPath'] -and $cfg.matugenPath) { Get-Command ([Environment]::ExpandEnvironmentVariables([string]$cfg.matugenPath)) -ErrorAction SilentlyContinue } else { Get-Command matugen -ErrorAction SilentlyContinue }
  if (-not $cmd) { return $null }
  try { $v = (& $cmd.Source --version 2>&1 | Out-String).Trim() } catch { $v = "$_" }
  if ($v -match '\b4\.2\.\d+\b') { Write-WsLog "colors: using $v ($($cmd.Source))"; return $cmd.Source }
  Write-WsLog "colors: matugen found but not 4.2.x ('$v'); using the accent color"
  return $null
}
$matugen = Test-Matugen
$matugenCache = @{}

function Get-MatugenColors([string]$path) {
  $key = $path + '|' + (Get-Item -LiteralPath $path).LastWriteTimeUtc.Ticks
  if ($matugenCache.ContainsKey($key)) { return $matugenCache[$key] }
  $psi = New-Object Diagnostics.ProcessStartInfo
  $psi.FileName = $matugen
  $psi.Arguments = ('image "{0}" --source-color-index 0 --dry-run -j hex -t scheme-tonal-spot -m dark' -f $path)
  $psi.UseShellExecute = $false; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true; $psi.CreateNoWindow = $true
  $p = [Diagnostics.Process]::Start($psi)
  $outTask = $p.StandardOutput.ReadToEndAsync(); $errTask = $p.StandardError.ReadToEndAsync()
  if (-not $p.WaitForExit(10000)) { try { $p.Kill() } catch { Write-Verbose 'already exited' }; throw 'matugen timed out (10 s)' }
  if ($p.ExitCode -ne 0) { throw "matugen exit $($p.ExitCode): $($errTask.Result.Trim())" }
  $json = $outTask.Result | ConvertFrom-Json
  $c = [ordered]@{}
  foreach ($n in [ArchLike.Palette]::Names) {
    $v = $json.colors.$n.dark.color
    if ($v -notmatch '^#[0-9a-fA-F]{6}$') { throw "matugen output has no color '$n'" }
    $c[$n] = $v.ToLowerInvariant()
  }
  $matugenCache[$key] = $c
  return $c
}

function Get-AccentSeed {
  $p = (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Accent' -Name AccentPalette -ErrorAction Stop).AccentPalette
  if ($p.Length -lt 16) { throw "AccentPalette is $($p.Length) bytes" }
  return ('#{0:x2}{1:x2}{2:x2}' -f $p[12], $p[13], $p[14])   # entry 3 = the accent color itself
}

function Get-Colors([string]$wallpaper) {
  if ($matugen -and $wallpaper -and (Test-Path -LiteralPath $wallpaper)) {
    try { return @{ source = 'matugen'; colors = (Get-MatugenColors $wallpaper) } }
    catch { Write-WsLog "colors: matugen failed, using the accent color: $_" }
  }
  $seed = Get-AccentSeed
  $d = [ArchLike.Palette]::FromHex($seed)
  $c = [ordered]@{}
  foreach ($n in [ArchLike.Palette]::Names) { $c[$n] = $d[$n] }
  return @{ source = "accent:$seed"; colors = $c }
}

$script:lastColorsSig = ''
function Publish-Colors([string]$wallpaper) {
  try { $r = Get-Colors $wallpaper } catch { Write-WsLog "colors: failed: $_"; return }
  $mons = @([ArchLike.Wallpaper]::GetMonitors() | ForEach-Object {
      [ordered]@{ left = $_.Left; top = $_.Top; width = $_.Width; height = $_.Height; wallpaper = $(if ($wallpaper) { $wallpaper } else { $_.Wallpaper }) } })
  $sig = (($r.colors.Values) -join ',') + '|' + $wallpaper
  if ($sig -eq $script:lastColorsSig) { return }
  $doc = [ordered]@{ version = 1; source = $r.source; wallpaper = $wallpaper; monitors = $mons; colors = $r.colors; updated = (Get-Date).ToString('o') }
  $tmp = "$colorsPath.tmp"
  [IO.File]::WriteAllText($tmp, (ConvertTo-Json $doc -Depth 5), (New-Object Text.UTF8Encoding $false))
  Move-Item -LiteralPath $tmp -Destination $colorsPath -Force
  $script:lastColorsSig = $sig
  # Wake every listener: set, give them a moment, reset. Listeners also re-read the file on their own timer.
  [void]$colorsEvent.Set(); Start-Sleep -Milliseconds 500; [void]$colorsEvent.Reset()
  Write-WsLog ("colors: {0} primary={1} surface={2} on_surface={3} ({4})" -f $r.source, $r.colors.primary, $r.colors.surface, $r.colors.on_surface, [IO.Path]::GetFileName($wallpaper))
}

# ---- lock screen ----
$script:lockReady = $false
if ($useLock) {
  try {
    Add-Type -AssemblyName System.Runtime.WindowsRuntime
    $null = [Windows.Storage.StorageFile, Windows.Storage, ContentType = WindowsRuntime]
    $null = [Windows.System.UserProfile.LockScreen, Windows.System.UserProfile, ContentType = WindowsRuntime]
    $ext = [System.WindowsRuntimeSystemExtensions].GetMethods()
    $script:asTaskOp = $ext | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' } | Select-Object -First 1
    $script:asTaskAct = $ext | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncAction' } | Select-Object -First 1
    $script:lockReady = [bool]($script:asTaskOp -and $script:asTaskAct)
  } catch { Write-WsLog "lockscreen: WinRT not available: $_" }
}
$script:lockWall = ''
function Set-LockScreenImage([string]$path) {
  if (-not $script:lockReady -or -not $path -or $path -eq $script:lockWall -or -not (Test-Path -LiteralPath $path)) { return }
  try {
    $t = $script:asTaskOp.MakeGenericMethod([Windows.Storage.StorageFile]).Invoke($null, @([Windows.Storage.StorageFile]::GetFileFromPathAsync($path)))
    if (-not $t.Wait(10000)) { throw 'timeout (open file)' }
    $t2 = $script:asTaskAct.Invoke($null, @([Windows.System.UserProfile.LockScreen]::SetImageFileAsync($t.Result)))
    if (-not $t2.Wait(20000)) { throw 'timeout (set image)' }
    $script:lockWall = $path
  } catch { Write-WsLog "lockscreen: set failed ($([IO.Path]::GetFileName($path))): $_" }
}

# ---- rotation ----
$script:bag = New-Object Collections.Generic.Queue[string]
$script:current = @([ArchLike.Wallpaper]::GetMonitors() | ForEach-Object Wallpaper | Where-Object { $_ })[0]
$script:nextRotate = (Get-Date) + $interval
$script:folderState = ''

function Get-NextWallpaper {
  if ($script:bag.Count -eq 0) {
    $files = @(Get-ChildItem -LiteralPath $folder -File -ErrorAction SilentlyContinue | Where-Object { $_.Extension -match '^\.(png|jpe?g|bmp)$' } | ForEach-Object FullName)
    $state = if (-not (Test-Path -LiteralPath $folder)) { 'missing' } elseif ($files.Count -eq 0) { 'empty' } else { 'ok' }
    if ($state -ne $script:folderState) {
      $script:folderState = $state
      if ($state -ne 'ok') { Write-WsLog "wallpaper: folder $state ($folder); keeping the current wallpaper and waiting" }
    }
    if ($files.Count -eq 0) { return $null }
    $order = @($files | Get-Random -Count $files.Count)
    if ($order.Count -gt 1 -and $order[0] -eq $script:current) { $order = @($order[1..($order.Count - 1)]) + $order[0] }
    foreach ($f in $order) { $script:bag.Enqueue($f) }
  }
  $next = $script:bag.Dequeue()
  if (-not (Test-Path -LiteralPath $next)) { return Get-NextWallpaper }   # deleted since the bag was filled
  return $next
}

function Step-Wallpaper {
  if ((Get-Date) -lt $script:nextRotate) { return }
  $script:nextRotate = (Get-Date) + $interval
  if ([ArchLike.Session]::IsBusy()) { Write-WsLog 'wallpaper: full-screen app in front; skipped'; return }
  $f = Get-NextWallpaper
  if (-not $f) { return }
  try {
    $next = $f
    $beforeFade = [Action] { if ($matugen) { Publish-Colors $next } }   # matugen colors are known before the fade; accent colors only after Windows updates them
    $note = [ArchLike.Transition]::Crossfade($script:current, $f, $fadeMs, $beforeFade)
    Write-WsLog "wallpaper: $([IO.Path]::GetFileName($f)) ($note)"
    $script:current = $f
    Set-LockScreenImage $f
    $script:syncAt = (Get-Date).AddSeconds(2)
  } catch { Write-WsLog "wallpaper: set failed ($([IO.Path]::GetFileName($f))): $_" }
}

$accentKey = [ArchLike.RegWatch]::Open('Software\Microsoft\Windows\CurrentVersion\Explorer\Accent')
$accentChanged = New-Object Threading.AutoResetEvent($false)
$accentHandle = $accentChanged.SafeWaitHandle.DangerousGetHandle()
[ArchLike.RegWatch]::Arm($accentKey, $accentHandle)

Write-WsLog "started: folder=$folder interval=$($interval.TotalSeconds)s fade=${fadeMs}ms lockScreen=$useLock"
$script:syncAt = $null
Publish-Colors $script:current
Set-LockScreenImage $script:current
$waits = [Threading.WaitHandle[]]@($stopEvent, $accentChanged)
while ($true) {
  Step-Wallpaper
  if ($script:syncAt -and (Get-Date) -ge $script:syncAt) { $script:syncAt = $null; Publish-Colors $script:current }
  $i = [Threading.WaitHandle]::WaitAny($waits, 1000)
  if ($i -eq 0) { Write-WsLog 'stopped'; break }
  if ($i -eq 1) {
    # Windows writes the accent in several steps: wait until it is quiet for 1.5 s, then update once.
    do { [ArchLike.RegWatch]::Arm($accentKey, $accentHandle) } while ($accentChanged.WaitOne(1500))
    if (-not $matugen) { Publish-Colors $script:current }
  }
}
$mutex.ReleaseMutex()
