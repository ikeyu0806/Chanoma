import 'package:flutter_test/flutter_test.dart';
import 'package:ma/git/changed_file.dart';
import 'package:ma/review/comment_progress.dart';
import 'package:ma/review/review_comment.dart';
import 'package:ma/review/review_summary.dart';
import 'package:ma/review/risk_detector.dart';

void main() {
  test('full summary', () {
    const changes = [
      ChangedFile(path: 'lib/a.dart', kind: ChangeKind.modified),
      ChangedFile(path: 'lib/b.dart', kind: ChangeKind.modified),
    ];
    const comments = [
      ReviewComment(
        id: 'c1',
        path: 'lib/a.dart',
        side: CommentSide.newSide,
        line: 3,
        body: '名前を直して\n詳細',
      ),
      ReviewComment(id: 'c2', path: 'lib/b.dart', body: '全体を見直す'),
      ReviewComment(id: 'c3', path: 'lib/b.dart', line: 9, body: 'ok'),
    ];
    final states = {
      'c1': CommentState.unsent,
      'c2': CommentState.addressed,
      'c3': CommentState.resolved,
    };
    final out = buildReviewSummary(
      repoName: 'ma',
      rangeLabel: '未コミット',
      changes: changes,
      isReviewed: (p) => p == 'lib/a.dart',
      additionsOf: (p) => p == 'lib/a.dart' ? 5 : 2,
      deletionsOf: (p) => p == 'lib/a.dart' ? 1 : 0,
      risksOf: (p) => p == 'lib/b.dart'
          ? const [
              RiskFlag(kind: RiskKind.skippedTest),
              RiskFlag(kind: RiskKind.dependency),
              RiskFlag(kind: RiskKind.skippedTest),
            ]
          : const [],
      comments: comments,
      stateOf: (c) => states[c.id]!,
      focusSessions: 2,
    );
    expect(out, '''## レビューまとめ（ma / 未コミット）

- 確認済み: 1 / 2 ファイル
- 要注意: 1 ファイル
- コメント: 3件（未送信 1・対応あり 1・解決済み 1）
- 集中セッション: 2回

### 確認したファイル
- `lib/a.dart` (+5 −1)

### 未確認のファイル
- `lib/b.dart` (+2 −0)

### 要注意の変更
- `lib/b.dart`: テストのスキップ・依存関係の変更

### コメント
- `lib/a.dart:3` 名前を直して — 未送信
- `lib/b.dart` ファイル全体: 全体を見直す — 対応あり
- `lib/b.dart:9` ok — 解決済み
''');
  });

  test('minimal summary omits optional lines and sections', () {
    final out = buildReviewSummary(
      repoName: 'r',
      rangeLabel: 'mainから',
      changes: const [ChangedFile(path: 'x', kind: ChangeKind.added)],
      isReviewed: (_) => false,
      additionsOf: (_) => 1,
      deletionsOf: (_) => 0,
      risksOf: (_) => const [],
      comments: const [],
      stateOf: (_) => CommentState.unsent,
      focusSessions: 0,
    );
    expect(out, '''## レビューまとめ（r / mainから）

- 確認済み: 0 / 1 ファイル

### 未確認のファイル
- `x` (+1 −0)
''');
  });
}
