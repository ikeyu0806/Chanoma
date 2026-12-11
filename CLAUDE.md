# Chanoma の開発規則

自作ツール共通の規則は `self-made-tools` スキルにある。このリポジトリの `lib/` は feature-first で書く。

## フォルダ構成

```
lib/
  main.dart          起動だけ
  app/               アプリ本体、最上位の画面、コマンド、複数の機能をつなぐもの
  features/<機能名>/ 機能ごとのロジックと状態。画面部品はその中の widgets/
  shared/            複数の機能で使うもの（theme/、widgets/、git/ など）
test/                lib と同じ階層
```

新しいファイルは、上から順に当てはまるところへ置く。

1. 一つの機能だけで使う → `features/<機能名>/`（画面部品は `widgets/`）
2. 二つ以上の機能をつなぐ、またはウィンドウ全体のもの → `app/`
3. 二つ以上の機能で使い、どの機能も知らないもの → `shared/`

## 守ること

- import は `app → features → shared` の一方向。機能どうしは import せず、`app/` でつなぐ。
- 最上位に `widgets/`、`models/`、`screens/` などの種類別フォルダを作らない。
- `app/app_shell.dart` にロジックを足さず、別のクラスやウィジェットに分ける。1 ファイル 500 行が目安。
- `flutter analyze` と `flutter test` を通す。import の向きは `test/architecture_test.dart` が確かめるので、通すためにテストを緩めない。
- `main` への push はそのままリリースになる。
