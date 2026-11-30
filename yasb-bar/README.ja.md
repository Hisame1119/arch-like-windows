# yasb-bar

[English](README.md)

DankMaterialShell 風の [YASB](https://github.com/amnweb/yasb) の上のバーです。色は壁紙に追従します。
左: クイック起動、今のウィンドウ、ウィンドウの切り替え。中央: メモリ、CPU、メディア、音の波形、komorebi のワークスペースとレイアウト、時計、天気。
右: 通知領域、ディスク、言語、通信量、Bluetooth、コントロール センター、通知、電源メニュー。

**確認した環境:** Windows 11 26H2（ビルド 26300）、1920×1080・拡大率 100%、YASB 2.0.9、komorebi 0.1.41、JetBrainsMono Nerd Font（v3）

## 前提

- YASB: `winget install --id AmN.yasb`
- JetBrainsMono Nerd Font: https://www.nerdfonts.com/font-downloads
- komorebi（ワークスペースとレイアウトの部品）。**komorebi を使わないとき:** この 2 つの部品は自分で消えます。代わりに起動中のアプリを並べるには、`config.yaml` の `widgets.center` で `"komorebi_workspaces"` と `"komorebi_active_layout"` を `"taskbar"` に置き換えます（部品の定義と CSS は入っています）。
- 任意: wallpaper-sync（壁紙の色。無ければ Windows のアクセント色）

## 入れ方と外し方

管理者権限は要りません。

```powershell
powershell -ExecutionPolicy Bypass -File .\install.ps1
powershell -ExecutionPolicy Bypass -File .\uninstall.ps1
```

- YASB の設定フォルダー（`%USERPROFILE%\.config\yasb`、または `YASB_CONFIG_HOME`）に `config.yaml`・`styles.css`・`accent.css`・`styles\*.css` を置きます。もとからあったファイルは控えを取り、`uninstall.ps1` で戻します。フォルダーのほかのファイルには触りません。
- 小さな常駐（`%LOCALAPPDATA%\arch-like-windows\yasb-bar\colors.ps1`、サインイン時のタスク `arch-like-windows-yasb-bar`）が、色が変わると `accent.css` を書き換えます。YASB は自分でスタイルを読み直します。
- カレンダーの祝日は米国です。`config.yaml` の `country_code` を変えてください。天気は初めて使うときに場所を聞かれます（Open-Meteo、API キー不要）。

## 色

`accent.css` は Material の役割をスタイルの変数に割り当てます。
`--accent` = primary、`--on-accent` = on_primary、`--accent-dark` = outline、`--surface` = surface_container、`--surface-high` = surface_container_high、`--on-surface` = on_surface、`--on-surface-variant` = on_surface_variant
