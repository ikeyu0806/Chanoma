import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../review/review_comment.dart';
import '../theme/ma_colors.dart';

const EdgeInsets _kCommentMargin = EdgeInsets.fromLTRB(56, 4, 16, 6);

class CommentCard extends StatelessWidget {
  const CommentCard({
    super.key,
    required this.comment,
    required this.onEdit,
    required this.onDelete,
  });

  final ReviewComment comment;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: _kCommentMargin,
      padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
      decoration: BoxDecoration(
        color: MaColors.selection,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 3),
            child: Icon(
              Icons.chat_bubble_outline,
              size: 14,
              color: MaColors.selectionText,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              comment.body,
              style: const TextStyle(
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
                IconButton(
                  icon: const Icon(Icons.edit_outlined),
                  iconSize: 15,
                  color: MaColors.textMuted,
                  visualDensity: VisualDensity.compact,
                  tooltip: '編集',
                  onPressed: onEdit,
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline),
                  iconSize: 15,
                  color: MaColors.textMuted,
                  visualDensity: VisualDensity.compact,
                  tooltip: '削除',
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
  });

  final String initialText;
  final ValueChanged<String> onSubmit;
  final VoidCallback onCancel;

  @override
  State<CommentEditor> createState() => _CommentEditorState();
}

class _CommentEditorState extends State<CommentEditor> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialText);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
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
              TextField(
                controller: _controller,
                autofocus: true,
                minLines: 2,
                maxLines: 8,
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.6,
                  color: MaColors.text,
                ),
                decoration: const InputDecoration.collapsed(
                  hintText: 'AIへの指摘を書く…',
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
                    child: const Text('キャンセル'),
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
                    child: const Text('コメント  ⌘⏎'),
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
