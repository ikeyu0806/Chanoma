import 'package:material_ui/material_ui.dart';

import 'ma_colors.dart';

/// Bundled fonts (assets/fonts, SIL OFL). The no-ligature JetBrains Mono
/// keeps `!=`, `=>` and `>=` exactly as written, which matters in review.
const String kCodeFontFamily = 'JetBrainsMonoNL';
const List<String> kCodeFontFallback = ['ZenKakuGothicNew', 'Hiragino Sans'];

/// UI and prose font: soft, calm Japanese gothic.
const String kUiFontFamily = 'ZenKakuGothicNew';
const List<String> kUiFontFallback = ['Hiragino Sans'];

TextStyle codeTextStyle({double fontSize = 13}) => TextStyle(
      fontFamily: kCodeFontFamily,
      fontFamilyFallback: kCodeFontFallback,
      fontSize: fontSize,
      height: 1.7,
      color: MaColors.text,
    );

ThemeData buildMaTheme() {
  final dark = MaColors.palette.brightness == Brightness.dark;
  final scheme = dark ? ColorScheme.dark : ColorScheme.light;
  final brightness = dark ? Brightness.dark : Brightness.light;
  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    fontFamily: kUiFontFamily,
    fontFamilyFallback: kUiFontFallback,
  );
  return ThemeData(
    useMaterial3: true,
    fontFamily: kUiFontFamily,
    fontFamilyFallback: kUiFontFallback,
    scaffoldBackgroundColor: MaColors.background,
    brightness: brightness,
    colorScheme: scheme(
      primary: MaColors.accentText,
      onPrimary: MaColors.surface,
      secondary: MaColors.accent,
      surface: MaColors.surface,
      onSurface: MaColors.text,
      outline: MaColors.border,
    ),
    dividerColor: MaColors.border,
    textSelectionTheme:
        TextSelectionThemeData(selectionColor: MaColors.accentSoft),
    textTheme: base.textTheme.apply(
      bodyColor: MaColors.text,
      displayColor: MaColors.text,
    ),
    scrollbarTheme: ScrollbarThemeData(
      thickness: WidgetStateProperty.all(6),
      radius: const Radius.circular(3),
      thumbColor: WidgetStateProperty.all(MaColors.border),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: MaColors.textSecondary,
        shape: const StadiumBorder(),
      ),
    ),
  );
}
