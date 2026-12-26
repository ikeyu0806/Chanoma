import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ma/features/editor/edit_buffer.dart';
import 'package:ma/features/files/new_file.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('chanoma_edit'));
  tearDown(() => tmp.deleteSync(recursive: true));

  test('ex commands', () {
    expect(parseExCommand('w'), isA<ExWrite>());
    expect(parseExCommand(' write '), isA<ExWrite>());
    expect((parseExCommand('q') as ExQuit).force, isFalse);
    expect((parseExCommand('q!') as ExQuit).force, isTrue);
    expect(parseExCommand('wq'), isA<ExWriteQuit>());
    expect(parseExCommand('x'), isA<ExWriteQuit>());
    expect(parseExCommand('e!'), isA<ExRevert>());
    expect((parseExCommand('42') as ExGoToLine).line, 42);
    expect((parseExCommand('wat') as ExUnknown).text, 'wat');
  });

  test('vim insert keys place the caret and open lines', () {
    const text = 'a\n  bc\nd';
    // caret on "b" (offset 4)
    expect(applyInsertKey(text, 4, 'i'), (text, 4));
    expect(applyInsertKey(text, 4, 'a'), (text, 5));
    expect(applyInsertKey(text, 6, 'a'), (text, 6)); // already at line end
    expect(applyInsertKey(text, 4, 'I'), (text, 4));
    expect(applyInsertKey(text, 2, 'I'), (text, 4)); // skips the indent
    expect(applyInsertKey(text, 4, 'A'), (text, 6));
    expect(applyInsertKey(text, 4, 'o'), ('a\n  bc\n  \nd', 9));
    expect(applyInsertKey(text, 4, 'O'), ('a\n  \n  bc\nd', 4));
    expect(applyInsertKey('', 0, 'o'), ('\n', 1));
  });

  test('indent unit follows the file', () {
    expect(indentUnit('a\n\tb\n'), '\t');
    expect(indentUnit('a\n    b\n        c\n'), '    ');
    expect(indentUnit('a\n  b\n    c\n'), '  ');
    expect(indentUnit('plain'), '  ');
  });

  test('line and column, line offsets', () {
    const text = 'ab\ncd\n';
    expect(lineColumnOf(text, 0), (1, 1));
    expect(lineColumnOf(text, 4), (2, 2));
    expect(lineColumnOf(text, 6), (3, 1));
    expect(offsetOfLine(text, 2), 3);
    expect(offsetOfLine(text, 99), 6);
  });

  test(
    'a buffer is read only until insert, tracks and saves changes',
    () async {
      final file = File(p.join(tmp.path, 'f.txt'))..writeAsStringSync('one\n');
      final b = EditBuffer(file.path, 'one\n');
      expect(b.mode, EditMode.normal);
      expect(b.dirty, isFalse);

      b.enterInsert('A');
      expect(b.mode, EditMode.insert);
      b.controller.text = 'one two\n';
      expect(b.dirty, isTrue);
      b.leaveInsert();
      expect(b.mode, EditMode.normal);
      expect(b.dirty, isTrue); // Esc keeps the edit

      // A change on disk does not overwrite unsaved edits.
      b.diskChanged('other\n');
      expect(b.text, 'one two\n');

      expect(await b.save(), isTrue);
      expect(file.readAsStringSync(), 'one two\n');
      expect(b.dirty, isFalse);
      expect(b.message, contains('written'));

      // Clean buffers follow the disk.
      b.diskChanged('three\n');
      expect(b.text, 'three\n');
      expect(b.dirty, isFalse);
      b.dispose();
    },
  );

  test(':e! reverts and the command line can be cancelled', () {
    final b = EditBuffer(p.join(tmp.path, 'g.txt'), 'x');
    b.enterInsert();
    b.controller.text = 'y';
    b.openCommandLine();
    expect(b.mode, EditMode.command);
    b.cancelCommandLine();
    expect(b.mode, EditMode.normal);
    b.revert();
    expect(b.text, 'x');
    expect(b.dirty, isFalse);
    b.dispose();
  });

  test('a save that fails reports an error and stays dirty', () async {
    final b = EditBuffer(p.join(tmp.path, 'missing', 'h.txt'), 'x');
    b.controller.text = 'y';
    expect(await b.save(), isFalse);
    expect(b.dirty, isTrue);
    expect(b.messageIsError, isTrue);
    b.dispose();
  });

  test('buffers keep unsaved edits when released, drop clean ones', () {
    final buffers = EditBuffers();
    var notified = 0;
    buffers.addListener(() => notified++);
    final a = buffers.open('/x/a', 'a');
    expect(identical(buffers.open('/x/a', 'ignored'), a), isTrue);
    a.controller.text = 'changed';
    expect(buffers.isDirty('/x/a'), isTrue);
    expect(notified, 1);
    buffers.release('/x/a');
    expect(buffers.of('/x/a'), same(a)); // still there with its edit

    final b = buffers.open('/x/b', 'b');
    buffers.release('/x/b');
    expect(buffers.of('/x/b'), isNull);
    expect(b.controller, isA<TextEditingController>());

    buffers.discard('/x/a');
    expect(buffers.of('/x/a'), isNull);
    expect(buffers.isDirty('/x/a'), isFalse);
    buffers.dispose();
  });

  test('closing a buffer while it saves is fine', () async {
    final dir = Directory.systemTemp.createTempSync('chanoma_buffer');
    addTearDown(() => dir.deleteSync(recursive: true));
    final b = EditBuffer('${dir.path}/a.txt', '');
    b.controller.text = 'x';
    final saving = b.save();
    b.dispose();
    expect(await saving, isTrue);
    expect(File(b.path).readAsStringSync(), 'x');
  });

  group('new file', () {
    test('resolves paths inside the folder only', () {
      final root = tmp.path;
      File(p.join(root, 'taken.txt')).writeAsStringSync('');
      expect(resolveNewPath(root, 'lib/a.dart').$1, p.join(root, 'lib/a.dart'));
      expect(resolveNewPath(root, '  ').$2, isNotNull);
      expect(resolveNewPath(root, '../out.txt').$2, contains('inside'));
      expect(resolveNewPath(root, 'taken.txt').$2, contains('already exists'));
    });

    test('creates files with parents, and folders with a trailing /', () async {
      final root = tmp.path;
      final (file, e1) = await createEntry(root, 'src/deep/new.txt');
      expect(e1, isNull);
      expect(file!.isDirectory, isFalse);
      expect(File(p.join(root, 'src/deep/new.txt')).existsSync(), isTrue);

      final (dir, e2) = await createEntry(root, 'docs/');
      expect(e2, isNull);
      expect(dir!.isDirectory, isTrue);
      expect(Directory(p.join(root, 'docs')).existsSync(), isTrue);

      final (again, e3) = await createEntry(root, 'src/deep/new.txt');
      expect(again, isNull);
      expect(e3, contains('already exists'));
    });

    test('starts in the active file\'s folder', () {
      expect(newFileStartFolder('/r', '/r/lib/x/a.dart'), 'lib/x/');
      expect(newFileStartFolder('/r', '/r/a.dart'), '');
      expect(newFileStartFolder('/r', null), '');
      expect(newFileStartFolder('/r', '/elsewhere/a.dart'), '');
    });
  });

  test('a file that is not UTF-8 is never edited or written', () async {
    final dir = Directory.systemTemp.createTempSync('chanoma_sjis');
    addTearDown(() => dir.deleteSync(recursive: true));
    final bytes = [0x93, 0xfa, 0x96, 0x7b]; // Shift_JIS
    final file = File('${dir.path}/a.csv')..writeAsBytesSync(bytes);
    final b = EditBuffer(file.path, utf8.decode(bytes, allowMalformed: true));
    addTearDown(b.dispose);
    b.enterInsert();
    expect(b.mode, EditMode.normal);
    expect(await b.save(), isFalse);
    expect(file.readAsBytesSync(), bytes);
  });
}
