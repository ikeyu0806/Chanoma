import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ma/app.dart';
import 'package:ma/persistence/app_state_store.dart';
import 'package:ma/platform/new_window.dart';
import 'package:ma/theme/theme_controller.dart';
import 'package:ma/widgets/changes_list_view.dart';
import 'package:ma/widgets/command_palette.dart';
import 'package:ma/widgets/editor_tab_bar.dart';
import 'package:ma/widgets/focus_status_bar.dart';
import 'package:ma/widgets/file_tree_view.dart';
import 'package:ma/workspace/commands.dart';
import 'package:ma/workspace/editor_group_view.dart';
import 'package:path/path.dart' as p;

void git(Directory dir, List<String> args) {
  final r = Process.runSync('git', [
    '-c',
    'user.email=t@example.com',
    '-c',
    'user.name=t',
    ...args,
  ], workingDirectory: dir.path);
  if (r.exitCode != 0) throw StateError('git $args failed: ${r.stderr}');
}

void main() {
  late Directory tmp;
  late Directory repo;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('chanoma_shell');
    repo = Directory(p.join(tmp.path, 'repo'))..createSync();
    git(repo, ['init', '-q']);
    File(p.join(repo.path, 'a.txt')).writeAsStringSync('a1\n');
    File(p.join(repo.path, 'b.txt')).writeAsStringSync('b1\n');
    git(repo, ['add', '.']);
    git(repo, ['commit', '-q', '-m', 'init']);
    File(p.join(repo.path, 'a.txt')).writeAsStringSync('a1\na2\n');
    File(p.join(repo.path, 'b.txt')).writeAsStringSync('b1\nb2\n');
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  AppStateStore store() =>
      AppStateStore(baseDir: Directory(p.join(tmp.path, 'state')));

  Future<void> pumpApp(WidgetTester tester, {String? folder}) async {
    // Real git / file IO must start in the real zone, not the fake one.
    await tester.runAsync(() async {
      await tester.pumpWidget(
        MaApp(
          themeController: ThemeController(
            autoTick: false,
            mode: MaThemeMode.day,
          ),
          initialFolder: folder,
          stateStore: store(),
        ),
      );
    });
    await tester.pump();
  }

  /// Lets real git / file IO finish.
  Future<void> settle(WidgetTester tester, {int ms = 1200}) async {
    for (var i = 0; i < ms ~/ 100; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> press(
    WidgetTester tester,
    LogicalKeyboardKey key, {
    bool meta = false,
    bool shift = false,
    bool alt = false,
    bool ctrl = false,
  }) async {
    if (meta) await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    if (ctrl) await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    if (alt) await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(key);
    if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    if (alt) await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    if (ctrl) await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    if (meta) await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    await tester.pump();
  }

  Finder tabs() => find.byWidgetPredicate((w) {
    final k = w.key;
    return k is ValueKey<String> &&
        k.value.startsWith('editor-tab-') &&
        !k.value.startsWith('editor-tab-close-');
  });

  Finder sidebarRow(Type view, String name) => find.descendant(
    of: find.byType(view),
    matching: find.textContaining(name, findRichText: true),
  );

  testWidgets('starts empty: no tabs, one group', (tester) async {
    await pumpApp(tester);
    expect(find.byType(EditorGroupView), findsOneWidget);
    expect(find.byType(EditorTabBar), findsNothing);
    expect(find.text('chanoma'), findsOneWidget);
    expect(find.text('open a folder to begin'), findsOneWidget);
  });

  testWidgets('opening a folder shows the first change as a preview tab', (
    tester,
  ) async {
    await pumpApp(tester, folder: repo.path);
    await settle(tester);
    expect(tabs(), findsOneWidget);
    expect(find.byType(EditorTabBar), findsOneWidget);
    expect(find.text('±'), findsOneWidget);
  });

  testWidgets('single click previews, double click pins, Cmd+W closes', (
    tester,
  ) async {
    await pumpApp(tester, folder: repo.path);
    await settle(tester);
    await tester.tap(sidebarRow(ChangesListView, 'b.txt'));
    await tester.pump();
    expect(tabs(), findsOneWidget); // replaced the preview

    await tester.tap(sidebarRow(ChangesListView, 'b.txt'));
    await tester.pump(); // second click pins it
    await tester.tap(sidebarRow(ChangesListView, 'a.txt'));
    await tester.pump();
    expect(tabs(), findsNWidgets(2));

    await press(tester, LogicalKeyboardKey.keyW, meta: true);
    expect(tabs(), findsOneWidget);
  });

  testWidgets('Cmd+\\ splits into two groups and Cmd+W closes the copy', (
    tester,
  ) async {
    await pumpApp(tester, folder: repo.path);
    await settle(tester);
    await press(tester, LogicalKeyboardKey.backslash, meta: true);
    expect(find.byType(EditorGroupView), findsNWidgets(2));
    expect(tabs(), findsNWidgets(2));
    await press(tester, LogicalKeyboardKey.keyW, meta: true);
    expect(find.byType(EditorGroupView), findsOneWidget);
    expect(tabs(), findsOneWidget);
  });

  testWidgets('Cmd+K W chord closes the editors of the group', (tester) async {
    await pumpApp(tester, folder: repo.path);
    await settle(tester);
    await tester.tap(sidebarRow(ChangesListView, 'b.txt'));
    await tester.tap(sidebarRow(ChangesListView, 'b.txt'));
    await tester.pump();
    await tester.tap(sidebarRow(ChangesListView, 'a.txt'));
    await tester.pump();
    expect(tabs(), findsNWidgets(2));

    await press(tester, LogicalKeyboardKey.keyK, meta: true);
    expect(find.byKey(const Key('chord-hint')), findsOneWidget);
    await press(tester, LogicalKeyboardKey.keyW);
    expect(find.byKey(const Key('chord-hint')), findsNothing);
    expect(tabs(), findsNothing);

    // Cmd+Shift+T brings one back.
    await press(tester, LogicalKeyboardKey.keyT, meta: true, shift: true);
    expect(tabs(), findsOneWidget);
  });

  testWidgets('a chord times out and clears its hint', (tester) async {
    await pumpApp(tester);
    await press(tester, LogicalKeyboardKey.keyK, meta: true);
    expect(find.byKey(const Key('chord-hint')), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1600));
    expect(find.byKey(const Key('chord-hint')), findsNothing);
  });

  testWidgets('Cmd+Shift+E shows the files tree; clicking opens a file tab', (
    tester,
  ) async {
    await pumpApp(tester, folder: repo.path);
    await settle(tester);
    await press(tester, LogicalKeyboardKey.keyE, meta: true, shift: true);
    expect(find.byType(FileTreeView), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(FileTreeView),
        matching: find.text('b.txt'),
      ),
    );
    await tester.pump();
    await settle(tester, ms: 300);
    expect(tabs(), findsNWidgets(1)); // previews replace each other
    expect(find.text('±'), findsNothing); // the open tab is a file editor
  });

  testWidgets('Cmd+Shift+P opens the palette and Enter runs a command', (
    tester,
  ) async {
    await pumpApp(tester, folder: repo.path);
    await settle(tester);
    await press(tester, LogicalKeyboardKey.keyP, meta: true, shift: true);
    expect(find.byType(CommandPalette), findsOneWidget);
    expect(find.text('split editor right'), findsOneWidget);
    expect(find.text('⌘\\'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'split editor right');
    await tester.pump();
    await press(tester, LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byType(CommandPalette), findsNothing);
    expect(find.byType(EditorGroupView), findsNWidgets(2));
  });

  testWidgets('Cmd+K Z enters zen mode, Esc Esc leaves it', (tester) async {
    await pumpApp(tester);
    expect(find.byType(FocusStatusBar), findsOneWidget);
    await press(tester, LogicalKeyboardKey.keyK, meta: true);
    await press(tester, LogicalKeyboardKey.keyZ);
    expect(find.byType(FocusStatusBar), findsNothing);
    await press(tester, LogicalKeyboardKey.escape);
    expect(find.byType(FocusStatusBar), findsNothing);
    await press(tester, LogicalKeyboardKey.escape);
    expect(find.byType(FocusStatusBar), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('the open editors come back when the folder is reopened', (
    tester,
  ) async {
    await pumpApp(tester, folder: repo.path);
    await settle(tester);
    await tester.tap(sidebarRow(ChangesListView, 'b.txt'));
    await tester.tap(sidebarRow(ChangesListView, 'b.txt'));
    await tester.pump();
    await press(tester, LogicalKeyboardKey.backslash, meta: true);
    expect(find.byType(EditorGroupView), findsNWidgets(2));
    await settle(tester, ms: 2000); // let the debounced save run

    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    await pumpApp(tester, folder: repo.path);
    await settle(tester);
    expect(find.byType(EditorGroupView), findsNWidgets(2));
    expect(tabs(), findsNWidgets(2));
  });

  testWidgets('text size keys still work', (tester) async {
    await pumpApp(tester);
    expect(find.text('100%'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.equal, meta: true);
    expect(find.text('110%'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.digit0, meta: true);
    expect(find.text('100%'), findsOneWidget);
  });

  test('the command table has unique ids and labels', () {
    final commands = buildCommands();
    expect({for (final c in commands) c.id}.length, commands.length);
    final listed = [
      for (final c in commands)
        if (c.palette) c.label,
    ];
    expect(listed.toSet().length, listed.length);
  });

  test('no two commands share a shortcut', () {
    final seen = <String, String>{};
    for (final c in buildCommands()) {
      for (final a in c.activators) {
        final key = 'k:${activatorLabel(a)}';
        expect(seen[key] ?? c.id, c.id, reason: '$key is used twice');
        seen[key] = c.id;
      }
      for (final a in c.chords) {
        final key = 'c:${activatorLabel(a)}';
        expect(seen[key] ?? c.id, c.id, reason: '$key is used twice');
        seen[key] = c.id;
      }
    }
  });

  test('shortcut labels', () {
    final byId = {for (final c in buildCommands()) c.id: c};
    expect(byId['editor.close']!.shortcut, '⌘W');
    expect(byId['editor.closeGroup']!.shortcut, '⌘K W');
    expect(byId['editor.closeAll']!.shortcut, '⌘K ⌘W');
    expect(byId['editor.splitDown']!.shortcut, '⌘K ⌘\\');
    expect(byId['editor.keep']!.shortcut, '⌘K ⏎');
    expect(byId['timer.toggle']!.shortcut, '⌘T');
    expect(byId['view.sideBySide']!.shortcut, '⇧⌘D');
    expect(byId['view.changes']!.shortcut, '⌃⇧G');
    expect(byId['palette.open']!.shortcut, '⇧⌘P');
    expect(byId['view.zen']!.shortcut, '⌘K Z');
  });

  test('filterCommands ranks by fuzzy match', () {
    final r = filterCommands(buildCommands(), 'splt edtr dwn');
    expect(r.first.id, 'editor.splitDown');
    expect(filterCommands(buildCommands(), 'zzzzqq'), isEmpty);
  });

  test('app bundle path from the executable', () {
    expect(
      appBundlePathFrom('/Applications/Chanoma.app/Contents/MacOS/Chanoma'),
      '/Applications/Chanoma.app',
    );
    expect(appBundlePathFrom('/usr/local/bin/dart'), isNull);
  });
}
