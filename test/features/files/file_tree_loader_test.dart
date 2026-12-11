import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ma/features/files/file_tree_loader.dart';
import 'package:path/path.dart' as p;

void main() {
  test('listDirectory sorts and filters', () async {
    final dir = Directory.systemTemp.createTempSync('ma_tree_');
    addTearDown(() => dir.deleteSync(recursive: true));
    for (final d in ['b', 'A', 'node_modules', '.git']) {
      Directory(p.join(dir.path, d)).createSync();
    }
    for (final f in ['z.txt', 'a.md', '.gitignore']) {
      File(p.join(dir.path, f)).writeAsStringSync('x');
    }
    final nodes = await listDirectory(dir.path);
    expect(nodes.map((n) => n.name).toList(),
        ['A', 'b', '.gitignore', 'a.md', 'z.txt']);
    expect(nodes.first.isDirectory, isTrue);
  });
}
