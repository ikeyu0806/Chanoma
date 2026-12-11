import 'package:flutter_test/flutter_test.dart';
import 'package:ma/features/focus/focus_timer.dart';

void main() {
  late DateTime t;
  late List<(FocusPhase, FocusPhase)> ends;
  late List<(FocusPhase, Duration)> completes;
  late FocusTimer timer;

  setUp(() {
    t = DateTime(2026);
    ends = [];
    completes = [];
    timer = FocusTimer(
      now: () => t,
      autoTick: false,
      onPhaseEnd: (f, n) => ends.add((f, n)),
      onPhaseComplete: (f, d) => completes.add((f, d)),
    );
  });

  tearDown(() => timer.dispose());

  void advance(Duration d) {
    t = t.add(d);
    timer.tick();
  }

  test('initial state', () {
    expect(timer.phase, FocusPhase.focus);
    expect(timer.remainingLabel, '25:00');
    expect(timer.isRunning, isFalse);
  });

  test('start, advance, pause keeps remaining', () {
    timer.start();
    advance(const Duration(minutes: 10));
    expect(timer.remainingLabel, '15:00');
    expect(timer.progress, closeTo(0.4, 0.001));
    timer.pause();
    advance(const Duration(minutes: 5));
    expect(timer.remainingLabel, '15:00');
    expect(timer.isRunning, isFalse);
  });

  test('focus ends into rest, rest ends into focus', () {
    timer.start();
    advance(const Duration(minutes: 26));
    expect(timer.phase, FocusPhase.rest);
    expect(timer.isRunning, isTrue);
    expect(timer.completedFocusCount, 1);
    expect(ends, [(FocusPhase.focus, FocusPhase.rest)]);
    advance(const Duration(minutes: 5));
    expect(timer.phase, FocusPhase.focus);
    expect(timer.isRunning, isFalse);
    expect(ends.last, (FocusPhase.rest, FocusPhase.focus));
    expect(ends.length, 2);
  });

  test('every 4th rest is long', () {
    for (var i = 1; i <= 4; i++) {
      timer.start();
      advance(const Duration(minutes: 25));
      expect(
        timer.phase,
        i == 4 ? FocusPhase.longRest : FocusPhase.rest,
      );
      advance(timer.remaining);
    }
  });

  test('skip does not call onPhaseEnd but counts', () {
    timer.skip();
    expect(timer.phase, FocusPhase.rest);
    expect(timer.completedFocusCount, 1);
    expect(ends, isEmpty);
  });

  test('reset', () {
    timer.start();
    advance(const Duration(minutes: 3));
    timer.reset();
    expect(timer.phase, FocusPhase.focus);
    expect(timer.remainingLabel, '25:00');
    expect(timer.isRunning, isFalse);
  });

  test('remainingLabel format', () {
    final short = FocusTimer(
      now: () => t,
      autoTick: false,
      focusDuration: const Duration(minutes: 4, seconds: 5),
    );
    expect(short.remainingLabel, '04:05');
    short.dispose();
  });

  test('onPhaseComplete reports the full duration on natural end only', () {
    timer.start();
    advance(const Duration(minutes: 25));
    expect(completes, [(FocusPhase.focus, const Duration(minutes: 25))]);
    expect(timer.currentPhaseDuration, const Duration(minutes: 5));
    timer.skip();
    expect(completes, hasLength(1));
  });
}
