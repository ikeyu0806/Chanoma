import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../features/editor/layout.dart';
import 'app_state_store.dart';

/// Saves the open editors of a folder and brings them back when the folder
/// is opened again.
class EditorPersistence {
  EditorPersistence(this._layout, this._store);

  final EditorLayout _layout;
  final AppStateStore _store;

  String? _folder;
  bool _ready = false;
  bool _restoring = false;
  Timer? _timer;

  /// The layout is being changed by this class rather than by the user.
  bool get restoring => _restoring;

  /// Switches to [folder] with no editors open. Nothing is saved until
  /// [restore] has finished.
  void begin(String folder) {
    _flush();
    _ready = false;
    _restoring = true;
    _layout.reset();
    _restoring = false;
    _folder = folder;
  }

  /// Leaves the folder after saving its editors, keeping open only those
  /// for which [keep] is true. Nothing is saved until the next [begin].
  void end({required bool Function(EditorKind kind, String path) keep}) {
    _flush();
    _ready = false;
    _folder = null;
    _restoring = true;
    _layout.prune((t) => keep(t.kind, t.path));
    _layout.forgetClosedWhere((c) => !keep(c.kind, c.path));
    _restoring = false;
  }

  /// Reopens the editors saved for the folder, dropping those for which
  /// [stillExists] is false. [onNothingSaved] runs when there were none.
  Future<void> restore({
    required bool Function() isCurrent,
    required bool Function(EditorTab tab) stillExists,
    required VoidCallback onNothingSaved,
  }) async {
    final folder = _folder;
    if (folder == null) return;
    final saved = await _store.loadEditors(folder);
    if (!isCurrent()) return;
    final restored = EditorLayout.fromJson(saved);
    if (restored != null) {
      restored.prune(stillExists);
      _restoring = true;
      _layout.replaceWith(restored);
      _restoring = false;
      _ready = true;
    } else {
      _ready = true;
      onNothingSaved();
    }
  }

  /// Saves shortly, once the layout stops changing.
  void scheduleSave() {
    if (!_ready || _restoring || _folder == null) return;
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 500), _save);
  }

  void dispose() => _flush();

  /// Writes a pending save now.
  void _flush() {
    if (_timer?.isActive ?? false) _save();
  }

  void _save() {
    _timer?.cancel();
    _timer = null;
    final folder = _folder;
    if (folder == null || !_ready) return;
    unawaited(_store.saveEditors(folder, _layout.toJson()));
  }
}
