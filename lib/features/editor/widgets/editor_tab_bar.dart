import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/theme/ma_colors.dart';
import '../../../shared/widgets/double_tap.dart';
import '../../../shared/widgets/zen/brush_marks.dart';
import '../layout.dart';

const double kEditorTabBarHeight = 34;

/// The tab strip of one editor group (VS Code style): preview tabs in italic,
/// brush underline under the active tab, × on hover and on the active tab,
/// middle click closes, scrolls sideways when crowded.
class EditorTabBar extends StatefulWidget {
  const EditorTabBar({
    super.key,
    required this.group,
    required this.focused,
    required this.onSelect,
    required this.onClose,
    required this.onPin,
    this.isReviewed,
    this.isDirty,
  });

  final EditorGroup group;

  /// Whether this is the focused group.
  final bool focused;
  final ValueChanged<String> onSelect;
  final ValueChanged<String> onClose;
  final ValueChanged<String> onPin;

  /// Review state of a diff editor's path (shown as a check next to ±).
  final bool Function(String path)? isReviewed;

  /// Whether a file editor's path has unsaved changes (● instead of ×).
  final bool Function(String path)? isDirty;

  @override
  State<EditorTabBar> createState() => _EditorTabBarState();
}

class _EditorTabBarState extends State<EditorTabBar> {
  final ScrollController _scroll = ScrollController();
  final Map<String, GlobalKey> _keys = {};
  final DoubleTapTracker _taps = DoubleTapTracker();
  String? _lastActive;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.group;
    final live = {for (final e in g.editors) e.id};
    _keys.removeWhere((id, _) => !live.contains(id));
    if (g.activeId != _lastActive) {
      _lastActive = g.activeId;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _keys[g.activeId]?.currentContext;
        if (ctx != null && ctx.mounted) {
          Scrollable.ensureVisible(
            ctx,
            duration: const Duration(milliseconds: 150),
          );
        }
      });
    }
    return Container(
      // Full width: inside a Column the strip would otherwise shrink-wrap
      // its tabs and sit centered.
      width: double.infinity,
      height: kEditorTabBarHeight,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: MaColors.border, width: 0.5)),
      ),
      child: SingleChildScrollView(
        controller: _scroll,
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (var i = 0; i < g.editors.length; i++)
              _EditorTabItem(
                key: _keys.putIfAbsent(g.editors[i].id, () => GlobalKey()),
                tab: g.editors[i],
                hint: editorHint(g.editors[i], g.editors),
                active: g.editors[i].id == g.activeId,
                focused: widget.focused,
                reviewed:
                    g.editors[i].kind == EditorKind.diff &&
                    (widget.isReviewed?.call(g.editors[i].path) ?? false),
                dirty:
                    g.editors[i].kind == EditorKind.file &&
                    (widget.isDirty?.call(g.editors[i].path) ?? false),
                onTap: () {
                  final id = g.editors[i].id;
                  widget.onSelect(id);
                  if (_taps.tap(id)) widget.onPin(id);
                },
                onClose: () => widget.onClose(g.editors[i].id),
              ),
          ],
        ),
      ),
    );
  }
}

class _EditorTabItem extends StatefulWidget {
  const _EditorTabItem({
    super.key,
    required this.tab,
    required this.hint,
    required this.active,
    required this.focused,
    required this.reviewed,
    this.dirty = false,
    required this.onTap,
    required this.onClose,
  });

  final EditorTab tab;
  final String? hint;
  final bool active;
  final bool focused;
  final bool reviewed;
  final bool dirty;
  final VoidCallback onTap;
  final VoidCallback onClose;

  @override
  State<_EditorTabItem> createState() => _EditorTabItemState();
}

class _EditorTabItemState extends State<_EditorTabItem> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final tab = widget.tab;
    final active = widget.active;
    final textColor = active ? MaColors.text : MaColors.textMuted;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Listener(
        onPointerDown: (e) {
          if (e.buttons == kMiddleMouseButton) widget.onClose();
        },
        child: GestureDetector(
          key: Key('editor-tab-${tab.id}'),
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Tooltip(
            message: tab.path,
            waitDuration: const Duration(milliseconds: 600),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 90, maxWidth: 240),
              child: IntrinsicWidth(
                child: Stack(
                  alignment: Alignment.bottomCenter,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 6, 0),
                      child: Row(
                        children: [
                          if (tab.kind == EditorKind.diff) ...[
                            Text(
                              widget.reviewed ? '✓' : '±',
                              style: TextStyle(
                                fontSize: 11,
                                color: widget.reviewed
                                    ? MaColors.accent
                                    : MaColors.textMuted,
                              ),
                            ),
                            const SizedBox(width: 5),
                          ],
                          Flexible(
                            child: Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(
                                    text: tab.basename,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: textColor,
                                      fontStyle: tab.isPreview
                                          ? FontStyle.italic
                                          : FontStyle.normal,
                                    ),
                                  ),
                                  if (widget.hint != null)
                                    TextSpan(
                                      text: '  ${widget.hint}',
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: MaColors.textMuted,
                                      ),
                                    ),
                                ],
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 6),
                          SizedBox(
                            width: 18,
                            child: _hover || (active && !widget.dirty)
                                ? InkWell(
                                    key: Key('editor-tab-close-${tab.id}'),
                                    borderRadius: BorderRadius.circular(9),
                                    onTap: widget.onClose,
                                    child: Icon(
                                      Icons.close,
                                      size: 13,
                                      color: _hover
                                          ? MaColors.textSecondary
                                          : MaColors.textMuted,
                                    ),
                                  )
                                : widget.dirty
                                ? Center(
                                    key: Key('unsaved-mark-${tab.id}'),
                                    child: Text(
                                      '●',
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: MaColors.warning,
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
                            color: widget.focused
                                ? MaColors.accent
                                : MaColors.textMuted,
                            progress: v,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
