# tweaks

[日本語](README.ja.md)

Small, independent tweaks. Pick the ones you want; each folder has its own `install.ps1` and `uninstall.ps1`.

**Tested with:** Windows 11 26H2 (build 26300), 1920×1080 at 100%, PowerShell 7.7, Windows Terminal 1.25, oh-my-posh 33.4.1, komorebi 0.1.41, whkd 0.2.10, YASB 2.0.9.

| Folder | What it does | Admin | Needs |
| :--- | :--- | :--- | :--- |
| [lockscreen](lockscreen/) | Sign-in screen shows the lock screen picture without the blur; no Spotlight, tips or suggestions on the lock screen | Yes | — |
| [window-shadow](window-shadow/) | Turns off shadows under windows (they dull komorebi's borders) | No | — |
| [terminal](terminal/) | Windows Terminal: PowerShell 7 by default, ComicShannsMono Nerd Font 12, 70% opacity with acrylic, a One Dark style scheme, block cursor | No | PowerShell 7, Windows Terminal; font optional (falls back to Cascadia Mono) |
| [prompt](prompt/) | oh-my-posh prompt for PowerShell 7 | No | oh-my-posh, a Nerd Font |
| [autostart](autostart/) | Starts komorebi (with whkd) and YASB at sign-in, without the usual Startup delay | No | komorebi and/or YASB |

```powershell
cd tweaks\<folder>
powershell -ExecutionPolicy Bypass -File .\install.ps1     # use an administrator PowerShell for "Admin: Yes"
powershell -ExecutionPolicy Bypass -File .\uninstall.ps1
```

Notes

- **lockscreen** writes the per-user part to the account that runs it. Run it from an administrator PowerShell opened by the same user.
- **window-shadow** must run in your desktop session (not over remote shells), because the change is applied to the session.
- **terminal** changes only these keys: `defaultProfile`, `profiles.defaults.font / opacity / useAcrylic / colorScheme / cursorShape`, and the scheme "Arch kitty". `uninstall.ps1` puts back exactly those keys and keeps your other changes.
  Get the font from [Nerd Fonts](https://www.nerdfonts.com/font-downloads) (ComicShannsMono).
- **prompt** adds a marked block to your PowerShell 7 profile (`Documents\PowerShell\Microsoft.PowerShell_profile.ps1`); `uninstall.ps1` removes only that block.
  The theme `prompt/arch-like.omp.json` is a modified copy of the oh-my-posh "atomic" theme (MIT, [LICENSE-oh-my-posh.txt](prompt/LICENSE-oh-my-posh.txt)).
  Install oh-my-posh with `winget install --id JanDeDobbeleer.OhMyPosh`.
- **autostart** registers the task `arch-like-windows-autostart`. If YASB or komorebi also start themselves, turn that off in their settings.
  Install them with `winget install --id LGUG2Z.komorebi`, `winget install --id LGUG2Z.whkd`, `winget install --id AmN.yasb`.
