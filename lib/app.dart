import 'package:material_ui/material_ui.dart';

import 'persistence/app_state_store.dart';
import 'theme/ma_theme.dart';
import 'theme/ma_theme_scope.dart';
import 'theme/theme_controller.dart';
import 'workspace/workspace_screen.dart';

class MaApp extends StatelessWidget {
  const MaApp({
    super.key,
    this.initialFolder,
    required this.themeController,
    this.stateStore,
  });

  final String? initialFolder;
  final AppStateStore? stateStore;
  final ThemeController themeController;

  @override
  Widget build(BuildContext context) {
    return MaThemeScope(
      notifier: themeController,
      child: ListenableBuilder(
        listenable: themeController,
        builder: (_, _) => MaterialApp(
          title: 'Chanoma',
          debugShowCheckedModeBanner: false,
          theme: buildMaTheme(),
          home: WorkspaceScreen(
            initialFolder: initialFolder,
            stateStore: stateStore,
          ),
        ),
      ),
    );
  }
}
