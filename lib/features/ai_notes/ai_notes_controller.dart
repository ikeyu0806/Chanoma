import 'dart:async';

import 'package:flutter/foundation.dart';

import 'claude_log_reader.dart';

typedef AiNotesLoader = Future<Map<String, List<AiEditNote>>> Function(
  String root,
);

class AiNotesController extends ChangeNotifier {
  AiNotesController({AiNotesLoader? loader, Duration? debounce})
    : _loader = loader ?? loadAiEditNotesInBackground,
      _debounce = debounce ?? const Duration(seconds: 3);

  final AiNotesLoader _loader;
  final Duration _debounce;

  Map<String, List<AiEditNote>> _notes = const {};
  String? _root;
  int _generation = 0;
  bool _loading = false;
  bool _rerun = false;
  bool _disposed = false;
  Timer? _timer;

  bool get isLoading => _loading;
  bool get hasAnyNotes => _notes.isNotEmpty;

  List<AiEditNote> notesFor(String repoRelativePath) =>
      _notes[repoRelativePath] ?? const [];

  Future<void> load(String root) async {
    _timer?.cancel();
    if (root != _root) {
      _root = root;
      _notes = const {};
      _rerun = false;
      notifyListeners();
    }
    final gen = ++_generation;
    _loading = true;
    notifyListeners();
    Map<String, List<AiEditNote>> result;
    try {
      result = await _loader(root);
    } catch (_) {
      result = const {};
    }
    if (_disposed || gen != _generation) return;
    _loading = false;
    _notes = result;
    notifyListeners();
    if (_rerun) {
      _rerun = false;
      unawaited(load(root));
    }
  }

  /// Forgets the folder and its notes.
  void clear() {
    _timer?.cancel();
    _generation++;
    _root = null;
    _notes = const {};
    _loading = false;
    _rerun = false;
    notifyListeners();
  }

  void scheduleReload() {
    final root = _root;
    if (root == null) return;
    _timer?.cancel();
    _timer = Timer(_debounce, () {
      if (_disposed) return;
      if (_loading) {
        _rerun = true;
      } else {
        unawaited(load(root));
      }
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}
