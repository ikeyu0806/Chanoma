import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../features/focus/focus_timer.dart';
import '../features/focus/phase_notifier.dart';
import '../features/review/comment_templates.dart';
import '../features/stats/daily_stats.dart';
import 'platform/menu_bar.dart';
import 'state/app_state_store.dart';
import 'state/repo_session.dart';
import 'state/text_scale_controller.dart';

/// Everything that belongs to the whole window rather than to one pane:
/// the focus timer and its menu bar item, stats, text size, comment
/// templates, view preferences, and the shared per-repo sessions.
class AppServices {
  AppServices({AppStateStore? stateStore})
    : stateStore = stateStore ?? AppStateStore() {
    sessions = RepoSessions(this.stateStore);
    timer = FocusTimer(
      onPhaseEnd: (f, n) => unawaited(notifyPhaseEnd(f, n)),
      onPhaseComplete: (f, d) {
        if (f == FocusPhase.focus) stats.recordFocus(d);
      },
    );
    timer.addListener(updateMenuBar);
    menuBar.setToggleHandler(timer.toggle);
    updateMenuBar();
    textScale.addListener(_onTextScaleChange);
    unawaited(stats.load());
    unawaited(
      this.stateStore.loadSideBySide().then((v) => sideBySide.value = v),
    );
    unawaited(
      this.stateStore.loadShowAiNotes().then((v) => showAiNotes.value = v),
    );
    unawaited(
      this.stateStore.loadTextScale().then((v) {
        if (!_disposed) textScale.setScale(v);
      }),
    );
    unawaited(
      this.stateStore.loadCommentTemplates().then((v) {
        if (!_disposed) templates.replace(v);
      }),
    );
  }

  final AppStateStore stateStore;
  late final RepoSessions sessions;
  late final FocusTimer timer;
  final StatsController stats = StatsController();
  final MenuBarBridge menuBar = MenuBarBridge();
  final TextScaleController textScale = TextScaleController();
  final CommentTemplates templates = CommentTemplates();

  /// Unified (false) or side-by-side (true) diffs, for every pane.
  final ValueNotifier<bool> sideBySide = ValueNotifier(false);
  final ValueNotifier<bool> showAiNotes = ValueNotifier(true);

  bool _disposed = false;
  double _savedTextScale = 1.0;

  void toggleSideBySide() {
    sideBySide.value = !sideBySide.value;
    unawaited(stateStore.saveSideBySide(sideBySide.value));
  }

  void toggleAiNotes() {
    showAiNotes.value = !showAiNotes.value;
    unawaited(stateStore.saveShowAiNotes(showAiNotes.value));
  }

  void _onTextScaleChange() {
    if (textScale.scale == _savedTextScale) return;
    _savedTextScale = textScale.scale;
    unawaited(stateStore.saveTextScale(_savedTextScale));
  }

  void updateMenuBar() {
    unawaited(
      menuBar.setTitle(
        menuBarTitle(
          timer.phase,
          timer.isRunning,
          timer.remaining,
          timer.currentPhaseDuration,
        ),
      ),
    );
  }

  void dispose() {
    _disposed = true;
    timer.removeListener(updateMenuBar);
    timer.dispose();
    stats.dispose();
    textScale.dispose();
    templates.dispose();
    sideBySide.dispose();
    showAiNotes.dispose();
  }
}

class AppServicesScope extends InheritedWidget {
  const AppServicesScope({
    super.key,
    required this.services,
    required super.child,
  });

  final AppServices services;

  static AppServices of(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<AppServicesScope>();
    assert(scope != null, 'No AppServicesScope above this context');
    return scope!.services;
  }

  /// Like [of], for use in `initState` (does not subscribe).
  static AppServices read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppServicesScope>()!.services;

  @override
  bool updateShouldNotify(AppServicesScope old) => services != old.services;
}
