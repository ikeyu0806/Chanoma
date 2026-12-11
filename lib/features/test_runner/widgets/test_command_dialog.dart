import 'package:material_ui/material_ui.dart';

import '../../../shared/theme/ma_colors.dart';
import '../../../shared/theme/ma_theme.dart';

/// Returns the command typed by the user; '' means "reset to auto-detect".
Future<String?> showTestCommandDialog(BuildContext context, String? current) {
  return showDialog<String>(
    context: context,
    builder: (_) => _TestCommandDialog(current ?? ''),
  );
}

class _TestCommandDialog extends StatefulWidget {
  const _TestCommandDialog(this.initial);

  final String initial;

  @override
  State<_TestCommandDialog> createState() => _TestCommandDialogState();
}

class _TestCommandDialogState extends State<_TestCommandDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() => Navigator.of(context).pop(_controller.text.trim());

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: MaColors.surface,
      title: const Text('test command', style: TextStyle(fontSize: 16)),
      content: SizedBox(
        width: 460,
        child: TextField(
          controller: _controller,
          autofocus: true,
          onSubmitted: (_) => _save(),
          style: codeTextStyle(fontSize: 13),
          decoration: const InputDecoration(
            helperText: 'Leave empty to auto-detect.',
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
