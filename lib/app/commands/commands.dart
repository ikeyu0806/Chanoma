import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../features/editor/layout.dart';
import '../app_services.dart';

/// What commands can act on. Implemented by the app shell.
abstract interface class CommandHost {
  AppServices get services;

  // Editors and groups.
  void closeEditor();
  void closeGroupEditors();
  void closeAllEditors();
  void reopenEditor();
  void nextEditor();
  void previousEditor();
  void openEditorAt(int index);
  void splitEditor(SplitAxis axis);
  void focusGroupAt(int index);
  void focusGroupInDirection(GroupDirection dir);
  void keepEditor();

  // Views.
  void toggleSidebar();
  void showExplorer();
  void showChanges();
  void openPalette();
  void quickOpen();
  void toggleZen();
  void newWindow();
  void closeWindow();
  void openFolder();
  void openFiles();
  void closeFolder();
  void cycleTheme();
  void showStats();

  // The active editor.
  void openFind();
  bool findNext();
  bool findPrevious();
  void goToLine();
  bool scrollToTop();
  bool scrollToBottom();

  // Editing files (vim-like).
  bool startInsert(String key);
  bool openExCommand();
  bool saveFile();
  void newMemo();
  void newFile();
  void openDraft();

  // Review.
  bool markReviewedAndNext();
  bool nextFile();
  bool previousFile();
  void copyNotes();
  void showSummary();
  void runTests();
}

/// One entry of the command table. The keyboard bindings, the ⌘K chords and
/// the command palette are all built from the same list, so they cannot
/// drift.
class AppCommand {
  const AppCommand({
    required this.id,
    required this.label,
    required this.run,
    this.activators = const [],
    this.chords = const [],
    this.keyActivators = const [],
    this.characters = const [],
    this.palette = true,
    this.shortcutLabel,
  });

  final String id;

  /// Lowercase, shown in the palette.
  final String label;

  /// Returns whether the command did something (bare keys that did nothing
  /// are passed on).
  final bool Function(CommandHost host) run;

  /// Shortcuts that work anywhere (they use modifiers).
  final List<SingleActivator> activators;

  /// Second keys of "⌘K, then ..." chords.
  final List<SingleActivator> chords;

  /// Bare keys (j, k ...) that must not fire while a text field has focus.
  final List<SingleActivator> keyActivators;

  /// Bare typed characters (`i`, `A`, `:` ...), matched by the character
  /// so they work on any keyboard layout. Same rules as [keyActivators].
  final List<String> characters;

  /// Whether the palette lists it.
  final bool palette;
  final String? shortcutLabel;

  /// Shortcut text for tooltips and the palette.
  String get shortcut {
    final explicit = shortcutLabel;
    if (explicit != null) return explicit;
    if (activators.isNotEmpty) return activatorLabel(activators.first);
    if (chords.isNotEmpty) return '⌘K ${activatorLabel(chords.first)}';
    if (keyActivators.isNotEmpty) return activatorLabel(keyActivators.first);
    if (characters.isNotEmpty) return characters.first;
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
    LogicalKeyboardKey.backslash: '\\',
    LogicalKeyboardKey.f1: 'F1',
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

SingleActivator _k(
  LogicalKeyboardKey key, {
  bool meta = false,
  bool ctrl = false,
  bool alt = false,
  bool shift = false,
}) => SingleActivator(key, meta: meta, control: ctrl, alt: alt, shift: shift);

/// A command that always "does something".
AppCommand _c(
  String id,
  String label,
  void Function(CommandHost h) run, {
  List<SingleActivator> keys = const [],
  List<SingleActivator> chords = const [],
  bool palette = true,
}) => AppCommand(
  id: id,
  label: label,
  run: (h) {
    run(h);
    return true;
  },
  activators: keys,
  chords: chords,
  palette: palette,
);

/// A command that reports whether it did something.
AppCommand _b(
  String id,
  String label,
  bool Function(CommandHost h) run, {
  List<SingleActivator> keys = const [],
  List<SingleActivator> bare = const [],
  String? shortcutLabel,
}) => AppCommand(
  id: id,
  label: label,
  run: run,
  activators: keys,
  keyActivators: bare,
  shortcutLabel: shortcutLabel,
);

/// A command typed as a bare character; reports whether it did something.
AppCommand _t(
  String id,
  String label,
  bool Function(CommandHost h) run, {
  required List<String> chars,
  bool palette = true,
}) => AppCommand(
  id: id,
  label: label,
  run: run,
  characters: chars,
  palette: palette,
);

/// The key that starts a chord: ⌘K.
final SingleActivator chordPrefix = _k(LogicalKeyboardKey.keyK, meta: true);

/// The single source of truth for commands and their shortcuts
/// (⌘ = meta), VS Code style.
List<AppCommand> buildCommands() {
  final plusKeys = [
    LogicalKeyboardKey.equal,
    LogicalKeyboardKey.add,
    LogicalKeyboardKey.numpadAdd,
    LogicalKeyboardKey.semicolon,
  ];
  return [
    // Editors and groups.
    _c(
      'editor.close',
      'close editor',
      (h) => h.closeEditor(),
      keys: [_k(LogicalKeyboardKey.keyW, meta: true)],
    ),
    _c(
      'editor.closeGroup',
      'close all editors in group',
      (h) => h.closeGroupEditors(),
      chords: [_k(LogicalKeyboardKey.keyW)],
    ),
    _c(
      'editor.closeAll',
      'close all editors',
      (h) => h.closeAllEditors(),
      chords: [_k(LogicalKeyboardKey.keyW, meta: true)],
    ),
    _c(
      'editor.reopen',
      'reopen closed editor',
      (h) => h.reopenEditor(),
      keys: [_k(LogicalKeyboardKey.keyT, meta: true, shift: true)],
    ),
    _c(
      'editor.next',
      'next editor',
      (h) => h.nextEditor(),
      keys: [
        _k(LogicalKeyboardKey.tab, ctrl: true),
        _k(LogicalKeyboardKey.arrowRight, meta: true, alt: true),
        _k(LogicalKeyboardKey.bracketRight, meta: true, shift: true),
        _k(LogicalKeyboardKey.braceRight, meta: true, shift: true),
      ],
    ),
    _c(
      'editor.previous',
      'previous editor',
      (h) => h.previousEditor(),
      keys: [
        _k(LogicalKeyboardKey.tab, ctrl: true, shift: true),
        _k(LogicalKeyboardKey.arrowLeft, meta: true, alt: true),
        _k(LogicalKeyboardKey.bracketLeft, meta: true, shift: true),
        _k(LogicalKeyboardKey.braceLeft, meta: true, shift: true),
      ],
    ),
    for (var i = 0; i < 9; i++)
      _c(
        'editor.at${i + 1}',
        'open editor ${i + 1}',
        (h) => h.openEditorAt(i),
        palette: false,
        keys: [_k(_digits[i], ctrl: true)],
      ),
    _c(
      'editor.keep',
      'keep editor',
      (h) => h.keepEditor(),
      chords: [_k(LogicalKeyboardKey.enter)],
    ),
    _c(
      'editor.splitRight',
      'split editor right',
      (h) => h.splitEditor(SplitAxis.horizontal),
      keys: [_k(LogicalKeyboardKey.backslash, meta: true)],
    ),
    _c(
      'editor.splitDown',
      'split editor down',
      (h) => h.splitEditor(SplitAxis.vertical),
      chords: [_k(LogicalKeyboardKey.backslash, meta: true)],
    ),
    for (var i = 0; i < 3; i++)
      _c(
        'group.focus${i + 1}',
        'focus group ${i + 1}',
        (h) => h.focusGroupAt(i),
        keys: [_k(_digits[i], meta: true)],
      ),
    _c(
      'group.focusLeft',
      'focus group left',
      (h) => h.focusGroupInDirection(GroupDirection.left),
      chords: [_k(LogicalKeyboardKey.arrowLeft)],
    ),
    _c(
      'group.focusRight',
      'focus group right',
      (h) => h.focusGroupInDirection(GroupDirection.right),
      chords: [_k(LogicalKeyboardKey.arrowRight)],
    ),
    // Views.
    _c(
      'view.sidebar',
      'toggle sidebar',
      (h) => h.toggleSidebar(),
      keys: [_k(LogicalKeyboardKey.keyB, meta: true)],
    ),
    _c(
      'view.explorer',
      'show files',
      (h) => h.showExplorer(),
      keys: [_k(LogicalKeyboardKey.keyE, meta: true, shift: true)],
    ),
    _c(
      'view.changes',
      'show changes',
      (h) => h.showChanges(),
      keys: [_k(LogicalKeyboardKey.keyG, ctrl: true, shift: true)],
    ),
    _c(
      'palette.open',
      'command palette',
      (h) => h.openPalette(),
      keys: [
        _k(LogicalKeyboardKey.keyP, meta: true, shift: true),
        _k(LogicalKeyboardKey.f1),
      ],
    ),
    _c(
      'file.quickOpen',
      'quick open file',
      (h) => h.quickOpen(),
      keys: [_k(LogicalKeyboardKey.keyP, meta: true)],
    ),
    _c(
      'view.zen',
      'toggle zen mode',
      (h) => h.toggleZen(),
      chords: [_k(LogicalKeyboardKey.keyZ)],
    ),
    _c(
      'window.new',
      'new window',
      (h) => h.newWindow(),
      keys: [_k(LogicalKeyboardKey.keyN, meta: true, shift: true)],
    ),
    _c('window.close', 'close window', (h) => h.closeWindow()),
    _c(
      'folder.open',
      'open folder',
      (h) => h.openFolder(),
      keys: [_k(LogicalKeyboardKey.keyO, meta: true)],
    ),
    _c(
      'file.open',
      'open file',
      (h) => h.openFiles(),
      keys: [_k(LogicalKeyboardKey.keyO, meta: true, shift: true)],
    ),
    _c(
      'folder.close',
      'close folder',
      (h) => h.closeFolder(),
      chords: [_k(LogicalKeyboardKey.keyF)],
    ),
    // Find.
    _c(
      'find.open',
      'find in file',
      (h) => h.openFind(),
      keys: [_k(LogicalKeyboardKey.keyF, meta: true)],
    ),
    _b(
      'find.next',
      'next match',
      (h) => h.findNext(),
      keys: [_k(LogicalKeyboardKey.keyG, meta: true)],
    ),
    _b(
      'find.previous',
      'previous match',
      (h) => h.findPrevious(),
      keys: [_k(LogicalKeyboardKey.keyG, meta: true, shift: true)],
    ),
    _c(
      'goto.line',
      'go to line',
      (h) => h.goToLine(),
      keys: [_k(LogicalKeyboardKey.keyG, ctrl: true)],
    ),
    // Review.
    _b(
      'review.markNext',
      'mark reviewed and go to next',
      (h) => h.markReviewedAndNext(),
      keys: [_k(LogicalKeyboardKey.enter, meta: true)],
    ),
    _c(
      'notes.copy',
      'copy notes',
      (h) => h.copyNotes(),
      keys: [_k(LogicalKeyboardKey.keyC, meta: true, shift: true)],
    ),
    _c(
      'review.summary',
      'review summary',
      (h) => h.showSummary(),
      keys: [_k(LogicalKeyboardKey.keyS, meta: true, shift: true)],
    ),
    _c(
      'tests.run',
      'run tests',
      (h) => h.runTests(),
      keys: [_k(LogicalKeyboardKey.keyR, meta: true)],
    ),
    // Editing files (vim-like): read only until a key or the edit button.
    _t(
      'edit.insert',
      'edit file (insert mode)',
      (h) => h.startInsert('i'),
      chars: ['i'],
    ),
    for (final (key, label) in const [
      ('a', 'edit file after the caret'),
      ('A', 'edit file at end of line'),
      ('I', 'edit file at start of line'),
      ('o', 'open a line below and edit'),
      ('O', 'open a line above and edit'),
    ])
      _t(
        'edit.insert.$key',
        label,
        (h) => h.startInsert(key),
        chars: [key],
        palette: false,
      ),
    _t(
      'edit.command',
      'vim command line (:w :q :wq)',
      (h) => h.openExCommand(),
      chars: [':'],
    ),
    _b(
      'file.save',
      'save file',
      (h) => h.saveFile(),
      keys: [_k(LogicalKeyboardKey.keyS, meta: true)],
    ),
    _c(
      'file.memo',
      'new memo',
      (h) => h.newMemo(),
      keys: [_k(LogicalKeyboardKey.keyN, meta: true)],
    ),
    _c(
      'file.new',
      'new file or folder',
      (h) => h.newFile(),
      keys: [_k(LogicalKeyboardKey.keyN, meta: true, alt: true)],
    ),
    _c('file.openDraft', 'open memo', (h) => h.openDraft()),
    _b(
      'file.next',
      'next changed file',
      (h) => h.nextFile(),
      bare: [_k(LogicalKeyboardKey.keyJ), _k(LogicalKeyboardKey.arrowDown)],
      shortcutLabel: 'j  ↓',
    ),
    _b(
      'file.previous',
      'previous changed file',
      (h) => h.previousFile(),
      bare: [_k(LogicalKeyboardKey.keyK), _k(LogicalKeyboardKey.arrowUp)],
      shortcutLabel: 'k  ↑',
    ),
    _b(
      'scroll.top',
      'scroll to top',
      (h) => h.scrollToTop(),
      keys: [
        _k(LogicalKeyboardKey.arrowUp, meta: true),
        _k(LogicalKeyboardKey.home, meta: true),
      ],
      shortcutLabel: '⌘↑',
    ),
    _b(
      'scroll.bottom',
      'scroll to bottom',
      (h) => h.scrollToBottom(),
      keys: [
        _k(LogicalKeyboardKey.arrowDown, meta: true),
        _k(LogicalKeyboardKey.end, meta: true),
      ],
      shortcutLabel: '⌘↓',
    ),
    // App-wide.
    _c(
      'view.sideBySide',
      'toggle side by side',
      (h) => h.services.toggleSideBySide(),
      keys: [_k(LogicalKeyboardKey.keyD, meta: true, shift: true)],
    ),
    _c(
      'theme.cycle',
      'switch theme',
      (h) => h.cycleTheme(),
      keys: [_k(LogicalKeyboardKey.keyL, meta: true, shift: true)],
    ),
    _c(
      'stats.show',
      'show stats',
      (h) => h.showStats(),
      keys: [_k(LogicalKeyboardKey.keyY, meta: true, shift: true)],
    ),
    _c(
      'timer.toggle',
      'start / pause focus timer',
      (h) => h.services.timer.toggle(),
      keys: [_k(LogicalKeyboardKey.keyT, meta: true)],
    ),
    _c(
      'text.larger',
      'larger text',
      (h) => h.services.textScale.increase(),
      keys: [
        for (final k in plusKeys) ...[
          _k(k, meta: true),
          _k(k, meta: true, shift: true),
        ],
      ],
    ),
    _c(
      'text.smaller',
      'smaller text',
      (h) => h.services.textScale.decrease(),
      keys: [
        _k(LogicalKeyboardKey.minus, meta: true),
        _k(LogicalKeyboardKey.numpadSubtract, meta: true),
      ],
    ),
    _c(
      'text.reset',
      'reset text size',
      (h) => h.services.textScale.reset(),
      keys: [
        _k(LogicalKeyboardKey.digit0, meta: true),
        _k(LogicalKeyboardKey.numpad0, meta: true),
      ],
    ),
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
