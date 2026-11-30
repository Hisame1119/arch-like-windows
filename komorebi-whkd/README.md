# komorebi-whkd

[日本語](README.ja.md)

[komorebi](https://github.com/LGUG2Z/komorebi) tiling (BSP, 4px gaps, 4px borders right on the window) and [whkd](https://github.com/LGUG2Z/whkd) hotkeys in the Hyprland style (Alt + h/j/k/l to focus, Alt + Shift + h/j/k/l to move, Alt + 1-8 for workspaces; see `whkdrc`). A helper:

- stops whkd while a game runs, so its hotkeys do not reach the game, and starts it again afterwards
- colors the window borders from the wallpaper: focused = primary, others = outline

**Tested with:** Windows 11 26H2 (build 26300), two monitors at 1920×1080 and 100%, komorebi 0.1.41, whkd 0.2.10.

## Needs

- komorebi: `winget install --id LGUG2Z.komorebi` (see its license: personal use)
- whkd: `winget install --id LGUG2Z.whkd`
- Recommended: tweaks\window-shadow (borders are drawn behind the window; the Windows shadow dulls them), tweaks\autostart (starts komorebi at sign-in)

## Install / uninstall

No administrator rights needed:

```powershell
powershell -ExecutionPolicy Bypass -File .\install.ps1
powershell -ExecutionPolicy Bypass -File .\uninstall.ps1
```

- `komorebi.json` goes to `KOMOREBI_CONFIG_HOME` (or your user folder), `whkdrc` to `WHKD_CONFIG_HOME` (or `%USERPROFILE%\.config`).
  If `applications.json` (komorebi's community application rules) is missing, it is downloaded.
  The files you had are backed up and come back with `uninstall.ps1`. A running komorebi is reloaded and whkd restarted.
- The helper runs from the sign-in task `arch-like-windows-komorebi-whkd`.

## Games

`%LOCALAPPDATA%\arch-like-windows\komorebi-whkd\games.json` lists the process names (without `.exe`) that count as games.
`steamGames: true` also counts any window whose program is under `\steamapps\common\`. Changes are picked up within 2 seconds.
The same games are also excluded from tiling in `komorebi.json` (`ignore_rules`).

Log: `%LOCALAPPDATA%\arch-like-windows\logs\komorebi-whkd.log`
