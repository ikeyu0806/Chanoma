import 'review_comment.dart';

enum CommentState { unsent, waiting, addressed, resolved }

/// Derives how far a comment has progressed. [currentFileHash] is the file's
/// current diff hash, or null when the path is no longer changed.
CommentState commentStateOf(ReviewComment c, String? currentFileHash) {
  switch (c.status) {
    case CommentStatus.open:
      return CommentState.unsent;
    case CommentStatus.resolved:
      return CommentState.resolved;
    case CommentStatus.sent:
      if (currentFileHash == null || currentFileHash != c.sentFileHash) {
        return CommentState.addressed;
      }
      return CommentState.waiting;
  }
}

String commentStateLabel(CommentState s) {
  switch (s) {
    case CommentState.unsent:
      return '未送信';
    case CommentState.waiting:
      return '対応待ち';
    case CommentState.addressed:
      return '対応あり';
    case CommentState.resolved:
      return '解決済み';
  }
}

/// '未送信 a・対応待ち b・対応あり c' (zero parts omitted); resolved is
/// included only when [includeResolved] is set.
String commentCountsLine(
  Iterable<CommentState> states, {
  bool includeResolved = false,
}) {
  final counts = {for (final s in CommentState.values) s: 0};
  for (final s in states) {
    counts[s] = counts[s]! + 1;
  }
  return [
    for (final s in CommentState.values)
      if ((includeResolved || s != CommentState.resolved) && counts[s]! > 0)
        '${commentStateLabel(s)} ${counts[s]}',
  ].join('・');
}
