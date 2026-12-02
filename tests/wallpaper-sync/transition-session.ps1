# Test helper (desktop session): one cross-fade from a red picture to a blue one with transition.cs.
# When the fade starts, the overlay must still show the old (red) picture on every row of every monitor,
# including the last row, and Windows must not treat it as a full-screen app (that would hide the taskbar).
# Prints "monitor <left>,<top> bottom-red=<n> bottom-blue=<n> middle-blue=<n> width=<w>" (every 4th pixel of the row)
# and the full-screen state (SHQueryUserNotificationState) before and during the change.
#   -CsDir: folder with the wallpaper and transition sources; -Namespace: their C# namespace; -Prefix: file name prefix ('' or 'ws-').
param([Parameter(Mandatory)][string]$CsDir, [string]$Namespace = 'ArchLike', [string]$Prefix = '')
$ErrorActionPreference = 'Stop'
Add-Type -Path (Join-Path $CsDir "$($Prefix)wallpaper.cs"), (Join-Path $CsDir "$($Prefix)transition.cs") -ReferencedAssemblies System.Windows.Forms, System.Drawing
Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices;
public static class AlwQuns {
  [DllImport("shell32.dll")] public static extern int SHQueryUserNotificationState(out int s);
  [DllImport("user32.dll")] static extern IntPtr GetDC(IntPtr h);
  [DllImport("user32.dll")] static extern int ReleaseDC(IntPtr h, IntPtr dc);
  [DllImport("gdi32.dll")] static extern bool BitBlt(IntPtr d, int x, int y, int w, int h, IntPtr s, int sx, int sy, int op);
  // SRCCOPY | CAPTUREBLT: include layered windows such as the overlay
  [DllImport("user32.dll")] static extern IntPtr GetTopWindow(IntPtr h);
  [DllImport("user32.dll")] static extern IntPtr GetWindow(IntPtr h, uint cmd);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, System.Text.StringBuilder b, int n);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr h, System.Text.StringBuilder b, int n);
  // Top-level windows from the top: "<index> taskbar" for Shell_TrayWnd / Shell_SecondaryTrayWnd, "<index> overlay" for *-transition
  public static string ZOrder() {
    var o = new System.Text.StringBuilder(); int i = 0;
    for (IntPtr h = GetTopWindow(IntPtr.Zero); h != IntPtr.Zero; h = GetWindow(h, 2), i++) {
      var c = new System.Text.StringBuilder(256); GetClassName(h, c, 256); var t = new System.Text.StringBuilder(256); GetWindowText(h, t, 256);
      if (c.ToString() == "Shell_TrayWnd" || c.ToString() == "Shell_SecondaryTrayWnd") o.Append(i + " taskbar;");
      else if (t.ToString().EndsWith("-transition")) o.Append(i + " overlay;");
    }
    return o.ToString();
  }
  public static void Grab(IntPtr target, int left, int top, int w, int h) { IntPtr s = GetDC(IntPtr.Zero); try { BitBlt(target, 0, 0, w, h, s, left, top, 0x00CC0020 | 0x40000000); } finally { ReleaseDC(IntPtr.Zero, s); } }
}
'@
$W = "$Namespace.Wallpaper" -as [type]; $T = "$Namespace.Transition" -as [type]
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('alw-tr-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory $tmp | Out-Null
function New-Solid([string]$path, [Drawing.Color]$c) {
  $b = New-Object Drawing.Bitmap 1920, 1080; $g = [Drawing.Graphics]::FromImage($b); $g.Clear($c); $g.Dispose()
  $b.Save($path, [Drawing.Imaging.ImageFormat]::Png); $b.Dispose()
}
$red = Join-Path $tmp 'red.png'; $blue = Join-Path $tmp 'blue.png'
New-Solid $red ([Drawing.Color]::FromArgb(220, 30, 30)); New-Solid $blue ([Drawing.Color]::FromArgb(30, 30, 220))
$before = @($W::GetMonitors() | ForEach-Object { [pscustomobject]@{ Id = $_.DevicePath; Path = $_.Wallpaper } })
$script:lines = @()
try {
  $W::SetAll($red); Start-Sleep -Seconds 3
  $s0 = 0; [void][AlwQuns]::SHQueryUserNotificationState([ref]$s0); $script:lines += "state-before $s0"
  $check = [Action]{
    $s = 0; [void][AlwQuns]::SHQueryUserNotificationState([ref]$s); $script:lines += "state-during $s"; $script:lines += "zorder " + [AlwQuns]::ZOrder()
    foreach ($m in $W::GetMonitors()) {
      $bmp = New-Object Drawing.Bitmap $m.Width, $m.Height
      $g = [Drawing.Graphics]::FromImage($bmp)
      $hdc = $g.GetHdc(); try { [AlwQuns]::Grab($hdc, $m.Left, $m.Top, $m.Width, $m.Height) } finally { $g.ReleaseHdc($hdc) }
      $g.Dispose()
      $count = { param($y, $want) $n = 0; for ($x = 0; $x -lt $m.Width; $x += 4) { $c = $bmp.GetPixel($x, $y); if ($want -eq 'red' -and $c.R -gt 150 -and $c.B -lt 90) { $n++ }; if ($want -eq 'blue' -and $c.B -gt 150 -and $c.R -lt 90) { $n++ } }; $n }
      $script:lines += ('monitor {0},{1} bottom-red={2} bottom-blue={3} middle-blue={4} width={5}' -f $m.Left, $m.Top, (& $count ($m.Height - 1) 'red'), (& $count ($m.Height - 1) 'blue'), (& $count ([int]($m.Height / 2)) 'blue'), [int]($m.Width / 4))
      $bmp.Dispose()
    }
  }
  $note = $T::Crossfade($red, $blue, 300, $check)
  $script:lines += "note $note"
} finally {
  foreach ($b in $before) { if ($b.Path -and (Test-Path $b.Path)) { try { $W::SetFor($b.Id, $b.Path) } catch { Write-Warning "could not restore the wallpaper of $($b.Id): $_" } } }
  Start-Sleep -Seconds 1
  Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
}
$script:lines
