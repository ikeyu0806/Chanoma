import 'package:material_ui/material_ui.dart';

import '../../shared/theme/ma_colors.dart';

/// Asks for a line number; null when cancelled.
Future<int?> showGoToLineDialog(BuildContext context) {
  final controller = TextEditingController();
  return showDialog<int>(
    context: context,
    barrierColor: Colors.black26,
    builder: (context) => Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.only(top: 80),
        child: Material(
          color: MaColors.surface,
          borderRadius: BorderRadius.circular(16),
          child: SizedBox(
            width: 320,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: TextField(
                key: const Key('go-to-line-field'),
                controller: controller,
                autofocus: true,
                keyboardType: TextInputType.number,
                style: TextStyle(fontSize: 14, color: MaColors.text),
                decoration: InputDecoration(
                  hintText: 'go to line',
                  hintStyle: TextStyle(fontSize: 14, color: MaColors.textMuted),
                  border: InputBorder.none,
                ),
                onSubmitted: (v) =>
                    Navigator.of(context).pop(int.tryParse(v.trim())),
              ),
            ),
          ),
        ),
      ),
    ),
  ).whenComplete(controller.dispose);
}
