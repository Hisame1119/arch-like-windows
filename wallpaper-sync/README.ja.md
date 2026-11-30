# wallpaper-sync

[English](README.md)

フォルダーの絵を壁紙としてシャッフルし、クロスフェードで全モニターを切り替えます。ロック画面も同じ絵にします。壁紙の色は、ほかの部品（バー、枠、時計）向けに書き出します。

**確認した環境:** Windows 11 26H2（ビルド 26300）、1920×1080・拡大率 100% のモニター 2 台、Windows PowerShell 5.1

## 入れ方と外し方

管理者権限は要りません。デスクトップにサインインした状態で実行します。

```powershell
powershell -ExecutionPolicy Bypass -File .\install.ps1 [-Folder <絵のフォルダー>] [-IntervalSeconds 300] [-FadeMs 1000] [-NoLockScreen]
powershell -ExecutionPolicy Bypass -File .\uninstall.ps1
```

- 既定のフォルダーは `Pictures\Wallpapers`（png・jpg・bmp）です。全部を 1 回ずつ出すまで同じ絵は出ません。
- フォルダーが空・無いときは、壁紙を替えずに、絵が入るまで待ちます。
- 全画面のアプリやゲームが前面にあるあいだは替えません。
- フェードはふつうのウィンドウなので、画面の録画にも映ります。
- `install.ps1` はスクリプトを `%LOCALAPPDATA%\arch-like-windows\wallpaper-sync\` に写し、サインイン時のタスク `arch-like-windows-wallpaper-sync` を登録します。「背景からアクセント カラーを自動的に選ぶ」もオンにします。
- `uninstall.ps1` は止めてすべて消し、前の壁紙・ロック画面の絵・アクセントの設定に戻します。
- 設定は、あとから `%LOCALAPPDATA%\arch-like-windows\wallpaper-sync\config.json` で変えられます。常駐が起動したときに読むので、変えたらサインインし直してください（または新しい値で `install.ps1` を実行し直します）。

## 色

Material You の 16 の役割（`primary`・`on_primary`・`surface`・`surface_container_high`・`on_surface`・`outline` など）を `%LOCALAPPDATA%\arch-like-windows\colors.json` に書き、名前付きイベント `Local\arch-like-windows-colors-changed` で知らせます。

- **[matugen](https://github.com/InioX/matugen) 4.2.x が PATH にあるとき:** Hyprland と DMS と同じ dark の「tonal-spot」の配色を作ります（`matugen image <壁紙> --source-color-index 0 --dry-run -j hex -t scheme-tonal-spot -m dark`）。
  ほかのバージョンの matugen は使いません。matugen が失敗したとき（エラー、10 秒を超える、色が欠けている）はアクセント色の方法に切り替え、理由をログに残します。
  PATH に無い matugen を使うときは、`config.json` に `"matugenPath": "%USERPROFILE%\\bin\\matugen.exe"` を足します。
  matugen には Windows 版の配布物がありません。Rust で作ります: `cargo install matugen --version 4.2.0 --locked`（Visual Studio の C++ ビルドツールが要ります）。
- **matugen が無いとき:** Windows が壁紙から選んだアクセント色から、役割ごとに同じ明るさの配色を作ります（matugen に近い色ですが、同じではありません）。

ログ: `%LOCALAPPDATA%\arch-like-windows\logs\wallpaper-sync.log`
