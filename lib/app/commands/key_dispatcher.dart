import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'commands.dart';
import 'focus_utils.dart';

const Duration _chordTimeout = Duration(milliseconds: 1500);
const Duration _zenEscWindow = Duration(milliseconds: 800);

/// Turns key events into commands: "⌘K, then ..." chords, bare keys, typed
/// characters, and esc esc to leave zen mode. Shortcuts with modifiers are
/// handled by [commandBindings] instead.
class KeyDispatcher {
  KeyDispatcher({
    required this.commands,
    required this.host,
    required this.hint,
    required this.isZen,
  });

  final List<AppCommand> commands;
  final CommandHost host;

  /// Shows the pending chord ("⌘K …") in the status bar.
  final ValueNotifier<String?> hint;
  final bool Function() isZen;

  bool _chordPending = false;
  Timer? _chordTimer;
  DateTime _zenEscAt = DateTime.fromMillisecondsSinceEpoch(0);

  void dispose() => _chordTimer?.cancel();

  KeyEventResult onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final keyboard = HardwareKeyboard.instance;
    final key = event.logicalKey;
    if (_chordPending) {
      if (_isModifier(key)) return KeyEventResult.ignored;
      _endChord();
      if (key == LogicalKeyboardKey.escape) return KeyEventResult.handled;
      for (final c in commands) {
        for (final a in c.chords) {
          if (a.accepts(event, keyboard)) {
            c.run(host);
            return KeyEventResult.handled;
          }
        }
      }
      return KeyEventResult.handled;
    }
    if (chordPrefix.accepts(event, keyboard)) {
      _startChord();
      return KeyEventResult.handled;
    }
    if (textFieldFocused()) return KeyEventResult.ignored;
    if (isZen() && key == LogicalKeyboardKey.escape && event is KeyDownEvent) {
      final now = DateTime.now();
      if (now.difference(_zenEscAt) < _zenEscWindow) {
        _zenEscAt = DateTime.fromMillisecondsSinceEpoch(0);
        host.toggleZen();
      } else {
        _zenEscAt = now;
      }
      return KeyEventResult.handled;
    }
    for (final c in commands) {
      for (final a in c.keyActivators) {
        if (a.accepts(event, keyboard)) {
          return c.run(host) ? KeyEventResult.handled : KeyEventResult.ignored;
        }
      }
    }
    final char = event.character;
    if (char != null &&
        event is KeyDownEvent &&
        !keyboard.isMetaPressed &&
        !keyboard.isControlPressed &&
        !keyboard.isAltPressed) {
      for (final c in commands) {
        if (c.characters.contains(char)) {
          return c.run(host) ? KeyEventResult.handled : KeyEventResult.ignored;
        }
      }
    }
    return KeyEventResult.ignored;
  }

  void _startChord() {
    _chordPending = true;
    hint.value = '⌘K …';
    _chordTimer?.cancel();
    _chordTimer = Timer(_chordTimeout, _endChord);
  }

  void _endChord() {
    _chordTimer?.cancel();
    _chordTimer = null;
    _chordPending = false;
    hint.value = null;
  }

  static bool _isModifier(LogicalKeyboardKey k) =>
      k == LogicalKeyboardKey.metaLeft ||
      k == LogicalKeyboardKey.metaRight ||
      k == LogicalKeyboardKey.shiftLeft ||
      k == LogicalKeyboardKey.shiftRight ||
      k == LogicalKeyboardKey.controlLeft ||
      k == LogicalKeyboardKey.controlRight ||
      k == LogicalKeyboardKey.altLeft ||
      k == LogicalKeyboardKey.altRight ||
      k == LogicalKeyboardKey.capsLock;
}
