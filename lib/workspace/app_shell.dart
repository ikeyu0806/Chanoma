import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../focus/focus_timer.dart';
import '../persistence/app_state_store.dart';
import '../platform/new_window.dart';
import '../theme/ma_colors.dart';
import '../theme/ma_theme_scope.dart';
import '../widgets/command_palette.dart';
import '../widgets/focus_status_bar.dart';
import '../widgets/rest_overlay.dart';
import '../widgets/stats_dialog.dart';
import '../widgets/tab_bar.dart';
import 'app_services.dart';
import 'commands.dart';
import 'focus_utils.dart';
import 'layout.dart';
import 'split_view.dart';
import 'workspace_pane.dart';

/// The window: tab bar, the active tab's panes, one status bar, the rest
/// overlay and every global shortcut.
class AppShell extends StatefulWidget {
  const AppShell({super.key, this.initialFolder, this.stateStore});

  /// A folder passed on launch: opens as the only tab.
  final String? initialFolder;

  /// Where settings are saved; tests pass one under a temp folder.
  final AppStateStore? stateStore;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> implements CommandHost {
  late final AppServices _services = AppServices(stateStore: widget.stateStore);
  late final LayoutModel _layout = LayoutModel.single(
    folder: widget.initialFolder,
  );
  final Map<String, GlobalKey<WorkspacePaneState>> _paneKeys = {};
  final List<AppCommand> _commands = buildCommands();
  late final Map<ShortcutActivator, VoidCallback> _bindings = commandBindings(
    _commands,
    this,
  );
  final List<Object> _closed = [];
  String? _renamingTabId;
  Timer? _layoutSaveTimer;
  bool _layoutTouched = false;
  bool _restoring = false;
  String? _lastFocusKey;
  bool _restOverlayDismissed = false;
  FocusPhase _lastPhase = FocusPhase.focus;
  String? _pendingKeyId;
  DateTime _pendingKeyAt = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  AppServices get services => _services;

  @override
  WorkspacePaneState? get pane =>
      _paneKeys[_layout.activeTab.focusedLeafId]?.currentState;

  @override
  void initState() {
    super.initState();
    _layout.addListener(_onLayoutChange);
    _services.timer.addListener(_onTimerChange);
    if (widget.initialFolder == null) unawaited(_restoreLayout());
  }

  @override
  void dispose() {
    _services.timer.removeListener(_onTimerChange);
    _layout.removeListener(_onLayoutChange);
    if (_layoutSaveTimer?.isActive ?? false) _saveLayout();
    _layoutSaveTimer?.cancel();
    _layout.dispose();
    _services.dispose();
    super.dispose();
  }

  // ---- Layout persistence ----

  Future<void> _restoreLayout() async {
    final store = _services.stateStore;
    final saved = await store.loadLayout();
    if (!mounted || _layoutTouched) return;
    final restored = LayoutModel.fromJson(saved);
    _restoring = true;
    if (restored != null) {
      _layout.replaceWith(restored);
    } else {
      final last = await store.loadLastFolder();
      if (last != null && await Directory(last).exists() && mounted) {
        if (!_layoutTouched) {
          _layout.setLeafFolder(_layout.activeTab.focusedLeafId, last);
        }
      }
    }
    _restoring = false;
  }

  void _onLayoutChange() {
    if (!_restoring) {
      _layoutTouched = true;
      _layoutSaveTimer?.cancel();
      _layoutSaveTimer = Timer(const Duration(milliseconds: 500), _saveLayout);
    }
    _syncPaneFocus();
  }

  void _saveLayout() {
    _layoutSaveTimer?.cancel();
    _layoutSaveTimer = null;
    unawaited(_services.stateStore.saveLayout(_layout.toJson()));
  }

  /// Moves keyboard focus into the focused pane when focus changed by
  /// command (not when the user is typing somewhere else).
  void _syncPaneFocus() {
    final tab = _layout.activeTab;
    final key = '${tab.id}/${tab.focusedLeafId}';
    if (key == _lastFocusKey) return;
    _lastFocusKey = key;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _renamingTabId != null) return;
      if (ModalRoute.of(context)?.isCurrent == false) return;
      pane?.focusPane();
    });
  }

  void _onTimerChange() {
    final t = _services.timer;
    if (t.phase != _lastPhase) {
      _lastPhase = t.phase;
      if (_restOverlayDismissed) setState(() => _restOverlayDismissed = false);
    }
  }

  // ---- CommandHost ----

  String? get _focusedFolder =>
      pane?.folder ?? _layout.activeTab.focusedLeaf.folder;

  void _remember(Object closed) {
    _closed.add(closed);
    if (_closed.length > 20) _closed.removeAt(0);
  }

  @override
  void newTab() => _layout.addTab(folder: _focusedFolder);

  @override
  void splitPane(SplitAxis axis) => _layout.splitFocused(axis);

  @override
  void closePane() => _remember(_layout.closeFocusedPane());

  @override
  void closeTab() => _remember(_layout.closeTab(_layout.activeIndex));

  @override
  void closeWindow() => unawaited(_services.menuBar.closeWindow());

  @override
  void reopenClosed() {
    if (_closed.isEmpty) return;
    _layout.reopen(_closed.removeLast());
  }

  @override
  void goToTab(int index) => _layout.selectTab(index);

  @override
  void goToLastTab() => _layout.selectLastTab();

  @override
  void nextTab() => _layout.nextTab();

  @override
  void previousTab() => _layout.previousTab();

  @override
  void focusNextPane() => _layout.mutateActive((t) => t.focusNext());

  @override
  void focusPreviousPane() => _layout.mutateActive((t) => t.focusPrevious());

  /// Where each leaf of the active tab sits on screen.
  Map<String, Rect> _leafRects() {
    final rects = <String, Rect>{};
    for (final leaf in _layout.activeTab.leaves) {
      final box = _paneKeys[leaf.id]?.currentContext?.findRenderObject();
      if (box is RenderBox && box.hasSize && box.attached) {
        rects[leaf.id] = box.localToGlobal(Offset.zero) & box.size;
      }
    }
    return rects;
  }

  @override
  void focusPaneInDirection(PaneDirection dir) {
    final rects = _leafRects();
    _layout.mutateActive((t) => t.focusDirection(dir, rects));
  }

  @override
  void resizePane(PaneDirection dir) =>
      _layout.mutateActive((t) => t.resize(dir));

  @override
  void equalizePanes() => _layout.mutateActive((t) => t.equalize());

  @override
  void toggleZoom() => _layout.mutateActive((t) => t.toggleZoom());

  @override
  void newWindow() => unawaited(openNewWindow(_focusedFolder));

  @override
  void renameTab() => setState(() => _renamingTabId = _layout.activeTab.id);

  @override
  void openPalette() {
    unawaited(
      showCommandPalette(context, _commands).then((command) {
        if (command != null && mounted) command.run(this);
      }),
    );
  }

  @override
  void cycleTheme() => MaThemeScope.of(context).cycleMode();

  @override
  void showStats() => showStatsDialog(context, _services.stats);

  void _finishRename(String? tabId, String? title) {
    final renaming = _renamingTabId;
    if (renaming == null) return;
    setState(() => _renamingTabId = null);
    if (tabId != null && tabId == renaming) _layout.renameTab(tabId, title);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) pane?.focusPane();
    });
  }

  // ---- Keys ----

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final previous = _pendingKeyId;
    _pendingKeyId = null;
    if (textFieldFocused()) return KeyEventResult.ignored;
    final keyboard = HardwareKeyboard.instance;
    for (final c in _commands) {
      for (final a in c.keyActivators) {
        if (!a.accepts(event, keyboard)) continue;
        if (c.doubleTap) {
          final now = DateTime.now();
          final again =
              previous == c.id &&
              now.difference(_pendingKeyAt) < const Duration(milliseconds: 500);
          if (!again) {
            _pendingKeyId = c.id;
            _pendingKeyAt = now;
            return KeyEventResult.handled;
          }
        }
        return c.run(this) ? KeyEventResult.handled : KeyEventResult.ignored;
      }
    }
    return KeyEventResult.ignored;
  }

  // ---- Build ----

  GlobalKey<WorkspacePaneState> _keyFor(String leafId) =>
      _paneKeys.putIfAbsent(leafId, () => GlobalKey<WorkspacePaneState>());

  Widget _hidden(Widget child, {required bool hidden}) => ExcludeFocus(
    excluding: hidden,
    child: Visibility(visible: !hidden, maintainState: true, child: child),
  );

  Widget _buildNode(TabModel tab, PaneNode node, {required bool active}) {
    if (node is PaneLeaf) {
      final focused = active && tab.focusedLeafId == node.id;
      return _hidden(
        WorkspacePane(
          key: _keyFor(node.id),
          leafId: node.id,
          initialFolder: node.folder,
          focused: focused,
          showFocus: tab.leaves.length > 1,
          onActivated: () => _layout.focusLeaf(node.id),
          onFolderChanged: (f) => _layout.setLeafFolder(node.id, f),
        ),
        hidden: tab.zoomed && tab.focusedLeafId != node.id,
      );
    }
    final split = node as PaneSplit;
    final first = _buildNode(tab, split.first, active: active);
    final second = _buildNode(tab, split.second, active: active);
    if (tab.zoomed) {
      final firstHasFocus = split.first.leaves.any(
        (l) => l.id == tab.focusedLeafId,
      );
      return Stack(
        fit: StackFit.expand,
        children: [
          _hidden(first, hidden: !firstHasFocus),
          _hidden(second, hidden: firstHasFocus),
        ],
      );
    }
    return SplitView(
      axis: split.axis,
      ratio: split.ratio,
      first: first,
      second: second,
      onRatioChanged: (r) => _layout.setRatio(split, r),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppServicesScope(
      services: _services,
      child: CallbackShortcuts(
        bindings: _bindings,
        child: Focus(
          autofocus: true,
          onKeyEvent: _onKey,
          child: Scaffold(
            backgroundColor: MaColors.background,
            body: ListenableBuilder(
              listenable: _layout,
              builder: (context, _) {
                final tabs = _layout.tabs;
                final live = {
                  for (final t in tabs)
                    for (final l in t.root.leaves) l.id,
                };
                _paneKeys.removeWhere((id, _) => !live.contains(id));
                return Column(
                  children: [
                    if (tabs.length > 1 || _renamingTabId != null)
                      MaTabBar(
                        layout: _layout,
                        renamingTabId: _renamingTabId,
                        onSelect: _layout.selectTab,
                        onClose: (i) => _remember(_layout.closeTab(i)),
                        onNew: newTab,
                        onStartRename: (id) =>
                            setState(() => _renamingTabId = id),
                        onRename: _finishRename,
                      ),
                    Expanded(
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          for (var i = 0; i < tabs.length; i++)
                            KeyedSubtree(
                              key: ValueKey(tabs[i].id),
                              child: _hidden(
                                _buildNode(
                                  tabs[i],
                                  tabs[i].root,
                                  active: i == _layout.activeIndex,
                                ),
                                hidden: i != _layout.activeIndex,
                              ),
                            ),
                          ListenableBuilder(
                            listenable: _services.timer,
                            builder: (context, _) {
                              final t = _services.timer;
                              final show =
                                  t.isRunning &&
                                  t.phase != FocusPhase.focus &&
                                  !_restOverlayDismissed;
                              if (!show) return const SizedBox.shrink();
                              return RestOverlay(
                                timer: t,
                                onDismiss: () => setState(
                                  () => _restOverlayDismissed = true,
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                    FocusStatusBar(
                      timer: _services.timer,
                      stats: _services.stats,
                      textScale: _services.textScale,
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
