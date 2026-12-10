import 'dart:io';

import 'package:path/path.dart' as p;

/// What [createEntry] made.
class NewEntry {
  const NewEntry(this.path, {required this.isDirectory});

  /// Absolute path.
  final String path;
  final bool isDirectory;
}

/// Checks a path typed into the new-file box. Returns the absolute path, or
/// an error message. A trailing `/` asks for a folder.
(String?, String?) resolveNewPath(String root, String input) {
  final typed = input.trim();
  if (typed.isEmpty) return (null, 'type a file name');
  final clean = typed.endsWith('/')
      ? typed.substring(0, typed.length - 1)
      : typed;
  if (clean.isEmpty) return (null, 'type a file name');
  final abs = p.normalize(p.isAbsolute(clean) ? clean : p.join(root, clean));
  if (!p.isWithin(root, abs)) return (null, 'must be inside the folder');
  if (FileSystemEntity.typeSync(abs, followLinks: false) !=
      FileSystemEntityType.notFound) {
    return (null, '${p.relative(abs, from: root)} already exists');
  }
  return (abs, null);
}

/// Creates the file (or folder, with a trailing `/`) typed as [input] under
/// [root], with any missing parent folders. Throws [FileSystemException] or
/// returns an error message. With [content] it makes a file holding that
/// text, never a folder.
Future<(NewEntry?, String?)> createEntry(
  String root,
  String input, {
  String? content,
}) async {
  final (abs, error) = resolveNewPath(root, input);
  if (abs == null) return (null, error);
  final isDir = input.trim().endsWith('/');
  if (isDir && content != null) return (null, 'type a file name');
  try {
    if (isDir) {
      await Directory(abs).create(recursive: true);
    } else {
      await Directory(p.dirname(abs)).create(recursive: true);
      await File(abs).create(exclusive: true);
      if (content != null) {
        await File(abs).writeAsString(content, flush: true);
      }
    }
  } on FileSystemException catch (e) {
    return (null, 'couldn\'t create: ${e.osError?.message ?? e.message}');
  }
  return (NewEntry(abs, isDirectory: isDir), null);
}

/// The folder a new file starts in: the active file's folder, relative to
/// [root], with a trailing `/` (empty at the root).
String newFileStartFolder(String root, String? activeFile) {
  if (activeFile == null || !p.isWithin(root, activeFile)) return '';
  final dir = p.relative(p.dirname(activeFile), from: root);
  if (dir == '.') return '';
  return '${p.posix.joinAll(p.split(dir))}/';
}
