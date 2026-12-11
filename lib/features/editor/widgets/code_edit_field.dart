import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/theme/ma_colors.dart';
import '../../../shared/theme/ma_theme.dart';
import '../edit_buffer.dart';

/// The insert-mode editor of a file: a plain monospace text field. Esc goes
/// back to normal mode; Tab indents instead of moving focus.
class CodeEditField extends StatefulWidget {
  const CodeEditField({super.key, required this.buffer});

  final EditBuffer buffer;

  @override
  State<CodeEditField> createState() => _CodeEditFieldState();
}

class _CodeEditFieldState extends State<CodeEditField> {
  final FocusNode _focus = FocusNode(debugLabel: 'code-edit');
  late String _indent = indentUnit(widget.buffer.text);
  int _seenRequest = -1;

  @override
  void initState() {
    super.initState();
    widget.buffer.addListener(_onBuffer);
    _onBuffer();
  }

  @override
  void didUpdateWidget(CodeEditField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.buffer != widget.buffer) {
      oldWidget.buffer.removeListener(_onBuffer);
      widget.buffer.addListener(_onBuffer);
      _indent = indentUnit(widget.buffer.text);
      _onBuffer();
    }
  }

  @override
  void dispose() {
    widget.buffer.removeListener(_onBuffer);
    _focus.dispose();
    super.dispose();
  }

  void _onBuffer() {
    final b = widget.buffer;
    if (b.mode == EditMode.insert && b.focusRequest != _seenRequest) {
      _seenRequest = b.focusRequest;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focus.requestFocus();
      });
    }
  }

  void _insert(String s) {
    final c = widget.buffer.controller;
    final sel = c.selection;
    if (!sel.isValid) return;
    c.value = c.value.copyWith(
      text: c.text.replaceRange(sel.start, sel.end, s),
      selection: TextSelection.collapsed(offset: sel.start + s.length),
      composing: TextRange.empty,
    );
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final keyboard = HardwareKeyboard.instance;
    // Leave IME composition alone.
    if (widget.buffer.controller.value.composing.isValid) {
      return KeyEventResult.ignored;
    }
    if (key == LogicalKeyboardKey.escape ||
        (key == LogicalKeyboardKey.bracketLeft && keyboard.isControlPressed)) {
      widget.buffer.leaveInsert();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.tab &&
        !keyboard.isShiftPressed &&
        !keyboard.isMetaPressed &&
        !keyboard.isControlPressed &&
        !keyboard.isAltPressed) {
      _insert(_indent);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      onKeyEvent: _onKey,
      skipTraversal: true,
      canRequestFocus: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 24, 0),
        child: TextField(
          key: const Key('code-edit-field'),
          controller: widget.buffer.controller,
          focusNode: _focus,
          maxLines: null,
          expands: true,
          keyboardType: TextInputType.multiline,
          textAlignVertical: TextAlignVertical.top,
          autocorrect: false,
          enableSuggestions: false,
          smartQuotesType: SmartQuotesType.disabled,
          smartDashesType: SmartDashesType.disabled,
          style: codeTextStyle().copyWith(color: MaColors.text),
          cursorColor: MaColors.accent,
          decoration: const InputDecoration(
            border: InputBorder.none,
            isCollapsed: true,
            contentPadding: EdgeInsets.only(bottom: 24),
          ),
        ),
      ),
    );
  }
}

/// The vim-style status line under a file editor: the mode (or the `:`
/// command line), messages, unsaved mark and caret position.
class ModeLine extends StatefulWidget {
  const ModeLine({super.key, required this.buffer, required this.onExCommand});

  final EditBuffer buffer;
  final ValueChanged<String> onExCommand;

  @override
  State<ModeLine> createState() => _ModeLineState();
}

class _ModeLineState extends State<ModeLine> {
  final TextEditingController _command = TextEditingController();
  final FocusNode _commandFocus = FocusNode(debugLabel: 'ex-command');

  @override
  void dispose() {
    _command.dispose();
    _commandFocus.dispose();
    super.dispose();
  }

  KeyEventResult _onCommandKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final empty = _command.text.isEmpty;
    if (event.logicalKey == LogicalKeyboardKey.escape ||
        (empty && event.logicalKey == LogicalKeyboardKey.backspace)) {
      _command.clear();
      widget.buffer.cancelCommandLine();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.buffer;
    return ListenableBuilder(
      listenable: Listenable.merge([b, b.controller]),
      builder: (context, _) {
        final small = TextStyle(fontSize: 11, color: MaColors.textMuted);
        final Widget left;
        switch (b.mode) {
          case EditMode.command:
            left = Expanded(
              child: Row(
                children: [
                  Text(':', style: codeTextStyle(fontSize: 12)),
                  Expanded(
                    child: Focus(
                      onKeyEvent: _onCommandKey,
                      skipTraversal: true,
                      canRequestFocus: false,
                      child: TextField(
                        key: const Key('ex-command-field'),
                        controller: _command,
                        focusNode: _commandFocus,
                        autofocus: true,
                        style: codeTextStyle(fontSize: 12)
                            .copyWith(color: MaColors.text),
                        cursorColor: MaColors.accent,
                        decoration: const InputDecoration(
                          border: InputBorder.none,
                          isCollapsed: true,
                        ),
                        onSubmitted: (value) {
                          _command.clear();
                          widget.onExCommand(value);
                        },
                      ),
                    ),
                  ),
                ],
              ),
            );
          case EditMode.insert:
            left = Text(
              '-- INSERT --',
              style: TextStyle(
                fontSize: 11,
                color: MaColors.accent,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.6,
              ),
            );
          case EditMode.normal:
            left = Text(
              'NORMAL · read only',
              style: TextStyle(
                fontSize: 11,
                color: MaColors.textMuted,
                letterSpacing: 0.6,
              ),
            );
        }
        final message = b.message;
        final sel = b.controller.selection;
        final (line, col) = lineColumnOf(
          b.text,
          sel.isValid ? sel.extentOffset : 0,
        );
        return Container(
          height: 26,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: MaColors.border)),
          ),
          child: Row(
            children: [
              if (b.mode == EditMode.command)
                left
              else ...[
                left,
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    message ??
                        (b.mode == EditMode.normal
                            ? 'i edit   :w save   :q close'
                            : b.isDraft
                            ? 'esc done   ⌘S save as a file'
                            : 'esc done   ⌘S save'),
                    key: const Key('mode-line-message'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: message != null && b.messageIsError
                        ? small.copyWith(color: MaColors.removed)
                        : message != null
                        ? small.copyWith(color: MaColors.textSecondary)
                        : small,
                  ),
                ),
              ],
              if (b.dirty) ...[
                const SizedBox(width: 10),
                Text(
                  '[+]',
                  key: const Key('mode-line-dirty'),
                  style: small.copyWith(color: MaColors.warning),
                ),
              ],
              if (b.mode == EditMode.insert) ...[
                const SizedBox(width: 10),
                Text('$line:$col', style: small),
              ],
            ],
          ),
        );
      },
    );
  }
}
