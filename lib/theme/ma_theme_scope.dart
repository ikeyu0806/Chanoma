import 'package:material_ui/material_ui.dart';

import 'ma_colors.dart';
import 'ma_palette.dart';
import 'theme_controller.dart';

class MaThemeScope extends InheritedNotifier<ThemeController> {
  const MaThemeScope({
    super.key,
    required ThemeController super.notifier,
    required super.child,
  });

  static ThemeController of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<MaThemeScope>();
    assert(scope != null, 'No MaThemeScope found in context');
    return scope!.notifier!;
  }

  /// The active palette; registers a dependency when a scope exists, and falls
  /// back to the globally active palette otherwise (e.g. in isolated tests).
  static MaPalette paletteOf(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<MaThemeScope>();
    return scope?.notifier?.palette ?? MaColors.palette;
  }
}
