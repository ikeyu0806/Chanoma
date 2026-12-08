import 'package:material_ui/material_ui.dart';

import '../theme/ma_colors.dart';

/// Finds case-insensitive, non-overlapping plain-substring matches of [query]
/// in [text]. Returns (start, end) pairs.
List<(int, int)> findMatches(String text, String query) {
  if (query.isEmpty) return const [];
  final t = text.toLowerCase();
  final q = query.toLowerCase();
  final out = <(int, int)>[];
  var i = 0;
  while (true) {
    final at = t.indexOf(q, i);
    if (at < 0) break;
    out.add((at, at + q.length));
    i = at + q.length;
  }
  return out;
}

/// Splits flat [spans] at range boundaries and paints matches with a
/// background, keeping each span's style.
List<TextSpan> applyHighlights(
  List<TextSpan> spans,
  List<(int start, int end, bool current)> ranges,
) {
  if (ranges.isEmpty) return spans;
  final out = <TextSpan>[];
  var offset = 0;
  for (final span in spans) {
    final text = span.text ?? '';
    final spanEnd = offset + text.length;
    var cursor = 0;
    for (final (start, end, current) in ranges) {
      if (end <= offset || start >= spanEnd) continue;
      final from = (start > offset ? start : offset) - offset;
      final to = (end < spanEnd ? end : spanEnd) - offset;
      if (from > cursor) {
        out.add(TextSpan(text: text.substring(cursor, from), style: span.style));
      }
      out.add(TextSpan(
        text: text.substring(from, to),
        style: (span.style ?? const TextStyle()).copyWith(
          backgroundColor:
              current ? MaColors.searchCurrent : MaColors.searchHit,
        ),
      ));
      cursor = to;
    }
    if (cursor < text.length) {
      out.add(TextSpan(text: text.substring(cursor), style: span.style));
    } else if (text.isEmpty) {
      out.add(span);
    }
    offset = spanEnd;
  }
  return out;
}

String spansText(List<TextSpan> spans) =>
    spans.map((s) => s.text ?? '').join();
