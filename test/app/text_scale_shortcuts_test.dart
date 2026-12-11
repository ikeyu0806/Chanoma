import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ma/app/app.dart';
import 'package:ma/app/state/app_state_store.dart';
import 'package:ma/shared/theme/theme_controller.dart';

void main() {
  late Directory tmp;

  setUp(() => tmp = Directory.systemTemp.createTempSync('chanoma_scale'));
  tearDown(() => tmp.deleteSync(recursive: true));

  Future<void> press(
    WidgetTester tester,
    LogicalKeyboardKey key, {
    bool shift = false,
  }) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(key);
    if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    await tester.pump();
  }

  testWidgets('Cmd +/-/0 change the reading text size', (tester) async {
    await tester.pumpWidget(
      MaApp(
        themeController: ThemeController(
          autoTick: false,
          mode: MaThemeMode.day,
        ),
        stateStore: AppStateStore(baseDir: tmp),
      ),
    );
    await tester.pump();
    expect(find.text('100%'), findsOneWidget);

    await press(tester, LogicalKeyboardKey.equal);
    expect(find.text('110%'), findsOneWidget);

    // On a JIS keyboard the "+" key reports as semicolon (with shift).
    await press(tester, LogicalKeyboardKey.semicolon, shift: true);
    expect(find.text('120%'), findsOneWidget);

    await press(tester, LogicalKeyboardKey.minus);
    expect(find.text('110%'), findsOneWidget);

    await press(tester, LogicalKeyboardKey.digit0);
    expect(find.text('100%'), findsOneWidget);
  });
}
