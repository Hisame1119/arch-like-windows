# start-menu-raycast-fix

[English](README.md)

Windhawk のモッド「Windows 11 Start Menu Styler」の **Raycast** テーマを使い、この環境向けの手直しを加えます。
このテーマはビルド 26200・拡大率 200% で作られていて、ビルド 26300・100% では検索画面がずれます。

- 検索画面の内側の `Border#AppBorder` だけぼかしが効かず、不透明な黒い箱になる → 透明にして、外側のぼかしだけにする
- 検索欄と区切り線が 12px 下にずれる → 上に戻す
- 一覧（Web の中身）は余白が二重になり、アイコンの後ろに 40px の灰色の下地が付く → 余白をそろえ、アイコンは 20px で下地なし

**確認した環境:** Windows 11 26H2（ビルド 26300）、1920×1080・拡大率 100%、Windhawk 1.7.3、Windows 11 Start Menu Styler 1.8

## 前提

- [Windhawk](https://windhawk.net/): `winget install --id RamenSoftware.Windhawk`
- モッド「Windows 11 Start Menu Styler」（Windhawk → 探索 →「Start Menu Styler」を検索 → インストール）

## 入れ方と外し方

**管理者**の PowerShell で実行します（モッドの設定は HKLM にあります）。

```powershell
powershell -ExecutionPolicy Bypass -File .\install.ps1
powershell -ExecutionPolicy Bypass -File .\uninstall.ps1
```

- `install.ps1` は、モッドの設定のキーをまるごと控えのフォルダーに書き出し（`.reg`）、テーマ名と `overrides.json` の内容を書き込み、スタートメニューを再起動します。
- `uninstall.ps1` は、設定のキーを消して控えを読み込み直すので、設定は入れる前のとおりに戻ります。
  入れたあとに自分で変えたモッドの設定も元に戻ります。外す直前の設定は同じ控えのフォルダーに `before-restore-<日時>.reg` として残すので、読み込めば取り戻せます。
- あとで Windhawk の画面からモッドの設定を変えると、この内容は上書きされます。もう一度 `install.ps1` を実行すれば戻ります。

## 入っているもの

このリポジトリ用に書いた上書きの値（`overrides.json`）とスクリプトだけです。Raycast テーマ本体はモッドに含まれていて、ここには入れていません（[THIRD_PARTY.md](../THIRD_PARTY.md)）。
