import 'package:material_ui/material_ui.dart';

import 'ma_colors.dart';

/// Syntax styles built from the active palette.
Map<String, TextStyle> maSyntaxTheme() {
  final kw = TextStyle(
    color: MaColors.keyword,
    fontWeight: FontWeight.w500,
  );
  final type = TextStyle(color: MaColors.type);
  final title = TextStyle(
    color: MaColors.text,
    fontWeight: FontWeight.w500,
  );
  final string = TextStyle(color: MaColors.removed);
  final number = TextStyle(color: MaColors.number);
  final comment = TextStyle(
    color: MaColors.textMuted,
    fontStyle: FontStyle.italic,
  );
  final meta = TextStyle(color: MaColors.textSecondary);
  return {
    'keyword': kw,
    'built_in': kw,
    'literal': kw,
    'type': type,
    'title.class': type,
    'title.class.inherited': type,
    'title': title,
    'title.function': title,
    'string': string,
    'regexp': string,
    'number': number,
    'comment': comment,
    'quote': comment,
    'meta': meta,
    'attr': meta,
    'attribute': meta,
    'variable': meta,
    'params': meta,
    'variable.language': meta,
    'symbol': type,
    'bullet': type,
    'link': type,
    'section': title,
    'emphasis': const TextStyle(fontStyle: FontStyle.italic),
    'strong': const TextStyle(fontWeight: FontWeight.w500),
  };
}
