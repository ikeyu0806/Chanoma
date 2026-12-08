/// Maps file names and extensions to highlight.js language names registered
/// in `code_highlighter.dart`.
library;

/// Whole file names that decide the language on their own.
const Map<String, String> _fileNameToLanguage = {
  'dockerfile': 'dockerfile',
  'makefile': 'makefile',
  'gnumakefile': 'makefile',
  'cmakelists.txt': 'cmake',
  'podfile': 'ruby',
  'gemfile': 'ruby',
  'rakefile': 'ruby',
  'brewfile': 'ruby',
  // Flutter's .metadata and Dart/Flutter lock files are YAML.
  '.metadata': 'yaml',
  'pubspec.lock': 'yaml',
  'yarn.lock': 'yaml',
  'cargo.lock': 'ini',
  'poetry.lock': 'ini',
  // Pattern files: '#' comments are what matters, bash colors them.
  '.gitignore': 'bash',
  '.gitattributes': 'bash',
  '.dockerignore': 'bash',
  '.npmignore': 'bash',
  '.env': 'bash',
  '.zshrc': 'bash',
  '.bashrc': 'bash',
  '.profile': 'bash',
  '.editorconfig': 'ini',
  '.gitconfig': 'ini',
};

const Map<String, String> _extToLanguage = {
  // TypeScript / JavaScript
  'ts': 'typescript',
  'tsx': 'typescript',
  'mts': 'typescript',
  'cts': 'typescript',
  'js': 'javascript',
  'jsx': 'javascript',
  'mjs': 'javascript',
  'cjs': 'javascript',
  // Python, Go, Dart
  'py': 'python',
  'pyi': 'python',
  'go': 'go',
  'dart': 'dart',
  // Data and config
  'json': 'json',
  'jsonc': 'json',
  'arb': 'json',
  'yaml': 'yaml',
  'yml': 'yaml',
  'toml': 'ini',
  'ini': 'ini',
  'cfg': 'ini',
  'conf': 'ini',
  // `//` comments and `#include` read best with the C grammar.
  'xcconfig': 'c',
  'properties': 'properties',
  'env': 'bash',
  // Shell
  'sh': 'bash',
  'bash': 'bash',
  'zsh': 'bash',
  // Docs
  'md': 'markdown',
  'markdown': 'markdown',
  // Apple / Xcode project files
  'swift': 'swift',
  'm': 'objectivec',
  'mm': 'objectivec',
  'h': 'c',
  'c': 'c',
  'cc': 'cpp',
  'cpp': 'cpp',
  'hpp': 'cpp',
  // Old-style plist syntax: C-like comments, strings and `key = value;`.
  'pbxproj': 'c',
  'xml': 'xml',
  'html': 'xml',
  'htm': 'xml',
  'svg': 'xml',
  'xib': 'xml',
  'storyboard': 'xml',
  'plist': 'xml',
  'entitlements': 'xml',
  'xcscheme': 'xml',
  'xcworkspacedata': 'xml',
  'xcsettings': 'xml',
  'iml': 'xml',
  // Other common languages
  'kt': 'kotlin',
  'kts': 'kotlin',
  'gradle': 'gradle',
  'java': 'java',
  'rs': 'rust',
  'rb': 'ruby',
  'php': 'php',
  'cs': 'csharp',
  'lua': 'lua',
  'sql': 'sql',
  'graphql': 'graphql',
  'gql': 'graphql',
  'proto': 'protobuf',
  'css': 'css',
  'scss': 'scss',
  'less': 'less',
  'diff': 'diff',
  'patch': 'diff',
  'dockerfile': 'dockerfile',
  'mk': 'makefile',
  'cmake': 'cmake',
};

const Map<String, String> _fenceAliases = {
  'ts': 'typescript',
  'js': 'javascript',
  'py': 'python',
  'golang': 'go',
  'sh': 'bash',
  'shell': 'bash',
  'zsh': 'bash',
  'console': 'bash',
  'yml': 'yaml',
  'toml': 'ini',
  'kt': 'kotlin',
  'rs': 'rust',
  'rb': 'ruby',
  'objc': 'objectivec',
  'c++': 'cpp',
  'cs': 'csharp',
  'html': 'xml',
  'svg': 'xml',
  'patch': 'diff',
  'docker': 'dockerfile',
  'make': 'makefile',
  'proto': 'protobuf',
  'gql': 'graphql',
};

/// Every language name the detector can return.
final Set<String> supportedLanguages = {
  ..._extToLanguage.values,
  ..._fileNameToLanguage.values,
};

String _fileName(String path) =>
    path.split(RegExp(r'[/\\]')).last.toLowerCase();

String _extension(String name) {
  final i = name.lastIndexOf('.');
  if (i <= 0 || i == name.length - 1) return '';
  return name.substring(i + 1);
}

/// The language for [path], from its file name or extension.
String? languageForPath(String path) {
  final name = _fileName(path);
  final byName = _fileNameToLanguage[name];
  if (byName != null) return byName;
  // `.env.local`, `Dockerfile.dev` and similar variants.
  if (name.startsWith('.env.')) return 'bash';
  if (name.startsWith('dockerfile.')) return 'dockerfile';
  return _extToLanguage[_extension(name)];
}

/// Like [languageForPath], but falls back to the `#!` line of the file,
/// so extensionless scripts such as `bin/ma` are highlighted too.
String? languageForFile(String path, {String? firstLine}) {
  final byPath = languageForPath(path);
  if (byPath != null) return byPath;
  if (firstLine == null) return null;
  return languageForShebang(firstLine);
}

/// The language named by a `#!` interpreter line, or null.
String? languageForShebang(String firstLine) {
  final line = firstLine.trim();
  if (!line.startsWith('#!')) return null;
  final parts = line.substring(2).trim().split(RegExp(r'\s+'));
  // `#!/usr/bin/env -S node --flag` → skip env and its options.
  var interpreter = parts.isEmpty ? '' : parts.first.split('/').last;
  if (interpreter == 'env') {
    interpreter = parts
        .skip(1)
        .firstWhere((p) => !p.startsWith('-'), orElse: () => '')
        .split('/')
        .last;
  }
  if (RegExp(r'^(ba|z|k|da)?sh$').hasMatch(interpreter)) return 'bash';
  if (interpreter.startsWith('python')) return 'python';
  if (interpreter == 'node' || interpreter == 'deno' || interpreter == 'bun') {
    return 'javascript';
  }
  if (interpreter == 'ruby') return 'ruby';
  if (interpreter == 'php') return 'php';
  if (interpreter == 'lua') return 'lua';
  if (interpreter == 'dart') return 'dart';
  return null;
}

String? languageForFenceTag(String tag) {
  final t = tag.trim().toLowerCase();
  final alias = _fenceAliases[t];
  if (alias != null) return alias;
  return supportedLanguages.contains(t) ? t : null;
}

bool isMarkdownPath(String path) {
  final ext = _extension(_fileName(path));
  return ext == 'md' || ext == 'markdown';
}
