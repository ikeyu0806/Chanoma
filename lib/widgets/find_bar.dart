import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../search/find_controller.dart';
import '../theme/ma_colors.dart';

class FindBar extends StatefulWidget {
  const FindBar(this.controller, {super.key});

  final FindController controller;

  @override
  State<FindBar> createState() => _FindBarState();
}

class _FindBarState extends State<FindBar> {
  final TextEditingController _text = TextEditingController();
  final FocusNode _focus = FocusNode();
  int _lastOpenCount = -1;

  @override
  void initState() {
    super.initState();
    _text.text = widget.controller.query;
    widget.controller.addListener(_sync);
    _sync();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_sync);
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _sync() {
    final c = widget.controller;
    if (_text.text != c.query) _text.text = c.query;
    if (c.openCount != _lastOpenCount) {
      _lastOpenCount = c.openCount;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _focus.requestFocus();
        _text.selection =
            TextSelection(baseOffset: 0, extentOffset: _text.text.length);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final status = c.matchCount == 0
            ? '0件'
            : '${c.currentIndex + 1} / ${c.matchCount}';
        return CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.enter): c.next,
            const SingleActivator(LogicalKeyboardKey.enter, shift: true):
                c.previous,
            const SingleActivator(LogicalKeyboardKey.escape): c.close,
          },
          child: Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: const BoxDecoration(
              border: Border(
                bottom: BorderSide(color: MaColors.border, width: 0.5),
              ),
            ),
            child: Row(
              children: [
                const Icon(Icons.search, size: 15, color: MaColors.textMuted),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _text,
                    focusNode: _focus,
                    autofocus: true,
                    onChanged: c.setQuery,
                    style: const TextStyle(fontSize: 13, color: MaColors.text),
                    decoration: const InputDecoration.collapsed(
                      hintText: '検索',
                      hintStyle: TextStyle(
                        fontSize: 13,
                        color: MaColors.textMuted,
                      ),
                    ),
                  ),
                ),
                Text(
                  status,
                  style: const TextStyle(
                    fontSize: 11,
                    color: MaColors.textMuted,
                  ),
                ),
                const SizedBox(width: 4),
                _button(Icons.keyboard_arrow_up, c.previous),
                _button(Icons.keyboard_arrow_down, c.next),
                _button(Icons.close, c.close),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _button(IconData icon, VoidCallback onPressed) => IconButton(
        iconSize: 15,
        visualDensity: VisualDensity.compact,
        color: MaColors.textSecondary,
        icon: Icon(icon),
        onPressed: onPressed,
      );
}
