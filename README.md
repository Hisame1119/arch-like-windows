# arch-like-windows

[日本語](README.ja.md)

Make Windows 11 look and feel like an Arch Linux desktop with Hyprland and DankMaterialShell:
a big clock on the wallpaper, a shuffling wallpaper whose colors flow into the bar and window borders,
a Material You styled status bar, tiling windows and a Raycast-like Start menu.

> Tested on one PC: Windows 11 26H2, 1920×1080 at 100%. Other setups may need small adjustments; issues and pull requests are welcome.

Each component lives in its own folder and can be installed on its own. When other components are installed too, they work together (see [Working together](#working-together)).

| Component | What it does | Needs |
| :--- | :--- | :--- |
| [wallpaper-clock](wallpaper-clock/) | Large clock drawn on the wallpaper. Picks a quiet area of the image, blinks the colon, moves when the wallpaper changes. | — (Adwaita Sans font recommended) |
| [wallpaper-sync](wallpaper-sync/) | Shuffles wallpapers from a folder with a cross-fade, uses the same picture on the lock screen and shares the wallpaper's colors. | — |
| [yasb-bar](yasb-bar/) | Full YASB status bar setup whose colors follow the wallpaper. | YASB, JetBrainsMono Nerd Font |
| [komorebi-whkd](komorebi-whkd/) | komorebi tiling and whkd hotkeys, with a watcher that pauses hotkeys while a game is running. | komorebi, whkd |
| [start-menu-raycast-fix](start-menu-raycast-fix/) | Adjusts the "Raycast" theme of Windows 11 Start Menu Styler for this setup. | Windhawk + Start Menu Styler v1.8 |
| [tweaks](tweaks/) | Small optional scripts: lock and sign-in screen, window shadows, Windows Terminal, PowerShell prompt, autostart. | See each script |

A separate YASB theme, **Arch Tonal**, with built-in widgets only and fixed colors, is prepared for [yasb-themes](https://github.com/amnweb/yasb-themes).

## Tested with

- Windows 11 26H2 (build 26300), 1920×1080, 100% scaling. Other resolutions and scaling may need manual adjustment.
- Each component's README lists the exact app versions it was tested with.

## Install and uninstall

Every component has `install.ps1` and `uninstall.ps1`.

```powershell
cd <component>
powershell -ExecutionPolicy Bypass -File .\install.ps1
powershell -ExecutionPolicy Bypass -File .\uninstall.ps1
```

- Required apps are never installed for you; each README gives the `winget` command.
- Administrator rights are requested only by scripts that need them.
- Before changing anything, `install.ps1` records the original state (files, registry values, scheduled tasks, fonts) in
  `%LOCALAPPDATA%\arch-like-windows\backup\<component>\<time>\manifest.json`.
  If the install fails halfway, everything done so far is rolled back. `uninstall.ps1` restores the latest backup.
- C# helpers are compiled at run time with `Add-Type`; no `.exe` files are shipped.

## Working together

Components only share two things:

- `%LOCALAPPDATA%\arch-like-windows\colors.json` — the 16 Material You color roles of the current wallpaper
- the named event `Local\arch-like-windows-colors-changed` — signaled when `colors.json` changes

If a component is missing, the others simply ignore it.

## Developer notes

- Checks: `tools/check-privacy.ps1` (personal data, keys, absolute paths, image metadata) and `tools/check-yasb-theme.ps1`.
  Run them before every commit and before publishing. The personal word list is kept in the git-ignored `.privacy-words.local.txt`.
- Tests: `tests/` (`tests/common/backup.Tests.ps1` runs on Windows; `tools/dev/run-remote.sh` runs it on a test PC over ssh).
- If a secret is ever published: revoke and regenerate it first, then remove it from the history, then tell the people affected.
  Deleting the repository does not take back what was already published.

## License

MIT for the files in this repository ([LICENSE](LICENSE)). Third-party apps, fonts and themes keep their own licenses: see [THIRD_PARTY.md](THIRD_PARTY.md).
