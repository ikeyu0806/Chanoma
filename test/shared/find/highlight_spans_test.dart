import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ma/shared/find/highlight_spans.dart';
import 'package:ma/shared/theme/ma_colors.dart';

void main() {
  test('splits across span boundaries keeping styles', () {
    const red = TextStyle(color: Color(0xFFFF0000));
    const blue = TextStyle(color: Color(0xFF0000FF));
    final out = applyHighlights(
      const [TextSpan(text: 'foo', style: red), TextSpan(text: 'bar', style: blue)],
      [(2, 4, false), (5, 6, true)],
    );
    expect(out.map((s) => s.text).toList(), ['fo', 'o', 'b', 'a', 'r']);
    expect(out[0].style, red);
    expect(out[1].style!.color, red.color);
    expect(out[1].style!.backgroundColor, MaColors.searchHit);
    expect(out[2].style!.color, blue.color);
    expect(out[2].style!.backgroundColor, MaColors.searchHit);
    expect(out[3].style, blue);
    expect(out[4].style!.backgroundColor, MaColors.searchCurrent);
  });

  test('findMatches is case-insensitive and non-overlapping', () {
    expect(findMatches('aAaA', 'aa'), [(0, 2), (2, 4)]);
    expect(findMatches('abc', ''), isEmpty);
  });
}
