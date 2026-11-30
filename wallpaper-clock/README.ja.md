# wallpaper-clock

[English](README.md)

全モニターの壁紙の上に大きな時計を出します。すべてのウィンドウより下にあり、クリックは素通りします。絵の静かな場所を選び、`:` をふわっと点滅させ、壁紙が替わると新しい場所へ滑って移ります。

**確認した環境:** Windows 11 26H2（ビルド 26300）、1920×1080・拡大率 100% のモニター 2 台、Windows PowerShell 5.1

## 入れ方と外し方

管理者権限は要りません。デスクトップにサインインした状態で実行します。

```powershell
powershell -ExecutionPolicy Bypass -File .\install.ps1 [-FontDir <フォルダー>] [-NoFont]
powershell -ExecutionPolicy Bypass -File .\uninstall.ps1
```

- フォントは Adwaita Sans（静的な Regular と Bold、SIL OFL）です。`install.ps1` はこのリポジトリのリリースから取ってきて、このユーザーに入れます。`-FontDir` を付けると、そのフォルダーの `AdwaitaSans-Regular-static.ttf` と `AdwaitaSans-Bold-static.ttf` を使います。フォントが無いときは Segoe UI で表示します。
- `install.ps1` はスクリプトを `%LOCALAPPDATA%\arch-like-windows\wallpaper-clock\` に写し、サインイン時のタスク `arch-like-windows-wallpaper-clock` を登録します。
- `uninstall.ps1` は止めてすべて消します。入れたフォントも消します（前から入っていたフォントは残します）。

## 時計の置き場所

1. `%LOCALAPPDATA%\arch-like-windows\wallpaper-clock\positions.json` に書いた位置（ファイル名ごと。モニターの大きさごとにも書けます）
2. 無ければ、絵のうち時計の大きさでいちばん模様の少ない場所。上のバー（48px）と下のタスクバー（56px）は避けます。絵は Windows の「画面いっぱい」と同じ切り抜きで調べ、結果は `%LOCALAPPDATA%\arch-like-windows\clock-cache.json` に覚えます。
3. 絵が読めないときは右上

## 設定

`%LOCALAPPDATA%\arch-like-windows\wallpaper-clock\config.json`:

| キー | 既定 | 意味 |
| :--- | :--- | :--- |
| `timeFormat` | `HH:mm` | 時刻の書式（.NET の日付書式） |
| `dateFormat` | `M/d ddd` | 日付の書式（`11/30 Mon`） |
| `culture` | `en-US` | 曜日・月の名前の言語（例: `ja-JP`） |

色: wallpaper-sync が入っていれば `colors.json` から（時刻は `primary`、日付は `on_surface`）。無ければ Windows のアクセント色から作ります。

ログ: `%LOCALAPPDATA%\arch-like-windows\logs\wallpaper-clock.log`
