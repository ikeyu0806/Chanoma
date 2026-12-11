import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/theme/ma_colors.dart';
import '../../../shared/widgets/zen/brush_marks.dart';
import '../comment_progress.dart';
import '../review_comment.dart';

const EdgeInsets _kCommentMargin = EdgeInsets.fromLTRB(56, 4, 16, 6);

class CommentCard extends StatelessWidget {
  const CommentCard({
    super.key,
    required this.comment,
    required this.onEdit,
    required this.onDelete,
    this.state = CommentState.unsent,
    this.onResolved,
  });

  final ReviewComment comment;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final CommentState state;
  final ValueChanged<bool>? onResolved;

  Widget _badge(String label, Color bg, Color fg) => Container(
    margin: const EdgeInsets.only(top: 2, left: 6),
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Text(label, style: TextStyle(fontSize: 11, color: fg)),
  );

  Widget _textAction(String label, VoidCallback onTap) => TextButton(
    style: TextButton.styleFrom(
      foregroundColor: MaColors.textSecondary,
      textStyle: const TextStyle(fontSize: 11),
      minimumSize: const Size(0, 24),
      padding: const EdgeInsets.symmetric(horizontal: 8),
    ),
    onPressed: onTap,
    child: Text(label),
  );

  @override
  Widget build(BuildContext context) {
    final resolved = state == CommentState.resolved;
    final sent =
        state == CommentState.waiting || state == CommentState.addressed;
    return Container(
      margin: _kCommentMargin,
      padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
      decoration: BoxDecoration(
        color: MaColors.selection,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: resolved
            ? CrossAxisAlignment.center
            : CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.only(top: resolved ? 0 : 3),
            child: SizedBox(
              width: 14,
              height: 14,
              child: resolved
                  ? Icon(
                      Icons.check_circle_outline,
                      size: 14,
                      color: MaColors.textMuted,
                    )
                  : const Center(child: InkDot(size: 9)),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: resolved
                ? Text(
                    comment.body.replaceAll('\n', ' '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      color: MaColors.textMuted,
                    ),
                  )
                : Text(
                    comment.body,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.6,
                      color: MaColors.selectionText,
                    ),
                  ),
          ),
          SelectionContainer.disabled(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (state == CommentState.waiting)
                  _badge('waiting', MaColors.background, MaColors.textSecondary)
                else if (state == CommentState.addressed)
                  _badge('addressed', MaColors.accentSoft, MaColors.accentText)
                else if (resolved)
                  _badge('resolved', MaColors.background, MaColors.textMuted),
                if (sent && onResolved != null)
                  _textAction('resolve', () => onResolved!(true)),
                if (resolved && onResolved != null)
                  _textAction('reopen', () => onResolved!(false)),
                if (!resolved)
                  IconButton(
                    icon: const Icon(Icons.edit_outlined),
                    iconSize: 15,
                    color: MaColors.textMuted,
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Edit',
                    onPressed: onEdit,
                  ),
                IconButton(
                  icon: const Icon(Icons.delete_outline),
                  iconSize: 15,
                  color: MaColors.textMuted,
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Delete',
                  onPressed: onDelete,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class CommentEditor extends StatefulWidget {
  const CommentEditor({
    super.key,
    this.initialText = '',
    required this.onSubmit,
    required this.onCancel,
    this.templates = const [],
    this.onEditTemplates,
  });

  final String initialText;
  final ValueChanged<String> onSubmit;
  final VoidCallback onCancel;
  final List<String> templates;
  final VoidCallback? onEditTemplates;

  @override
  State<CommentEditor> createState() => _CommentEditorState();
}

class _CommentEditorState extends State<CommentEditor> {
  late final TextEditingController _controller;
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialText);
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _insertTemplate(String template) {
    final current = _controller.text;
    final text = current.isEmpty ? template : '$current\n$template';
    _controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _focus.requestFocus();
  }

  Widget _chip({
    required Widget child,
    required VoidCallback onTap,
    Key? key,
  }) {
    return InkWell(
      key: key,
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Ink(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: MaColors.background,
          borderRadius: BorderRadius.circular(10),
        ),
        child: child,
      ),
    );
  }

  Widget _templateChips() {
    final style = TextStyle(fontSize: 11, color: MaColors.textSecondary);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final t in widget.templates)
            _chip(onTap: () => _insertTemplate(t), child: Text(t, style: style)),
          if (widget.onEditTemplates != null)
            _chip(
              onTap: widget.onEditTemplates!,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.tune, size: 12, color: MaColors.textSecondary),
                  SizedBox(width: 4),
                  Text('edit templates', style: style),
                ],
              ),
            ),
        ],
      ),
    );
  }

  void _submit() {
    final text = _controller.text;
    if (text.trim().isEmpty) return;
    widget.onSubmit(text);
  }

  @override
  Widget build(BuildContext context) {
    return SelectionContainer.disabled(
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.enter, meta: true): _submit,
          const SingleActivator(LogicalKeyboardKey.escape): widget.onCancel,
        },
        child: Container(
          margin: _kCommentMargin,
          padding: const EdgeInsets.fromLTRB(12, 10, 10, 8),
          decoration: BoxDecoration(
            color: MaColors.surface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: MaColors.accent, width: 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.templates.isNotEmpty || widget.onEditTemplates != null)
                _templateChips(),
              TextField(
                controller: _controller,
                focusNode: _focus,
                autofocus: true,
                minLines: 2,
                maxLines: 8,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.6,
                  color: MaColors.text,
                ),
                decoration: const InputDecoration.collapsed(
                  hintText: 'Write a note for Claude…',
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: MaColors.textSecondary,
                      textStyle: const TextStyle(fontSize: 12),
                      minimumSize: const Size(0, 28),
                    ),
                    onPressed: widget.onCancel,
                    child: const Text('cancel'),
                  ),
                  const SizedBox(width: 6),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: MaColors.accentSoft,
                      foregroundColor: MaColors.accentText,
                      shape: const StadiumBorder(),
                      elevation: 0,
                      textStyle: const TextStyle(fontSize: 12),
                      minimumSize: const Size(0, 28),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    onPressed: _submit,
                    child: const Text('add note  ⌘⏎'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
