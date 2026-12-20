import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ma/features/files/workspace_controller.dart';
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

  test('close leaves no folder', () async {
    await c.openFolder(dir.path);
    await c.selectFile(p.join(dir.path, 'hello.txt'));
    c.close();
    expect(c.rootPath, isNull);
    expect(c.selectedPath, isNull);
    expect(c.visibleRows(), isEmpty);
    expect(await c.allFiles(), isEmpty);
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
    expect(c.fileError, 'Binary files can\'t be shown');
    expect(c.fileContent, isNull);
  });

  test('relativePath', () async {
    expect(c.relativePath('/x'), isNull);
    await c.openFolder(dir.path);
    expect(c.relativePath(p.join(dir.path, 'sub', 'child.txt')),
        p.join('sub', 'child.txt'));
  });

  test('revealFile expands ancestors and selects', () async {
    await c.openFolder(dir.path);
    final deep = p.join(dir.path, 'sub', 'deep');
    Directory(deep).createSync();
    File(p.join(deep, 'x.txt')).writeAsStringSync('x');
    await c.refreshTree();
    await c.revealFile(p.join(deep, 'x.txt'));
    expect(c.isExpanded(p.join(dir.path, 'sub')), isTrue);
    expect(c.isExpanded(deep), isTrue);
    expect(c.selectedPath, p.join(deep, 'x.txt'));
    expect(c.visibleRows().any((r) => r.node.name == 'x.txt'), isTrue);
  });

  test('allFiles is cached until refreshTree', () async {
    await c.openFolder(dir.path);
    expect(await c.allFiles(), contains('sub/child.txt'));
    File(p.join(dir.path, 'new.txt')).writeAsStringSync('n');
    expect(await c.allFiles(), isNot(contains('new.txt')));
    await c.refreshTree();
    expect(await c.allFiles(), contains('new.txt'));
  });
}
