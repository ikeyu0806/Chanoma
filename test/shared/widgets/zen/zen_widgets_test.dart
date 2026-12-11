import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ma/shared/widgets/zen/enso.dart';
import 'package:ma/shared/widgets/zen/incense_stick.dart';
import 'package:ma/shared/widgets/zen/ink_wash.dart';

void main() {
  testWidgets('EnsoProgress shows partial progress', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: EnsoProgress(reviewed: 2, total: 6)),
      ),
    );
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('2 / 6'), findsOneWidget);
    expect(find.text('reviewed'), findsOneWidget);
    expect(find.text('all clear'), findsNothing);
  });

  testWidgets('EnsoProgress shows all clear when complete and animates', (
    tester,
  ) async {
    Widget build(int r) => MaterialApp(
      home: Scaffold(body: EnsoProgress(reviewed: r, total: 6)),
    );
    await tester.pumpWidget(build(5));
    await tester.pumpWidget(build(6));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('6 / 6'), findsOneWidget);
    expect(find.text('all clear'), findsOneWidget);
    expect(find.text('reviewed'), findsNothing);
  });

  testWidgets('IncenseStick renders running and paused', (tester) async {
    Widget build(bool running, double remaining) => MaterialApp(
      home: Scaffold(
        body: Center(
          child: IncenseStick(remaining: remaining, running: running),
        ),
      ),
    );
    await tester.pumpWidget(build(true, 0.7));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 2));
    expect(tester.getSize(find.byType(IncenseStick)), const Size(110, 22));
    await tester.pumpWidget(build(false, 0.3));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpWidget(build(false, 0));
    expect(tester.takeException(), isNull);
    // Paused: no animation left running.
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('InkWash renders, ignores pointer and does not take clicks', (
    tester,
  ) async {
    var taps = 0;
    Widget build(String key) => MaterialApp(
      home: Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            Align(
              alignment: Alignment.topRight,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => taps++,
                child: const SizedBox(width: 50, height: 50),
              ),
            ),
            // On top, so a missing IgnorePointer would swallow the tap.
            InkWash(seedKey: key),
          ],
        ),
      ),
    );
    await tester.pumpWidget(build('lib/a.dart'));
    await tester.pump(const Duration(milliseconds: 800));
    expect(
      find.descendant(
        of: find.byType(InkWash),
        matching: find.byType(IgnorePointer),
      ),
      findsWidgets,
    );
    await tester.tapAt(const Offset(780, 20));
    expect(taps, 1);
    await tester.pumpWidget(build('lib/b.dart'));
    await tester.pump(const Duration(milliseconds: 800));
    expect(tester.takeException(), isNull);
  });
}
