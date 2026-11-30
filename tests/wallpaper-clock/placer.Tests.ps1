# Tests for wallpaper-clock/placer.cs (no desktop needed; Windows, because System.Drawing uses GDI+).
# Four generated pictures (plain, detail on one side, detail everywhere, very tall), the cache, a manual position and a broken file.
$ErrorActionPreference = 'Stop'
$root = Join-Path $PSScriptRoot '..\..'
Add-Type -Path (Join-Path $root 'wallpaper-clock\placer.cs') -ReferencedAssemblies System.Drawing, System.Web.Extensions
Add-Type -AssemblyName System.Drawing
$failed = 0
function Assert($cond, $msg) { if ($cond) { Write-Host "  ok   $msg" } else { Write-Host "  FAIL $msg" -ForegroundColor Red; $script:failed++ } }
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('alw-placer-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory $tmp | Out-Null
$rng = New-Object Random 42
function New-Picture([string]$name, [int]$w, [int]$h, [scriptblock]$isBusy) {
  $bmp = New-Object Drawing.Bitmap $w, $h
  $g = [Drawing.Graphics]::FromImage($bmp); $g.Clear([Drawing.Color]::FromArgb(40, 60, 90)); $g.Dispose()
  for ($y = 0; $y -lt $h; $y += 4) { for ($x = 0; $x -lt $w; $x += 4) {
      if (& $isBusy $x $y) { $v = $rng.Next(256); $c = [Drawing.Color]::FromArgb($v, 255 - $v, ($v * 7) % 256)
        for ($dy = 0; $dy -lt 4 -and $y + $dy -lt $h; $dy++) { for ($dx = 0; $dx -lt 4 -and $x + $dx -lt $w; $dx++) { $bmp.SetPixel($x + $dx, $y + $dy, $c) } } } } }
  $path = Join-Path $tmp $name; $bmp.Save($path, [Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose(); return $path
}
$W = 1920; $H = 1080; $cw = 480; $ch = 280
$cache = Join-Path $tmp 'clock-cache.json'; $manual = Join-Path $tmp 'positions.json'
function Test-Inside($p, [string]$label) {
  $top = $H * $p.Y / 100 - $ch / 2; $bottom = $H * $p.Y / 100 + $ch / 2; $left = $W * $p.X / 100 - $cw / 2; $right = $W * $p.X / 100 + $cw / 2
  Assert ($top -ge 48 -and $bottom -le $H - 56 -and $left -ge 0 -and $right -le $W) ("{0}: clock stays clear of the bar and the taskbar (top {1:n0}, bottom {2:n0})" -f $label, $top, $bottom)
}
try {
  $pics = [ordered]@{
    plain   = New-Picture 'plain.png' 960 540 { $false }
    oneSide = New-Picture 'one-side.png' 960 540 { $args[0] -lt 480 }
    busy    = New-Picture 'busy.png' 480 270 { $true }
    right   = New-Picture 'right.png' 960 540 { $args[0] -ge 480 }
    tall    = New-Picture 'tall.png' 240 2400 { ($args[1] -ge 1100 -and $args[1] -lt 1300 -and $args[0] -ge 120) -or ($args[1] -lt 600 -and $args[0] -lt 120) }
  }
  $r = @{}
  foreach ($k in $pics.Keys) {
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $r[$k] = [ArchLike.ClockPlacer]::Pick($pics[$k], $W, $H, $cw, $ch, $manual, $cache)
    Write-Host ("  {0}: x={1} y={2} {3} {4} ({5} ms)" -f $k, $r[$k].X, $r[$k].Y, $r[$k].Source, $r[$k].Note, $sw.ElapsedMilliseconds)
    Assert ($r[$k].Source -eq 'computed') "$k is analysed"
    Test-Inside $r[$k] $k
  }
  Assert ([Math]::Abs($r.plain.X - 80) -le 10 -and [Math]::Abs($r.plain.Y - 22) -le 10) 'plain picture: the default spot (top right)'
  Assert ($r.oneSide.X -gt 55) 'detail on the left: the clock goes right'
  Assert ($r.right.X -lt 45) 'detail on the right: the clock goes left (not just the default spot)'
  Assert ($r.tall.X -lt 45) 'very tall picture: only the "Fill" crop counts (detail on the right of the middle, ignored detail at the top left)'

  $again = [ArchLike.ClockPlacer]::Pick($pics.oneSide, $W, $H, $cw, $ch, $manual, $cache)
  Assert ($again.Source -eq 'cache' -and $again.X -eq $r.oneSide.X -and $again.Y -eq $r.oneSide.Y) 'second time comes from the cache'
  Assert ((Get-Content $cache -Raw) -match 'one-side.png') 'cache file written'

  Set-Content $manual '{ "wallpapers": { "ONE-SIDE.png": { "x": 30, "y": 70 }, "plain.png": { "1920x1080": { "x": 12.5, "y": 40 } } } }'
  $m1 = [ArchLike.ClockPlacer]::Pick($pics.oneSide, $W, $H, $cw, $ch, $manual, $cache)
  $m2 = [ArchLike.ClockPlacer]::Pick($pics.plain, $W, $H, $cw, $ch, $manual, $cache)
  Assert ($m1.Source -eq 'manual' -and $m1.X -eq 30 -and $m1.Y -eq 70) 'manual position wins over the cache (name match ignores case)'
  Assert ($m2.Source -eq 'manual' -and $m2.X -eq 12.5 -and $m2.Y -eq 40) 'manual position per monitor size'

  $broken = Join-Path $tmp 'broken.png'; Set-Content $broken 'not an image'
  $b = [ArchLike.ClockPlacer]::Pick($broken, $W, $H, $cw, $ch, $manual, $cache)
  Assert ($b.Source -eq 'default' -and $b.X -eq 80 -and $b.Y -eq 22) "broken picture: default spot ($($b.Note))"
  $none = [ArchLike.ClockPlacer]::Pick((Join-Path $tmp 'missing.png'), $W, $H, $cw, $ch, $manual, $cache)
  Assert ($none.Source -eq 'default') 'missing picture: default spot'
} finally { Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue }
if ($failed) { Write-Host "$failed test(s) failed" -ForegroundColor Red; exit 1 }
Write-Host 'all tests passed'; exit 0
