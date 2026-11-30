# arch-like-windows yasb-bar: keeps accent.css in the YASB config folder in step with the wallpaper colors.
# YASB re-reads its stylesheet when the file content changes (watch_stylesheet), so the bar recolors itself.
$ErrorActionPreference = 'Stop'
$mutex = New-Object Threading.Mutex($false, 'Local\arch-like-windows-yasb-bar')
if (-not $mutex.WaitOne(0)) { exit 0 }
Add-Type -Path (Join-Path $PSScriptRoot 'palette.cs')
. (Join-Path $PSScriptRoot 'colors-common.ps1')
$log = New-AlwLogger 'yasb-bar'
$dir = if ($env:YASB_CONFIG_HOME) { $env:YASB_CONFIG_HOME } else { Join-Path $env:USERPROFILE '.config\yasb' }
$css = Join-Path $dir 'accent.css'
& $log "started: $css"
Watch-AlwColors -Name 'yasb-bar' -Log $log -OnChange {
  param($r)
  $c = $r.colors
  $text = @"
/* arch-like-windows: colors of the bar. Rewritten by colors.ps1 from the wallpaper ($($r.source)); edits here are overwritten.
   accent = primary, on-accent = on_primary, accent-dark = outline, surface = surface_container, surface-high = surface_container_high */
:root {
    --accent-light: $($c.primary);
    --accent-icon: $($c.primary);
    --accent: $($c.primary);
    --accent-dark: $($c.outline);
    --on-accent: $($c.on_primary);
    --surface: $($c.surface_container);
    --surface-rgb: $(ConvertTo-AlwRgb $c.surface_container);
    --surface-high: $($c.surface_container_high);
    --surface-high-rgb: $(ConvertTo-AlwRgb $c.surface_container_high);
    --on-surface: $($c.on_surface);
    --on-surface-rgb: $(ConvertTo-AlwRgb $c.on_surface);
    --on-surface-variant: $($c.on_surface_variant);
}
"@ -replace "`r`n", "`n"
  # Write in place: YASB reacts to "modified", not to a rename.
  [IO.File]::WriteAllText($css, $text, (New-Object Text.UTF8Encoding $false))
}
$mutex.ReleaseMutex()
