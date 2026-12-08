import 'dart:io';

import 'focus_timer.dart';

Future<void> notifyPhaseEnd(FocusPhase finished, FocusPhase next) async {
  final message = finished == FocusPhase.focus
      ? '集中おつかれさまでした。${focusPhaseLabel(next)}で整えましょう'
      : '整いました。次の集中を始めましょう';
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
