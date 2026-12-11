import 'package:flutter_test/flutter_test.dart';
import 'package:ma/shared/git/changed_file.dart';
import 'package:ma/features/review/comment_progress.dart';
import 'package:ma/features/review/review_comment.dart';
import 'package:ma/features/review/review_summary.dart';
import 'package:ma/features/review/risk_detector.dart';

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
      rangeLabel: 'uncommitted',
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
    expect(out, '''## Review summary (ma / uncommitted)

- Reviewed: 1 / 2 files
- Needs attention: 1 file
- Notes: 3 (unsent 1 · addressed 1 · resolved 1)
- Focus sessions: 2

### Reviewed files
- `lib/a.dart` (+5 −1)

### Unreviewed files
- `lib/b.dart` (+2 −0)

### Changes needing attention
- `lib/b.dart`: skipped test · dependency change

### Notes
- `lib/a.dart:3` 名前を直して — unsent
- `lib/b.dart` whole file: 全体を見直す — addressed
- `lib/b.dart:9` ok — resolved
''');
  });

  test('minimal summary omits optional lines and sections', () {
    final out = buildReviewSummary(
      repoName: 'r',
      rangeLabel: 'since main',
      changes: const [ChangedFile(path: 'x', kind: ChangeKind.added)],
      isReviewed: (_) => false,
      additionsOf: (_) => 1,
      deletionsOf: (_) => 0,
      risksOf: (_) => const [],
      comments: const [],
      stateOf: (_) => CommentState.unsent,
      focusSessions: 0,
    );
    expect(out, '''## Review summary (r / since main)

- Reviewed: 0 / 1 files

### Unreviewed files
- `x` (+1 −0)
''');
  });
}
