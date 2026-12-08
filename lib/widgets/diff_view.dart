import 'package:material_ui/material_ui.dart';

import '../git/diff_parser.dart';
import '../highlight/code_highlighter.dart';
import '../highlight/language_detector.dart';
import '../review/comment_store.dart';
import '../review/review_comment.dart';
import '../theme/ma_colors.dart';
import '../theme/ma_theme.dart';
import 'comment_widgets.dart';
import 'empty_state.dart';

class DiffView extends StatefulWidget {
  const DiffView({
    super.key,
    required this.diff,
    required this.path,
    required this.comments,
    this.fileCommentRequest = 0,
  });

  final ParsedDiff diff;
  final String path;
  final CommentStore comments;
  final int fileCommentRequest;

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

class _HunkData {
  _HunkData(this.hunk, this.spans);

  final DiffHunk hunk;
  final List<List<TextSpan>> spans;
}

class _DiffViewState extends State<DiffView> {
  List<_HunkData> _hunks = const [];
  double _numberWidth = 32;
  _Anchor? _draft;
  String? _editingId;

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
    if (oldWidget.path != widget.path) {
      _draft = null;
      _editingId = null;
    }
    if (oldWidget.fileCommentRequest != widget.fileCommentRequest) {
      _draft = _Anchor.file;
      _editingId = null;
    }
  }

  void _build() {
    final language = languageForFile(
      widget.path,
      firstLine: _firstNewLine(widget.diff),
    );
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
    _numberWidth = maxNumber.toString().length * 8.0 + 16;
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
    for (final data in _hunks) {
      rows.add((_) => _buildHeader(data.hunk));
      for (var i = 0; i < data.hunk.lines.length; i++) {
        final line = data.hunk.lines[i];
        final spans = data.spans[i];
        final anchor = _anchorOf(line);
        seen.add(anchor);
        rows.add((_) => _DiffLineRow(
              line: line,
              spans: spans,
              numberWidth: _numberWidth,
              onComment: () => _openEditor(anchor),
            ));
        for (final c in byAnchor[anchor] ?? const <ReviewComment>[]) {
          rows.add((_) => _commentWidget(c));
        }
        if (_draft == anchor) {
          rows.add((_) => _newEditor(anchor, line));
        }
      }
    }
    final orphans = [
      for (final e in byAnchor.entries)
        if (!seen.contains(e.key)) ...e.value,
    ];
    if (orphans.isNotEmpty) {
      rows.add((_) => const SelectionContainer.disabled(
            child: Padding(
              padding: EdgeInsets.fromLTRB(56, 16, 16, 4),
              child: Text(
                'この差分に表示できないコメント',
                style: TextStyle(fontSize: 11, color: MaColors.textMuted),
              ),
            ),
          ));
      for (final c in orphans) {
        rows.add((_) => _commentWidget(c));
      }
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
    return ListenableBuilder(
      listenable: widget.comments,
      builder: (context, _) {
        final noLines = widget.diff.isBinary || widget.diff.hunks.isEmpty;
        final message = widget.diff.isBinary
            ? 'バイナリファイルの差分は表示できません'
            : 'テキストの差分はありません';
        final rows = _rows();
        if (noLines && rows.isEmpty) {
          return EmptyState(title: message);
        }
        final itemCount = rows.length + (noLines ? 1 : 0);
        return SelectionArea(
          child: ListView.builder(
            padding: const EdgeInsets.only(bottom: 24),
            itemCount: itemCount,
            itemBuilder: (context, i) {
              if (i < rows.length) return rows[i](context);
              return Padding(
                padding: const EdgeInsets.all(24),
                child: Center(
                  child: Text(
                    message,
                    style: const TextStyle(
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

class _DiffLineRow extends StatefulWidget {
  const _DiffLineRow({
    required this.line,
    required this.spans,
    required this.numberWidth,
    required this.onComment,
  });

  final DiffLine line;
  final List<TextSpan> spans;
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
        color: bg ?? Colors.transparent,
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
                        width: 20,
                        child: _hovered
                            ? const Padding(
                                padding: EdgeInsets.only(top: 4),
                                child: Icon(
                                  Icons.add_comment_outlined,
                                  size: 14,
                                  color: MaColors.accentText,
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
