import 'dart:io';

import 'package:path/path.dart' as p;

import '../workspace/file_tree_loader.dart';

/// Repo-relative, '/'-separated paths of every file under [root], sorted.
Future<List<String>> listAllFiles(String root, {int limit = 20000}) async {
  final result = <String>[];
  Future<void> walk(Directory dir) async {
    if (result.length >= limit) return;
    try {
      await for (final entity in dir.list(followLinks: false)) {
        if (result.length >= limit) return;
        if (kIgnoredNames.contains(p.basename(entity.path))) continue;
        if (entity is Directory) {
          await walk(entity);
        } else if (entity is File) {
          result.add(p.posix.joinAll(p.split(p.relative(entity.path, from: root))));
        }
      }
    } on FileSystemException {
      // Unreadable directory: skip.
    }
  }

  await walk(Directory(root));
  result.sort();
  return result;
}
