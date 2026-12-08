import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'layout.dart';
import 'app_services.dart';
import 'workspace_pane.dart';

/// What commands can act on. Implemented by the app shell.
abstract interface class CommandHost {
  AppServices get services;

  /// The focused pane of the active tab, if it is built.
  WorkspacePaneState? get pane;

  void newTab();
  void splitPane(SplitAxis axis);
  void closePane();
  void closeTab();
  void closeWindow();
  void reopenClosed();
  void goToTab(int index);
  void goToLastTab();
  void nextTab();
  void previousTab();
  void focusNextPane();
  void focusPreviousPane();
  void focusPaneInDirection(PaneDirection dir);
  void resizePane(PaneDirection dir);
  void equalizePanes();
  void toggleZoom();
  void newWindow();
  void renameTab();
  void openPalette();
  void cycleTheme();
  void showStats();
}

enum CommandScope { app, pane }

/// One entry of the command table. The keyboard bindings and the command
/// palette are both built from the same list, so they cannot drift.
class AppCommand {
  const AppCommand({
    required this.id,
    required this.label,
    required this.scope,
    required this.run,
    this.activators = const [],
    this.keyActivators = const [],
    this.doubleTap = false,
    this.palette = true,
    this.shortcutLabel,
  });

  final String id;

  /// Lowercase, shown in the palette.
  final String label;
  final CommandScope scope;

  /// Returns whether the command did something (single keys that did nothing
  /// are passed on).
  final bool Function(CommandHost host) run;

  /// Shortcuts that work anywhere (they use modifiers).
  final List<SingleActivator> activators;

  /// Bare keys (j, k, g, ⌃D ...) that must not fire while a text field has
  /// focus.
  final List<SingleActivator> keyActivators;

  /// The key activator must be pressed twice quickly (vim's `gg`).
  final bool doubleTap;

  /// Whether the palette lists it.
  final bool palette;
  final String? shortcutLabel;

  /// Shortcut text for tooltips and the palette.
  String get shortcut {
    final explicit = shortcutLabel;
    if (explicit != null) return explicit;
    if (activators.isNotEmpty) return activatorLabel(activators.first);
    if (keyActivators.isNotEmpty) {
      final label = activatorLabel(keyActivators.first);
      return doubleTap ? '$label$label' : label;
    }
    return '';
  }
}

String _keyLabel(LogicalKeyboardKey key) {
  final special = <LogicalKeyboardKey, String>{
    LogicalKeyboardKey.arrowLeft: '←',
    LogicalKeyboardKey.arrowRight: '→',
    LogicalKeyboardKey.arrowUp: '↑',
    LogicalKeyboardKey.arrowDown: '↓',
    LogicalKeyboardKey.enter: '⏎',
    LogicalKeyboardKey.tab: '⇥',
    LogicalKeyboardKey.equal: '=',
    LogicalKeyboardKey.add: '+',
    LogicalKeyboardKey.numpadAdd: '+',
    LogicalKeyboardKey.semicolon: ';',
    LogicalKeyboardKey.minus: '−',
    LogicalKeyboardKey.numpadSubtract: '−',
    LogicalKeyboardKey.bracketLeft: '[',
    LogicalKeyboardKey.bracketRight: ']',
    LogicalKeyboardKey.braceLeft: '[',
    LogicalKeyboardKey.braceRight: ']',
    LogicalKeyboardKey.home: 'Home',
    LogicalKeyboardKey.end: 'End',
  };
  final s = special[key];
  if (s != null) return s;
  final label = key.keyLabel;
  return label.length == 1 ? label.toUpperCase() : label;
}

/// "⌃⌥⇧⌘K" style label for [a].
String activatorLabel(SingleActivator a) {
  final b = StringBuffer();
  if (a.control) b.write('⌃');
  if (a.alt) b.write('⌥');
  if (a.shift) b.write('⇧');
  if (a.meta) b.write('⌘');
  b.write(_keyLabel(a.trigger));
  return b.toString();
}

SingleActivator _k(
  LogicalKeyboardKey key, {
  bool meta = false,
  bool ctrl = false,
  bool alt = false,
  bool shift = false,
}) => SingleActivator(key, meta: meta, control: ctrl, alt: alt, shift: shift);

const _digits = [
  LogicalKeyboardKey.digit1,
  LogicalKeyboardKey.digit2,
  LogicalKeyboardKey.digit3,
  LogicalKeyboardKey.digit4,
  LogicalKeyboardKey.digit5,
  LogicalKeyboardKey.digit6,
  LogicalKeyboardKey.digit7,
  LogicalKeyboardKey.digit8,
  LogicalKeyboardKey.digit9,
];

AppCommand _app(
  String id,
  String label,
  void Function(CommandHost h) run, {
  List<SingleActivator> keys = const [],
  bool palette = true,
}) => AppCommand(
  id: id,
  label: label,
  scope: CommandScope.app,
  run: (h) {
    run(h);
    return true;
  },
  activators: keys,
  palette: palette,
);

AppCommand _pane(
  String id,
  String label,
  bool Function(WorkspacePaneState p) run, {
  List<SingleActivator> keys = const [],
  List<SingleActivator> bare = const [],
  bool doubleTap = false,
  String? shortcutLabel,
}) => AppCommand(
  id: id,
  label: label,
  scope: CommandScope.pane,
  run: (h) {
    final p = h.pane;
    return p != null && run(p);
  },
  activators: keys,
  keyActivators: bare,
  doubleTap: doubleTap,
  shortcutLabel: shortcutLabel,
);

/// The single source of truth for commands and their shortcuts
/// (⌘ = meta). Pane-scoped commands act on the focused pane.
List<AppCommand> buildCommands() {
  final plusKeys = [
    LogicalKeyboardKey.equal,
    LogicalKeyboardKey.add,
    LogicalKeyboardKey.numpadAdd,
    LogicalKeyboardKey.semicolon,
  ];
  final dirs = {
    PaneDirection.left: ('left', LogicalKeyboardKey.arrowLeft),
    PaneDirection.right: ('right', LogicalKeyboardKey.arrowRight),
    PaneDirection.up: ('up', LogicalKeyboardKey.arrowUp),
    PaneDirection.down: ('down', LogicalKeyboardKey.arrowDown),
  };
  return [
    // Tabs, panes, window.
    _app('tab.new', 'new tab', (h) => h.newTab(), keys: [
      _k(LogicalKeyboardKey.keyT, meta: true),
    ]),
    _app('pane.splitRight', 'split right', (h) => h.splitPane(SplitAxis.horizontal), keys: [
      _k(LogicalKeyboardKey.keyD, meta: true),
    ]),
    _app('pane.splitDown', 'split down', (h) => h.splitPane(SplitAxis.vertical), keys: [
      _k(LogicalKeyboardKey.keyD, meta: true, shift: true),
    ]),
    _app('pane.close', 'close pane', (h) => h.closePane(), keys: [
      _k(LogicalKeyboardKey.keyW, meta: true),
    ]),
    _app('tab.close', 'close tab', (h) => h.closeTab(), keys: [
      _k(LogicalKeyboardKey.keyW, meta: true, alt: true),
    ]),
    _app('window.close', 'close window', (h) => h.closeWindow(), keys: [
      _k(LogicalKeyboardKey.keyW, meta: true, shift: true),
    ]),
    _app('closed.reopen', 'reopen closed pane or tab', (h) => h.reopenClosed(), keys: [
      _k(LogicalKeyboardKey.keyT, meta: true, shift: true),
    ]),
    for (var i = 0; i < 8; i++)
      _app('tab.goto${i + 1}', 'go to tab ${i + 1}', (h) => h.goToTab(i), palette: false, keys: [
        _k(_digits[i], meta: true),
        _k(_digits[i], ctrl: true),
      ]),
    _app('tab.last', 'go to last tab', (h) => h.goToLastTab(), palette: false, keys: [
      _k(_digits[8], meta: true),
      _k(_digits[8], ctrl: true),
    ]),
    _app('tab.next', 'next tab', (h) => h.nextTab(), keys: [
      _k(LogicalKeyboardKey.tab, ctrl: true),
      _k(LogicalKeyboardKey.bracketRight, meta: true, shift: true),
      _k(LogicalKeyboardKey.braceRight, meta: true, shift: true),
    ]),
    _app('tab.previous', 'previous tab', (h) => h.previousTab(), keys: [
      _k(LogicalKeyboardKey.tab, ctrl: true, shift: true),
      _k(LogicalKeyboardKey.bracketLeft, meta: true, shift: true),
      _k(LogicalKeyboardKey.braceLeft, meta: true, shift: true),
    ]),
    _app('pane.next', 'next pane', (h) => h.focusNextPane(), keys: [
      _k(LogicalKeyboardKey.bracketRight, meta: true),
    ]),
    _app('pane.previous', 'previous pane', (h) => h.focusPreviousPane(), keys: [
      _k(LogicalKeyboardKey.bracketLeft, meta: true),
    ]),
    for (final e in dirs.entries)
      _app('pane.focus.${e.value.$1}', 'focus pane ${e.value.$1}', (h) => h.focusPaneInDirection(e.key), keys: [
        _k(e.value.$2, meta: true, alt: true),
      ]),
    for (final e in dirs.entries)
      _app('pane.resize.${e.value.$1}', 'resize pane ${e.value.$1}', (h) => h.resizePane(e.key), keys: [
        _k(e.value.$2, meta: true, ctrl: true),
      ]),
    _app('pane.equalize', 'equalize panes', (h) => h.equalizePanes(), keys: [
      _k(LogicalKeyboardKey.equal, meta: true, ctrl: true),
      _k(LogicalKeyboardKey.equal, meta: true, ctrl: true, shift: true),
      _k(LogicalKeyboardKey.add, meta: true, ctrl: true, shift: true),
    ]),
    _app('pane.zoom', 'zoom pane', (h) => h.toggleZoom(), keys: [
      _k(LogicalKeyboardKey.enter, meta: true, shift: true),
    ]),
    _app('window.new', 'new window', (h) => h.newWindow(), keys: [
      _k(LogicalKeyboardKey.keyN, meta: true),
      _k(LogicalKeyboardKey.keyN, meta: true, shift: true),
    ]),
    _app('tab.rename', 'rename tab', (h) => h.renameTab(), keys: [
      _k(LogicalKeyboardKey.keyR, meta: true, shift: true),
    ]),
    _app('palette.open', 'command palette', (h) => h.openPalette(), keys: [
      _k(LogicalKeyboardKey.keyP, meta: true, shift: true),
    ]),
    // App-wide.
    _app('theme.cycle', 'switch theme', (h) => h.cycleTheme(), keys: [
      _k(LogicalKeyboardKey.keyL, meta: true, shift: true),
    ]),
    _app('stats.show', 'show stats', (h) => h.showStats(), keys: [
      _k(LogicalKeyboardKey.keyY, meta: true, shift: true),
    ]),
    _app('timer.toggle', 'start / pause focus timer', (h) => h.services.timer.toggle(), keys: [
      _k(LogicalKeyboardKey.keyT, meta: true, ctrl: true),
    ]),
    _app('text.larger', 'larger text', (h) => h.services.textScale.increase(), keys: [
      for (final k in plusKeys) ...[
        _k(k, meta: true),
        _k(k, meta: true, shift: true),
      ],
    ]),
    _app('text.smaller', 'smaller text', (h) => h.services.textScale.decrease(), keys: [
      _k(LogicalKeyboardKey.minus, meta: true),
      _k(LogicalKeyboardKey.numpadSubtract, meta: true),
    ]),
    _app('text.reset', 'reset text size', (h) => h.services.textScale.reset(), keys: [
      _k(LogicalKeyboardKey.digit0, meta: true),
      _k(LogicalKeyboardKey.numpad0, meta: true),
    ]),
    // Pane-level.
    _pane('folder.open', 'open folder', (p) { p.openFolder(); return true; }, keys: [
      _k(LogicalKeyboardKey.keyO, meta: true),
    ]),
    _pane('file.quickOpen', 'quick open file', (p) { p.quickOpen(); return true; }, keys: [
      _k(LogicalKeyboardKey.keyP, meta: true),
    ]),
    _pane('find.open', 'find in file', (p) { p.openFind(); return true; }, keys: [
      _k(LogicalKeyboardKey.keyF, meta: true),
    ]),
    _pane('find.next', 'next match', (p) => p.findNext(), keys: [
      _k(LogicalKeyboardKey.keyG, meta: true),
      _k(LogicalKeyboardKey.keyG, meta: true, alt: true),
    ]),
    _pane('find.previous', 'previous match', (p) => p.findPrevious(), keys: [
      _k(LogicalKeyboardKey.keyG, meta: true, shift: true),
    ]),
    _pane('tests.run', 'run tests', (p) { p.runTests(); return true; }, keys: [
      _k(LogicalKeyboardKey.keyR, meta: true),
    ]),
    _pane('review.markNext', 'mark reviewed and go to next', (p) => p.markReviewedAndNext(), keys: [
      _k(LogicalKeyboardKey.enter, meta: true),
    ]),
    _pane('notes.copy', 'copy notes', (p) { p.copyPrompt(); return true; }, keys: [
      _k(LogicalKeyboardKey.keyC, meta: true, shift: true),
    ]),
    _pane('review.summary', 'review summary', (p) { p.showSummary(); return true; }, keys: [
      _k(LogicalKeyboardKey.keyS, meta: true, shift: true),
    ]),
    _pane('view.sideBySide', 'toggle side by side', (p) { p.toggleSideBySide(); return true; }, keys: [
      _k(LogicalKeyboardKey.keyS, meta: true, alt: true),
    ]),
    _pane('mode.changes', 'show changes', (p) { p.showChanges(); return true; }, keys: [
      _k(LogicalKeyboardKey.digit1, meta: true, shift: true),
    ]),
    _pane('mode.files', 'show files', (p) { p.showFiles(); return true; }, keys: [
      _k(LogicalKeyboardKey.digit2, meta: true, shift: true),
    ]),
    _pane('mode.toggle', 'toggle changes / files', (p) { p.toggleMode(); return true; }, keys: [
      _k(LogicalKeyboardKey.keyB, meta: true, alt: true),
    ]),
    _pane('sidebar.toggle', 'toggle sidebar', (p) { p.toggleSidebar(); return true; }, keys: [
      _k(LogicalKeyboardKey.keyB, meta: true),
    ]),
    _pane('file.next', 'next file', (p) => p.nextFile(), bare: [
      _k(LogicalKeyboardKey.keyJ),
      _k(LogicalKeyboardKey.arrowDown),
      _k(LogicalKeyboardKey.bracketRight),
    ], shortcutLabel: 'j  ]'),
    _pane('file.previous', 'previous file', (p) => p.previousFile(), bare: [
      _k(LogicalKeyboardKey.keyK),
      _k(LogicalKeyboardKey.arrowUp),
      _k(LogicalKeyboardKey.bracketLeft),
    ], shortcutLabel: 'k  ['),
    _pane('scroll.top', 'scroll to top', (p) => p.scrollToTop(), keys: [
      _k(LogicalKeyboardKey.arrowUp, meta: true),
      _k(LogicalKeyboardKey.home, meta: true),
    ], bare: [
      _k(LogicalKeyboardKey.keyG),
    ], doubleTap: true, shortcutLabel: 'gg  ⌘↑'),
    _pane('scroll.bottom', 'scroll to bottom', (p) => p.scrollToBottom(), keys: [
      _k(LogicalKeyboardKey.arrowDown, meta: true),
      _k(LogicalKeyboardKey.end, meta: true),
    ], bare: [
      _k(LogicalKeyboardKey.keyG, shift: true),
    ], shortcutLabel: '⇧G  ⌘↓'),
    _pane('scroll.halfDown', 'scroll half page down', (p) => p.scrollHalfPage(down: true), bare: [
      _k(LogicalKeyboardKey.keyD, ctrl: true),
    ]),
    _pane('scroll.halfUp', 'scroll half page up', (p) => p.scrollHalfPage(down: false), bare: [
      _k(LogicalKeyboardKey.keyU, ctrl: true),
    ]),
  ];
}

/// Keyboard bindings for every modifier shortcut in [commands].
Map<ShortcutActivator, VoidCallback> commandBindings(
  List<AppCommand> commands,
  CommandHost host,
) => {
  for (final c in commands)
    for (final a in c.activators) a: () => c.run(host),
};
