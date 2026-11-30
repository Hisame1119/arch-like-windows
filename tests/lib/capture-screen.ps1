# Test helper (desktop session): saves all monitors (the virtual screen) to a PNG.
param([Parameter(Mandatory)][string]$Out)
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type -TypeDefinition 'using System.Runtime.InteropServices; public static class AlwDpi2 { [DllImport("user32.dll")] public static extern bool SetProcessDPIAware(); }'
[void][AlwDpi2]::SetProcessDPIAware()
$b = [System.Windows.Forms.SystemInformation]::VirtualScreen
$bmp = New-Object System.Drawing.Bitmap $b.Width, $b.Height
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.CopyFromScreen($b.Location, [System.Drawing.Point]::Empty, $b.Size)
$bmp.Save($Out, [System.Drawing.Imaging.ImageFormat]::Png); $g.Dispose(); $bmp.Dispose()
"saved $Out ($($b.Width)x$($b.Height) at $($b.X),$($b.Y))"
