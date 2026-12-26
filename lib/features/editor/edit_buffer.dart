import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';

/// Vim-like modes of a file editor. Files open in [normal] (read only);
/// [insert] edits the text; [command] reads an ex command after `:`.
enum EditMode { normal, insert, command }

/// A parsed `:` command.
sealed class ExCommand {
  const ExCommand();
}

/// `:w`
class ExWrite extends ExCommand {
  const ExWrite();
}

/// `:q`, or `:q!` with [force].
class ExQuit extends ExCommand {
  const ExQuit({this.force = false});
  final bool force;
}

/// `:wq`, `:x`
class ExWriteQuit extends ExCommand {
  const ExWriteQuit();
}

/// `:e!`: throw away unsaved changes.
class ExRevert extends ExCommand {
  const ExRevert();
}

/// `:42`
class ExGoToLine extends ExCommand {
  const ExGoToLine(this.line);
  final int line;
}

/// Anything else (shown as an error).
class ExUnknown extends ExCommand {
  const ExUnknown(this.text);
  final String text;
}

/// Parses what was typed after `:`.
ExCommand parseExCommand(String input) {
  final s = input.trim();
  final line = int.tryParse(s);
  if (line != null) return ExGoToLine(line);
  switch (s) {
    case 'w':
    case 'write':
      return const ExWrite();
    case 'q':
    case 'quit':
      return const ExQuit();
    case 'q!':
    case 'quit!':
      return const ExQuit(force: true);
    case 'wq':
    case 'x':
    case 'xit':
      return const ExWriteQuit();
    case 'e!':
    case 'edit!':
      return const ExRevert();
  }
  return ExUnknown(s);
}

/// Where a vim insert key puts the caret: `i` `a` `I` `A` `o` `O`.
/// Returns the new text (o / O open a line) and caret offset.
(String, int) applyInsertKey(String text, int caret, String key) {
  caret = caret.clamp(0, text.length);
  final lineStart = caret == 0 ? 0 : text.lastIndexOf('\n', caret - 1) + 1;
  var lineEnd = text.indexOf('\n', caret);
  if (lineEnd < 0) lineEnd = text.length;
  final indent = RegExp(r'^[ \t]*')
      .stringMatch(text.substring(lineStart, lineEnd))!;
  switch (key) {
    case 'a':
      return (text, caret < lineEnd ? caret + 1 : caret);
    case 'I':
      return (text, lineStart + indent.length);
    case 'A':
      return (text, lineEnd);
    case 'o':
      final insert = '\n$indent';
      return (
        text.replaceRange(lineEnd, lineEnd, insert),
        lineEnd + insert.length,
      );
    case 'O':
      final insert = '$indent\n';
      return (
        text.replaceRange(lineStart, lineStart, insert),
        lineStart + indent.length,
      );
    default: // 'i'
      return (text, caret);
  }
}

/// The indentation one Tab inserts: a tab if the file indents with tabs,
/// otherwise its smallest space indent (2 when unsure).
String indentUnit(String text) {
  var smallest = 0;
  for (final line in const LineSplitter().convert(text)) {
    if (line.trim().isEmpty) continue;
    if (line.startsWith('\t')) return '\t';
    final n = line.length - line.trimLeft().length;
    if (n > 0 && (smallest == 0 || n < smallest)) smallest = n;
  }
  return smallest == 4 || smallest == 8 ? '    ' : '  ';
}

/// 1-based (line, column) of [offset] in [text].
(int, int) lineColumnOf(String text, int offset) {
  offset = offset.clamp(0, text.length);
  var line = 1;
  var start = 0;
  for (var i = 0; i < offset; i++) {
    if (text.codeUnitAt(i) == 0x0a) {
      line++;
      start = i + 1;
    }
  }
  return (line, offset - start + 1);
}

/// Offset of the start of 1-based [line] (clamped).
int offsetOfLine(String text, int line) {
  var offset = 0;
  for (var l = 1; l < line; l++) {
    final next = text.indexOf('\n', offset);
    if (next < 0) break;
    offset = next + 1;
  }
  return offset;
}

/// One open file's text, mode and unsaved changes. Lives longer than the
/// editor widget, so switching tabs keeps edits (like vim's hidden buffers).
class EditBuffer extends ChangeNotifier {
  EditBuffer(this.path, String text, {this.isDraft = false})
    : _saved = text,
      controller = TextEditingController(text: text) {
    controller.addListener(_onText);
  }

  final String path;

  /// A memo: every change is written at once, so nothing is lost.
  final bool isDraft;
  final TextEditingController controller;
  String _saved;
  EditMode _mode = EditMode.normal;
  bool _dirty = false;
  String? _message;
  bool _messageIsError = false;
  int _focusRequest = 0;
  bool _disposed = false;

  EditMode get mode => _mode;
  String get text => controller.text;
  bool get dirty => _dirty;

  /// Some bytes were not UTF-8 (such as Shift_JIS) and show as U+FFFD.
  /// Writing the text back would destroy them, so it stays read only.
  bool get notUtf8 => !isDraft && !_dirty && _saved.contains('\uFFFD');

  /// Status line text (e.g. "written", an error).
  String? get message => _message;
  bool get messageIsError => _messageIsError;

  /// Bumped when the insert field should take focus.
  int get focusRequest => _focusRequest;

  void _onText() {
    if (isDraft && controller.text != _saved) _writeDraft();
    final d = controller.text != _saved;
    if (d != _dirty) {
      _dirty = d;
      notifyListeners();
    }
  }

  void _writeDraft() {
    final text = controller.text;
    try {
      File(path).writeAsStringSync(text);
      _saved = text;
    } on FileSystemException catch (e) {
      _say('couldn\'t keep: ${e.osError?.message ?? e.message}', error: true);
      notifyListeners();
    }
  }

  void _say(String? message, {bool error = false}) {
    _message = message;
    _messageIsError = error;
  }

  /// Enters insert mode with a vim insert key (`i` `a` `I` `A` `o` `O`).
  void enterInsert([String key = 'i']) {
    if (notUtf8) {
      report('not a UTF-8 file: read only', error: true);
      return;
    }
    final sel = controller.selection;
    final caret = sel.isValid ? sel.baseOffset : 0;
    final (text, offset) = applyInsertKey(controller.text, caret, key);
    controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: offset),
    );
    _mode = EditMode.insert;
    _focusRequest++;
    _say(null);
    notifyListeners();
  }

  /// Esc: back to normal (read-only) mode. Unsaved changes stay.
  void leaveInsert() {
    if (_mode == EditMode.normal) return;
    _mode = EditMode.normal;
    _say(_dirty ? 'unsaved changes — :w to save' : null);
    notifyListeners();
  }

  void openCommandLine() {
    _mode = EditMode.command;
    _say(null);
    notifyListeners();
  }

  void cancelCommandLine() {
    if (_mode != EditMode.command) return;
    _mode = EditMode.normal;
    notifyListeners();
  }

  /// Moves the caret to 1-based [line] (where `i` will start typing).
  void moveCaretToLine(int line) {
    controller.selection = TextSelection.collapsed(
      offset: offsetOfLine(controller.text, line),
    );
  }

  /// Writes the text to disk. Returns whether it worked.
  Future<bool> save() async {
    if (notUtf8) {
      report('not a UTF-8 file: read only', error: true);
      return false;
    }
    final text = controller.text;
    try {
      await File(path).writeAsString(text, flush: true);
    } on FileSystemException catch (e) {
      if (_disposed) return false;
      _say('couldn\'t write: ${e.osError?.message ?? e.message}', error: true);
      notifyListeners();
      return false;
    }
    if (_disposed) return true; // closed while writing
    _saved = text;
    _dirty = controller.text != _saved;
    final lines = text.isEmpty ? 0 : const LineSplitter().convert(text).length;
    _say('written, $lines lines');
    notifyListeners();
    return true;
  }

  /// `:e!`: back to the last saved text.
  void revert() {
    controller.text = _saved;
    _mode = EditMode.normal;
    _say('reverted');
    notifyListeners();
  }

  /// The file changed on disk. Unsaved edits win; otherwise take the new
  /// text.
  void diskChanged(String text) {
    // A draft is only written here; what was read may already be old.
    if (isDraft || _dirty || text == _saved) return;
    final caret = controller.selection;
    _saved = text;
    controller.value = TextEditingValue(
      text: text,
      selection: caret.isValid && caret.baseOffset <= text.length
          ? caret
          : const TextSelection.collapsed(offset: 0),
    );
  }

  /// Shows [message] on the status line.
  void report(String message, {bool error = false}) {
    _say(message, error: error);
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    controller.removeListener(_onText);
    controller.dispose();
    super.dispose();
  }
}

/// Every open [EditBuffer] of the window, by absolute path.
class EditBuffers extends ChangeNotifier {
  EditBuffers({this.isDraft});

  /// Whether a path is a memo.
  final bool Function(String path)? isDraft;
  final Map<String, EditBuffer> _buffers = {};

  EditBuffer? of(String path) => _buffers[path];

  bool isDirty(String path) => _buffers[path]?.dirty ?? false;

  Iterable<EditBuffer> get dirtyBuffers =>
      _buffers.values.where((b) => b.dirty);

  /// The buffer for [path], made from [text] if there is none yet.
  EditBuffer open(String path, String text) {
    final existing = _buffers[path];
    if (existing != null) return existing;
    final b = EditBuffer(
      path,
      text,
      isDraft: isDraft?.call(path) ?? false,
    );
    var lastDirty = false;
    b.addListener(() {
      if (b.dirty != lastDirty) {
        lastDirty = b.dirty;
        notifyListeners();
      }
    });
    _buffers[path] = b;
    return b;
  }

  /// Drops [path]'s buffer unless it holds unsaved changes.
  void release(String path) {
    final b = _buffers[path];
    if (b == null || b.dirty) return;
    _buffers.remove(path);
    b.dispose();
  }

  /// Drops the buffers without unsaved changes whose path passes [test].
  void releaseWhere(bool Function(String path) test) {
    for (final path in _buffers.keys.where(test).toList()) {
      release(path);
    }
  }

  /// Drops [path]'s buffer, unsaved changes and all.
  void discard(String path) {
    final b = _buffers.remove(path);
    if (b == null) return;
    final wasDirty = b.dirty;
    b.dispose();
    if (wasDirty) notifyListeners();
  }

  void clear() {
    final hadDirty = _buffers.values.any((b) => b.dirty);
    for (final b in _buffers.values) {
      b.dispose();
    }
    _buffers.clear();
    if (hadDirty) notifyListeners();
  }

  @override
  void dispose() {
    for (final b in _buffers.values) {
      b.dispose();
    }
    _buffers.clear();
    super.dispose();
  }
}
