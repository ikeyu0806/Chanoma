import 'package:flutter_test/flutter_test.dart';
import 'package:ma/app/app.dart';
import 'package:ma/shared/theme/theme_controller.dart';
import 'package:ma/shared/widgets/empty_state.dart';

void main() {
  testWidgets('shows initial workspace screen', (tester) async {
    await tester.pumpWidget(MaApp(
      themeController: ThemeController(autoTick: false, mode: MaThemeMode.day),
    ));
    expect(find.text('open folder'), findsWidgets);
    expect(find.text('chanoma'), findsOneWidget);
    // The content card must take real space (regression: a Stack with only
    // positioned children collapsed it to zero size).
    final size = tester.getSize(find.byType(EmptyState));
    expect(size.width, greaterThan(100));
    expect(size.height, greaterThan(100));
  });
}
