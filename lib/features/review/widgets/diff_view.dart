import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../shared/find/find_controller.dart';
import '../../../shared/find/find_scroll.dart';
import '../../../shared/find/highlight_spans.dart';
import '../../../shared/git/diff_parser.dart';
import '../../../shared/highlight/code_highlighter.dart';
import '../../../shared/highlight/language_detector.dart';
import '../../../shared/theme/ma_colors.dart';
import '../../../shared/theme/ma_palette.dart';
import '../../../shared/theme/ma_theme.dart';
import '../../../shared/theme/ma_theme_scope.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/zen/brush_marks.dart';
import '../comment_progress.dart';
import '../comment_store.dart';
import '../review_comment.dart';
import 'comment_widgets.dart';

class DiffView extends StatefulWidget {
  const DiffView({
    super.key,
    required this.diff,
    required this.path,
    required this.comments,
    this.fileCommentRequest = 0,
    this.sideBySide = false,
    this.loadNewFileLines,
    this.collapsedByDefault = false,
    this.flaggedNewLines = const {},
    this.stateOf = _defaultStateOf,
    this.onResolved,
    this.templates = const [],
    this.onEditTemplates,
    this.find,
  });

  final ParsedDiff diff;
  final String path;
  final CommentStore comments;
  final int fileCommentRequest;
  final bool sideBySide;

  /// Reads the new version of the file (lines), or null when unavailable.
  /// Called lazily the first time a gap is expanded.
  final Future<List<String>?> Function()? loadNewFileLines;

  /// Show a placeholder (e.g. for generated files) until the user opts in.
  final bool collapsedByDefault;

  /// New-side line numbers carrying medium/high risk flags.
  final Set<int> flaggedNewLines;

  /// Derived progress of a comment; defaults to the status alone.
  final CommentState Function(ReviewComment) stateOf;
  final void Function(String id, bool resolved)? onResolved;
  final List<String> templates;
  final VoidCallback? onEditTemplates;
  final FindController? find;

  static CommentState _defaultStateOf(ReviewComment c) =>
      commentStateOf(c, null);

  @override
  State<DiffView> createState() => _DiffViewState();
}

class _Anchor {
  const _Anchor(this.side, this.line);

  static const file = _Anchor(null, null);

  final CommentSide? side;
  final int? line;

  @override
  bool operator ==(Object other) =>
      other is _Anchor && other.side == side && other.line == line;

  @override
  int get hashCode => Object.hash(side, line);
}

_Anchor _anchorOf(DiffLine line) => line.kind == DiffLineKind.removed
    ? _Anchor(CommentSide.oldSide, line.oldNumber)
    : _Anchor(CommentSide.newSide, line.newNumber);

int _newCount(DiffHunk h) =>
    h.lines.where((l) => l.kind != DiffLineKind.removed).length;
int _oldCount(DiffHunk h) =>
    h.lines.where((l) => l.kind != DiffLineKind.added).length;
int _newFirst(DiffHunk h) => _newCount(h) == 0 ? h.newStart + 1 : h.newStart;
int _newEnd(DiffHunk h) {
  final n = _newCount(h);
  return n == 0 ? h.newStart : h.newStart + n - 1;
}

int _oldEnd(DiffHunk h) {
  final n = _oldCount(h);
  return n == 0 ? h.oldStart : h.oldStart + n - 1;
}

/// Hidden (unchanged) lines of the new file, 1-based inclusive. [end] is null
/// when unknown (trailing gap before the file is loaded).
class _Gap {
  const _Gap(this.start, this.end, this.offset);

  final int start;
  final int? end;
  final int offset;
}

class _Pair {
  const _Pair(this.left, this.leftSpans, this.right, this.rightSpans);

  final DiffLine? left;
  final List<TextSpan>? leftSpans;
  final DiffLine? right;
  final List<TextSpan>? rightSpans;
}

class _HunkData {
  _HunkData(this.hunk, this.spans);

  final DiffHunk hunk;
  final List<List<TextSpan>> spans;
}

class _DiffViewState extends State<DiffView> {
  List<_HunkData> _hunks = const [];
  int _maxNumber = 0;
  String? _language;
  _Anchor? _draft;
  String? _editingId;
  bool _revealed = false;
  final Set<int> _expandedGaps = {};
  final Map<int, List<List<TextSpan>>> _gapSpans = {};
  List<String>? _fileLines;
  bool _linesLoaded = false;
  bool _linesLoading = false;
  int _loadGen = 0;
  final ScrollController _scroll = ScrollController();
  final GlobalKey _currentKey = GlobalKey();
  int _matchTotal = 0;
  int _currentRow = -1;
  String _lastQuery = '';
  int _lastIndex = 0;
  bool _pendingScroll = false;
  MaPalette _palette = MaColors.palette;

  @override
  void initState() {
    super.initState();
    _build();
    widget.find?.addListener(_onFind);
    _lastQuery = widget.find?.query ?? '';
    _lastIndex = widget.find?.currentIndex ?? 0;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final palette = MaThemeScope.paletteOf(context);
    if (!identical(palette, _palette)) {
      _palette = palette;
      _build();
    }
  }

  @override
  void dispose() {
    widget.find?.removeListener(_onFind);
    _scroll.dispose();
    super.dispose();
  }

  void _onFind() {
    final find = widget.find!;
    if (find.query != _lastQuery || find.currentIndex != _lastIndex) {
      _pendingScroll = true;
    }
    _lastQuery = find.query;
    _lastIndex = find.currentIndex;
    setState(() {});
  }

  void _reportMatchCount(int count) {
    _matchTotal = count;
    final find = widget.find;
    if (find == null || find.matchCount == count) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.find == find) find.setMatchCount(_matchTotal);
    });
  }

  @override
  void didUpdateWidget(DiffView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.find != widget.find) {
      oldWidget.find?.removeListener(_onFind);
      widget.find?.addListener(_onFind);
    }
    if (oldWidget.diff != widget.diff || oldWidget.path != widget.path) {
      _build();
    }
    if (oldWidget.path != widget.path) {
      _draft = null;
      _editingId = null;
      _revealed = false;
      _expandedGaps.clear();
      _resetLines();
    } else if (oldWidget.diff != widget.diff && _linesLoaded) {
      // The file may have changed on disk: reload if gaps are open.
      _resetLines();
      if (_expandedGaps.isNotEmpty) unawaited(_ensureLines());
    }
    if (oldWidget.fileCommentRequest != widget.fileCommentRequest) {
      _draft = _Anchor.file;
      _editingId = null;
    }
  }

  void _resetLines() {
    _loadGen++;
    _fileLines = null;
    _linesLoaded = false;
    _linesLoading = false;
    _gapSpans.clear();
  }

  Future<void> _ensureLines() async {
    final loader = widget.loadNewFileLines;
    if (loader == null || _linesLoaded || _linesLoading) return;
    _linesLoading = true;
    final gen = _loadGen;
    List<String>? lines;
    try {
      lines = await loader();
    } catch (_) {
      lines = null;
    }
    if (!mounted || gen != _loadGen) return;
    setState(() {
      _fileLines = lines;
      _linesLoaded = true;
      _linesLoading = false;
    });
  }

  void _expandGap(int index) {
    setState(() => _expandedGaps.add(index));
    unawaited(_ensureLines());
  }

  void _build() {
    final language = languageForFile(
      widget.path,
      firstLine: _firstNewLine(widget.diff),
    );
    _language = language;
    _gapSpans.clear();
    final hunks = <_HunkData>[];
    var maxNumber = 0;
    for (final hunk in widget.diff.hunks) {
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
      final spansList = <List<TextSpan>>[];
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
        spansList.add(spans);
        if ((line.oldNumber ?? 0) > maxNumber) maxNumber = line.oldNumber!;
        if ((line.newNumber ?? 0) > maxNumber) maxNumber = line.newNumber!;
      }
      hunks.add(_HunkData(hunk, spansList));
    }
    _hunks = hunks;
    _maxNumber = maxNumber;
  }

  _Gap? _gapAt(int h) {
    final hunks = widget.diff.hunks;
    if (hunks.isEmpty) return null;
    if (h == 0) {
      final first = _newFirst(hunks[0]);
      return first > 1 ? _Gap(1, first - 1, 0) : null;
    }
    final prev = hunks[h - 1];
    final offset = _newEnd(prev) - _oldEnd(prev);
    final start = _newEnd(prev) + 1;
    if (h < hunks.length) {
      final end = _newFirst(hunks[h]) - 1;
      return end >= start ? _Gap(start, end, offset) : null;
    }
    if (prev.oldStart == 0 || prev.newStart == 0) return null;
    if (!_linesLoaded) return _Gap(start, null, offset);
    final total = _fileLines?.length ?? 0;
    return total >= start ? _Gap(start, total, offset) : null;
  }

  ({List<DiffLine> lines, List<List<TextSpan>> spans}) _gapLines(
    int h,
    _Gap gap,
  ) {
    final file = _fileLines ?? const <String>[];
    final end = math.min(gap.end!, file.length);
    final lines = <DiffLine>[
      for (var n = gap.start; n <= end; n++)
        DiffLine(
          kind: DiffLineKind.context,
          text: file[n - 1],
          oldNumber: n - gap.offset,
          newNumber: n,
        ),
    ];
    final spans = _gapSpans.putIfAbsent(h, () {
      final highlighted = codeHighlighter.highlightLines(
        lines.map((l) => l.text).join('\n'),
        _language,
        base: codeTextStyle(),
      );
      return [
        for (var i = 0; i < lines.length; i++)
          i < highlighted.length
              ? highlighted[i]
              : [TextSpan(text: lines[i].text)],
      ];
    });
    return (lines: lines, spans: spans);
  }

  List<_Pair> _pairsOf(List<DiffLine> lines, List<List<TextSpan>> spans) {
    final pairs = <_Pair>[];
    var i = 0;
    while (i < lines.length) {
      final line = lines[i];
      if (line.kind == DiffLineKind.context) {
        pairs.add(_Pair(line, spans[i], line, spans[i]));
        i++;
      } else if (line.kind == DiffLineKind.added) {
        pairs.add(_Pair(null, null, line, spans[i]));
        i++;
      } else {
        final removedStart = i;
        while (i < lines.length && lines[i].kind == DiffLineKind.removed) {
          i++;
        }
        final addedStart = i;
        while (i < lines.length && lines[i].kind == DiffLineKind.added) {
          i++;
        }
        final removedCount = addedStart - removedStart;
        final addedCount = i - addedStart;
        for (var k = 0; k < math.max(removedCount, addedCount); k++) {
          final l = k < removedCount ? removedStart + k : -1;
          final r = k < addedCount ? addedStart + k : -1;
          pairs.add(_Pair(
            l >= 0 ? lines[l] : null,
            l >= 0 ? spans[l] : null,
            r >= 0 ? lines[r] : null,
            r >= 0 ? spans[r] : null,
          ));
        }
      }
    }
    return pairs;
  }

  void _openEditor(_Anchor anchor) {
    setState(() {
      _draft = anchor;
      _editingId = null;
    });
  }

  void _closeEditor() {
    setState(() {
      _draft = null;
      _editingId = null;
    });
  }

  Widget _commentWidget(ReviewComment c) {
    if (_editingId == c.id) {
      return CommentEditor(
        key: ValueKey('edit-${c.id}'),
        initialText: c.body,
        templates: widget.templates,
        onEditTemplates: widget.onEditTemplates,
        onSubmit: (text) {
          widget.comments.update(c.id, text);
          setState(() => _editingId = null);
        },
        onCancel: _closeEditor,
      );
    }
    return CommentCard(
      key: ValueKey(c.id),
      comment: c,
      state: widget.stateOf(c),
      onResolved: widget.onResolved == null
          ? null
          : (v) => widget.onResolved!(c.id, v),
      onEdit: () => setState(() {
        _editingId = c.id;
        _draft = null;
      }),
      onDelete: () => widget.comments.remove(c.id),
    );
  }

  Widget _newEditor(_Anchor anchor, DiffLine? line) {
    return CommentEditor(
      key: ValueKey('draft-${anchor.side}-${anchor.line}'),
      templates: widget.templates,
      onEditTemplates: widget.onEditTemplates,
      onSubmit: (text) {
        widget.comments.add(
          path: widget.path,
          side: anchor.side,
          line: anchor.line,
          lineText: line?.text,
          body: text,
        );
        setState(() => _draft = null);
      },
      onCancel: _closeEditor,
    );
  }

  bool _isFlagged(DiffLine line) =>
      line.newNumber != null && widget.flaggedNewLines.contains(line.newNumber);

  List<WidgetBuilder> _rows() {
    final rows = <WidgetBuilder>[];
    final comments = widget.comments.forPath(widget.path);
    final byAnchor = <_Anchor, List<ReviewComment>>{};
    final fileLevel = <ReviewComment>[];
    for (final c in comments) {
      if (c.isFileLevel) {
        fileLevel.add(c);
      } else {
        byAnchor.putIfAbsent(_Anchor(c.side, c.line), () => []).add(c);
      }
    }
    for (final c in fileLevel) {
      rows.add((_) => _commentWidget(c));
    }
    if (_draft == _Anchor.file) {
      rows.add((_) => _newEditor(_Anchor.file, null));
    }
    final seen = <_Anchor>{};
    final scaler = MediaQuery.textScalerOf(context);
    final numberWidth = scaler.scale(
      math.max(_maxNumber, _fileLines?.length ?? 0).toString().length * 8.0 +
          16,
    );
    var pairIndex = 0;
    final query = widget.find?.query ?? '';
    final currentMatch = widget.find?.currentIndex ?? 0;
    var matchCounter = 0;
    _currentRow = -1;

    // Highlights [spans] for the query; tracks the global match numbering and
    // whether the current match sits in the row about to be added.
    List<TextSpan> highlight(List<TextSpan> spans) {
      if (query.isEmpty) return spans;
      final ranges = <(int, int, bool)>[];
      for (final (start, end) in findMatches(spansText(spans), query)) {
        final isCurrent = matchCounter == currentMatch;
        if (isCurrent) _currentRow = rows.length;
        ranges.add((start, end, isCurrent));
        matchCounter++;
      }
      return applyHighlights(spans, ranges);
    }

    void addAnchored(_Anchor anchor, DiffLine line) {
      seen.add(anchor);
      for (final c in byAnchor[anchor] ?? const <ReviewComment>[]) {
        rows.add((_) => _commentWidget(c));
      }
      if (_draft == anchor) {
        rows.add((_) => _newEditor(anchor, line));
      }
    }

    void addLines(List<DiffLine> lines, List<List<TextSpan>> spans) {
      if (widget.sideBySide) {
        for (final rawPair in _pairsOf(lines, spans)) {
          final index = pairIndex++;
          final pair = query.isEmpty
              ? rawPair
              : _Pair(
                  rawPair.left,
                  rawPair.leftSpans == null
                      ? null
                      : highlight(rawPair.leftSpans!),
                  rawPair.right,
                  rawPair.rightSpans == null
                      ? null
                      : highlight(rawPair.rightSpans!),
                );
          rows.add((_) => _SplitRow(
                key: Key('pair-row-$index'),
                pair: pair,
                numberWidth: numberWidth,
                onComment: _openEditor,
                flaggedNewLines: widget.flaggedNewLines,
                noted: byAnchor.keys.toSet(),
              ));
          final left = pair.left;
          final right = pair.right;
          final la = left == null ? null : _anchorOf(left);
          final ra = right == null ? null : _anchorOf(right);
          if (left != null) addAnchored(la!, left);
          if (right != null && ra != la) addAnchored(ra!, right);
        }
        return;
      }
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        final spans0 = highlight(spans[i]);
        final anchor = _anchorOf(line);
        rows.add((_) => _DiffLineRow(
              line: line,
              spans: spans0,
              numberWidth: numberWidth,
              onComment: () => _openEditor(anchor),
              flagged: _isFlagged(line),
              hasNote: byAnchor.containsKey(anchor),
            ));
        addAnchored(anchor, line);
      }
    }

    final canExpand = widget.loadNewFileLines != null;
    for (var h = 0; h <= _hunks.length; h++) {
      final gap = canExpand ? _gapAt(h) : null;
      if (gap != null) {
        if (_expandedGaps.contains(h) && _linesLoaded && gap.end != null) {
          final g = _gapLines(h, gap);
          addLines(g.lines, g.spans);
        } else {
          final label = gap.end == null
              ? '\u22ef show more \u22ef'
              : '\u22ef ${gap.end! - gap.start + 1} unchanged lines \u22ef';
          rows.add((_) => _GapRow(
                key: Key('gap-$h'),
                label: label,
                onTap: () => _expandGap(h),
              ));
        }
      }
      if (h < _hunks.length) {
        final data = _hunks[h];
        rows.add((_) => _buildHeader(data.hunk));
        addLines(data.hunk.lines, data.spans);
      }
    }
    final orphans = [
      for (final e in byAnchor.entries)
        if (!seen.contains(e.key)) ...e.value,
    ];
    if (orphans.isNotEmpty) {
      rows.add((_) => SelectionContainer.disabled(
            child: Padding(
              padding: EdgeInsets.fromLTRB(56, 16, 16, 4),
              child: Text(
                'notes that can\'t be shown in this diff',
                style: TextStyle(fontSize: 11, color: MaColors.textMuted),
              ),
            ),
          ));
      for (final c in orphans) {
        rows.add((_) => _commentWidget(c));
      }
    }
    _reportMatchCount(matchCounter);
    final currentRow = _currentRow;
    if (currentRow >= 0) {
      final inner = rows[currentRow];
      rows[currentRow] = (c) => KeyedSubtree(key: _currentKey, child: inner(c));
    }
    return rows;
  }

  Widget _buildHeader(DiffHunk hunk) {
    return SelectionContainer.disabled(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
        child: Text(
          hunk.header,
          style: codeTextStyle(fontSize: 11.5)
              .copyWith(color: MaColors.textMuted),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.collapsedByDefault && !_revealed) {
      _reportMatchCount(0);
      return EmptyState(
        title: 'generated file',
        message:
            '+${widget.diff.additions} −${widget.diff.deletions} lines',
        actionLabel: 'show diff',
        onAction: () => setState(() => _revealed = true),
      );
    }
    return ListenableBuilder(
      listenable: widget.comments,
      builder: (context, _) {
        final noLines = widget.diff.isBinary || widget.diff.hunks.isEmpty;
        final message = widget.diff.isBinary
            ? 'Diffs of binary files can\'t be shown.'
            : 'No text changes.';
        final rows = _rows();
        if (noLines && rows.isEmpty) {
          return EmptyState(title: message);
        }
        if (_pendingScroll) {
          _pendingScroll = false;
          if (_currentRow >= 0) {
            scrollToFindMatch(
              _scroll,
              _currentRow,
              _currentKey,
              rowHeight:
                  MediaQuery.textScalerOf(context).scale(kFindRowHeight),
            );
          }
        }
        final itemCount = rows.length + (noLines ? 1 : 0);
        return SelectionArea(
          child: ListView.builder(
            controller: _scroll,
            padding: const EdgeInsets.only(bottom: 24),
            itemCount: itemCount,
            itemBuilder: (context, i) {
              if (i < rows.length) return rows[i](context);
              return Padding(
                padding: const EdgeInsets.all(24),
                child: Center(
                  child: Text(
                    message,
                    style: TextStyle(
                      fontSize: 12,
                      color: MaColors.textMuted,
                    ),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class _GapRow extends StatelessWidget {
  const _GapRow({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SelectionContainer.disabled(
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            height: MediaQuery.textScalerOf(context).scale(26),
            color: MaColors.background.withValues(alpha: 0.6),
            alignment: Alignment.center,
            child: Text(
              label,
              style: TextStyle(fontSize: 11, color: MaColors.textMuted),
            ),
          ),
        ),
      ),
    );
  }
}

class _SplitRow extends StatelessWidget {
  const _SplitRow({
    super.key,
    required this.pair,
    required this.numberWidth,
    required this.onComment,
    this.flaggedNewLines = const {},
    this.noted = const {},
  });

  final _Pair pair;
  final double numberWidth;
  final void Function(_Anchor) onComment;
  final Set<int> flaggedNewLines;
  final Set<_Anchor> noted;

  @override
  Widget build(BuildContext context) {
    final left = pair.left;
    final right = pair.right;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _SplitCell(
              line: left,
              spans: pair.leftSpans,
              isLeft: true,
              hasNote: left != null && noted.contains(_anchorOf(left)),
              numberWidth: numberWidth,
              onComment: left == null ? null : () => onComment(_anchorOf(left)),
            ),
          ),
          Container(width: 1, color: MaColors.border),
          Expanded(
            child: _SplitCell(
              line: right,
              spans: pair.rightSpans,
              isLeft: false,
              hasNote: right != null && noted.contains(_anchorOf(right)),
              flagged: right?.newNumber != null &&
                  flaggedNewLines.contains(right!.newNumber),
              numberWidth: numberWidth,
              onComment:
                  right == null ? null : () => onComment(_anchorOf(right)),
            ),
          ),
        ],
      ),
    );
  }
}

class _SplitCell extends StatefulWidget {
  const _SplitCell({
    required this.line,
    required this.spans,
    required this.isLeft,
    required this.numberWidth,
    required this.onComment,
    this.flagged = false,
    this.hasNote = false,
  });

  final DiffLine? line;
  final List<TextSpan>? spans;
  final bool isLeft;
  final bool flagged;
  final bool hasNote;
  final double numberWidth;
  final VoidCallback? onComment;

  @override
  State<_SplitCell> createState() => _SplitCellState();
}

class _SplitCellState extends State<_SplitCell> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final line = widget.line;
    if (line == null) {
      return Container(color: MaColors.background.withValues(alpha: 0.5));
    }
    final spans = widget.spans ?? const <TextSpan>[];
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
        marker = '\u2212';
        markerColor = MaColors.removed;
      case DiffLineKind.context:
        bg = null;
        marker = ' ';
        markerColor = MaColors.textMuted;
    }
    final number = widget.isLeft ? line.oldNumber : line.newNumber;
    final anchor = _anchorOf(line);
    final gutterKey = Key(
      widget.isLeft && line.kind == DiffLineKind.context
          ? 'gutter-ctx-${line.oldNumber}'
          : (anchor.side == CommentSide.oldSide
              ? 'gutter-old-${anchor.line}'
              : 'gutter-new-${anchor.line}'),
    );
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Container(
        key: widget.flagged ? Key('flag-new-${line.newNumber}') : null,
        decoration: BoxDecoration(
          color: bg,
          border: widget.flagged
              ? Border(
                  left: BorderSide(color: MaColors.warning, width: 3),
                )
              : null,
        ),
        padding: widget.flagged ? null : const EdgeInsets.only(left: 3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SelectionContainer.disabled(
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  key: gutterKey,
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.onComment,
                  child: Row(
                    children: [
                      SizedBox(
                        width: widget.numberWidth,
                        child: Text(
                          number?.toString() ?? '',
                          textAlign: TextAlign.right,
                          style: codeTextStyle()
                              .copyWith(color: MaColors.lineNumber),
                        ),
                      ),
                      SizedBox(
                        width: MediaQuery.textScalerOf(context).scale(20),
                        child: _hovered
                            ? Padding(
                                padding: EdgeInsets.only(top: 4),
                                child: Icon(
                                  Icons.add_comment_outlined,
                                  size: 14,
                                  color: MaColors.accentText,
                                ),
                              )
                            : widget.hasNote
                                ? Padding(
                                    padding: const EdgeInsets.only(top: 7),
                                    child: Center(
                                      child: InkDot(
                                        size: 8,
                                        seed: anchor.line ?? 0,
                                      ),
                                    ),
                                  )
                                : Text(
                                    marker,
                                    textAlign: TextAlign.center,
                                    style: codeTextStyle()
                                        .copyWith(color: markerColor),
                                  ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Text.rich(
                TextSpan(
                  style: codeTextStyle(),
                  children:
                      spans.isEmpty || (spans.length == 1 && spans[0].text == '')
                          ? [const TextSpan(text: ' ')]
                          : spans,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DiffLineRow extends StatefulWidget {
  const _DiffLineRow({
    required this.line,
    required this.spans,
    required this.numberWidth,
    required this.onComment,
    this.flagged = false,
    this.hasNote = false,
  });

  final DiffLine line;
  final List<TextSpan> spans;
  final bool flagged;
  final bool hasNote;
  final double numberWidth;
  final VoidCallback onComment;

  @override
  State<_DiffLineRow> createState() => _DiffLineRowState();
}

class _DiffLineRowState extends State<_DiffLineRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final line = widget.line;
    final spans = widget.spans;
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
        marker = '\u2212';
        markerColor = MaColors.removed;
      case DiffLineKind.context:
        bg = null;
        marker = ' ';
        markerColor = MaColors.textMuted;
    }
    final numberStyle = codeTextStyle().copyWith(color: MaColors.lineNumber);
    final anchor = _anchorOf(line);
    final gutterKey = Key(anchor.side == CommentSide.oldSide
        ? 'gutter-old-${anchor.line}'
        : 'gutter-new-${anchor.line}');
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Container(
        key: widget.flagged ? Key('flag-new-${line.newNumber}') : null,
        decoration: BoxDecoration(
          color: bg,
          border: widget.flagged
              ? Border(
                  left: BorderSide(color: MaColors.warning, width: 3),
                )
              : null,
        ),
        padding: widget.flagged ? null : const EdgeInsets.only(left: 3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SelectionContainer.disabled(
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  key: gutterKey,
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.onComment,
                  child: Row(
                    children: [
                      SizedBox(
                        width: widget.numberWidth,
                        child: Text(
                          line.oldNumber?.toString() ?? '',
                          textAlign: TextAlign.right,
                          style: numberStyle,
                        ),
                      ),
                      SizedBox(
                        width: widget.numberWidth,
                        child: Text(
                          line.newNumber?.toString() ?? '',
                          textAlign: TextAlign.right,
                          style: numberStyle,
                        ),
                      ),
                      SizedBox(
                        width: MediaQuery.textScalerOf(context).scale(20),
                        child: _hovered
                            ? Padding(
                                padding: EdgeInsets.only(top: 4),
                                child: Icon(
                                  Icons.add_comment_outlined,
                                  size: 14,
                                  color: MaColors.accentText,
                                ),
                              )
                            : widget.hasNote
                                ? Padding(
                                    padding: const EdgeInsets.only(top: 7),
                                    child: Center(
                                      child: InkDot(
                                        size: 8,
                                        seed: anchor.line ?? 0,
                                      ),
                                    ),
                                  )
                                : Text(
                                    marker,
                                    textAlign: TextAlign.center,
                                    style: codeTextStyle()
                                        .copyWith(color: markerColor),
                                  ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text.rich(
                TextSpan(
                  style: codeTextStyle(),
                  children:
                      spans.isEmpty || (spans.length == 1 && spans[0].text == '')
                          ? [const TextSpan(text: ' ')]
                          : spans,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The new file's first line, when the diff shows it (for `#!` detection).
String? _firstNewLine(ParsedDiff diff) {
  if (diff.hunks.isEmpty) return null;
  for (final line in diff.hunks.first.lines) {
    if (line.newNumber == 1) return line.text;
  }
  return null;
}
