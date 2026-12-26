import 'package:material_ui/material_ui.dart';

import '../../features/editor/layout.dart';
import '../../features/editor/widgets/editor_tab_bar.dart';
import '../../shared/find/find_bar.dart';
import '../../shared/find/find_controller.dart';
import '../../shared/theme/ma_colors.dart';
import '../../shared/widgets/empty_state.dart';
import '../../shared/widgets/zen/ink_wash.dart';
import 'editor_views.dart';

/// One editor group on screen: its tab bar, a find bar and the active
/// editor. Find, scrolling and go-to-line are per group.
class EditorGroupView extends StatefulWidget {
  const EditorGroupView({
    super.key,
    required this.group,
    required this.layout,
    required this.env,
    required this.focused,
    required this.showTabBar,
    required this.showFocus,
    required this.onActivated,
    this.padding = EdgeInsets.zero,
  });

  final EditorGroup group;
  final EditorLayout layout;
  final EditorEnv env;
  final bool focused;
  final bool showTabBar;

  /// Mark the focused group (only useful with several groups).
  final bool showFocus;
  final VoidCallback onActivated;
  final EdgeInsets padding;

  @override
  State<EditorGroupView> createState() => EditorGroupViewState();
}

class EditorGroupViewState extends State<EditorGroupView> {
  final FindController find = FindController();
  final GlobalKey _contentKey = GlobalKey();
  final ValueNotifier<int?> _jump = ValueNotifier(null);
  final Map<String, GlobalKey<EditorContentState>> _contentKeys = {};
  String? _lastActiveId;

  EditorContentState? get _activeContent {
    final id = widget.group.active?.id;
    return id == null ? null : _contentKeys[id]?.currentState;
  }

  /// Vim insert keys (`i` `a` `o` ...) in a file editor.
  bool startInsert(String key) => _activeContent?.startInsert(key) ?? false;

  /// `:` in a file editor.
  bool openCommandLine() => _activeContent?.openCommandLine() ?? false;

  /// ⌘S in a file editor.
  bool save() => _activeContent?.save() ?? false;

  @override
  void dispose() {
    find.dispose();
    _jump.dispose();
    super.dispose();
  }

  void openFind() {
    if (widget.group.active == null) return;
    find.open();
  }

  bool findNext() {
    if (widget.group.active == null) return false;
    if (!find.visible && find.query.isEmpty) {
      find.open();
    } else {
      find.next();
    }
    return true;
  }

  bool findPrevious() {
    if (widget.group.active == null) return false;
    if (!find.visible && find.query.isEmpty) {
      find.open();
    } else {
      find.previous();
    }
    return true;
  }

  /// Scrolls the active code editor to [line] (1-based). False for diffs.
  bool goToLine(int line) {
    final tab = widget.group.active;
    if (tab == null || tab.kind != EditorKind.file) return false;
    _jump.value = null;
    _jump.value = line;
    return true;
  }

  bool get canGoToLine => widget.group.active?.kind == EditorKind.file;

  /// The tallest vertical scrollable inside the content (the diff, file or
  /// rendered markdown).
  ScrollPosition? _contentScroll() {
    final root = _contentKey.currentContext;
    if (root == null) return null;
    ScrollPosition? best;
    void visit(Element e) {
      if (e is StatefulElement && e.state is ScrollableState) {
        final pos = (e.state as ScrollableState).position;
        if (pos.axis == Axis.vertical &&
            pos.hasViewportDimension &&
            (best == null || pos.viewportDimension > best!.viewportDimension)) {
          best = pos;
        }
      }
      e.visitChildren(visit);
    }

    (root as Element).visitChildren(visit);
    return best;
  }

  bool scrollToTop() {
    final pos = _contentScroll();
    if (pos == null) return false;
    pos.jumpTo(pos.minScrollExtent);
    return true;
  }

  bool scrollToBottom() {
    final pos = _contentScroll();
    if (pos == null) return false;
    pos.jumpTo(pos.maxScrollExtent);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final again = _contentScroll();
      if (again != null && again.pixels < again.maxScrollExtent) {
        again.jumpTo(again.maxScrollExtent);
      }
    });
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.group;
    final env = widget.env;
    final active = g.active;
    if (active?.id != _lastActiveId) {
      _lastActiveId = active?.id;
      if (find.visible || find.query.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) => find.close());
      }
    }
    final focusedLook = widget.showFocus && widget.focused;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => widget.onActivated(),
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(
            color: focusedLook
                ? MaColors.accent.withValues(alpha: 0.5)
                : Colors.transparent,
          ),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            InkWash(seedKey: active?.path ?? ''),
            Column(
              children: [
                if (widget.showTabBar && g.editors.isNotEmpty)
                  ListenableBuilder(
                    listenable: env.buffers,
                    builder: (context, _) => EditorTabBar(
                      group: g,
                      focused: widget.focused,
                      isReviewed: env.review.isReviewed,
                      isDirty: env.buffers.isDirty,
                      onSelect: (id) => widget.layout.activate(g.id, id),
                      onClose: (id) => widget.layout.close(g.id, id),
                      onPin: (id) => widget.layout.pin(g.id, id),
                    ),
                  ),
                Expanded(
                  child: ListenableBuilder(
                    listenable: env.services.textScale,
                    builder: (context, child) => MediaQuery(
                      data: MediaQuery.of(context).copyWith(
                        textScaler: TextScaler.linear(
                          env.services.textScale.scale,
                        ),
                      ),
                      child: child!,
                    ),
                    child: Padding(
                      padding: widget.padding,
                      child: Column(
                        key: _contentKey,
                        children: [
                          ListenableBuilder(
                            listenable: find,
                            builder: (context, _) => find.visible
                                ? FindBar(find)
                                : const SizedBox.shrink(),
                          ),
                          Expanded(child: _content(active)),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _content(EditorTab? active) {
    final env = widget.env;
    if (active == null) {
      if (env.workspace.rootPath == null) {
        return EmptyState(
          title: 'open a folder to begin',
          message:
              '⌘O also opens a folder, ⌘⇧O a file. ⌘N writes a memo.',
          actionLabel: 'open folder',
          onAction: env.openFolder,
        );
      }
      return const EmptyState(
        title: 'no editor open',
        message: 'Pick a file on the left, or ⌘P to quick open. ⌘N writes a memo.',
      );
    }
    final live = {for (final e in widget.group.editors) e.id};
    _contentKeys.removeWhere((id, _) => !live.contains(id));
    return EditorContent(
      key: _contentKeys.putIfAbsent(
        active.id,
        () => GlobalKey<EditorContentState>(),
      ),
      env: env,
      tab: active,
      find: find,
      jumpToLine: _jump,
      focused: widget.focused,
      onAct: () => widget.layout.pin(widget.group.id, active.id),
      onClose: () => widget.layout.close(widget.group.id, active.id),
    );
  }
}
