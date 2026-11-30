# wallpaper-sync

[日本語](README.ja.md)

Shuffles the pictures in a folder as your wallpaper, with a cross-fade, on every monitor. The lock screen gets the same
picture. The wallpaper's colors are written for the other components (bar, borders, clock).

**Tested with:** Windows 11 26H2 (build 26300), two monitors at 1920×1080 and 100%, Windows PowerShell 5.1.

## Install / uninstall

No administrator rights needed. Run it while signed in to your desktop:

```powershell
powershell -ExecutionPolicy Bypass -File .\install.ps1 [-Folder <pictures>] [-IntervalSeconds 300] [-FadeMs 1000] [-NoLockScreen]
powershell -ExecutionPolicy Bypass -File .\uninstall.ps1
```

- Default folder: `Pictures\Wallpapers` (png, jpg, bmp). Every picture is shown once before any repeats.
- If the folder is empty or missing, the wallpaper stays as it is and the change waits until pictures appear.
- Changes pause while a full-screen app or game is in front.
- The fade is a normal window, so screen recordings show it too.
- `install.ps1` copies the scripts to `%LOCALAPPDATA%\arch-like-windows\wallpaper-sync\` and adds the sign-in task `arch-like-windows-wallpaper-sync`.
  It also turns on "pick an accent color from my background".
- `uninstall.ps1` stops it, removes everything and puts back your previous wallpaper, lock screen picture and accent setting.
- Settings can be changed later in `%LOCALAPPDATA%\arch-like-windows\wallpaper-sync\config.json`. They are read when the helper starts: sign out and in again (or run `install.ps1` again with the new options).

## Colors

The 16 Material You roles (`primary`, `on_primary`, `surface`, `surface_container_high`, `on_surface`, `outline`, ...) are written to
`%LOCALAPPDATA%\arch-like-windows\colors.json`. Then the named event `Local\arch-like-windows-colors-changed` is signaled.

- **With [matugen](https://github.com/InioX/matugen) 4.2.x on PATH:** the same dark "tonal-spot" scheme as Hyprland + DMS
  (`matugen image <wallpaper> --source-color-index 0 --dry-run -j hex -t scheme-tonal-spot -m dark`).
  Other matugen versions are not used. If matugen fails (error, more than 10 s, missing colors), the accent color is used, and the log says why.
  To use a matugen that is not on PATH, add `"matugenPath": "%USERPROFILE%\\bin\\matugen.exe"` to `config.json`.
  matugen has no Windows release; build it with Rust: `cargo install matugen --version 4.2.0 --locked` (needs the Visual Studio C++ build tools).
- **Without matugen:** Windows picks an accent color from the wallpaper. A tonal palette is built from it (the same tones per role; close to matugen, not identical).

Log: `%LOCALAPPDATA%\arch-like-windows\logs\wallpaper-sync.log`
