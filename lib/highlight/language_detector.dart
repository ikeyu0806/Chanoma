const Map<String, String> _extToLanguage = {
  'ts': 'typescript',
  'tsx': 'typescript',
  'mts': 'typescript',
  'cts': 'typescript',
  'js': 'javascript',
  'jsx': 'javascript',
  'mjs': 'javascript',
  'cjs': 'javascript',
  'py': 'python',
  'go': 'go',
  'dart': 'dart',
  'json': 'json',
  'yaml': 'yaml',
  'yml': 'yaml',
  'sh': 'bash',
  'bash': 'bash',
  'zsh': 'bash',
  'md': 'markdown',
  'markdown': 'markdown',
  'swift': 'swift',
  'kt': 'kotlin',
  'kts': 'kotlin',
  'rs': 'rust',
  'sql': 'sql',
  'css': 'css',
  'html': 'xml',
  'htm': 'xml',
  'xml': 'xml',
  'xib': 'xml',
  'plist': 'xml',
};

const Map<String, String> _fenceAliases = {
  'ts': 'typescript',
  'js': 'javascript',
  'py': 'python',
  'golang': 'go',
  'sh': 'bash',
  'shell': 'bash',
  'zsh': 'bash',
  'yml': 'yaml',
  'kt': 'kotlin',
  'rs': 'rust',
  'html': 'xml',
};

final Set<String> _languageNames = _extToLanguage.values.toSet();

String _extension(String path) {
  final name = path.split(RegExp(r'[/\\]')).last;
  final i = name.lastIndexOf('.');
  if (i < 0 || i == name.length - 1) return '';
  return name.substring(i + 1).toLowerCase();
}

String? languageForPath(String path) => _extToLanguage[_extension(path)];

String? languageForFenceTag(String tag) {
  final t = tag.trim().toLowerCase();
  final alias = _fenceAliases[t];
  if (alias != null) return alias;
  return _languageNames.contains(t) ? t : null;
}

bool isMarkdownPath(String path) {
  final ext = _extension(path);
  return ext == 'md' || ext == 'markdown';
}
