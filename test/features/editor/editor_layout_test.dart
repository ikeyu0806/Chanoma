import 'dart:ui' show Rect;

import 'package:flutter_test/flutter_test.dart';
import 'package:ma/features/editor/layout.dart';

void main() {
  late EditorLayout l;
  setUp(() => l = EditorLayout());

  List<String> paths([EditorGroup? g]) => [
    for (final e in (g ?? l.activeGroup).editors) e.path,
  ];

  test('starts with one empty group', () {
    expect(l.groups.length, 1);
    expect(l.activeEditor, isNull);
  });

  test('a preview open replaces the previous preview', () {
    l.open(EditorKind.file, '/a', preview: true);
    l.open(EditorKind.file, '/b', preview: true);
    expect(paths(), ['/b']);
    expect(l.activeEditor!.isPreview, isTrue);
  });

  test('a normal open pins and later previews go beside it', () {
    l.open(EditorKind.file, '/a');
    l.open(EditorKind.file, '/b', preview: true);
    l.open(EditorKind.file, '/c', preview: true);
    expect(paths(), ['/a', '/c']);
    expect(l.activeGroup.editors.first.pinned, isTrue);
  });

  test('opening an open file activates it; a pinned open pins the preview', () {
    l.open(EditorKind.file, '/a', preview: true);
    l.open(EditorKind.file, '/b');
    l.open(EditorKind.file, '/a');
    expect(l.activeEditor!.path, '/a');
    expect(l.activeEditor!.pinned, isTrue);
    expect(paths(), ['/a', '/b']);
  });

  test('the same path as diff and file are two editors', () {
    l.open(EditorKind.file, 'x');
    l.open(EditorKind.diff, 'x');
    expect(l.activeGroup.editors.length, 2);
  });

  test('pin and keepActive', () {
    final t = l.open(EditorKind.file, '/a', preview: true);
    l.pin(l.activeGroupId, t.id);
    expect(t.pinned, isTrue);
    final u = l.open(EditorKind.file, '/b', preview: true);
    expect(l.keepActive(), isTrue);
    expect(u.pinned, isTrue);
  });

  test('closing activates the right neighbour, else the left', () {
    for (final n in ['/a', '/b', '/c']) {
      l.open(EditorKind.file, n);
    }
    l.activateAt(1);
    l.closeActive();
    expect(l.activeEditor!.path, '/c');
    l.closeActive();
    expect(l.activeEditor!.path, '/a');
  });

  test(
    'closing the last editor closes the group unless it is the only one',
    () {
      l.open(EditorKind.file, '/a');
      l.closeActive();
      expect(l.groups.length, 1);
      expect(l.activeEditor, isNull);

      l.open(EditorKind.file, '/a');
      l.split(SplitAxis.horizontal);
      expect(l.groups.length, 2);
      l.closeActive();
      expect(l.groups.length, 1);
      expect(l.activeEditor!.path, '/a');
    },
  );

  test('split duplicates the active editor into a focused new group', () {
    l.open(EditorKind.diff, 'lib/a.dart');
    final first = l.activeGroupId;
    final g = l.split(SplitAxis.horizontal);
    expect(l.groups.length, 2);
    expect(l.activeGroupId, g.id);
    expect(g.active!.path, 'lib/a.dart');
    expect(g.active!.kind, EditorKind.diff);
    expect(g.active!.id, isNot(l.groupById(first)!.active!.id));
    expect(l.root, isA<GroupSplit>());
    expect((l.root as GroupSplit).axis, SplitAxis.horizontal);
    l.split(SplitAxis.vertical);
    expect(l.groups.length, 3);
  });

  test('reopen closed editors, latest first', () {
    l.open(EditorKind.file, '/a');
    l.open(EditorKind.file, '/b');
    l.closeActive();
    l.closeActive();
    expect(l.activeEditor, isNull);
    expect(l.reopenClosed(), isTrue);
    expect(l.activeEditor!.path, '/a');
    expect(l.reopenClosed(), isTrue);
    expect(paths(), ['/a', '/b']);
    expect(l.reopenClosed(), isFalse);
  });

  test('close group editors and close all', () {
    l.open(EditorKind.file, '/a');
    l.split(SplitAxis.horizontal);
    l.open(EditorKind.file, '/b');
    l.closeGroupEditors(l.activeGroupId);
    expect(l.groups.length, 1);
    l.open(EditorKind.file, '/c');
    l.split(SplitAxis.vertical);
    l.closeAll();
    expect(l.groups.length, 1);
    expect(l.editorCount, 0);
    expect(l.reopenClosed(), isTrue);
  });

  test('step and activate by index wrap within the group', () {
    for (final n in ['/a', '/b', '/c']) {
      l.open(EditorKind.file, n);
    }
    expect(l.activeEditor!.path, '/c');
    l.stepEditor(1);
    expect(l.activeEditor!.path, '/a');
    l.stepEditor(-1);
    expect(l.activeEditor!.path, '/c');
    expect(l.activateAt(1), isTrue);
    expect(l.activeEditor!.path, '/b');
    expect(l.activateAt(5), isFalse);
  });

  test('focus group N and by direction', () {
    l.open(EditorKind.file, '/a');
    final g1 = l.activeGroupId;
    final g2 = l.split(SplitAxis.horizontal).id;
    expect(l.focusGroupAt(0), isTrue);
    expect(l.activeGroupId, g1);
    expect(l.focusGroupAt(1), isTrue);
    expect(l.activeGroupId, g2);
    expect(l.focusGroupAt(2), isFalse);
    final rects = {
      g1: const Rect.fromLTWH(0, 0, 100, 100),
      g2: const Rect.fromLTWH(100, 0, 100, 100),
    };
    expect(l.focusDirection(GroupDirection.left, rects), isTrue);
    expect(l.activeGroupId, g1);
    expect(l.focusDirection(GroupDirection.left, rects), isFalse);
  });

  test('prune drops editors and empty groups', () {
    l.open(EditorKind.file, '/a');
    l.open(EditorKind.file, '/gone');
    l.split(SplitAxis.horizontal);
    l.prune((e) => e.path != '/gone');
    expect(paths(l.groups.first), ['/a']);
    l.prune((e) => false);
    expect(l.groups.length, 1);
    expect(l.editorCount, 0);
  });

  test('hint appears only for clashing basenames', () {
    l.open(EditorKind.file, '/r/lib/a/main.dart');
    l.open(EditorKind.file, '/r/lib/b/main.dart');
    l.open(EditorKind.file, '/r/lib/c.dart');
    final e = l.activeGroup.editors;
    expect(editorHint(e[0], e), 'lib/a');
    expect(editorHint(e[1], e), 'lib/b');
    expect(editorHint(e[2], e), isNull);
  });

  test('json round trip keeps groups, editors, pins and the active group', () {
    l.open(EditorKind.diff, 'a.dart');
    l.open(EditorKind.file, '/r/b.dart', preview: true);
    l.split(SplitAxis.vertical);
    l.open(EditorKind.file, '/r/c.dart');
    (l.root as GroupSplit).ratio = 0.3;
    final copy = EditorLayout.fromJson(l.toJson())!;
    expect(copy.groups.length, 2);
    expect(copy.activeGroupId, l.activeGroupId);
    expect((copy.root as GroupSplit).axis, SplitAxis.vertical);
    expect((copy.root as GroupSplit).ratio, closeTo(0.3, 1e-9));
    final g = copy.groups.first;
    expect([for (final e in g.editors) e.path], ['a.dart', '/r/b.dart']);
    expect(g.editors[1].pinned, isFalse);
    expect(g.editors[0].kind, EditorKind.diff);
    expect(g.active!.path, l.groups.first.active!.path);
    // New ids never collide with restored ones.
    final created = copy.open(EditorKind.file, '/new');
    final ids = [
      for (final gg in copy.groups)
        for (final e in gg.editors) e.id,
    ];
    expect(ids.toSet().length, ids.length);
    expect(created.id, isNotEmpty);
  });

  test('bad json is rejected', () {
    expect(EditorLayout.fromJson(null), isNull);
    expect(EditorLayout.fromJson({'root': 1}), isNull);
  });
}
