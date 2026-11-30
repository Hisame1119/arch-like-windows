# tweaks

[English](README.md)

互いに独立した小物です。使いたいものだけ選んでください。フォルダーごとに `install.ps1` と `uninstall.ps1` があります。

**確認した環境:** Windows 11 26H2（ビルド 26300）、1920×1080・拡大率 100%、PowerShell 7.7、Windows Terminal 1.25、oh-my-posh 33.4.1、komorebi 0.1.41、whkd 0.2.10、YASB 2.0.9

| フォルダー | すること | 管理者 | 前提 |
| :--- | :--- | :--- | :--- |
| [lockscreen](lockscreen/) | サインイン画面にロック画面の絵をぼかさずに出す。ロック画面のスポットライト・豆知識・おすすめを消す | 要る | なし |
| [window-shadow](window-shadow/) | ウィンドウの下の影を消す（komorebi の枠がくすむため） | 要らない | なし |
| [terminal](terminal/) | Windows Terminal: 既定を PowerShell 7 に、ComicShannsMono Nerd Font 12、不透明度 70%＋アクリル、One Dark 風の配色、ブロックのカーソル | 要らない | PowerShell 7、Windows Terminal。フォントは任意（無ければ Cascadia Mono） |
| [prompt](prompt/) | PowerShell 7 の oh-my-posh のプロンプト | 要らない | oh-my-posh、Nerd Font |
| [autostart](autostart/) | サインイン時に komorebi（whkd 付き）と YASB を、スタートアップの遅れなしで起動する | 要らない | komorebi と YASB のどちらか、または両方 |

```powershell
cd tweaks\<フォルダー>
powershell -ExecutionPolicy Bypass -File .\install.ps1     # 「管理者: 要る」は管理者の PowerShell で
powershell -ExecutionPolicy Bypass -File .\uninstall.ps1
```

メモ

- **lockscreen** のユーザーごとの部分は、実行したアカウントに書き込みます。同じユーザーで開いた管理者の PowerShell から実行してください。
- **window-shadow** は、デスクトップのセッションで実行してください（変更はそのセッションに適用されるため。リモートのシェルからは不可）。
- **terminal** が変えるのは、`defaultProfile`、`profiles.defaults` の `font`・`opacity`・`useAcrylic`・`colorScheme`・`cursorShape`、配色「Arch kitty」だけです。`uninstall.ps1` はこれらだけを元に戻し、ほかの変更は残します。
  フォントは [Nerd Fonts](https://www.nerdfonts.com/font-downloads)（ComicShannsMono）から入手できます。
- **prompt** は PowerShell 7 のプロフィール（`Documents\PowerShell\Microsoft.PowerShell_profile.ps1`）に印付きの塊を足し、`uninstall.ps1` はその塊だけを消します。
  テーマ `prompt/arch-like.omp.json` は、oh-my-posh の「atomic」テーマを改変したものです（MIT、[LICENSE-oh-my-posh.txt](prompt/LICENSE-oh-my-posh.txt)）。
  oh-my-posh は `winget install --id JanDeDobbeleer.OhMyPosh` で入れます。
- **autostart** はタスク `arch-like-windows-autostart` を登録します。YASB や komorebi が自分でも起動する設定なら、そちらは切ってください。
  入れ方: `winget install --id LGUG2Z.komorebi`、`winget install --id LGUG2Z.whkd`、`winget install --id AmN.yasb`
