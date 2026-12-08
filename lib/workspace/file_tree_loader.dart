import 'dart:io';

import 'package:path/path.dart' as p;

import 'file_node.dart';

const Set<String> kIgnoredNames = {
  '.git',
  '.dart_tool',
  'node_modules',
  'build',
  '.idea',
  '.DS_Store',
  '__pycache__',
  '.venv',
  'venv',
  'dist',
  '.next',
  'Pods',
  '.gradle',
};

Future<List<FileNode>> listDirectory(String dirPath) async {
  try {
    final dirs = <FileNode>[];
    final files = <FileNode>[];
    await for (final entity in Directory(dirPath).list(followLinks: false)) {
      final name = p.basename(entity.path);
      if (kIgnoredNames.contains(name)) continue;
      final isDir = entity is Directory;
      final node = FileNode(path: entity.path, name: name, isDirectory: isDir);
      (isDir ? dirs : files).add(node);
    }
    int cmp(FileNode a, FileNode b) =>
        a.name.toLowerCase().compareTo(b.name.toLowerCase());
    dirs.sort(cmp);
    files.sort(cmp);
    return [...dirs, ...files];
  } on FileSystemException {
    return [];
  }
}
