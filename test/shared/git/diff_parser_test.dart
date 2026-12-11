import 'package:flutter_test/flutter_test.dart';
import 'package:ma/shared/git/diff_parser.dart';

void main() {
  test('parses two hunks', () {
    const diff = '''diff --git a/x.txt b/x.txt
index 111..222 100644
--- a/x.txt
+++ b/x.txt
@@ -1,3 +1,3 @@
 one
-two
+TWO
 three
@@ -10,2 +10,3 @@ fn
 ten
+eleven
 twelve
\\ No newline at end of file
''';
    final d = parseUnifiedDiff(diff);
    expect(d.isBinary, isFalse);
    expect(d.hunks.length, 2);
    expect(d.additions, 2);
    expect(d.deletions, 1);
    final h1 = d.hunks[0];
    expect(h1.header, '@@ -1,3 +1,3 @@');
    expect(h1.lines.map((l) => l.kind), [
      DiffLineKind.context,
      DiffLineKind.removed,
      DiffLineKind.added,
      DiffLineKind.context,
    ]);
    expect(h1.lines[1].oldNumber, 2);
    expect(h1.lines[1].newNumber, isNull);
    expect(h1.lines[2].newNumber, 2);
    expect(h1.lines[3].oldNumber, 3);
    expect(h1.lines[3].newNumber, 3);
    final h2 = d.hunks[1];
    expect(h2.oldStart, 10);
    expect(h2.lines.length, 3);
    expect(h2.lines[1].text, 'eleven');
    expect(h2.lines[2].newNumber, 12);
  });

  test('detects binary', () {
    final d = parseUnifiedDiff(
        'diff --git a/x b/x\nBinary files a/x and b/x differ\n');
    expect(d.isBinary, isTrue);
    expect(d.hunks, isEmpty);
  });

  test('empty string', () {
    final d = parseUnifiedDiff('');
    expect(d.hunks, isEmpty);
    expect(d.isBinary, isFalse);
  });
}
