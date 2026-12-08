# Chanoma（茶の間）

AIが書いたコードをレビューするための、読み取り専用の macOS ビューアです。変更差分の確認、確認済みの管理、行コメントをAIへ渡すところまでを軽く行えます。

## 名前とアイコン

茶の間は、家の中でいちばん人が集まり、お茶を飲みながらくつろぐ部屋です。AIと一緒に開発する毎日の中で、気負わずに戻ってこられる場所にしたい、という思いからこの名前にしました。

- **茶**：お茶を一服するように、AIの仕事を落ち着いて受け取り、味わう
- **間**：書くことから少し距離を置き、見るための間合いをとる。旧名 Ma（間）もここに残っています

レビューは、茶の湯の「拝見」に似ています。亭主（AI）が点てたものを、客（あなた）が手に取り、向きを変えながら細部まで眺めます。茶の間は、その拝見を毎日の暮らしの中で、肩の力を抜いて続けるための部屋です。

アイコンは、横から見た楽茶碗です。口縁から抹茶色の釉薬が流れ、土の色の胴へと続きます。画面の配色（生成り・木肌・抹茶）も同じ色合いでそろえ、静かに集中できて、愛着の持てる場所を目指しています。

アイコンは `scripts/make_icon.swift` で描いています。形や色を変えたら、次のコマンドで全サイズを作り直せます。

```sh
swift scripts/make_icon.swift
```

名前は Ma（間）、Haiken（拝見）を経て Chanoma になりました。`ma` コマンドは `chanoma` の短縮形として残しています。保存データの場所（`dev.ikeyu.ma`）も引き継いでいます。

## 必要なもの

- Flutter
- Xcode（`xcode-select` が CommandLineTools を指している場合は `export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` を設定）

## インストール

```sh
scripts/install.sh
```

リリースビルドを `/Applications/Chanoma.app` に配置し、`chanoma` と `ma` コマンドをリンクします。旧名の `Ma.app` や `Haiken.app` があればゴミ箱へ移します。

## 他の Mac に入れる

紹介サイト <https://chanoma.trace-effect.workers.dev> から入れられます。

```sh
curl -fsSL https://chanoma.trace-effect.workers.dev/install.sh | bash
```

アプリを `/Applications` に入れ、`chanoma` コマンドを追加します。ダウンロードした zip は SHA-256 で検証します。もう一度実行すると最新版に更新されます。

### サイトの更新（公開する側）

```sh
scripts/release.sh      # リリースビルド → site/public/download/Chanoma.zip
scripts/deploy_site.sh  # Cloudflare Workers（静的サイト）へ公開
```

サイトの中身は `site/public`、インストール用スクリプトの元は `site/install.sh.in` です。zip は Cloudflare の上限（1 ファイル 25 MiB）を超えると `release.sh` が止まります。

## 使い方

```sh
chanoma          # 現在のフォルダを開く
chanoma <dir>    # 指定フォルダを開く
ma <dir>         # 短縮形（chanoma と同じ）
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
| ⌘⇧S | レビューのまとめ |
| ⌘⇧D | 左右並びの差分に切り替え |
| ⌘P | ファイルを開く（あいまい検索） |
| ⌘F | ファイル内検索 |
| ⌘R | テストを実行 |
| ⌘T | 集中タイマーの開始・一時停止 |
| ⌘⇧L | テーマの切り替え（自動・昼・夜） |
| ⌘＋ / ⌘− / ⌘0 | 文字の大きさを変える・元に戻す（右の本文エリア。下のバーの A− / A+ でも変更できます） |
| ⌘⇧Y | 今日の整い（集中と確認の記録） |

## 保存される状態

確認済みの印、コメント、設定、日々の記録は `~/Library/Application Support/dev.ikeyu.ma` に保存されます。
