enum DiffLineKind { context, added, removed }

class DiffLine {
  const DiffLine({
    required this.kind,
    required this.text,
    this.oldNumber,
    this.newNumber,
  });

  final DiffLineKind kind;
  final String text;
  final int? oldNumber;
  final int? newNumber;
}

class DiffHunk {
  const DiffHunk({
    required this.header,
    required this.oldStart,
    required this.newStart,
    required this.lines,
  });

  final String header;
  final int oldStart;
  final int newStart;
  final List<DiffLine> lines;
}

class ParsedDiff {
  const ParsedDiff({
    required this.hunks,
    required this.isBinary,
    required this.additions,
    required this.deletions,
  });

  final List<DiffHunk> hunks;
  final bool isBinary;
  final int additions;
  final int deletions;

  static const empty =
      ParsedDiff(hunks: [], isBinary: false, additions: 0, deletions: 0);
}

final RegExp _hunkHeader =
    RegExp(r'^@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@(.*)$');

ParsedDiff parseUnifiedDiff(String diff) {
  final rows = diff.split('\n');
  final hunks = <DiffHunk>[];
  var isBinary = false;
  var additions = 0;
  var deletions = 0;

  String? header;
  var oldStart = 0;
  var newStart = 0;
  var oldNo = 0;
  var newNo = 0;
  var lines = <DiffLine>[];

  void finish() {
    if (header != null) {
      hunks.add(DiffHunk(
        header: header!,
        oldStart: oldStart,
        newStart: newStart,
        lines: lines,
      ));
    }
    header = null;
    lines = <DiffLine>[];
  }

  for (var i = 0; i < rows.length; i++) {
    final row = rows[i];
    final m = _hunkHeader.firstMatch(row);
    if (m != null) {
      finish();
      header = row;
      oldStart = int.parse(m.group(1)!);
      newStart = int.parse(m.group(3)!);
      oldNo = oldStart;
      newNo = newStart;
      continue;
    }
    if (row.startsWith('Binary files ') || row == 'GIT binary patch') {
      isBinary = true;
      continue;
    }
    if (header == null) continue;
    if (row.startsWith('diff --git')) {
      finish();
      continue;
    }
    if (row.isEmpty) {
      if (i == rows.length - 1) continue;
      // An empty line mid-hunk is a context line whose space was stripped.
      lines.add(DiffLine(
        kind: DiffLineKind.context,
        text: '',
        oldNumber: oldNo++,
        newNumber: newNo++,
      ));
      continue;
    }
    final marker = row[0];
    final text = row.substring(1);
    if (marker == ' ') {
      lines.add(DiffLine(
        kind: DiffLineKind.context,
        text: text,
        oldNumber: oldNo++,
        newNumber: newNo++,
      ));
    } else if (marker == '+') {
      additions++;
      lines.add(DiffLine(
          kind: DiffLineKind.added, text: text, newNumber: newNo++));
    } else if (marker == '-') {
      deletions++;
      lines.add(DiffLine(
          kind: DiffLineKind.removed, text: text, oldNumber: oldNo++));
    }
    // '\' (no newline marker) and anything else is skipped.
  }
  finish();
  return ParsedDiff(
    hunks: hunks,
    isBinary: isBinary,
    additions: additions,
    deletions: deletions,
  );
}
