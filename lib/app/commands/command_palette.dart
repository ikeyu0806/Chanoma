import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/theme/ma_colors.dart';
import '../../shared/utils/fuzzy_match.dart';
import 'commands.dart';

/// Lets the user pick a command; returns it, or null when dismissed.
Future<AppCommand?> showCommandPalette(
  BuildContext context,
  List<AppCommand> commands,
) {
  return showDialog<AppCommand>(
    context: context,
    barrierColor: Colors.black26,
    builder: (_) => CommandPalette(commands: commands),
  );
}

/// Commands matching [query], best first (all of them, in table order, when
/// the query is empty).
List<AppCommand> filterCommands(List<AppCommand> commands, String query) {
  final listed = [for (final c in commands) if (c.palette) c];
  final q = query.trim();
  if (q.isEmpty) return listed;
  final byLabel = {for (final c in listed) c.label: c};
  return [
    for (final label in rankPaths(q, byLabel.keys, limit: 100)) byLabel[label]!,
  ];
}

const double _rowHeight = 36;
const double _listMaxHeight = 380;

class CommandPalette extends StatefulWidget {
  const CommandPalette({super.key, required this.commands});

  final List<AppCommand> commands;

  @override
  State<CommandPalette> createState() => _CommandPaletteState();
}

class _CommandPaletteState extends State<CommandPalette> {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scroll = ScrollController();
  late List<AppCommand> _results = filterCommands(widget.commands, '');
  int _selected = 0;

  @override
  void initState() {
    super.initState();
    _controller.addListener(() {
      setState(() {
        _results = filterCommands(widget.commands, _controller.text);
        _selected = 0;
      });
      if (_scroll.hasClients) _scroll.jumpTo(0);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _move(int delta) {
    if (_results.isEmpty) return;
    setState(() => _selected = (_selected + delta).clamp(0, _results.length - 1));
    if (!_scroll.hasClients) return;
    final top = _selected * _rowHeight;
    final bottom = top + _rowHeight;
    final viewport = _scroll.position.viewportDimension;
    if (top < _scroll.offset) {
      _scroll.jumpTo(top);
    } else if (bottom > _scroll.offset + viewport) {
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
                      style: TextStyle(fontSize: 14, color: MaColors.text),
                      decoration: InputDecoration(
                        hintText: 'run a command',
                        hintStyle: TextStyle(
                          fontSize: 14,
                          color: MaColors.textMuted,
                        ),
                        prefixIcon: Icon(
                          Icons.keyboard_command_key,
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
    if (_results.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Text(
          'no matching commands',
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
          final c = _results[i];
          return InkWell(
            key: Key('command-row-${c.id}'),
            onTap: () => _choose(i),
            child: Container(
              color: i == _selected ? MaColors.selection : null,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      c.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, color: MaColors.text),
                    ),
                  ),
                  Text(
                    c.shortcut,
                    style: TextStyle(fontSize: 11, color: MaColors.textMuted),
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
