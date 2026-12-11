import 'package:material_ui/material_ui.dart';

import '../../shared/theme/ma_colors.dart';

/// The app's short message at the bottom of the window.
SnackBar appSnackBar(String text) {
  return SnackBar(
    content: Text(
      text,
      style: TextStyle(fontSize: 13, color: MaColors.surface),
    ),
    behavior: SnackBarBehavior.floating,
    backgroundColor: MaColors.text,
    width: 460,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    duration: const Duration(seconds: 4),
  );
}

/// Shows [text], replacing any message still on screen.
void showAppMessage(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(appSnackBar(text));
}
