# Third-party software and credits

The MIT license in [LICENSE](LICENSE) covers only the files written for this repository.
Everything below belongs to its authors and keeps its own license. This repository does **not** bundle any of it,
except the modified oh-my-posh prompt theme and the clock font noted in the tables (the font is attached to a GitHub release, not stored in git).

Versions are the ones this repository was tested with (checked 2026-11-30).

## Software

| Name | Author | License | Source and version | Bundled | Attribution |
| :--- | :--- | :--- | :--- | :--- | :--- |
| YASB (Yet Another Status Bar) | amnweb and contributors | MIT | https://github.com/amnweb/yasb — v2.0.9 | No (install it yourself) | Status bar by amnweb, MIT. `yasb-bar/` contains a configuration and styles for it, based on the examples in the YASB wiki. |
| komorebi | LGUG2Z | Komorebi License 2.0.0 (source-available; personal use) | https://github.com/LGUG2Z/komorebi — v0.1.41 | No | Tiling window manager by LGUG2Z. `komorebi-whkd/` contains only configuration files. Check its license before any commercial use. |
| whkd | LGUG2Z | Komorebi License 2.0.0 | https://github.com/LGUG2Z/whkd — v0.2.10 | No | Hotkey daemon by LGUG2Z. Configuration only. |
| komorebi application-specific configuration (`applications.json`) | LGUG2Z and contributors | MIT | https://github.com/LGUG2Z/komorebi-application-specific-configuration | No (downloaded by `komorebi-whkd/install.ps1` when missing) | Community rules for applications under komorebi. |
| Windhawk | Ramen Software (m417z) | GPL-3.0 | https://github.com/ramensoftware/windhawk — v1.7.3 | No | Customization platform by Ramen Software. |
| Windows 11 Start Menu Styler (Windhawk mod), including its built-in "Raycast" theme | m417z (mod); Maws7140 (Raycast theme) | GPL-3.0 | https://github.com/ramensoftware/windhawk-mods (`mods/windows-11-start-menu-styler.wh.cpp`) — mod v1.8; theme: https://github.com/ramensoftware/windows-11-start-menu-styling-guide/tree/main/Themes/Raycast | No | `start-menu-raycast-fix/` only selects the theme by name in the mod settings and adds its own override values written for this repository. It does not contain or redistribute the theme. |
| oh-my-posh (program and its "atomic" theme) | Jan De Dobbeleer and contributors | MIT | https://github.com/JanDeDobbeleer/oh-my-posh — v33.4.1; theme `themes/atomic.omp.json` | Program: no. Theme: **yes, modified** (`tweaks/prompt/arch-like.omp.json`) | The prompt theme is a modified copy of the oh-my-posh "atomic" theme. Copyright 2022 Jan De Dobbeleer, MIT; the license is included as `tweaks/prompt/LICENSE-oh-my-posh.txt`. |
| matugen | InioX and contributors | GPL-2.0 | https://github.com/InioX/matugen — v4.2.x (optional) | No (optional; called as an external program if you installed it) | Material You color generator. |
| Material Color Utilities (tonal-spot scheme) | Google / material-foundation | Apache-2.0 | https://github.com/material-foundation/material-color-utilities | No | The color roles and the tonal-spot scheme follow Material Design 3. The fallback palette is computed by code written for this repository; no code was copied. |
| DankMaterialShell (DMS; now dux-shell) | AvengeMedia / duxlabs-dev | MIT | https://github.com/duxlabs-dev/dux-shell (formerly AvengeMedia/DankMaterialShell) | No | The look (Material You colors from the wallpaper, top bar) is inspired by DMS on Hyprland. No code was copied. |
| PercentClock (DMS plugin) | Hisame1119 | — | The author's own DMS plugin on Linux (not published) | No | `wallpaper-clock/` re-implements its look for Windows from scratch. |

## Fonts

| Name | Author | License | Source and version | Bundled | Attribution |
| :--- | :--- | :--- | :--- | :--- | :--- |
| Adwaita Sans | The Inter Project Authors; Renzhi Li; Jamie Gravendeel; Florian Müllner | SIL OFL 1.1 (no Reserved Font Name) | https://gitlab.gnome.org/GNOME/adwaita-fonts — font version 4.001 (variable font, `sans/AdwaitaSans-Regular.ttf`) | **Release asset only** (static instances, see below) | Clock font. Modified: static instances (wght 400 and 700, opsz 14) were extracted with fontTools `varLib.instancer`. Family name stays "Adwaita Sans Text" because the license reserves no font name. Shipped with `OFL.txt`. |
| Inter | The Inter Project Authors | SIL OFL 1.1 | https://github.com/rsms/inter | No | Adwaita Sans is based on Inter. |
| JetBrains Mono Nerd Font | JetBrains (font), Ryan L McIntyre and contributors (Nerd Fonts patch) | SIL OFL 1.1 (font), MIT (patcher) | https://github.com/ryanoasis/nerd-fonts — v3.x | No (install it yourself) | Font of the YASB bar. |
| ComicShannsMono Nerd Font | shannpersand (Comic Shanns), jesusmgg (Comic Shanns Mono), Nerd Fonts contributors | MIT | https://github.com/ryanoasis/nerd-fonts (`patched-fonts/ComicShannsMono`) — Comic Shanns Mono 1.3.2 | No | Optional font for Windows Terminal in `tweaks/`. |

## Wallpapers

No wallpaper images are included. Screenshots use photos that allow redistribution:

- "Milky way with Matterhorn" by Pascal Debrunner (https://unsplash.com/photos/xu9ck-3xTvI), Unsplash License: the Arch Tonal preview images.
