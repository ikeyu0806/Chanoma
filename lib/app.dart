import 'package:material_ui/material_ui.dart';

import 'theme/ma_theme.dart';
import 'workspace/workspace_screen.dart';

class MaApp extends StatelessWidget {
  const MaApp({super.key, this.initialFolder});

  final String? initialFolder;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Ma',
      debugShowCheckedModeBanner: false,
      theme: buildMaTheme(),
      home: WorkspaceScreen(initialFolder: initialFolder),
    );
  }
}
