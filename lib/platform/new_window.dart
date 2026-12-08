import 'dart:io';

/// `/Applications/X.app/Contents/MacOS/X` -> `/Applications/X.app`, or null
/// when [executable] is not inside an app bundle.
String? appBundlePathFrom(String executable) {
  final parts = executable.split('/');
  final macOs = parts.lastIndexOf('MacOS');
  if (macOs < 2 || parts[macOs - 1] != 'Contents') return null;
  final bundle = parts[macOs - 2];
  if (!bundle.endsWith('.app')) return null;
  return parts.sublist(0, macOs - 1).join('/');
}

/// Opens another instance of this app, showing [folder] when given.
/// Does nothing outside a macOS app bundle (tests, `flutter run` on other
/// platforms).
Future<void> openNewWindow(String? folder) async {
  if (!Platform.isMacOS || Platform.environment.containsKey('FLUTTER_TEST')) {
    return;
  }
  final bundle = appBundlePathFrom(Platform.resolvedExecutable);
  if (bundle == null) return;
  try {
    await Process.start('open', [
      '-n',
      '-a',
      bundle,
      if (folder != null) ...['--args', folder],
    ], mode: ProcessStartMode.detached);
  } catch (_) {}
}
