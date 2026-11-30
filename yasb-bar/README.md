# yasb-bar

[日本語](README.ja.md)

A full [YASB](https://github.com/amnweb/yasb) top bar in the style of DankMaterialShell, whose colors follow the wallpaper.
Left: quick launch, active window, window switcher. Centre: memory, CPU, media, audio visualizer, komorebi workspaces and layout, clock, weather.
Right: tray, disk, language, network traffic, Bluetooth, control centre, notifications, power menu.

**Tested with:** Windows 11 26H2 (build 26300), 1920×1080 at 100%, YASB 2.0.9, komorebi 0.1.41, JetBrainsMono Nerd Font (v3).

## Needs

- YASB: `winget install --id AmN.yasb`
- JetBrainsMono Nerd Font: https://www.nerdfonts.com/font-downloads
- komorebi for the workspace and layout widgets. **Not using komorebi?** Those two widgets hide themselves. To show your running apps there instead, edit `config.yaml`: in `widgets.center`, replace `"komorebi_workspaces"` and `"komorebi_active_layout"` with `"taskbar"` (already defined and styled).
- Optional: wallpaper-sync (colors from the wallpaper; without it the Windows accent color is used)

## Install / uninstall

No administrator rights needed:

```powershell
powershell -ExecutionPolicy Bypass -File .\install.ps1
powershell -ExecutionPolicy Bypass -File .\uninstall.ps1
```

- Files go to your YASB config folder (`%USERPROFILE%\.config\yasb`, or `YASB_CONFIG_HOME`): `config.yaml`, `styles.css`, `accent.css`, `styles\*.css`.
  The files you had there are backed up and come back with `uninstall.ps1`; other files in the folder are not touched.
- A small helper (`%LOCALAPPDATA%\arch-like-windows\yasb-bar\colors.ps1`, sign-in task `arch-like-windows-yasb-bar`) rewrites `accent.css` when the colors change. YASB reloads the stylesheet by itself.
- The calendar shows US holidays; change `country_code` in `config.yaml`. The weather widget asks for your location on first use (Open-Meteo, no API key).

## Colors

`accent.css` maps the Material roles to the variables used by the styles:
`--accent` = primary, `--on-accent` = on_primary, `--accent-dark` = outline, `--surface` = surface_container, `--surface-high` = surface_container_high, `--on-surface` = on_surface, `--on-surface-variant` = on_surface_variant.
