import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'app.dart';

void main(List<String> args) {
  runApp(MaApp(initialFolder: initialFolderFromArgs(args)));
}

/// Returns the first launch argument that names an existing directory.
///
/// macOS may add its own flags (such as `-NSDocumentRevisionsDebugMode YES`),
/// so anything that is not a directory is ignored.
String? initialFolderFromArgs(List<String> args) {
  for (final arg in args) {
    if (arg.startsWith('-')) continue;
    if (Directory(arg).existsSync()) return Directory(arg).absolute.path;
  }
  return null;
}
