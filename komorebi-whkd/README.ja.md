# komorebi-whkd

[English](README.md)

[komorebi](https://github.com/LGUG2Z/komorebi) のタイル配置（BSP、すき間 4px、ウィンドウに密着した 4px の枠）と、Hyprland 風の [whkd](https://github.com/LGUG2Z/whkd) のショートカットです（Alt + h/j/k/l で移動、Alt + Shift + h/j/k/l でウィンドウを動かす、Alt + 1〜8 でワークスペース。詳しくは `whkdrc`）。常駐が次のことをします。

- ゲーム中は whkd を止め（ショートカットがゲームに入らないように）、終わったら起動し直す
- ウィンドウの枠を壁紙の色にする（今のウィンドウ = primary、ほか = outline）

**確認した環境:** Windows 11 26H2（ビルド 26300）、1920×1080・拡大率 100% のモニター 2 台、komorebi 0.1.41、whkd 0.2.10

## 前提

- komorebi: `winget install --id LGUG2Z.komorebi`（ライセンスは個人利用向け。確認してください）
- whkd: `winget install --id LGUG2Z.whkd`
- おすすめ: tweaks\window-shadow（枠はウィンドウの後ろに描かれ、Windows の影でくすむため）、tweaks\autostart（サインイン時に komorebi を起動）

## 入れ方と外し方

管理者権限は要りません。

```powershell
powershell -ExecutionPolicy Bypass -File .\install.ps1
powershell -ExecutionPolicy Bypass -File .\uninstall.ps1
```

- `komorebi.json` は `KOMOREBI_CONFIG_HOME`（無ければユーザーのフォルダー）に、`whkdrc` は `WHKD_CONFIG_HOME`（無ければ `%USERPROFILE%\.config`）に置きます。`applications.json`（komorebi のアプリ別の規則。有志の一覧）が無ければ取ってきます。もとからあったファイルは控えを取り、`uninstall.ps1` で戻します。動いている komorebi は設定を読み直し、whkd は起動し直します。
- 常駐はサインイン時のタスク `arch-like-windows-komorebi-whkd` で動きます。

## ゲーム

`%LOCALAPPDATA%\arch-like-windows\komorebi-whkd\games.json` に、ゲームとみなすプロセス名（`.exe` なし）を書きます。`steamGames: true` なら、`\steamapps\common\` の下のプログラムのウィンドウもゲームとみなします。書き換えは 2 秒以内に反映されます。同じゲームは `komorebi.json` の `ignore_rules` でタイル配置からも外しています。

ログ: `%LOCALAPPDATA%\arch-like-windows\logs\komorebi-whkd.log`
