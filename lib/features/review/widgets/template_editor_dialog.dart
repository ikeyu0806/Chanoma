import 'package:material_ui/material_ui.dart';

import '../../../shared/theme/ma_colors.dart';

Future<List<String>?> showTemplateEditorDialog(
  BuildContext context,
  List<String> current,
) {
  return showDialog<List<String>>(
    context: context,
    builder: (_) => _TemplateEditorDialog(current),
  );
}

class _TemplateEditorDialog extends StatefulWidget {
  const _TemplateEditorDialog(this.current);

  final List<String> current;

  @override
  State<_TemplateEditorDialog> createState() => _TemplateEditorDialogState();
}

class _TemplateEditorDialogState extends State<_TemplateEditorDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.current.join('\n'),
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    final lines = [
      for (final l in _controller.text.split('\n'))
        if (l.trim().isNotEmpty) l.trim(),
    ];
    Navigator.of(context).pop(lines);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: MaColors.surface,
      title: const Text('edit templates', style: TextStyle(fontSize: 16)),
      content: SizedBox(
        width: 460,
        child: TextField(
          controller: _controller,
          autofocus: true,
          minLines: 8,
          maxLines: 14,
          style: TextStyle(
            fontSize: 13,
            height: 1.6,
            color: MaColors.text,
          ),
          decoration: const InputDecoration(
            helperText: 'One template per line.',
            border: OutlineInputBorder(),
          ),
        ),
      ),
      actions: [
        TextButton(
          style: TextButton.styleFrom(foregroundColor: MaColors.textSecondary),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: MaColors.accentSoft,
            foregroundColor: MaColors.accentText,
            elevation: 0,
          ),
          onPressed: _save,
          child: const Text('save'),
        ),
      ],
    );
  }
}
