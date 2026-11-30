# arch-like-windows

[English](README.md)

Windows 11 を、Hyprland と DankMaterialShell の Arch Linux のような見た目と使い心地にする設定です。
壁紙の上の大きな時計、色がバーやウィンドウの枠にも移る壁紙のシャッフル、Material You 風のステータスバー、ウィンドウのタイル配置、Raycast 風のスタートメニューが入っています。

> 確かめたのは 1 台の PC（Windows 11 26H2、1920×1080・拡大率 100%）だけです。ほかの環境では少し調整が要るかもしれません。Issue や Pull Request を歓迎します。

部品はフォルダーごとに分かれていて、1 つずつ入れられます。ほかの部品も入っていれば連携します（[部品どうしの連携](#部品どうしの連携)）。

| 部品 | すること | 前提 |
| :--- | :--- | :--- |
| [wallpaper-clock](wallpaper-clock/) | 壁紙の上に大きな時計を出す。絵の静かな場所を選び、`:` を点滅させ、壁紙が替わると移動する | なし（Adwaita Sans フォント推奨） |
| [wallpaper-sync](wallpaper-sync/) | フォルダーの壁紙をクロスフェードでシャッフルし、ロック画面も同じ絵にして、壁紙の色をほかの部品に配る | なし |
| [yasb-bar](yasb-bar/) | 壁紙の色に追従する YASB の完全版 | YASB、JetBrainsMono Nerd Font |
| [komorebi-whkd](komorebi-whkd/) | komorebi のタイル配置と whkd のショートカット。ゲーム中はショートカットを止める見張り付き | komorebi、whkd |
| [start-menu-raycast-fix](start-menu-raycast-fix/) | Windows 11 Start Menu Styler の「Raycast」テーマをこの環境に合わせる | Windhawk と Start Menu Styler v1.8 |
| [tweaks](tweaks/) | 選んで使う小物: ロック画面とサインイン画面、ウィンドウの影、Windows Terminal、PowerShell のプロンプト、自動起動 | 各スクリプトの説明を参照 |

YASB に最初から入っている部品だけで作り、色を固定したテーマ「**Arch Tonal**」を、別に [yasb-themes](https://github.com/amnweb/yasb-themes) 向けに用意しています。

## 確認した環境

- Windows 11 26H2（ビルド 26300）、1920×1080、拡大率 100%。ほかの解像度や拡大率では、各自で調整してください。
- 確かめたアプリのバージョンは、各部品の README に書いています。

## 入れ方と外し方

各部品に `install.ps1` と `uninstall.ps1` があります。

```powershell
cd <部品>
powershell -ExecutionPolicy Bypass -File .\install.ps1
powershell -ExecutionPolicy Bypass -File .\uninstall.ps1
```

- 必要なアプリは自動では入れません。各 README に `winget` のコマンドを書いています。
- 管理者権限は、要るスクリプトだけが求めます。
- `install.ps1` は、変える前に元の状態（ファイル、レジストリの値、タスク スケジューラーのタスク、フォント）を
  `%LOCALAPPDATA%\arch-like-windows\backup\<部品>\<日時>\manifest.json` に記録します。
  途中で失敗したら、それまでの変更を元に戻します。`uninstall.ps1` は最新の控えから元に戻します。
- C# の部分は実行時に `Add-Type` でコンパイルします。`.exe` は配っていません。

## 部品どうしの連携

部品どうしが共有するのは次の 2 つだけです。

- `%LOCALAPPDATA%\arch-like-windows\colors.json` — 今の壁紙から作った Material You の 16 色
- 名前付きイベント `Local\arch-like-windows-colors-changed` — `colors.json` が変わったときに知らせる

相手の部品が無ければ、何もしません。

## 開発者向けメモ

- 点検: `tools/check-privacy.ps1`（個人情報、鍵、絶対パス、画像のメタデータ）と `tools/check-yasb-theme.ps1`。
  コミット前と公開前に必ず通します。個人の語の一覧は、git に入れない `.privacy-words.local.txt` に置きます。
- テスト: `tests/`（`tests/common/backup.Tests.ps1` は Windows で動かします。`tools/dev/run-remote.sh` で ssh 先の試験用 PC で動かせます）。
- 秘密が漏れたとき: まず鍵を失効させて作り直し、次に履歴から消し、関係する人に知らせます。
  公開したものは、リポジトリを消しても取り戻せない前提で扱います。

## ライセンス

このリポジトリのファイルは MIT です（[LICENSE](LICENSE)）。他人のアプリ・フォント・テーマは、それぞれのライセンスに従います（[THIRD_PARTY.md](THIRD_PARTY.md)）。
