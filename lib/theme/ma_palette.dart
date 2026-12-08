import 'package:material_ui/material_ui.dart';

/// A complete set of Chanoma colors. [day] is the original light palette.
class MaPalette {
  const MaPalette({
    required this.brightness,
    required this.background,
    required this.surface,
    required this.codeBlock,
    required this.border,
    required this.track,
    required this.text,
    required this.textSecondary,
    required this.textMuted,
    required this.lineNumber,
    required this.accent,
    required this.accentSoft,
    required this.accentText,
    required this.selection,
    required this.selectionText,
    required this.added,
    required this.keyword,
    required this.addedBg,
    required this.removed,
    required this.removedBg,
    required this.warning,
    required this.warningBg,
    required this.type,
    required this.number,
    required this.searchHit,
    required this.searchCurrent,
  });

  final Brightness brightness;
  final Color background;
  final Color surface;
  final Color codeBlock;
  final Color border;
  final Color track;
  final Color text;
  final Color textSecondary;
  final Color textMuted;
  final Color lineNumber;
  final Color accent;
  final Color accentSoft;
  final Color accentText;
  final Color selection;
  final Color selectionText;
  final Color added;
  final Color keyword;
  final Color addedBg;
  final Color removed;
  final Color removedBg;
  final Color warning;
  final Color warningBg;
  final Color type;
  final Color number;
  final Color searchHit;
  final Color searchCurrent;

  static const MaPalette day = MaPalette(
    brightness: Brightness.light,
    background: Color(0xFFE7E6E4),
    surface: Color(0xFFFBFAF8),
    codeBlock: Color(0xFFF3F1EC),
    border: Color(0xFFD2D0CB),
    track: Color(0xFFDAD8D3),
    text: Color(0xFF232A22),
    textSecondary: Color(0xFF524F49),
    textMuted: Color(0xFF85827B),
    lineNumber: Color(0xFFA29F98),
    accent: Color(0xFF9AAA8C),
    accentSoft: Color(0xFFDDE4D5),
    accentText: Color(0xFF33462C),
    selection: Color(0xFFEFE8DC),
    selectionText: Color(0xFF4A4033),
    added: Color(0xFF3D5534),
    keyword: Color(0xFF3F6A31),
    addedBg: Color(0xFFE8EEE3),
    removed: Color(0xFF7A5F40),
    removedBg: Color(0xFFF2ECE4),
    warning: Color(0xFFA0642B),
    warningBg: Color(0xFFF6EADB),
    type: Color(0xFF535A68),
    number: Color(0xFF5A6E4B),
    searchHit: Color(0xFFE9DCB8),
    searchCurrent: Color(0xFFD6BE8A),
  );

  static const MaPalette night = MaPalette(
    brightness: Brightness.dark,
    background: Color(0xFF1E221D),
    surface: Color(0xFF262B25),
    codeBlock: Color(0xFF2C322B),
    border: Color(0xFF3A4138),
    track: Color(0xFF333A31),
    text: Color(0xFFE3E6DC),
    textSecondary: Color(0xFFB4B8AC),
    textMuted: Color(0xFF8B9083),
    lineNumber: Color(0xFF6E7468),
    accent: Color(0xFF8FA27E),
    accentSoft: Color(0xFF34402F),
    accentText: Color(0xFFC9DDB6),
    selection: Color(0xFF3A3529),
    selectionText: Color(0xFFE6D8BF),
    added: Color(0xFFA9CB92),
    keyword: Color(0xFF9CC584),
    addedBg: Color(0xFF26331F),
    removed: Color(0xFFD9A877),
    removedBg: Color(0xFF3A2C20),
    warning: Color(0xFFE0A35C),
    warningBg: Color(0xFF3D2E1E),
    type: Color(0xFFA9B4C8),
    number: Color(0xFFB5C99A),
    searchHit: Color(0xFF5A4C2A),
    searchCurrent: Color(0xFF7A6430),
  );
}
