import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ma/features/stats/daily_stats.dart';

void main() {
  late Directory dir;
  late DateTime now;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('ma_stats_');
    now = DateTime(2026, 3, 5, 10);
  });
  tearDown(() => dir.deleteSync(recursive: true));

  StatsController make() => StatsController(
    store: StatsStore(baseDir: dir),
    now: () => now,
  );

  test('dayKey', () {
    expect(dayKey(DateTime(2026, 1, 2, 23, 59)), '2026-01-02');
  });

  test('records and today', () {
    final c = make();
    addTearDown(c.dispose);
    c.recordFocus(const Duration(minutes: 25));
    c.recordFocus(const Duration(seconds: 90));
    c.recordReviewed(3);
    c.recordReviewed(0);
    c.recordCommentsSent(2);
    c.recordCommentsSent(-1);
    expect(c.today.focusSessions, 2);
    expect(c.today.focusMinutes, 27);
    expect(c.today.filesReviewed, 3);
    expect(c.today.commentsSent, 2);
  });

  test('lastDays zero-fills in order across a day boundary', () {
    final c = make();
    addTearDown(c.dispose);
    now = DateTime(2026, 3, 1, 23, 59);
    c.recordFocus(const Duration(minutes: 25));
    now = DateTime(2026, 3, 2, 0, 1);
    c.recordFocus(const Duration(minutes: 10));
    final days = c.lastDays(3);
    expect(days.map((d) => dayKey(d.$1)), [
      '2026-02-28',
      '2026-03-01',
      '2026-03-02',
    ]);
    expect(days.map((d) => d.$2.focusMinutes), [0, 25, 10]);
    expect(c.today.focusSessions, 1);
  });

  test('persistence round trip', () async {
    final c = make();
    c.recordFocus(const Duration(minutes: 25));
    c.recordReviewed(2);
    await c.flush();
    c.dispose();
    final c2 = make();
    addTearDown(c2.dispose);
    await c2.load();
    expect(c2.today.focusSessions, 1);
    expect(c2.today.focusMinutes, 25);
    expect(c2.today.filesReviewed, 2);
  });

  test('prunes to 120 days', () async {
    final store = StatsStore(baseDir: dir);
    final all = {
      for (var i = 0; i < 130; i++)
        dayKey(DateTime(2026, 1, 1 + i)): const DayStats(focusSessions: 1),
    };
    await store.save(all);
    final loaded = await store.load();
    expect(loaded, hasLength(120));
    expect(loaded.containsKey(dayKey(DateTime(2026, 1, 1))), isFalse);
    expect(loaded.containsKey(dayKey(DateTime(2026, 1, 130))), isTrue);
  });

  test('corrupt file yields empty', () async {
    File('${dir.path}/stats.json').writeAsStringSync('{not json');
    expect(await StatsStore(baseDir: dir).load(), isEmpty);
  });
}
