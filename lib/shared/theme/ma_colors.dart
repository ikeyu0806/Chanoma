import 'package:material_ui/material_ui.dart';

import 'ma_palette.dart';

/// Static access to the active palette, so call sites stay `MaColors.text`.
abstract final class MaColors {
  static MaPalette _palette = MaPalette.day;
  static MaPalette get palette => _palette;
  static void activate(MaPalette p) => _palette = p;

  static Color get background => _palette.background;
  static Color get surface => _palette.surface;
  static Color get codeBlock => _palette.codeBlock;
  static Color get border => _palette.border;
  static Color get track => _palette.track;
  static Color get text => _palette.text;
  static Color get textSecondary => _palette.textSecondary;
  static Color get textMuted => _palette.textMuted;
  static Color get lineNumber => _palette.lineNumber;
  static Color get accent => _palette.accent;
  static Color get accentSoft => _palette.accentSoft;
  static Color get accentText => _palette.accentText;
  static Color get selection => _palette.selection;
  static Color get selectionText => _palette.selectionText;
  static Color get added => _palette.added;
  static Color get keyword => _palette.keyword;
  static Color get addedBg => _palette.addedBg;
  static Color get removed => _palette.removed;
  static Color get removedBg => _palette.removedBg;
  static Color get warning => _palette.warning;
  static Color get warningBg => _palette.warningBg;
  static Color get type => _palette.type;
  static Color get number => _palette.number;
  static Color get searchHit => _palette.searchHit;
  static Color get searchCurrent => _palette.searchCurrent;
}
