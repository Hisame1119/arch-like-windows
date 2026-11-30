# start-menu-raycast-fix

[日本語](README.ja.md)

Turns on the **Raycast** theme of the Windhawk mod *Windows 11 Start Menu Styler* and adds fixes for this setup.
The theme was made on build 26200 at 200% scaling; on build 26300 at 100% the search view is off:

- the inner `Border#AppBorder` of the search view is an opaque black box (its blur does not apply) → made transparent, so only the outer blur shows
- the search box and the divider sit 12px too low → moved up
- the result list (web content) has doubled padding and a 40px grey plate behind each icon → padding evened out, 20px icons without a plate

**Tested with:** Windows 11 26H2 (build 26300), 1920×1080 at 100%, Windhawk 1.7.3, Windows 11 Start Menu Styler 1.8.

## Needs

- [Windhawk](https://windhawk.net/): `winget install --id RamenSoftware.Windhawk`
- The mod *Windows 11 Start Menu Styler* (Windhawk → Explore → search "Start Menu Styler" → Install)

## Install / uninstall

Run in an **administrator** PowerShell (the mod settings are stored under HKLM):

```powershell
powershell -ExecutionPolicy Bypass -File .\install.ps1
powershell -ExecutionPolicy Bypass -File .\uninstall.ps1
```

- `install.ps1` exports the whole mod settings key (`.reg`) into the backup folder, then writes the theme name and the styles from `overrides.json`, and restarts the Start menu.
- `uninstall.ps1` deletes the settings key and imports the export again, so the settings are exactly as before install.
  Changes you made to the mod settings after installing are therefore undone; the settings as they were right before the uninstall are saved as `before-restore-<time>.reg` in the same backup folder, so you can import them again.
- Changing the mod settings in Windhawk afterwards overwrites these values; run `install.ps1` again to re-apply.

## What is in here

Only the override values written for this repository (`overrides.json`) and the scripts. The Raycast theme itself is part of the mod and is not included (see [THIRD_PARTY.md](../THIRD_PARTY.md)).
