import 'package:material_ui/material_ui.dart';

import '../git/diff_parser.dart';
import '../highlight/code_highlighter.dart';
import '../highlight/language_detector.dart';
import '../theme/ma_colors.dart';
import '../theme/ma_theme.dart';
import 'empty_state.dart';

class DiffView extends StatefulWidget {
  const DiffView({super.key, required this.diff, required this.path});

  final ParsedDiff diff;
  final String path;

  @override
  State<DiffView> createState() => _DiffViewState();
}

class _Row {
  const _Row.header(this.header)
      : line = null,
        spans = null;
  const _Row.line(this.line, this.spans) : header = null;

  final DiffHunk? header;
  final DiffLine? line;
  final List<TextSpan>? spans;
}

class _DiffViewState extends State<DiffView> {
  List<_Row> _rows = const [];
  double _numberWidth = 32;

  @override
  void initState() {
    super.initState();
    _build();
  }

  @override
  void didUpdateWidget(DiffView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.diff != widget.diff || oldWidget.path != widget.path) {
      _build();
    }
  }

  void _build() {
    final language = languageForPath(widget.path);
    final rows = <_Row>[];
    var maxNumber = 0;
    for (final hunk in widget.diff.hunks) {
      rows.add(_Row.header(hunk));
      final newText = hunk.lines
          .where((l) => l.kind != DiffLineKind.removed)
          .map((l) => l.text)
          .join('\n');
      final oldText = hunk.lines
          .where((l) => l.kind != DiffLineKind.added)
          .map((l) => l.text)
          .join('\n');
      final newSide = codeHighlighter.highlightLines(
        newText,
        language,
        base: codeTextStyle(),
      );
      final oldSide = codeHighlighter.highlightLines(
        oldText,
        language,
        base: codeTextStyle(),
      );
      var ni = 0;
      var oi = 0;
      for (final line in hunk.lines) {
        List<TextSpan>? spans;
        switch (line.kind) {
          case DiffLineKind.context:
            if (ni < newSide.length) spans = newSide[ni];
            ni++;
            oi++;
          case DiffLineKind.added:
            if (ni < newSide.length) spans = newSide[ni];
            ni++;
          case DiffLineKind.removed:
            if (oi < oldSide.length) spans = oldSide[oi];
            oi++;
        }
        spans ??= [TextSpan(text: line.text)];
        rows.add(_Row.line(line, spans));
        if ((line.oldNumber ?? 0) > maxNumber) maxNumber = line.oldNumber!;
        if ((line.newNumber ?? 0) > maxNumber) maxNumber = line.newNumber!;
      }
    }
    _rows = rows;
    _numberWidth = maxNumber.toString().length * 8.0 + 16;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.diff.isBinary) {
      return const EmptyState(title: 'バイナリファイルの差分は表示できません');
    }
    if (widget.diff.hunks.isEmpty) {
      return const EmptyState(title: 'テキストの差分はありません');
    }
    return SelectionArea(
      child: ListView.builder(
        padding: const EdgeInsets.only(bottom: 24),
        itemCount: _rows.length,
        itemBuilder: (context, i) {
          final row = _rows[i];
          final header = row.header;
          if (header != null) {
            return SelectionContainer.disabled(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                child: Text(
                  header.header,
                  style: codeTextStyle(fontSize: 11.5)
                      .copyWith(color: MaColors.textMuted),
                ),
              ),
            );
          }
          return _buildLine(row.line!, row.spans!);
        },
      ),
    );
  }

  Widget _buildLine(DiffLine line, List<TextSpan> spans) {
    final Color? bg;
    final String marker;
    final Color markerColor;
    switch (line.kind) {
      case DiffLineKind.added:
        bg = MaColors.addedBg;
        marker = '+';
        markerColor = MaColors.added;
      case DiffLineKind.removed:
        bg = MaColors.removedBg;
        marker = '−';
        markerColor = MaColors.removed;
      case DiffLineKind.context:
        bg = null;
        marker = ' ';
        markerColor = MaColors.textMuted;
    }
    final numberStyle = codeTextStyle().copyWith(color: MaColors.lineNumber);
    return Container(
      color: bg ?? Colors.transparent,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SelectionContainer.disabled(
            child: Row(
              children: [
                SizedBox(
                  width: _numberWidth,
                  child: Text(
                    line.oldNumber?.toString() ?? '',
                    textAlign: TextAlign.right,
                    style: numberStyle,
                  ),
                ),
                SizedBox(
                  width: _numberWidth,
                  child: Text(
                    line.newNumber?.toString() ?? '',
                    textAlign: TextAlign.right,
                    style: numberStyle,
                  ),
                ),
                SizedBox(
                  width: 20,
                  child: Text(
                    marker,
                    textAlign: TextAlign.center,
                    style: codeTextStyle().copyWith(color: markerColor),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text.rich(
              TextSpan(
                style: codeTextStyle(),
                children: spans.isEmpty || (spans.length == 1 && spans[0].text == '')
                    ? [const TextSpan(text: ' ')]
                    : spans,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
