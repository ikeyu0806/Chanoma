import 'dart:io';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ma/app/app.dart';
import 'package:ma/app/state/app_state_store.dart';
import 'package:ma/app/platform/new_window.dart';
import 'package:ma/shared/theme/theme_controller.dart';
import 'package:ma/features/review/widgets/changes_list_view.dart';
import 'package:ma/app/commands/command_palette.dart';
import 'package:ma/features/editor/widgets/editor_tab_bar.dart';
import 'package:ma/app/widgets/focus_status_bar.dart';
import 'package:ma/features/files/widgets/file_tree_view.dart';
import 'package:ma/app/commands/commands.dart';
import 'package:ma/app/editors/editor_group_view.dart';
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
  tearDown(() {
    // A save still in flight may add a file while the folder is deleted.
    for (var i = 0; i < 5 && tmp.existsSync(); i++) {
      try {
        tmp.deleteSync(recursive: true);
      } on FileSystemException {
        sleep(const Duration(milliseconds: 50));
      }
    }
  });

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

  /// Waits until [done], letting real git / file IO run meanwhile. Each wait
  /// moves pending IO along one step, so a fixed wait can be too short.
  Future<void> waitFor(
    WidgetTester tester,
    bool Function() done, {
    String? reason,
  }) async {
    final clock = Stopwatch()..start();
    while (!done()) {
      if (clock.elapsed > const Duration(seconds: 20)) {
        fail('timed out waiting${reason == null ? '' : ': $reason'}');
      }
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 10));
    }
  }

  bool shown(Finder finder) => finder.evaluate().isNotEmpty;

  /// What [file] holds, or null while it doesn't exist.
  String? contentOf(File file) =>
      file.existsSync() ? file.readAsStringSync() : null;

  /// Whether the insert-mode field has the keyboard.
  bool typing() {
    final field = find.byKey(const Key('code-edit-field')).evaluate();
    return field.isNotEmpty &&
        (field.first.widget as TextField).focusNode!.hasFocus;
  }

  /// Runs the app for [ms] more, for nothing in particular.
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

  /// Starts the app in the test repository and waits for it to load.
  Future<void> openRepo(WidgetTester tester) async {
    await pumpApp(tester, folder: repo.path);
    await waitFor(
      tester,
      () => shown(tabs()) && shown(sidebarRow(ChangesListView, 'b.txt')),
      reason: 'the folder to load',
    );
  }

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
    await openRepo(tester);
    expect(tabs(), findsOneWidget);
    expect(find.byType(EditorTabBar), findsOneWidget);
    expect(find.text('±'), findsOneWidget);
  });

  testWidgets('single click previews, double click pins, Cmd+W closes', (
    tester,
  ) async {
    await openRepo(tester);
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
    await openRepo(tester);
    await press(tester, LogicalKeyboardKey.backslash, meta: true);
    expect(find.byType(EditorGroupView), findsNWidgets(2));
    expect(tabs(), findsNWidgets(2));
    await press(tester, LogicalKeyboardKey.keyW, meta: true);
    expect(find.byType(EditorGroupView), findsOneWidget);
    expect(tabs(), findsOneWidget);
  });

  testWidgets('Cmd+K W chord closes the editors of the group', (tester) async {
    await openRepo(tester);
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
    await openRepo(tester);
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

  Future<void> openFileTab(WidgetTester tester, String name) async {
    await press(tester, LogicalKeyboardKey.keyE, meta: true, shift: true);
    // The editor reads the file with real IO: start it in the real zone.
    await tester.runAsync(() async {
      await tester.tap(
        find.descendant(
          of: find.byType(FileTreeView),
          matching: find.text(name),
        ),
      );
      await tester.pump();
    });
    await waitFor(
      tester,
      () => shown(find.text('NORMAL · read only')),
      reason: '$name to open',
    );
  }

  /// Runs [cmd] on the `:` line and waits until [done].
  Future<void> exCommand(
    WidgetTester tester,
    String cmd, {
    required bool Function() done,
  }) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.semicolon, character: ':');
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
    await tester.pump();
    await tester.enterText(find.byKey(const Key('ex-command-field')), cmd);
    // :w writes with real IO: run it in the real zone.
    await tester.runAsync(() async {
      await tester.testTextInput.receiveAction(TextInputAction.done);
    });
    await tester.pump();
    await waitFor(tester, done, reason: ':$cmd');
  }

  testWidgets('files are read only until i; Esc then :w saves', (
    tester,
  ) async {
    await openRepo(tester);
    await openFileTab(tester, 'b.txt');
    expect(find.byKey(const Key('code-edit-field')), findsNothing);
    expect(find.text('NORMAL · read only'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyI, character: 'i');
    await tester.pump();
    await tester.pump();
    final field = find.byKey(const Key('code-edit-field'));
    expect(field, findsOneWidget);
    expect(find.text('-- INSERT --'), findsOneWidget);

    await tester.enterText(field, 'b1\nb2\nb3\n');
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(field, findsNothing);
    expect(find.byKey(const Key('mode-line-dirty')), findsOneWidget);
    // The unsaved edit shows in the read-only view.
    expect(find.textContaining('b3', findRichText: true), findsWidgets);

    await exCommand(
      tester,
      'w',
      done: () =>
          contentOf(File(p.join(repo.path, 'b.txt'))) == 'b1\nb2\nb3\n' &&
          !shown(find.byKey(const Key('mode-line-dirty'))),
    );
    expect(
      File(p.join(repo.path, 'b.txt')).readAsStringSync(),
      'b1\nb2\nb3\n',
    );
    expect(find.byKey(const Key('mode-line-dirty')), findsNothing);
  });

  testWidgets(':q refuses unsaved changes, :q! drops them and closes', (
    tester,
  ) async {
    await openRepo(tester);
    await openFileTab(tester, 'b.txt');
    await tester.tap(find.text('edit'));
    await tester.pump();
    await tester.pump();
    await tester.enterText(find.byKey(const Key('code-edit-field')), 'zzz');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();

    await exCommand(
      tester,
      'q',
      done: () => shown(find.textContaining('no write since last change')),
    );
    expect(tabs(), findsNWidgets(1));
    expect(find.textContaining('no write since last change'), findsOneWidget);
    await exCommand(tester, 'q!', done: () => !shown(tabs()));
    expect(tabs(), findsNothing);
    expect(File(p.join(repo.path, 'b.txt')).readAsStringSync(), 'b1\nb2\n');
  });

  testWidgets('Cmd+S saves while typing', (tester) async {
    await openRepo(tester);
    await openFileTab(tester, 'a.txt');
    await tester.sendKeyEvent(LogicalKeyboardKey.keyO, character: 'o');
    await tester.pump();
    await tester.pump();
    await tester.enterText(find.byKey(const Key('code-edit-field')), 'hi\n');
    await tester.runAsync(() async {
      await press(tester, LogicalKeyboardKey.keyS, meta: true);
    });
    await waitFor(
      tester,
      () => contentOf(File(p.join(repo.path, 'a.txt'))) == 'hi\n',
      reason: 'the save',
    );
    expect(File(p.join(repo.path, 'a.txt')).readAsStringSync(), 'hi\n');
    expect(find.text('-- INSERT --'), findsOneWidget); // still typing
  });

  testWidgets('Cmd+Alt+N makes a file at a path, ready to type', (
    tester,
  ) async {
    await openRepo(tester);
    await press(tester, LogicalKeyboardKey.keyN, meta: true, alt: true);
    await tester.pump();
    final field = find.byKey(const Key('new-file-field'));
    expect(field, findsOneWidget);
    await tester.enterText(field, 'notes/todo.md');
    // Creating and reading the file is real IO: run it in the real zone.
    await tester.runAsync(() async {
      await tester.testTextInput.receiveAction(TextInputAction.done);
    });
    await waitFor(
      tester,
      () =>
          typing() &&
          shown(
            find.descendant(
              of: find.byType(FileTreeView),
              matching: find.text('todo.md'),
            ),
          ),
      reason: 'the new file to open',
    );
    expect(File(p.join(repo.path, 'notes', 'todo.md')).existsSync(), isTrue);
    expect(field, findsNothing);
    expect(
      find.descendant(of: tabs(), matching: find.text('todo.md')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('code-edit-field')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(FileTreeView),
        matching: find.text('todo.md'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('the memo button opens a memo ready to type', (
    tester,
  ) async {
    await openRepo(tester);
    await tester.tap(find.byKey(const Key('memo-button')));
    await tester.pump();
    await tester.pump();
    final field = find.byKey(const Key('code-edit-field'));
    expect(field, findsOneWidget); // at once: no name asked
    expect(tester.widget<TextField>(field).focusNode!.hasFocus, isTrue);
    final draft = File(p.join(tmp.path, 'state', 'drafts', 'memo-1'));
    tester.testTextInput.enterText('hey!');
    await tester.pump();
    expect(draft.readAsStringSync(), 'hey!');
    await settle(tester, ms: 300);
    expect(find.text('hey!'), findsOneWidget);

    // Closing keeps it; Cmd+Shift+T brings it back.
    await press(tester, LogicalKeyboardKey.keyW, meta: true);
    await settle(tester, ms: 300);
    expect(draft.existsSync(), isTrue);
    await press(tester, LogicalKeyboardKey.keyT, meta: true, shift: true);
    await waitFor(tester, typing, reason: 'the reopened file');
    expect(find.textContaining('kept until you save'), findsOneWidget);
    // Ready to type again, at the end.
    final reopened = tester.widget<TextField>(field);
    expect(reopened.focusNode!.hasFocus, isTrue);
    expect(reopened.controller!.selection.baseOffset, 4);

    // Cmd+S gives it a name and stays in the file.
    await press(tester, LogicalKeyboardKey.keyS, meta: true);
    await tester.pump();
    await tester.enterText(
      find.byKey(const Key('new-file-field')),
      'notes/memo.md',
    );
    await tester.runAsync(() async {
      await tester.testTextInput.receiveAction(TextInputAction.done);
    });
    await waitFor(
      tester,
      () =>
          contentOf(File(p.join(repo.path, 'notes', 'memo.md'))) == 'hey!' &&
          !draft.existsSync() &&
          typing() &&
          !shown(find.text('memo-1')),
      reason: 'the save',
    );
    expect(
      File(p.join(repo.path, 'notes', 'memo.md')).readAsStringSync(),
      'hey!',
    );
    expect(draft.existsSync(), isFalse);
    expect(
      find.descendant(of: tabs(), matching: find.text('memo.md')),
      findsOneWidget,
    );
    expect(find.text('memo-1'), findsNothing);
    expect(find.text('-- INSERT --'), findsOneWidget);
    expect(tester.widget<TextField>(field).focusNode!.hasFocus, isTrue);
  });

  testWidgets('a memo works without a folder; empty ones go', (
    tester,
  ) async {
    await pumpApp(tester);
    await press(tester, LogicalKeyboardKey.keyN, meta: true);
    await tester.pump();
    final drafts = Directory(p.join(tmp.path, 'state', 'drafts'));
    expect(find.byKey(const Key('code-edit-field')), findsOneWidget);
    expect(drafts.listSync(), hasLength(1));
    await press(tester, LogicalKeyboardKey.keyW, meta: true);
    await settle(tester, ms: 300);
    expect(drafts.listSync(), isEmpty);
    expect(tabs(), findsNothing);

    // :q! throws a written one away.
    await press(tester, LogicalKeyboardKey.keyN, meta: true);
    await tester.pump();
    tester.testTextInput.enterText('x');
    await settle(tester, ms: 300);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await exCommand(tester, 'q!', done: () => !shown(tabs()));
    await settle(tester, ms: 300);
    expect(drafts.listSync(), isEmpty);
    expect(tabs(), findsNothing);
  });

  testWidgets('memos come back after a restart', (tester) async {
    await openRepo(tester);
    await press(tester, LogicalKeyboardKey.keyN, meta: true);
    await tester.pump();
    tester.testTextInput.enterText('keep me');
    final settings = File(p.join(tmp.path, 'state', 'settings.json'));
    await waitFor(
      tester,
      () => contentOf(settings)?.contains('memo-1') ?? false,
      reason: 'the layout to be saved',
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    await openRepo(tester);
    await waitFor(tester, typing, reason: 'the memo');
    expect(
      find.descendant(of: tabs(), matching: find.text('memo-1')),
      findsOneWidget,
    );
    final field = tester.widget<TextField>(
      find.byKey(const Key('code-edit-field')),
    );
    expect(field.controller!.text, 'keep me');
    expect(field.focusNode!.hasFocus, isTrue);
  });

  testWidgets('a new file says when the file exists', (tester) async {
    await openRepo(tester);
    await press(tester, LogicalKeyboardKey.keyE, meta: true, shift: true);
    await tester.tap(find.byKey(const Key('new-file-button')));
    await tester.pump();
    await tester.enterText(find.byKey(const Key('new-file-field')), 'a.txt');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await waitFor(tester, () => shown(find.textContaining('already exists')));
    expect(find.textContaining('already exists'), findsOneWidget);
  });

  testWidgets('Cmd+Shift+P opens the palette and Enter runs a command', (
    tester,
  ) async {
    await openRepo(tester);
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
    await openRepo(tester);
    await tester.tap(sidebarRow(ChangesListView, 'b.txt'));
    await tester.tap(sidebarRow(ChangesListView, 'b.txt'));
    await tester.pump();
    await press(tester, LogicalKeyboardKey.backslash, meta: true);
    expect(find.byType(EditorGroupView), findsNWidgets(2));
    final settings = File(p.join(tmp.path, 'state', 'settings.json'));
    await waitFor(
      tester,
      () => contentOf(settings)?.contains('"split"') ?? false,
      reason: 'the layout to be saved',
    );

    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    await openRepo(tester);
    expect(find.byType(EditorGroupView), findsNWidgets(2));
    expect(tabs(), findsNWidgets(2));
  });

  testWidgets('closing the folder empties the window but keeps memos', (
    tester,
  ) async {
    await openRepo(tester);
    await press(tester, LogicalKeyboardKey.keyN, meta: true);
    await tester.pump();
    tester.testTextInput.enterText('keep me');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    final settings = File(p.join(tmp.path, 'state', 'settings.json'));
    await waitFor(
      tester,
      () => contentOf(settings)?.contains('lastFolder') ?? false,
      reason: 'the folder to be remembered',
    );

    await tester.tap(find.byKey(const Key('close-folder-button')));
    await tester.pump();
    expect(find.text('chanoma'), findsOneWidget);
    expect(find.byType(ChangesListView), findsNothing);
    expect(find.byType(FileTreeView), findsNothing);
    expect(find.byKey(const Key('close-folder-button')), findsNothing);
    expect(tabs(), findsOneWidget);
    expect(
      find.descendant(of: tabs(), matching: find.text('memo-1')),
      findsOneWidget,
    );
    await waitFor(
      tester,
      () => !(contentOf(settings)?.contains('lastFolder') ?? true),
      reason: 'the folder to be forgotten',
    );

    // The next launch starts with no folder.
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    await pumpApp(tester);
    await settle(tester, ms: 500);
    expect(find.text('open a folder to begin'), findsOneWidget);
  });

  testWidgets('Cmd+K F closes the folder', (tester) async {
    await openRepo(tester);
    await press(tester, LogicalKeyboardKey.keyK, meta: true);
    await press(tester, LogicalKeyboardKey.keyF);
    expect(tabs(), findsNothing);
    expect(find.text('open a folder to begin'), findsOneWidget);
  });

  /// What the macOS runner sends for "Open With" and drops.
  Future<void> openFromFinder(WidgetTester tester, List<String> paths) async {
    await tester.runAsync(
      () => tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'dev.ikeyu.ma/open',
        const StandardMethodCodec().encodeMethodCall(MethodCall('open', paths)),
        (_) {},
      ),
    );
    await tester.pump();
  }

  testWidgets('a file from Finder opens without a folder', (tester) async {
    final file = File(p.join(tmp.path, 'loose.txt'))
      ..writeAsStringSync('hello loose\n');
    await pumpApp(tester);
    await openFromFinder(tester, [file.path]);
    await waitFor(
      tester,
      () => shown(find.textContaining('hello loose', findRichText: true)),
    );
    expect(tabs(), findsOneWidget);
  });

  testWidgets('files the app was launched with open beside the last folder', (
    tester,
  ) async {
    final file = File(p.join(tmp.path, 'loose.txt'))
      ..writeAsStringSync('hello loose\n');
    await tester.runAsync(() => store().saveLastFolder(repo.path));
    const channel = MethodChannel('dev.ikeyu.ma/open');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (_) async => [file.path]);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await pumpApp(tester);
    await waitFor(
      tester,
      () => shown(find.textContaining('hello loose', findRichText: true)),
    );
    expect(tabs(), findsNWidgets(2)); // the folder's first change is kept
  });

  testWidgets('quitting asks about unsaved changes', (tester) async {
    await openRepo(tester);
    await openFileTab(tester, 'b.txt');
    expect(await tester.binding.handleRequestAppExit(), AppExitResponse.exit);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyI, character: 'i');
    await tester.pump();
    await tester.pump();
    await tester.enterText(find.byKey(const Key('code-edit-field')), 'new\n');
    await tester.pump();

    var answer = tester.binding.handleRequestAppExit();
    await tester.pumpAndSettle();
    await tester.tap(find.text('cancel'));
    await tester.pumpAndSettle();
    expect(await answer, AppExitResponse.cancel);

    AppExitResponse? response;
    answer = tester.binding.handleRequestAppExit()
      ..then((r) => response = r);
    await tester.pumpAndSettle();
    await tester.tap(find.text('save'));
    await waitFor(tester, () => response != null);
    expect(response, AppExitResponse.exit);
    expect(File(p.join(repo.path, 'b.txt')).readAsStringSync(), 'new\n');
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
    expect(byId['folder.close']!.shortcut, '⌘K F');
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
