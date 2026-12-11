import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ma/features/focus/focus_timer.dart';
import 'package:ma/app/state/text_scale_controller.dart';
import 'package:ma/features/stats/daily_stats.dart';
import 'package:ma/app/widgets/focus_status_bar.dart';

void main() {
  testWidgets('shows timer and toggles on tap', (tester) async {
    final timer = FocusTimer(autoTick: false);
    addTearDown(timer.dispose);
    final stats = StatsController(
      store: StatsStore(baseDir: Directory.systemTemp.createTempSync('ma_sb_')),
    );
    addTearDown(stats.dispose);
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: FocusStatusBar(timer: timer, stats: stats, textScale: TextScaleController()))),
    );
    expect(find.text('focus 25:00'), findsOneWidget);
    await tester.tap(find.text('focus 25:00'));
    await tester.pump();
    expect(timer.isRunning, isTrue);
  });

  testWidgets('text size controls change and reset the scale', (tester) async {
    final timer = FocusTimer(autoTick: false);
    addTearDown(timer.dispose);
    final stats = StatsController(
      store: StatsStore(baseDir: Directory.systemTemp.createTempSync('ma_sb_')),
    );
    addTearDown(stats.dispose);
    final scale = TextScaleController();
    addTearDown(scale.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FocusStatusBar(timer: timer, stats: stats, textScale: scale),
        ),
      ),
    );
    expect(find.text('100%'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.text_increase));
    await tester.pump();
    expect(find.text('110%'), findsOneWidget);
    await tester.tap(find.text('110%'));
    await tester.pump();
    expect(find.text('100%'), findsOneWidget);
    expect(scale.scale, 1.0);
  });
}
