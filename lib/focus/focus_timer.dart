import 'dart:async';

import 'package:flutter/foundation.dart';

enum FocusPhase { focus, rest, longRest }

String focusPhaseLabel(FocusPhase p) => switch (p) {
      FocusPhase.focus => 'focus',
      FocusPhase.rest => 'break',
      FocusPhase.longRest => 'long break',
    };

typedef PhaseEndCallback = void Function(FocusPhase finished, FocusPhase next);

class FocusTimer extends ChangeNotifier {
  FocusTimer({
    DateTime Function()? now,
    this.focusDuration = const Duration(minutes: 25),
    this.restDuration = const Duration(minutes: 5),
    this.longRestDuration = const Duration(minutes: 15),
    this.longRestEvery = 4,
    this.onPhaseEnd,
    this.onPhaseComplete,
    this._autoTick = true,
  })  : _now = now ?? DateTime.now {
    _remaining = focusDuration;
  }

  final DateTime Function() _now;
  final bool _autoTick;
  final Duration focusDuration;
  final Duration restDuration;
  final Duration longRestDuration;
  final int longRestEvery;
  final PhaseEndCallback? onPhaseEnd;

  /// Called on natural phase end with the finished phase's full duration.
  final void Function(FocusPhase finished, Duration duration)? onPhaseComplete;

  FocusPhase _phase = FocusPhase.focus;
  bool _isRunning = false;
  late Duration _remaining;
  DateTime? _endsAt;
  int _completedFocusCount = 0;
  Timer? _ticker;

  FocusPhase get phase => _phase;
  bool get isRunning => _isRunning;
  int get completedFocusCount => _completedFocusCount;
  Duration get currentPhaseDuration => _durationOf(_phase);

  Duration _durationOf(FocusPhase p) => switch (p) {
        FocusPhase.focus => focusDuration,
        FocusPhase.rest => restDuration,
        FocusPhase.longRest => longRestDuration,
      };

  Duration get remaining {
    final raw = _isRunning ? _endsAt!.difference(_now()) : _remaining;
    if (raw <= Duration.zero) return Duration.zero;
    final secs = (raw.inMilliseconds + 999) ~/ 1000;
    return Duration(seconds: secs);
  }

  double get progress {
    final total = _durationOf(_phase).inMilliseconds;
    if (total <= 0) return 1;
    final raw = _isRunning ? _endsAt!.difference(_now()) : _remaining;
    final left = raw.inMilliseconds.clamp(0, total);
    return 1 - left / total;
  }

  String get remainingLabel {
    final r = remaining;
    final m = r.inMinutes.toString().padLeft(2, '0');
    final s = (r.inSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  void start() {
    if (_isRunning) return;
    _isRunning = true;
    _endsAt = _now().add(_remaining);
    _startTicker();
    notifyListeners();
  }

  void pause() {
    if (!_isRunning) return;
    _remaining = _endsAt!.difference(_now());
    if (_remaining < Duration.zero) _remaining = Duration.zero;
    _isRunning = false;
    _endsAt = null;
    _stopTicker();
    notifyListeners();
  }

  void toggle() => _isRunning ? pause() : start();

  void reset() {
    _stopTicker();
    _phase = FocusPhase.focus;
    _isRunning = false;
    _endsAt = null;
    _remaining = focusDuration;
    notifyListeners();
  }

  void skip() => _transition(natural: false);

  void tick() {
    if (!_isRunning) return;
    if (_endsAt!.difference(_now()) <= Duration.zero) {
      _transition(natural: true);
    } else {
      notifyListeners();
    }
  }

  void _transition({required bool natural}) {
    final finished = _phase;
    final FocusPhase next;
    if (finished == FocusPhase.focus) {
      _completedFocusCount++;
      next = _completedFocusCount % longRestEvery == 0
          ? FocusPhase.longRest
          : FocusPhase.rest;
    } else {
      next = FocusPhase.focus;
    }
    _phase = next;
    _remaining = _durationOf(next);
    final run = next != FocusPhase.focus;
    _isRunning = run;
    _endsAt = run ? _now().add(_remaining) : null;
    if (run) {
      _startTicker();
    } else {
      _stopTicker();
    }
    notifyListeners();
    if (natural) {
      onPhaseComplete?.call(finished, _durationOf(finished));
      onPhaseEnd?.call(finished, next);
    }
  }

  void _startTicker() {
    _ticker?.cancel();
    if (!_autoTick) return;
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => tick());
  }

  void _stopTicker() {
    _ticker?.cancel();
    _ticker = null;
  }

  @override
  void dispose() {
    _stopTicker();
    super.dispose();
  }
}
