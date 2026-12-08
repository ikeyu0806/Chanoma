import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ma/app.dart';
import 'package:ma/persistence/app_state_store.dart';
import 'package:ma/platform/new_window.dart';
import 'package:ma/theme/theme_controller.dart';
import 'package:ma/widgets/command_palette.dart';
import 'package:ma/widgets/tab_bar.dart';
import 'package:ma/workspace/commands.dart';
import 'package:ma/workspace/workspace_pane.dart';

void main() {
  late Directory tmp;

  setUp(() => tmp = Directory.systemTemp.createTempSync('chanoma_shell'));
  tearDown(() => tmp.deleteSync(recursive: true));

  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(
      MaApp(
        themeController: ThemeController(
          autoTick: false,
          mode: MaThemeMode.day,
        ),
        stateStore: AppStateStore(baseDir: tmp),
      ),
    );
    await tester.pump();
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

  testWidgets('starts with one pane and no tab bar', (tester) async {
    await pumpApp(tester);
    expect(find.byType(WorkspacePane), findsOneWidget);
    expect(find.byType(MaTabBar), findsNothing);
  });

  testWidgets('Cmd+D splits, Cmd+W closes the pane again', (tester) async {
    await pumpApp(tester);
    await press(tester, LogicalKeyboardKey.keyD, meta: true);
    expect(find.byType(WorkspacePane), findsNWidgets(2));
    await press(tester, LogicalKeyboardKey.keyD, meta: true, shift: true);
    expect(find.byType(WorkspacePane), findsNWidgets(3));
    await press(tester, LogicalKeyboardKey.keyW, meta: true);
    await press(tester, LogicalKeyboardKey.keyW, meta: true);
    expect(find.byType(WorkspacePane), findsOneWidget);
  });

  testWidgets('Cmd+T adds a tab and shows the bar; closing returns', (
    tester,
  ) async {
    await pumpApp(tester);
    await press(tester, LogicalKeyboardKey.keyT, meta: true);
    expect(find.byType(MaTabBar), findsOneWidget);
    expect(find.text('new tab'), findsNWidgets(2));
    expect(find.byType(WorkspacePane), findsOneWidget); // only the active tab

    await press(tester, LogicalKeyboardKey.digit1, meta: true);
    await press(tester, LogicalKeyboardKey.digit2, ctrl: true);
    await press(tester, LogicalKeyboardKey.keyW, meta: true); // last pane
    expect(find.byType(MaTabBar), findsNothing);
    expect(find.byType(WorkspacePane), findsOneWidget);

    // Reopen the closed tab.
    await press(tester, LogicalKeyboardKey.keyT, meta: true, shift: true);
    expect(find.byType(MaTabBar), findsOneWidget);
  });

  testWidgets('Cmd+Shift+R renames a tab', (tester) async {
    await pumpApp(tester);
    await press(tester, LogicalKeyboardKey.keyT, meta: true);
    await press(tester, LogicalKeyboardKey.keyR, meta: true, shift: true);
    expect(find.byKey(const Key('tab-rename-field')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('tab-rename-field')), 'review');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(find.text('review'), findsOneWidget);
  });

  testWidgets('Cmd+Shift+P opens the palette and Enter runs a command', (
    tester,
  ) async {
    await pumpApp(tester);
    await press(tester, LogicalKeyboardKey.keyP, meta: true, shift: true);
    expect(find.byType(CommandPalette), findsOneWidget);
    expect(find.text('split right'), findsOneWidget);
    expect(find.text('⌘D'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'split right');
    await tester.pump();
    await press(tester, LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byType(CommandPalette), findsNothing);
    expect(find.byType(WorkspacePane), findsNWidgets(2));
  });

  testWidgets('zoom hides the other pane', (tester) async {
    await pumpApp(tester);
    await press(tester, LogicalKeyboardKey.keyD, meta: true);
    await press(tester, LogicalKeyboardKey.enter, meta: true, shift: true);
    expect(find.byType(WorkspacePane), findsOneWidget);
    await press(tester, LogicalKeyboardKey.enter, meta: true, shift: true);
    expect(find.byType(WorkspacePane), findsNWidgets(2));
  });

  test('the command table has unique ids and labels', () {
    final commands = buildCommands();
    expect({for (final c in commands) c.id}.length, commands.length);
    final listed = [for (final c in commands) if (c.palette) c.label];
    expect(listed.toSet().length, listed.length);
  });

  test('shortcut labels', () {
    final byId = {for (final c in buildCommands()) c.id: c};
    expect(byId['pane.splitDown']!.shortcut, '⇧⌘D');
    expect(byId['timer.toggle']!.shortcut, '⌃⌘T');
    expect(byId['pane.focus.left']!.shortcut, '⌥⌘←');
    expect(byId['palette.open']!.shortcut, '⇧⌘P');
  });

  test('filterCommands ranks by fuzzy match', () {
    final r = filterCommands(buildCommands(), 'splt dwn');
    expect(r.first.id, 'pane.splitDown');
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
