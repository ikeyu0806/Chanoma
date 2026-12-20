import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ma/features/editor/layout.dart';
import 'package:ma/shared/git/review_range.dart';
import 'package:ma/app/state/app_state_store.dart';
import 'package:ma/features/review/review_comment.dart';
import 'package:ma/shared/utils/stable_hash.dart';
import 'package:ma/shared/theme/theme_controller.dart';

void main() {
  late Directory dir;
  late AppStateStore store;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('ma_state_');
    store = AppStateStore(baseDir: dir);
  });

  tearDown(() => dir.deleteSync(recursive: true));

  test('last folder round-trip', () async {
    expect(await store.loadLastFolder(), isNull);
    await store.saveLastFolder('/tmp/x');
    expect(await store.loadLastFolder(), '/tmp/x');
  });

  test('clearing the last folder keeps the other settings', () async {
    await store.clearLastFolder();
    await store.saveLastFolder('/tmp/x');
    await store.saveSideBySide(true);
    await store.clearLastFolder();
    expect(await store.loadLastFolder(), isNull);
    expect(await store.loadSideBySide(), isTrue);
  });

  test('settings changed together all stay', () async {
    await store.saveLastFolder('/tmp/x');
    await Future.wait([
      store.saveSideBySide(true),
      store.saveThemeMode(MaThemeMode.night),
      store.clearLastFolder(),
    ]);
    expect(await store.loadSideBySide(), isTrue);
    expect(await store.loadThemeMode(), MaThemeMode.night);
    expect(await store.loadLastFolder(), isNull);
  });

  test('showAiNotes defaults to true and round-trips', () async {
    expect(await store.loadShowAiNotes(), isTrue);
    await store.saveLastFolder('/tmp/x');
    await store.saveShowAiNotes(false);
    expect(await store.loadShowAiNotes(), isFalse);
    expect(await store.loadLastFolder(), '/tmp/x');
    await store.saveShowAiNotes(true);
    expect(await store.loadShowAiNotes(), isTrue);
  });

  test('theme mode defaults to auto and round-trips', () async {
    expect(await store.loadThemeMode(), MaThemeMode.auto);
    await store.saveLastFolder('/tmp/x');
    await store.saveThemeMode(MaThemeMode.night);
    expect(await store.loadThemeMode(), MaThemeMode.night);
    expect(await store.loadLastFolder(), '/tmp/x');
    await store.saveThemeMode(MaThemeMode.day);
    expect(await store.loadThemeMode(), MaThemeMode.day);
  });

  test('text scale defaults to 1.0 and round-trips', () async {
    expect(await store.loadTextScale(), 1.0);
    await store.saveTextScale(1.3);
    expect(await store.loadTextScale(), 1.3);
  });

  test('repo state round-trip', () async {
    const state = RepoState(
      reviewed: {'a.dart': 'abc'},
      comments: [
        ReviewComment(
          id: 'c1',
          path: 'a.dart',
          side: CommentSide.newSide,
          line: 3,
          lineText: 'x',
          body: 'new',
        ),
        ReviewComment(
          id: 'c2',
          path: 'a.dart',
          side: CommentSide.oldSide,
          line: 4,
          lineText: 'y',
          body: 'old',
        ),
        ReviewComment(id: 'c3', path: 'b.dart', body: 'file'),
      ],
    );
    await store.saveRepoState('/repo', state);
    final loaded = await store.loadRepoState('/repo');
    expect(loaded.reviewed, {'a.dart': 'abc'});
    expect(loaded.comments.map((c) => c.id), ['c1', 'c2', 'c3']);
    expect(loaded.comments[0].side, CommentSide.newSide);
    expect(loaded.comments[1].side, CommentSide.oldSide);
    expect(loaded.comments[1].line, 4);
    expect(loaded.comments[1].lineText, 'y');
    expect(loaded.comments[2].isFileLevel, isTrue);
    expect(loaded.comments[2].side, isNull);
  });

  test('missing and corrupt files give empty state', () async {
    expect((await store.loadRepoState('/none')).comments, isEmpty);
    final file = File('${dir.path}/repos/${stableHash('/bad')}.json')
      ..createSync(recursive: true)
      ..writeAsStringSync('{not json');
    expect(file.existsSync(), isTrue);
    final loaded = await store.loadRepoState('/bad');
    expect(loaded.reviewed, isEmpty);
    expect(loaded.comments, isEmpty);
  });

  test('range round-trip and old files default', () async {
    await store.saveRepoState(
      '/r',
      const RepoState(
        reviewed: {},
        comments: [],
        range: ReviewRange.sinceBranch('main'),
      ),
    );
    expect(
      (await store.loadRepoState('/r')).range,
      const ReviewRange.sinceBranch('main'),
    );
    File('${dir.path}/repos/${stableHash('/old')}.json')
      ..createSync(recursive: true)
      ..writeAsStringSync('{"reviewed":{"a":"b"},"comments":[]}');
    final old = await store.loadRepoState('/old');
    expect(old.range, const ReviewRange.uncommitted());
    expect(old.reviewed, {'a': 'b'});
  });

  test('sideBySide round-trip keeps lastFolder', () async {
    expect(await store.loadSideBySide(), isFalse);
    await store.saveLastFolder('/x');
    await store.saveSideBySide(true);
    expect(await store.loadSideBySide(), isTrue);
    expect(await store.loadLastFolder(), '/x');
    await store.saveLastFolder('/y');
    expect(await store.loadSideBySide(), isTrue);
  });

  test('comment templates default and round-trip', () async {
    expect(
      await store.loadCommentTemplates(),
      AppStateStore.defaultCommentTemplates,
    );
    await store.saveLastFolder('/x');
    await store.saveCommentTemplates(['a', 'b']);
    expect(await store.loadCommentTemplates(), ['a', 'b']);
    expect(await store.loadLastFolder(), '/x');
    await store.saveCommentTemplates([]);
    expect(await store.loadCommentTemplates(), isEmpty);
  });

  test('test command override round-trip', () async {
    await store.saveRepoState(
      '/repo',
      const RepoState(reviewed: {}, comments: [], testCommand: 'make check'),
    );
    expect((await store.loadRepoState('/repo')).testCommand, 'make check');
    await store.saveRepoState(
      '/repo',
      const RepoState(reviewed: {}, comments: []),
    );
    expect((await store.loadRepoState('/repo')).testCommand, isNull);
  });

  test(
    'editors are saved per folder and the old layout key is ignored',
    () async {
      final a = EditorLayout();
      a.open(EditorKind.file, '/r1/a.dart');
      a.split(SplitAxis.horizontal);
      final b = EditorLayout();
      b.open(EditorKind.diff, 'lib/x.dart', preview: true);

      await store.saveEditors('/r1', a.toJson());
      await store.saveEditors('/r2', b.toJson());
      expect(await store.loadEditors('/r3'), isNull);

      final ra = EditorLayout.fromJson(await store.loadEditors('/r1'))!;
      expect(ra.groups.length, 2);
      expect(ra.groups.first.editors.single.path, '/r1/a.dart');
      final rb = EditorLayout.fromJson(await store.loadEditors('/r2'))!;
      expect(rb.groups.single.editors.single.pinned, isFalse);
      expect(rb.groups.single.editors.single.kind, EditorKind.diff);
    },
  );
}
