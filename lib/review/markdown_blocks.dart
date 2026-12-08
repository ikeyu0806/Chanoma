import 'dart:typed_data';

final RegExp _fenceOpen = RegExp(r'^ {0,3}(`{3,}|~{3,})');

/// Splits [md] into blocks separated by blank lines. Fenced code blocks are
/// kept whole even when they contain blank lines.
List<String> splitMarkdownBlocks(String md) {
  final blocks = <String>[];
  var current = <String>[];
  String? fence; // the opening fence run, while inside a fenced block

  void flush() {
    if (current.isNotEmpty) {
      final text = current.join('\n').trimRight();
      if (text.isNotEmpty) blocks.add(text);
    }
    current = <String>[];
  }

  for (final raw in md.split('\n')) {
    final line = raw.endsWith('\r') ? raw.substring(0, raw.length - 1) : raw;
    final open = fence;
    if (open != null) {
      current.add(line);
      final t = line.trim();
      if (t.length >= open.length &&
          t.split('').every((ch) => ch == open[0])) {
        fence = null;
      }
      continue;
    }
    final m = _fenceOpen.firstMatch(line);
    if (m != null) {
      fence = m.group(1);
      current.add(line);
      continue;
    }
    if (line.trim().isEmpty) {
      flush();
    } else {
      current.add(line);
    }
  }
  flush();
  return blocks;
}

enum BlockChange { same, added, removed }

class BlockDiff {
  const BlockDiff(this.text, this.change);

  final String text;
  final BlockChange change;
}

/// Block-level diff using a longest common subsequence on exact strings.
List<BlockDiff> diffBlocks(List<String> oldBlocks, List<String> newBlocks) {
  final n = oldBlocks.length;
  final m = newBlocks.length;
  if (n * m > 4000000) {
    return [
      for (final b in oldBlocks) BlockDiff(b, BlockChange.removed),
      for (final b in newBlocks) BlockDiff(b, BlockChange.added),
    ];
  }
  final w = m + 1;
  final t = Int32List((n + 1) * w);
  for (var i = n - 1; i >= 0; i--) {
    for (var j = m - 1; j >= 0; j--) {
      t[i * w + j] = oldBlocks[i] == newBlocks[j]
          ? t[(i + 1) * w + j + 1] + 1
          : (t[(i + 1) * w + j] >= t[i * w + j + 1]
              ? t[(i + 1) * w + j]
              : t[i * w + j + 1]);
    }
  }
  final result = <BlockDiff>[];
  var i = 0;
  var j = 0;
  var oi = 0; // start of the pending mismatch region
  var nj = 0;
  void flushRegion(int oldEnd, int newEnd) {
    for (var k = oi; k < oldEnd; k++) {
      result.add(BlockDiff(oldBlocks[k], BlockChange.removed));
    }
    for (var k = nj; k < newEnd; k++) {
      result.add(BlockDiff(newBlocks[k], BlockChange.added));
    }
  }

  while (i < n && j < m) {
    if (oldBlocks[i] == newBlocks[j]) {
      flushRegion(i, j);
      result.add(BlockDiff(oldBlocks[i], BlockChange.same));
      i++;
      j++;
      oi = i;
      nj = j;
    } else if (t[(i + 1) * w + j] >= t[i * w + j + 1]) {
      i++;
    } else {
      j++;
    }
  }
  flushRegion(n, m);
  return result;
}
