import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ma/workspace/workspace_controller.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory dir;
  late WorkspaceController c;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('ma_ws_');
    Directory(p.join(dir.path, 'sub')).createSync();
    File(p.join(dir.path, 'sub', 'child.txt')).writeAsStringSync('child');
    File(p.join(dir.path, 'hello.txt')).writeAsStringSync('hello');
    File(p.join(dir.path, 'bin.dat')).writeAsBytesSync([65, 0, 66]);
    c = WorkspaceController();
  });

  tearDown(() {
    c.dispose();
    dir.deleteSync(recursive: true);
  });

  test('openFolder lists root', () async {
    await c.openFolder(dir.path);
    expect(c.visibleRows().map((r) => r.node.name).toList(),
        ['sub', 'bin.dat', 'hello.txt']);
  });

  test('toggleDirectory expands and collapses', () async {
    await c.openFolder(dir.path);
    final sub = p.join(dir.path, 'sub');
    await c.toggleDirectory(sub);
    expect(c.isExpanded(sub), isTrue);
    final rows = c.visibleRows();
    expect(rows[1].node.name, 'child.txt');
    expect(rows[1].depth, 1);
    await c.toggleDirectory(sub);
    expect(c.visibleRows().any((r) => r.node.name == 'child.txt'), isFalse);
  });

  test('selectFile reads text', () async {
    await c.openFolder(dir.path);
    await c.selectFile(p.join(dir.path, 'hello.txt'));
    expect(c.fileContent, 'hello');
    expect(c.fileError, isNull);
    expect(c.isLoadingFile, isFalse);
  });

  test('binary file sets error', () async {
    await c.openFolder(dir.path);
    await c.selectFile(p.join(dir.path, 'bin.dat'));
    expect(c.fileError, 'バイナリファイルは表示できません');
    expect(c.fileContent, isNull);
  });

  test('relativePath', () async {
    expect(c.relativePath('/x'), isNull);
    await c.openFolder(dir.path);
    expect(c.relativePath(p.join(dir.path, 'sub', 'child.txt')),
        p.join('sub', 'child.txt'));
  });
}
