import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ma/shared/theme/ma_colors.dart';
import 'package:ma/shared/theme/ma_palette.dart';
import 'package:ma/shared/theme/ma_theme_scope.dart';
import 'package:ma/shared/theme/theme_controller.dart';
import 'package:ma/features/editor/widgets/code_view.dart';

Color? _colorOf(WidgetTester tester, String word) {
  Color? found;
  for (final rt in tester.widgetList<RichText>(find.byType(RichText))) {
    rt.text.visitChildren((span) {
      if (span is TextSpan && span.text == word) found = span.style?.color;
      return true;
    });
  }
  return found;
}

void main() {
  tearDown(() => MaColors.activate(MaPalette.day));

  testWidgets('CodeView recolors when the palette switches', (tester) async {
    final c = ThemeController(mode: MaThemeMode.day, autoTick: false);
    MaColors.activate(c.palette);
    await tester.pumpWidget(
      MaThemeScope(
        notifier: c,
        child: ListenableBuilder(
          listenable: c,
          builder: (_, _) => MaterialApp(
            home: Scaffold(
              body: CodeView(code: 'class A {}\n', path: 'a.dart'),
            ),
          ),
        ),
      ),
    );
    expect(_colorOf(tester, 'class'), MaPalette.day.keyword);
    c.setMode(MaThemeMode.night);
    await tester.pump();
    expect(_colorOf(tester, 'class'), MaPalette.night.keyword);
  });
}
