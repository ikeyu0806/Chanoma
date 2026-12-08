import 'dart:convert';
import 'dart:io';

/// Detects the command that runs the project's tests, or null.
Future<String?> detectTestCommand(String root) async {
  Future<String?> read(String name) async {
    try {
      final f = File('$root/$name');
      return await f.exists() ? await f.readAsString() : null;
    } catch (_) {
      return null;
    }
  }

  bool exists(String name) =>
      File('$root/$name').existsSync() || Directory('$root/$name').existsSync();

  final pubspec = await read('pubspec.yaml');
  if (pubspec != null) {
    return pubspec.contains('sdk: flutter') ? 'flutter test' : 'dart test';
  }

  final packageJson = await read('package.json');
  if (packageJson != null) {
    try {
      final json = jsonDecode(packageJson);
      final scripts = json is Map ? json['scripts'] : null;
      if (scripts is Map && scripts.isNotEmpty && scripts['test'] != null) {
        if (exists('pnpm-lock.yaml')) return 'pnpm test';
        if (exists('yarn.lock')) return 'yarn test';
        if (exists('bun.lockb')) return 'bun test';
        return 'npm test';
      }
    } catch (_) {}
  }

  if (exists('go.mod')) return 'go test ./...';
  if (exists('Cargo.toml')) return 'cargo test';

  const pythonMarkers = [
    'pyproject.toml',
    'pytest.ini',
    'setup.cfg',
    'tox.ini',
    'requirements.txt',
  ];
  if (pythonMarkers.any(exists) && (exists('tests') || exists('test'))) {
    return 'pytest';
  }

  final makefile = await read('Makefile');
  if (makefile != null &&
      makefile.split('\n').any((l) => l.startsWith('test:'))) {
    return 'make test';
  }
  return null;
}
