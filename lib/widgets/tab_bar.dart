import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/ma_colors.dart';
import '../workspace/layout.dart';
import 'zen/brush_marks.dart';

const double kTabBarHeight = 34;

/// Terminal-style tab strip. Shown by the shell only when there is more than
/// one tab (or a rename is in progress).
class MaTabBar extends StatelessWidget {
  const MaTabBar({
    super.key,
    required this.layout,
    required this.onSelect,
    required this.onClose,
    required this.onNew,
    required this.onStartRename,
    required this.onRename,
    this.renamingTabId,
  });

  final LayoutModel layout;
  final ValueChanged<int> onSelect;
  final ValueChanged<int> onClose;
  final VoidCallback onNew;
  final ValueChanged<String> onStartRename;

  /// Called with the tab id and the new title (null clears it), or with a
  /// null id when the rename was cancelled.
  final void Function(String? tabId, String? title) onRename;
  final String? renamingTabId;

  @override
  Widget build(BuildContext context) {
    final tabs = layout.tabs;
    return Container(
      height: kTabBarHeight,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: MaColors.border, width: 0.5)),
      ),
      child: Row(
        children: [
          Expanded(
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: tabs.length,
              itemBuilder: (context, i) {
                final tab = tabs[i];
                return _TabItem(
                  key: ValueKey(tab.id),
                  title: tab.title,
                  index: i,
                  active: i == layout.activeIndex,
                  renaming: renamingTabId == tab.id,
                  initialRename: tab.customTitle ?? tab.title,
                  onTap: () => onSelect(i),
                  onClose: () => onClose(i),
                  onDoubleTap: () => onStartRename(tab.id),
                  onRenameDone: (text) => onRename(tab.id, text),
                  onRenameCancel: () => onRename(null, null),
                );
              },
            ),
          ),
          Tooltip(
            message: 'New tab (⌘T)',
            child: InkWell(
              key: const Key('tab-new'),
              onTap: onNew,
              child: SizedBox(
                width: 34,
                height: kTabBarHeight,
                child: Icon(Icons.add, size: 16, color: MaColors.textMuted),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TabItem extends StatefulWidget {
  const _TabItem({
    super.key,
    required this.title,
    required this.index,
    required this.active,
    required this.renaming,
    required this.initialRename,
    required this.onTap,
    required this.onClose,
    required this.onDoubleTap,
    required this.onRenameDone,
    required this.onRenameCancel,
  });

  final String title;
  final int index;
  final bool active;
  final bool renaming;
  final String initialRename;
  final VoidCallback onTap;
  final VoidCallback onClose;
  final VoidCallback onDoubleTap;
  final ValueChanged<String> onRenameDone;
  final VoidCallback onRenameCancel;

  @override
  State<_TabItem> createState() => _TabItemState();
}

class _TabItemState extends State<_TabItem> {
  bool _hover = false;
  TextEditingController? _controller;
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    if (widget.renaming) _startEditing();
  }

  @override
  void didUpdateWidget(_TabItem old) {
    super.didUpdateWidget(old);
    if (widget.renaming && !old.renaming) _startEditing();
    if (!widget.renaming && old.renaming) {
      _controller?.dispose();
      _controller = null;
    }
  }

  void _startEditing() {
    _controller = TextEditingController(text: widget.initialRename)
      ..selection = TextSelection(
        baseOffset: 0,
        extentOffset: widget.initialRename.length,
      );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _controller?.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.active;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onDoubleTap: widget.onDoubleTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 96, maxWidth: 220),
          child: Stack(
            alignment: Alignment.bottomCenter,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 6, 0),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: widget.renaming ? _field() : _label(active),
                    ),
                    const SizedBox(width: 6),
                    SizedBox(
                      width: 18,
                      child: (_hover || active) && !widget.renaming
                          ? InkWell(
                              key: Key('tab-close-${widget.index}'),
                              borderRadius: BorderRadius.circular(9),
                              onTap: widget.onClose,
                              child: Opacity(
                                opacity: _hover ? 1 : 0.0,
                                child: Icon(
                                  Icons.close,
                                  size: 13,
                                  color: MaColors.textSecondary,
                                ),
                              ),
                            )
                          : null,
                    ),
                  ],
                ),
              ),
              Positioned(
                left: 8,
                right: 8,
                bottom: 0,
                height: 6,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: active ? 1.0 : 0.0),
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeOutCubic,
                  builder: (context, v, _) => CustomPaint(
                    painter: BrushUnderlinePainter(
                      color: MaColors.accent,
                      progress: v,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _label(bool active) => Text(
    widget.title,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(
      fontSize: 12,
      color: active ? MaColors.text : MaColors.textMuted,
    ),
  );

  Widget _field() {
    return Focus(
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent &&
            event.logicalKey == LogicalKeyboardKey.escape) {
          widget.onRenameCancel();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: SizedBox(
        width: 140,
        child: TextField(
          key: const Key('tab-rename-field'),
          controller: _controller,
          focusNode: _focus,
          style: TextStyle(fontSize: 12, color: MaColors.text),
          cursorColor: MaColors.accent,
          decoration: const InputDecoration(
            isDense: true,
            border: InputBorder.none,
            contentPadding: EdgeInsets.symmetric(vertical: 8),
          ),
          onSubmitted: widget.onRenameDone,
          onTapOutside: (_) => widget.onRenameDone(_controller?.text ?? ''),
        ),
      ),
    );
  }
}
