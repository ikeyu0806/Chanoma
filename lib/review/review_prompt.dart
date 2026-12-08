import 'review_comment.dart';

String _indent(String body) =>
    body.split('\n').map((l) => '  $l').join('\n');

String buildReviewPrompt(List<ReviewComment> comments) {
  if (comments.isEmpty) return '';
  final buf = StringBuffer('Please address the following review notes.\n');
  String? currentPath;
  var firstInSection = true;
  for (final c in comments) {
    if (c.path != currentPath) {
      currentPath = c.path;
      firstInSection = true;
      buf.write('\n## ${c.path}\n\n');
    }
    if (!firstInSection) buf.write('\n');
    firstInSection = false;
    final lines = c.body.split('\n');
    if (c.isFileLevel) {
      buf.write('- Whole file: ${lines.first}\n');
      for (final l in lines.skip(1)) {
        buf.write('  $l\n');
      }
      continue;
    }
    if (c.side == CommentSide.oldSide) {
      buf.write('- `${c.path}` removed line (old line ${c.line})\n');
    } else {
      buf.write('- `${c.path}:${c.line}`\n');
    }
    final text = c.lineText?.trim();
    if (text != null && text.isNotEmpty) {
      buf.write('  > $text\n\n');
    }
    buf.write('${_indent(c.body)}\n');
  }
  return buf.toString();
}
