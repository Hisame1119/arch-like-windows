# wallpaper-clock

[日本語](README.ja.md)

A large clock on the wallpaper of every monitor, below all windows and click-through. It finds a quiet area of the
picture, blinks the colon with a soft fade, and slides to a new place when the wallpaper changes.

**Tested with:** Windows 11 26H2 (build 26300), two monitors at 1920×1080 and 100%, Windows PowerShell 5.1.

## Install / uninstall

No administrator rights needed. Run it while signed in to your desktop:

```powershell
powershell -ExecutionPolicy Bypass -File .\install.ps1 [-FontDir <folder>] [-NoFont]
powershell -ExecutionPolicy Bypass -File .\uninstall.ps1
```

- Font: Adwaita Sans (static Regular and Bold instances, SIL OFL). `install.ps1` downloads them from this repository's release
  and installs them for your user. With `-FontDir` it takes `AdwaitaSans-Regular-static.ttf` and `AdwaitaSans-Bold-static.ttf` from a folder instead.
  Without the font the clock uses Segoe UI.
- `install.ps1` copies the scripts to `%LOCALAPPDATA%\arch-like-windows\wallpaper-clock\` and adds the sign-in task `arch-like-windows-wallpaper-clock`.
- `uninstall.ps1` stops it and removes everything, including fonts it installed (fonts you already had stay).

## Where the clock goes

1. A position you set in `%LOCALAPPDATA%\arch-like-windows\wallpaper-clock\positions.json` (by file name, optionally per monitor size).
2. Otherwise the quietest clock-sized area of the picture (least detail). The top bar (48px) and the taskbar (56px) are avoided.
   The picture is analysed as Windows shows it ("Fill"). The result is cached in `%LOCALAPPDATA%\arch-like-windows\clock-cache.json`.
3. If the picture cannot be read: top right.

## Settings

`%LOCALAPPDATA%\arch-like-windows\wallpaper-clock\config.json`:

| Key | Default | Meaning |
| :--- | :--- | :--- |
| `timeFormat` | `HH:mm` | .NET date format of the time |
| `dateFormat` | `M/d ddd` | .NET date format of the date (`11/30 Mon`) |
| `culture` | `en-US` | language of day and month names (e.g. `ja-JP`) |

Colors: from wallpaper-sync (`colors.json`) when it is installed: time in `primary`, date in `on_surface`. Otherwise from the Windows accent color.

Log: `%LOCALAPPDATA%\arch-like-windows\logs\wallpaper-clock.log`
