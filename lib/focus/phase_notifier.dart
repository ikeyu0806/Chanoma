import 'dart:io';

import 'focus_timer.dart';

Future<void> notifyPhaseEnd(FocusPhase finished, FocusPhase next) async {
  final message = finished == FocusPhase.focus
      ? 'Focus done. Time for a ${focusPhaseLabel(next)}.'
      : 'Settled. Ready for the next focus.';
  final escaped = message.replaceAll(r'\', r'\\').replaceAll('"', r'\"');
  await Future.wait([
    _run('osascript', [
      '-e',
      'display notification "$escaped" with title "Chanoma"',
    ]),
    _run('afplay', ['/System/Library/Sounds/Glass.aiff']),
  ]);
}

Future<void> _run(String exe, List<String> args) async {
  try {
    await Process.run(exe, args);
  } catch (_) {}
}
