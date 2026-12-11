import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ma/shared/highlight/code_highlighter.dart';
import 'package:ma/shared/theme/ma_colors.dart';

String _text(List<TextSpan> line) => line.map((s) => s.text ?? '').join();

void main() {
  const base = TextStyle(fontSize: 13);
  const src = 'class A {\n\n  int x = 1;\n}\n';

  test('dart lines match source and keyword is colored', () {
    final lines = codeHighlighter.highlightLines(src, 'dart', base: base);
    final expected = src.substring(0, src.length - 1).split('\n');
    expect(lines.length, expected.length);
    for (var i = 0; i < lines.length; i++) {
      expect(_text(lines[i]), expected[i]);
    }
    final span = lines[0].firstWhere((s) => s.text == 'class');
    expect(span.style?.color, MaColors.keyword);
  });

  test('null language gives plain spans', () {
    final lines = codeHighlighter.highlightLines('a\n\nb', null, base: base);
    expect(lines.length, 3);
    expect(lines[1], isEmpty);
    expect(lines[0].single.text, 'a');
    expect(lines[0].single.style, base);
  });

  test('CRLF is normalized', () {
    final lines = codeHighlighter.highlightLines('a\r\nb\r\n', 'dart', base: base);
    expect(lines.length, 2);
    expect(_text(lines[0]), 'a');
    expect(_text(lines[1]), 'b');
  });

  test('empty code gives one empty line', () {
    final lines = codeHighlighter.highlightLines('', 'dart', base: base);
    expect(lines.length, 1);
    expect(lines[0], isEmpty);
  });
}
