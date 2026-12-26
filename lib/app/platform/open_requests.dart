import 'package:flutter/services.dart';

/// Files and folders opened from outside the window: Finder's "Open With",
/// a drop on the window or the Dock icon, `chanoma <file>`.
class OpenRequests {
  OpenRequests({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('dev.ikeyu.ma/open');

  final MethodChannel _channel;

  /// Calls [onOpen] with absolute paths, first for those the app was
  /// launched with.
  Future<void> listen(void Function(List<String> paths) onOpen) async {
    _channel.setMethodCallHandler((call) async {
      if (call.method != 'open') throw MissingPluginException();
      onOpen((call.arguments as List).cast<String>());
    });
    try {
      final waiting = await _channel.invokeListMethod<String>('ready');
      if (waiting != null && waiting.isNotEmpty) onOpen(waiting);
    } on MissingPluginException {
      // Not running under the macOS runner.
    } on PlatformException {
      // Ignore.
    }
  }

  void dispose() => _channel.setMethodCallHandler(null);
}
