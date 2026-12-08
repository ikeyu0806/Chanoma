# Ma

AIが書いたコードをレビューするための、読み取り専用の macOS ビューアです。変更差分の確認、確認済みの管理、行コメントをAIへ渡すところまでを軽く行えます。

## 必要なもの

- Flutter
- Xcode（`xcode-select` が CommandLineTools を指している場合は `export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` を設定）

## インストール

```sh
scripts/install.sh
```

リリースビルドを `/Applications/Ma.app` に配置し、`ma` コマンドをリンクします。

## 使い方

```sh
ma          # 現在のフォルダを開く
ma <dir>    # 指定フォルダを開く
```

## ショートカット

| キー | 動作 |
| --- | --- |
| ⌘O | フォルダを開く |
| ⌘1 | 変更モード |
| ⌘2 | ファイルモード |
| j / k または ↓ / ↑ | ファイル移動（変更モード） |
| ⌘⏎ | 確認済みにして次へ |
| ⌘⇧C | 指摘をAIへコピー |

## 保存される状態

確認済みの印、コメント、最後に開いたフォルダは `~/Library/Application Support/dev.ikeyu.ma` に保存されます。
