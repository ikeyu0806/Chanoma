import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ma/stats/daily_stats.dart';
import 'package:ma/widgets/stats_dialog.dart';

void main() {
  testWidgets('shows metrics and 7 weekday labels', (tester) async {
    final dir = Directory.systemTemp.createTempSync('ma_sd_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final stats = StatsController(
      store: StatsStore(baseDir: dir),
      now: () => DateTime(2026, 3, 5),
    );
    addTearDown(stats.dispose);
    stats.recordFocus(const Duration(minutes: 25));
    stats.recordReviewed(3);
    stats.recordCommentsSent(2);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showStatsDialog(context, stats),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('今日の整い'), findsOneWidget);
    expect(find.text('1回'), findsOneWidget);
    expect(find.text('25分'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('いいリズムです。休憩も忘れずに。'), findsOneWidget);
    var labels = 0;
    for (final ch in '日月火水木金土'.split('')) {
      labels += tester.widgetList(find.text(ch)).length;
    }
    expect(labels, 7);
  });
}
