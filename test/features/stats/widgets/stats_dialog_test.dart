import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ma/features/stats/daily_stats.dart';
import 'package:ma/features/stats/widgets/stats_dialog.dart';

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
    expect(find.text('today'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    expect(find.text('25 min'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('Good rhythm. Remember to take breaks.'), findsOneWidget);
    var labels = 0;
    for (final ch in ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat']) {
      labels += tester.widgetList(find.text(ch)).length;
    }
    expect(labels, 7);
  });
}
