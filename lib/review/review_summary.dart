import '../git/changed_file.dart';
import 'comment_progress.dart';
import 'review_comment.dart';
import 'risk_detector.dart';

String buildReviewSummary({
  required String repoName,
  required String rangeLabel,
  required List<ChangedFile> changes,
  required bool Function(String) isReviewed,
  required int Function(String) additionsOf,
  required int Function(String) deletionsOf,
  required List<RiskFlag> Function(String) risksOf,
  required List<ReviewComment> comments,
  required CommentState Function(ReviewComment) stateOf,
  required int focusSessions,
}) {
  String stat(String path) =>
      '`$path` (+${additionsOf(path)} −${deletionsOf(path)})';

  final reviewed = [
    for (final c in changes)
      if (isReviewed(c.path)) c,
  ];
  final unreviewed = [
    for (final c in changes)
      if (!isReviewed(c.path)) c,
  ];
  final risky = [
    for (final c in changes)
      if (_isRisky(risksOf(c.path))) c,
  ];

  final buf = StringBuffer('## レビューまとめ（$repoName / $rangeLabel）\n\n');
  buf.write('- 確認済み: ${reviewed.length} / ${changes.length} ファイル\n');
  if (risky.isNotEmpty) buf.write('- 要注意: ${risky.length} ファイル\n');
  if (comments.isNotEmpty) {
    final parts = commentCountsLine(
      comments.map(stateOf),
      includeResolved: true,
    );
    buf.write('- コメント: ${comments.length}件（$parts）\n');
  }
  if (focusSessions > 0) buf.write('- 集中セッション: $focusSessions回\n');

  if (reviewed.isNotEmpty) {
    buf.write('\n### 確認したファイル\n');
    for (final c in reviewed) {
      buf.write('- ${stat(c.path)}\n');
    }
  }
  if (unreviewed.isNotEmpty) {
    buf.write('\n### 未確認のファイル\n');
    for (final c in unreviewed) {
      buf.write('- ${stat(c.path)}\n');
    }
  }
  if (risky.isNotEmpty) {
    buf.write('\n### 要注意の変更\n');
    for (final c in risky) {
      final labels = <String>[];
      for (final f in risksOf(c.path)) {
        final l = riskLabel(f.kind);
        if (!labels.contains(l)) labels.add(l);
      }
      buf.write('- `${c.path}`: ${labels.join('・')}\n');
    }
  }
  if (comments.isNotEmpty) {
    buf.write('\n### コメント\n');
    for (final c in comments) {
      final first = c.body.split('\n').first;
      final label = commentStateLabel(stateOf(c));
      if (c.isFileLevel) {
        buf.write('- `${c.path}` ファイル全体: $first — $label\n');
      } else {
        buf.write('- `${c.path}:${c.line}` $first — $label\n');
      }
    }
  }
  return buf.toString();
}

bool _isRisky(List<RiskFlag> flags) {
  final s = maxSeverity(flags);
  return s != null && s != RiskSeverity.low;
}
