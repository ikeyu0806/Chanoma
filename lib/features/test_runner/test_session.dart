import 'package:flutter/foundation.dart';

import 'test_command.dart';
import 'test_runner.dart';

/// Running the tests of the open folder: which command, and whether the
/// panel is open.
class TestSession extends ChangeNotifier {
  final TestRunner runner = TestRunner();

  String? _override;
  String? _detected;
  bool _panelOpen = false;
  int _folderId = 0;
  bool _disposed = false;

  bool get panelOpen => _panelOpen;

  /// The command the user chose, else the detected one.
  String? get command => _override ?? _detected;

  /// Forgets the previous folder.
  void reset() {
    _folderId++;
    runner.stop();
    _override = null;
    _detected = null;
    notifyListeners();
  }

  void setOverride(String? command) {
    _override = command;
    notifyListeners();
  }

  void togglePanel() {
    _panelOpen = !_panelOpen;
    notifyListeners();
  }

  void closePanel() {
    _panelOpen = false;
    notifyListeners();
  }

  Future<void> detect(String root) async {
    final id = _folderId;
    final found = await detectTestCommand(root);
    if (_disposed || id != _folderId) return;
    _detected = found;
    notifyListeners();
  }

  Future<void> run(String root) async {
    final id = _folderId;
    _panelOpen = true;
    notifyListeners();
    final found = _override ?? await detectTestCommand(root);
    if (_disposed || id != _folderId) return;
    _detected = found;
    notifyListeners();
    if (found != null) await runner.run(root, found);
  }

  @override
  void dispose() {
    _disposed = true;
    runner.dispose();
    super.dispose();
  }
}
