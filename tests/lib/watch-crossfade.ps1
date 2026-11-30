# Test helper (desktop session): samples the primary screen as a 64x36 thumbnail every ~50 ms for -Seconds and
# prints one line per frame: "<ms> <mean absolute change from the previous frame>". A cross-fade shows as a run of
# frames with small changes spread over several hundred ms; an instant switch is a single large change.
param([int]$Seconds = 15)
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type -TypeDefinition 'using System.Runtime.InteropServices; public static class AlwDpi { [DllImport("user32.dll")] public static extern bool SetProcessDPIAware(); }'
[void][AlwDpi]::SetProcessDPIAware()
$b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
$full = New-Object System.Drawing.Bitmap $b.Width, $b.Height
$gf = [System.Drawing.Graphics]::FromImage($full)
$thumb = New-Object System.Drawing.Bitmap 64, 36
$gt = [System.Drawing.Graphics]::FromImage($thumb)
$prev = $null
$sw = [Diagnostics.Stopwatch]::StartNew()
while ($sw.Elapsed.TotalSeconds -lt $Seconds) {
  $gf.CopyFromScreen($b.Location, [System.Drawing.Point]::Empty, $b.Size)
  $gt.DrawImage($full, 0, 0, 64, 36)
  $cur = New-Object int[] (64 * 36 * 3)
  $i = 0
  for ($y = 0; $y -lt 36; $y++) { for ($x = 0; $x -lt 64; $x++) { $c = $thumb.GetPixel($x, $y); $cur[$i] = $c.R; $cur[$i + 1] = $c.G; $cur[$i + 2] = $c.B; $i += 3 } }
  if ($prev) {
    $d = 0; for ($k = 0; $k -lt $cur.Length; $k++) { $d += [Math]::Abs($cur[$k] - $prev[$k]) }
    '{0} {1:n2}' -f $sw.ElapsedMilliseconds, ($d / $cur.Length)
  }
  $prev = $cur
  Start-Sleep -Milliseconds 30
}
