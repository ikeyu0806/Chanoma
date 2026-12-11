import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/find/find_controller.dart';
import '../../../shared/find/find_scroll.dart';
import '../../../shared/find/highlight_spans.dart';
import '../../../shared/highlight/code_highlighter.dart';
import '../../../shared/highlight/language_detector.dart';
import '../../../shared/theme/ma_colors.dart';
import '../../../shared/theme/ma_palette.dart';
import '../../../shared/theme/ma_theme.dart';
import '../../../shared/theme/ma_theme_scope.dart';

class CodeView extends StatefulWidget {
  const CodeView({
    super.key,
    required this.code,
    required this.path,
    this.find,
    this.jumpToLine,
  });

  final String code;
  final String path;
  final FindController? find;

  /// Set to a 1-based line number to scroll there (approximate for wrapped
  /// lines).
  final ValueListenable<int?>? jumpToLine;

  @override
  State<CodeView> createState() => _CodeViewState();
}

class _CodeViewState extends State<CodeView> {
  late List<List<TextSpan>> _lines;
  MaPalette _palette = MaColors.palette;
  final ScrollController _scroll = ScrollController();
  final GlobalKey _currentKey = GlobalKey();
  // line index -> (start, end, global match index)
  Map<int, List<(int, int, int)>> _matches = const {};
  Map<int, int> _matchLine = const {};
  int _matchTotal = 0;
  String _lastQuery = '';
  int _lastIndex = 0;

  @override
  void initState() {
    super.initState();
    _highlight();
    widget.find?.addListener(_onFind);
    widget.jumpToLine?.addListener(_onJump);
    _lastQuery = widget.find?.query ?? '';
    _lastIndex = widget.find?.currentIndex ?? 0;
    _recompute();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final palette = MaThemeScope.paletteOf(context);
    if (!identical(palette, _palette)) {
      _palette = palette;
      _highlight();
      _recompute();
    }
  }

  void _onJump() {
    final line = widget.jumpToLine?.value;
    if (line == null || !_scroll.hasClients) return;
    final rowHeight = MediaQuery.textScalerOf(context).scale(kFindRowHeight);
    final target = ((line - 1).clamp(0, _lines.length - 1)) * rowHeight;
    _scroll.jumpTo(target.clamp(0.0, _scroll.position.maxScrollExtent));
  }

  @override
  void dispose() {
    widget.find?.removeListener(_onFind);
    widget.jumpToLine?.removeListener(_onJump);
    _scroll.dispose();
    super.dispose();
  }

  void _recompute() {
    final query = widget.find?.query ?? '';
    final matches = <int, List<(int, int, int)>>{};
    final matchLine = <int, int>{};
    var n = 0;
    if (query.isNotEmpty) {
      for (var i = 0; i < _lines.length; i++) {
        for (final (start, end) in findMatches(spansText(_lines[i]), query)) {
          (matches[i] ??= []).add((start, end, n));
          matchLine[n] = i;
          n++;
        }
      }
    }
    _matches = matches;
    _matchLine = matchLine;
    _matchTotal = n;
    final find = widget.find;
    if (find != null && find.matchCount != n) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.find == find) find.setMatchCount(_matchTotal);
      });
    }
  }

  void _onFind() {
    final find = widget.find!;
    final queryChanged = find.query != _lastQuery;
    if (queryChanged) _recompute();
    final moved = queryChanged || find.currentIndex != _lastIndex;
    _lastQuery = find.query;
    _lastIndex = find.currentIndex;
    setState(() {});
    final line = _matchLine[find.currentIndex];
    if (moved && line != null) {
      scrollToFindMatch(
        _scroll,
        line,
        _currentKey,
        rowHeight: MediaQuery.textScalerOf(context).scale(kFindRowHeight),
      );
    }
  }

  @override
  void didUpdateWidget(CodeView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.code != widget.code || oldWidget.path != widget.path) {
      _highlight();
      _recompute();
    }
    if (oldWidget.find != widget.find) {
      oldWidget.find?.removeListener(_onFind);
      widget.find?.addListener(_onFind);
      _recompute();
    }
  }

  void _highlight() {
    _lines = codeHighlighter.highlightLines(
      widget.code,
      languageForFile(widget.path, firstLine: widget.code.split('\n').first),
      base: codeTextStyle(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final gutterWidth = MediaQuery.textScalerOf(context)
        .scale(_lines.length.toString().length * 8.0 + 28);
    return SelectionArea(
      child: ListView.builder(
        controller: _scroll,
        padding: const EdgeInsets.fromLTRB(0, 4, 24, 24),
        itemCount: _lines.length,
        itemBuilder: (context, i) {
          var line = _lines[i];
          final lineMatches = _matches[i];
          var isCurrentRow = false;
          if (lineMatches != null) {
            final current = widget.find!.currentIndex;
            line = applyHighlights(line, [
              for (final (start, end, n) in lineMatches)
                (start, end, n == current),
            ]);
            isCurrentRow = lineMatches.any((m) => m.$3 == current);
          }
          return Row(
            key: isCurrentRow ? _currentKey : null,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SelectionContainer.disabled(
                child: SizedBox(
                  width: gutterWidth,
                  child: Text(
                    '${i + 1}',
                    textAlign: TextAlign.right,
                    style: codeTextStyle().copyWith(color: MaColors.lineNumber),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    style: codeTextStyle(),
                    children: line.isEmpty ? [const TextSpan(text: ' ')] : line,
                  ),
                  softWrap: true,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
