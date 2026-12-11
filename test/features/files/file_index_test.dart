import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ma/features/files/file_index.dart';
import 'package:path/path.dart' as p;

void main() {
  test('lists relative sorted paths and skips ignored names', () async {
    final dir = Directory.systemTemp.createTempSync('ma_idx_');
    addTearDown(() => dir.deleteSync(recursive: true));
    void write(String rel) {
      final f = File(p.join(dir.path, rel));
      f.parent.createSync(recursive: true);
      f.writeAsStringSync('x');
    }

    write('b.txt');
    write('a/z.dart');
    write('a/b/c.dart');
    write('node_modules/pkg/index.js');
    write('.git/config');
    write('lib/.DS_Store');
    expect(await listAllFiles(dir.path), ['a/b/c.dart', 'a/z.dart', 'b.txt']);
    expect(await listAllFiles(dir.path, limit: 1), hasLength(1));
  });
}
