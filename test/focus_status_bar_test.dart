import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ma/focus/focus_timer.dart';
import 'package:ma/widgets/focus_status_bar.dart';

void main() {
  testWidgets('shows timer and toggles on tap', (tester) async {
    final timer = FocusTimer(autoTick: false);
    addTearDown(timer.dispose);
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: FocusStatusBar(timer: timer))),
    );
    expect(find.text('集中 25:00'), findsOneWidget);
    await tester.tap(find.text('集中 25:00'));
    await tester.pump();
    expect(timer.isRunning, isTrue);
  });
}
