import 'package:flutter/services.dart';

import '../../features/focus/focus_timer.dart';

String _mmss(Duration d) {
  final m = d.inMinutes.toString().padLeft(2, '0');
  final s = (d.inSeconds % 60).toString().padLeft(2, '0');
  return '$m:$s';
}

String menuBarTitle(
  FocusPhase phase,
  bool isRunning,
  Duration remaining,
  Duration fullDuration,
) {
  if (!isRunning && remaining == fullDuration) return 'ma';
  if (isRunning) {
    final label = phase == FocusPhase.focus ? 'focus' : 'break';
    return '$label ${_mmss(remaining)}';
  }
  return '⏸ ${_mmss(remaining)}';
}

class MenuBarBridge {
  MenuBarBridge({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('dev.ikeyu.ma/menubar');

  final MethodChannel _channel;
  String? _lastTitle;

  Future<void> setTitle(String title) async {
    if (title == _lastTitle) return;
    _lastTitle = title;
    try {
      await _channel.invokeMethod<void>('setTitle', title);
    } on MissingPluginException {
      // Not running under the macOS runner.
    } on PlatformException {
      // Ignore.
    }
  }

  /// Closes the native window (the app quits with its last window).
  Future<void> closeWindow() async {
    try {
      await _channel.invokeMethod<void>('closeWindow');
    } on MissingPluginException {
      // Not running under the macOS runner.
    } on PlatformException {
      // Ignore.
    }
  }

  void setToggleHandler(VoidCallback onToggle) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'toggleTimer') {
        onToggle();
        return null;
      }
      throw MissingPluginException();
    });
  }
}
