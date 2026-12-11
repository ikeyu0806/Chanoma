import 'package:material_ui/material_ui.dart';

import '../shared/theme/ma_theme.dart';
import '../shared/theme/ma_theme_scope.dart';
import '../shared/theme/theme_controller.dart';
import 'app_shell.dart';
import 'state/app_state_store.dart';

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
          home: AppShell(
            initialFolder: initialFolder,
            stateStore: stateStore,
          ),
        ),
      ),
    );
  }
}
