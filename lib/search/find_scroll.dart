import 'package:material_ui/material_ui.dart';

/// Row height estimate used to bring a not-yet-built row into the viewport.
const double kFindRowHeight = 22.0;

/// Jumps near [row], then centers the keyed match row once it is built.
void scrollToFindMatch(ScrollController controller, int row, GlobalKey key) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (controller.hasClients) {
      controller.jumpTo(
        (row * kFindRowHeight).clamp(0.0, controller.position.maxScrollExtent),
      );
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = key.currentContext;
      if (ctx == null || !ctx.mounted) return;
      Scrollable.ensureVisible(
        ctx,
        alignment: 0.3,
        duration: const Duration(milliseconds: 150),
      );
    });
  });
}
