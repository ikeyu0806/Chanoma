import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../workspace/file_tree_loader.dart';

class WorkspaceWatcher {
  StreamSubscription<FileSystemEvent>? _sub;
  Timer? _timer;

  void start(String root, VoidCallback onChange) {
    stop();
    try {
      _sub = Directory(root).watch(recursive: true).listen(
        (event) {
          if (_ignored(root, event.path)) return;
          _timer?.cancel();
          _timer = Timer(const Duration(milliseconds: 400), onChange);
        },
        onError: (Object _) {},
      );
    } on FileSystemException {
      // Watching is best effort.
    }
  }

  void stop() {
    _sub?.cancel();
    _sub = null;
    _timer?.cancel();
    _timer = null;
  }

  bool _ignored(String root, String path) {
    final parts = p.split(p.relative(path, from: root));
    for (final part in parts) {
      if (part != '.git' && kIgnoredNames.contains(part)) return true;
    }
    final gitIndex = parts.indexOf('.git');
    if (gitIndex >= 0 && gitIndex + 1 < parts.length) {
      final next = parts[gitIndex + 1];
      if (next == 'objects' || next == 'logs') return true;
    }
    if (parts.isNotEmpty && parts.last.endsWith('.lock')) return true;
    return false;
  }
}
