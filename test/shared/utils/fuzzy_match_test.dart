import 'package:flutter_test/flutter_test.dart';
import 'package:ma/shared/utils/fuzzy_match.dart';

void main() {
  test('subsequence or null', () {
    expect(fuzzyScore('abc', 'a_b_c.dart'), isNotNull);
    expect(fuzzyScore('ABC', 'xaxbxc'), isNotNull);
    expect(fuzzyScore('cba', 'abc'), isNull);
    expect(fuzzyScore('z', 'abc'), isNull);
    expect(fuzzyScore('', 'abc'), 0);
  });

  test('basename match ranks above scattered match', () {
    final ranked = rankPaths('wsc', [
      'very/deep/lib/widgets/some/other/case_file.dart',
      'lib/workspace/workspace_screen.dart',
      'docs/w/s/c.md',
    ]);
    expect(ranked.first, 'lib/workspace/workspace_screen.dart');
  });

  test('limit and non-matches', () {
    final paths = [for (var i = 0; i < 100; i++) 'f$i.txt', 'other.md'];
    expect(rankPaths('f', paths, limit: 10), hasLength(10));
    expect(rankPaths('zzz', paths), isEmpty);
  });
}
