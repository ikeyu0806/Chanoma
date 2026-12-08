import 'package:material_ui/material_ui.dart';

import 'ma_colors.dart';

/// Bundled fonts (assets/fonts, SIL OFL). The no-ligature JetBrains Mono
/// keeps `!=`, `=>` and `>=` exactly as written, which matters in review.
const String kCodeFontFamily = 'JetBrainsMonoNL';
const List<String> kCodeFontFallback = ['ZenKakuGothicNew', 'Hiragino Sans'];

/// UI chrome font: monospace, with the Japanese gothic as fallback so
/// Japanese user content (file names, notes) still renders.
const String kUiFontFamily = 'JetBrainsMonoNL';
const List<String> kUiFontFallback = ['ZenKakuGothicNew', 'Hiragino Sans'];

/// Prose font (rendered markdown): soft, calm Japanese gothic.
const String kProseFontFamily = 'ZenKakuGothicNew';
const List<String> kProseFontFallback = ['Hiragino Sans'];

/// Accent serif, used only for short English "voice" moments.
const String kAccentFontFamily = 'CormorantGaramond';
const List<String> kAccentFontFallback = ['ZenKakuGothicNew'];

TextStyle accentTextStyle({
  double fontSize = 15,
  bool italic = false,
  Color? color,
}) =>
    TextStyle(
      fontFamily: kAccentFontFamily,
      fontFamilyFallback: kAccentFontFallback,
      fontSize: fontSize,
      fontStyle: italic ? FontStyle.italic : FontStyle.normal,
      fontVariations: const [FontVariation('wght', 500)],
      // Lining figures: Cormorant's default old-style 1 reads like an I.
      fontFeatures: const [FontFeature.liningFigures()],
      fontWeight: FontWeight.w500,
      height: 1.25,
      color: color ?? MaColors.text,
    );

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
