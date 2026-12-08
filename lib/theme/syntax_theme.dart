import 'package:material_ui/material_ui.dart';

import 'ma_colors.dart';

const TextStyle _kw = TextStyle(
  color: MaColors.keyword,
  fontWeight: FontWeight.w500,
);
const TextStyle _type = TextStyle(color: MaColors.type);
const TextStyle _title = TextStyle(
  color: MaColors.text,
  fontWeight: FontWeight.w500,
);
const TextStyle _string = TextStyle(color: MaColors.removed);
const TextStyle _number = TextStyle(color: MaColors.number);
const TextStyle _comment = TextStyle(
  color: MaColors.textMuted,
  fontStyle: FontStyle.italic,
);
const TextStyle _meta = TextStyle(color: MaColors.textSecondary);

const Map<String, TextStyle> maSyntaxTheme = {
  'keyword': _kw,
  'built_in': _kw,
  'literal': _kw,
  'type': _type,
  'title.class': _type,
  'title.class.inherited': _type,
  'title': _title,
  'title.function': _title,
  'string': _string,
  'regexp': _string,
  'number': _number,
  'comment': _comment,
  'quote': _comment,
  'meta': _meta,
  'attr': _meta,
  'attribute': _meta,
  'variable': _meta,
  'params': _meta,
  'variable.language': _meta,
  'symbol': _type,
  'bullet': _type,
  'link': _type,
  'section': _title,
  'emphasis': TextStyle(fontStyle: FontStyle.italic),
  'strong': TextStyle(fontWeight: FontWeight.w500),
};
