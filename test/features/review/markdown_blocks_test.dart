import 'package:flutter_test/flutter_test.dart';
import 'package:ma/features/review/markdown_blocks.dart';

List<String> summary(List<BlockDiff> d) =>
    [for (final b in d) '${b.change.name}:${b.text}'];

void main() {
  test('splits on blank lines and drops empty blocks', () {
    expect(splitMarkdownBlocks('# T\n\n\npara 1\npara 2  \n\n- a\n- b\n\n'),
        ['# T', 'para 1\npara 2', '- a\n- b']);
    expect(splitMarkdownBlocks(''), isEmpty);
  });

  test('keeps fenced code with blank lines whole', () {
    final blocks = splitMarkdownBlocks('intro\n\n```dart\na\n\nb\n```\n\nafter');
    expect(blocks, ['intro', '```dart\na\n\nb\n```', 'after']);
    expect(splitMarkdownBlocks('~~~\nx\n\ny\n~~~'), ['~~~\nx\n\ny\n~~~']);
  });

  test('diffBlocks identical', () {
    final d = diffBlocks(['a', 'b'], ['a', 'b']);
    expect(summary(d), ['same:a', 'same:b']);
  });

  test('diffBlocks insert, delete, modify', () {
    expect(summary(diffBlocks(['a', 'c'], ['a', 'b', 'c'])),
        ['same:a', 'added:b', 'same:c']);
    expect(summary(diffBlocks(['a', 'b', 'c'], ['a', 'c'])),
        ['same:a', 'removed:b', 'same:c']);
    expect(summary(diffBlocks(['a', 'b', 'c'], ['a', 'B', 'c'])),
        ['same:a', 'removed:b', 'added:B', 'same:c']);
    expect(summary(diffBlocks([], ['x'])), ['added:x']);
    expect(summary(diffBlocks(['x'], [])), ['removed:x']);
  });
}
