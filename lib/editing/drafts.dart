import 'dart:io';

import 'package:path/path.dart' as p;

/// Untitled files: text typed before it has a name. Each one is a real file
/// in [dir], outside any folder, so it survives closing the app.
class Drafts {
  Drafts(this.dir);

  final Directory dir;

  bool isDraft(String path) => p.isWithin(dir.path, path);

  /// Makes an empty `untitled-N`. Throws [FileSystemException].
  String create() {
    dir.createSync(recursive: true);
    for (var n = 1; ; n++) {
      final file = File(p.join(dir.path, 'untitled-$n'));
      if (file.existsSync()) continue;
      try {
        file.createSync(exclusive: true);
        return file.path;
      } on FileSystemException {
        // Another window may have just taken the name.
        if (!file.existsSync()) rethrow;
      }
    }
  }

  /// The names of the drafts with something in them.
  List<String> names() {
    if (!dir.existsSync()) return [];
    return [
      for (final f in dir.listSync().whereType<File>())
        if (!isBlank(f.path)) p.basename(f.path),
    ]..sort();
  }

  bool isBlank(String path) {
    try {
      return File(path).readAsStringSync().trim().isEmpty;
    } on FileSystemException {
      return !File(path).existsSync();
    }
  }

  void delete(String path) {
    if (!isDraft(path)) return;
    try {
      File(path).deleteSync();
    } on FileSystemException {
      // Already gone.
    }
  }
}
