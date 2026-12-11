import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'app/state/app_state_store.dart';
import 'shared/theme/ma_colors.dart';
import 'shared/theme/theme_controller.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = AppStateStore();
  final controller = ThemeController(mode: await store.loadThemeMode());
  MaColors.activate(controller.palette);
  var savedMode = controller.mode;
  controller.addListener(() {
    if (controller.mode != savedMode) {
      savedMode = controller.mode;
      store.saveThemeMode(savedMode);
    }
  });
  runApp(MaApp(
    initialFolder: initialFolderFromArgs(args),
    themeController: controller,
  ));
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
