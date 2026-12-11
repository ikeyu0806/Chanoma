import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../../shared/theme/ma_colors.dart';
import '../../../shared/utils/fuzzy_match.dart';

/// Returns the chosen repo-relative path, or null when dismissed.
Future<String?> showQuickOpenDialog(
  BuildContext context, {
  required Future<List<String>> Function() loadFiles,
  required Set<String> changedPaths,
}) {
  return showDialog<String>(
    context: context,
    barrierColor: Colors.black26,
    builder: (_) => _QuickOpenDialog(
      loadFiles: loadFiles,
      changedPaths: changedPaths,
    ),
  );
}

const double _rowHeight = 40;
const double _listMaxHeight = 360;

class _QuickOpenDialog extends StatefulWidget {
  const _QuickOpenDialog({
    required this.loadFiles,
    required this.changedPaths,
  });

  final Future<List<String>> Function() loadFiles;
  final Set<String> changedPaths;

  @override
  State<_QuickOpenDialog> createState() => _QuickOpenDialogState();
}

class _QuickOpenDialogState extends State<_QuickOpenDialog> {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scroll = ScrollController();
  List<String>? _files;
  List<String> _results = const [];
  int _selected = 0;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_refilter);
    widget.loadFiles().then((files) {
      if (!mounted) return;
      setState(() {
        _files = files;
        _refilter();
      });
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _refilter() {
    final files = _files;
    if (files == null) return;
    final query = _controller.text.trim();
    final List<String> results;
    if (query.isEmpty) {
      final changed = [
        for (final f in files)
          if (widget.changedPaths.contains(f)) f,
      ];
      results = [
        ...changed,
        ...rankPaths('', files.where((f) => !widget.changedPaths.contains(f))),
      ].take(50).toList();
    } else {
      results = rankPaths(query, files);
    }
    setState(() {
      _results = results;
      _selected = 0;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _move(int delta) {
    if (_results.isEmpty) return;
    setState(() {
      _selected = (_selected + delta).clamp(0, _results.length - 1);
    });
    if (!_scroll.hasClients) return;
    final top = _selected * _rowHeight;
    final bottom = top + _rowHeight;
    final offset = _scroll.offset;
    final viewport = _scroll.position.viewportDimension;
    if (top < offset) {
      _scroll.jumpTo(top);
    } else if (bottom > offset + viewport) {
      _scroll.jumpTo(bottom - viewport);
    }
  }

  void _choose(int index) {
    if (index < 0 || index >= _results.length) return;
    Navigator.of(context).pop(_results[index]);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowDown) {
      _move(1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      _move(-1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      if (event is KeyDownEvent) _choose(_selected);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape) {
      if (event is KeyDownEvent) Navigator.of(context).pop();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.only(top: 80),
        child: Material(
          color: MaColors.surface,
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: SizedBox(
            width: 560,
            child: Focus(
              onKeyEvent: _onKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    child: TextField(
                      controller: _controller,
                      autofocus: true,
                      style: TextStyle(
                        fontSize: 14,
                        color: MaColors.text,
                      ),
                      decoration: InputDecoration(
                        hintText: 'Search by file name',
                        hintStyle: TextStyle(
                          fontSize: 14,
                          color: MaColors.textMuted,
                        ),
                        prefixIcon: Icon(
                          Icons.search,
                          size: 16,
                          color: MaColors.textMuted,
                        ),
                        border: InputBorder.none,
                      ),
                    ),
                  ),
                  Container(height: 0.5, color: MaColors.border),
                  _buildBody(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_files == null) {
      return Padding(
        padding: EdgeInsets.all(20),
        child: SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: MaColors.accent,
          ),
        ),
      );
    }
    if (_results.isEmpty) {
      return Padding(
        padding: EdgeInsets.all(20),
        child: Text(
          'No matching files',
          style: TextStyle(fontSize: 12, color: MaColors.textMuted),
        ),
      );
    }
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: _listMaxHeight),
      child: ListView.builder(
        controller: _scroll,
        padding: const EdgeInsets.symmetric(vertical: 4),
        itemExtent: _rowHeight,
        itemCount: _results.length,
        itemBuilder: (context, i) {
          final path = _results[i];
          final dir = p.posix.dirname(path);
          return InkWell(
            key: Key('quick-open-row-$i'),
            onTap: () => _choose(i),
            child: Container(
              color: i == _selected ? MaColors.selection : null,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Text(
                    p.posix.basename(path),
                    style: TextStyle(
                      fontSize: 13,
                      color: MaColors.text,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      dir == '.' ? '' : dir,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: MaColors.textMuted,
                      ),
                    ),
                  ),
                  if (widget.changedPaths.contains(path))
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: MaColors.accentSoft,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'changed',
                        style: TextStyle(
                          fontSize: 10,
                          color: MaColors.accentText,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
