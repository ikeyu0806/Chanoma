const List<String> _generatedSuffixes = [
  '.g.dart',
  '.freezed.dart',
  '.gr.dart',
  '.mocks.dart',
  '.pb.dart',
  '.min.js',
  '.min.css',
  '.pbxproj',
];

const Set<String> _generatedNames = {
  'pubspec.lock',
  'package-lock.json',
  'yarn.lock',
  'pnpm-lock.yaml',
  'Podfile.lock',
  'Cargo.lock',
  'poetry.lock',
};

const List<String> _generatedDirs = ['.dart_tool', 'build', 'dist', 'Generated'];

/// Whether [path] (repo-relative, '/' separated) looks machine-generated.
bool isGeneratedPath(String path) {
  final segments = path.split('/');
  final name = segments.last;
  if (_generatedNames.contains(name)) return true;
  if (name.startsWith('GeneratedPluginRegistrant.')) return true;
  for (final s in _generatedSuffixes) {
    if (name.endsWith(s)) return true;
  }
  for (var i = 0; i < segments.length - 1; i++) {
    if (_generatedDirs.contains(segments[i])) return true;
  }
  return false;
}
