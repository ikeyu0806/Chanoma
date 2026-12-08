import 'package:material_ui/material_ui.dart';

import '../theme/ma_colors.dart';
import '../theme/ma_theme.dart';
import 'zen/enso.dart';

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.title,
    this.message,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    // Scales down in narrow or short panes instead of overflowing.
    return Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const EnsoMark(30),
              const SizedBox(height: 14),
              Text(
                title,
                textAlign: TextAlign.center,
                style: accentTextStyle(fontSize: 24),
              ),
              if (message != null) ...[
                const SizedBox(height: 8),
                Text(
                  message!,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: MaColors.textSecondary),
                ),
              ],
              if (actionLabel != null) ...[
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: onAction,
                  style: FilledButton.styleFrom(
                    backgroundColor: MaColors.accentSoft,
                    foregroundColor: MaColors.accentText,
                    shape: const StadiumBorder(),
                    elevation: 0,
                  ),
                  child: Text(actionLabel!),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
