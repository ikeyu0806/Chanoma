import 'package:path/path.dart' as p;

import '../../shared/git/changed_file.dart';
import '../../shared/git/diff_parser.dart';
import 'generated_files.dart';

enum RiskSeverity { low, medium, high }

enum RiskKind {
  secret,
  deletedTest,
  fewerTests,
  skippedTest,
  lintSuppressed,
  dependency,
  migration,
  ciConfig,
  largeChange,
  todo,
  debugOutput,
}

class RiskFlag {
  const RiskFlag({required this.kind, this.newLine, this.oldLine});

  final RiskKind kind;
  final int? newLine;
  final int? oldLine;
}

String riskLabel(RiskKind k) {
  switch (k) {
    case RiskKind.secret:
      return 'possible secret';
    case RiskKind.deletedTest:
      return 'deleted test';
    case RiskKind.fewerTests:
      return 'fewer tests';
    case RiskKind.skippedTest:
      return 'skipped test';
    case RiskKind.lintSuppressed:
      return 'silenced warning';
    case RiskKind.dependency:
      return 'dependency change';
    case RiskKind.migration:
      return 'migration';
    case RiskKind.ciConfig:
      return 'config / CI';
    case RiskKind.largeChange:
      return 'large change';
    case RiskKind.todo:
      return 'TODO';
    case RiskKind.debugOutput:
      return 'debug output';
  }
}

RiskSeverity riskSeverity(RiskKind k) {
  switch (k) {
    case RiskKind.secret:
    case RiskKind.deletedTest:
    case RiskKind.fewerTests:
    case RiskKind.skippedTest:
      return RiskSeverity.high;
    case RiskKind.lintSuppressed:
    case RiskKind.dependency:
    case RiskKind.migration:
    case RiskKind.ciConfig:
    case RiskKind.largeChange:
      return RiskSeverity.medium;
    case RiskKind.todo:
    case RiskKind.debugOutput:
      return RiskSeverity.low;
  }
}

final RegExp _testDir = RegExp(r'(^|/)(test|tests|__tests__|spec)/');
final RegExp _testName =
    RegExp(r'(_test\.|\.test\.|\.spec\.)|^test_.*\.py$');

bool isTestPath(String path) =>
    _testDir.hasMatch(path) || _testName.hasMatch(p.posix.basename(path));

final RegExp _testDecl = RegExp(
  r'\b(test|testWidgets|it|describe)\s*\(|def test_|func Test|@Test',
);

final List<RegExp> _skipPatterns = [
  RegExp(r'''skip:\s*(true|'|")'''),
  RegExp(r'\.skip\('),
  RegExp(r'\bxit\('),
  RegExp(r'\bxdescribe\('),
  RegExp(r'@pytest\.mark\.skip'),
  RegExp(r't\.Skip\('),
  RegExp(r'@Disabled'),
  RegExp(r'@Ignore'),
];

final List<RegExp> _lintPatterns = [
  RegExp(r'//\s*ignore(_for_file)?:'),
  RegExp(r'eslint-disable'),
  RegExp(r'@ts-ignore'),
  RegExp(r'@ts-expect-error'),
  RegExp(r'#\s*noqa'),
  RegExp(r'#\s*type:\s*ignore'),
  RegExp(r'//\s*nolint'),
  RegExp(r'swiftlint:disable'),
];

final RegExp _todoPattern = RegExp(r'\b(TODO|FIXME|XXX|HACK)\b');

final List<RegExp> _debugPatterns = [
  RegExp(r'\bprint\('),
  RegExp(r'\bdebugPrint\('),
  RegExp(r'console\.(log|debug)\('),
  RegExp(r'fmt\.Print(ln|f)?\('),
  RegExp(r'\bdump\('),
  RegExp(r'\bpp\('),
];

final List<RegExp> _secretPatterns = [
  RegExp(r'AKIA[0-9A-Z]{16}'),
  RegExp(r'-----BEGIN [A-Z ]*PRIVATE KEY-----'),
  RegExp(r'\bsk-[A-Za-z0-9_-]{20,}'),
  RegExp(r'\bghp_[A-Za-z0-9]{30,}'),
  RegExp(r'\bxox[baprs]-[A-Za-z0-9-]{10,}'),
  RegExp(
    r'''(api[_-]?key|secret|token|password|passwd)\s*[:=]\s*['"][^'"\s]{8,}['"]''',
    caseSensitive: false,
  ),
];

const Set<String> _dependencyNames = {
  'pubspec.yaml',
  'package.json',
  'go.mod',
  'go.sum',
  'requirements.txt',
  'pyproject.toml',
  'Pipfile',
  'Gemfile',
  'Podfile',
  'Cargo.toml',
  'build.gradle',
  'build.gradle.kts',
};

const Set<String> _lockNames = {
  'pubspec.lock',
  'package-lock.json',
  'yarn.lock',
  'pnpm-lock.yaml',
  'Podfile.lock',
  'Cargo.lock',
  'poetry.lock',
};

bool _isSecretFile(String name) {
  if (name == '.env.example' || name == '.env.sample') return false;
  if (name == '.env' || name.startsWith('.env.')) return true;
  if (name.endsWith('.pem') || name.endsWith('.p12') || name.endsWith('.key')) {
    return true;
  }
  return name == 'id_rsa' || name == 'id_ed25519';
}

bool _isCiConfig(String path, String name) {
  if (path.startsWith('.github/') || path.startsWith('.gitlab-ci')) return true;
  if (name.startsWith('Dockerfile')) return true;
  if (name.startsWith('docker-compose') && name.endsWith('.yml')) return true;
  return name.endsWith('.entitlements') ||
      name == 'Info.plist' ||
      name == 'AndroidManifest.xml' ||
      name == '.env.example';
}

List<RiskFlag> detectRisks(String path, ChangeKind kind, ParsedDiff diff) {
  final flags = <RiskFlag>[];
  final name = p.posix.basename(path);
  final lowerPath = path.toLowerCase();
  final testFile = isTestPath(path);
  final deleted = kind == ChangeKind.deleted;

  void file(RiskKind k) => flags.add(RiskFlag(kind: k));

  if (testFile && deleted) file(RiskKind.deletedTest);
  if (!deleted && _isSecretFile(name)) file(RiskKind.secret);
  if (_dependencyNames.contains(name) ||
      (_lockNames.contains(name) && isGeneratedPath(path))) {
    file(RiskKind.dependency);
  }
  if (lowerPath.contains('migration') ||
      lowerPath.contains('migrate') ||
      lowerPath.endsWith('.sql')) {
    file(RiskKind.migration);
  }
  if (_isCiConfig(path, name)) file(RiskKind.ciConfig);
  if (diff.additions + diff.deletions > 400 && !isGeneratedPath(path)) {
    file(RiskKind.largeChange);
  }

  var removedTests = 0;
  var addedTests = 0;
  for (final hunk in diff.hunks) {
    for (final line in hunk.lines) {
      if (line.kind == DiffLineKind.removed) {
        if (_testDecl.hasMatch(line.text)) removedTests++;
        continue;
      }
      if (line.kind != DiffLineKind.added) continue;
      final text = line.text;
      if (_testDecl.hasMatch(text)) addedTests++;
      void flag(RiskKind k) =>
          flags.add(RiskFlag(kind: k, newLine: line.newNumber));
      if (_secretPatterns.any((r) => r.hasMatch(text))) flag(RiskKind.secret);
      if (_skipPatterns.any((r) => r.hasMatch(text))) {
        flag(RiskKind.skippedTest);
      }
      if (_lintPatterns.any((r) => r.hasMatch(text))) {
        flag(RiskKind.lintSuppressed);
      }
      if (_todoPattern.hasMatch(text)) flag(RiskKind.todo);
      if (!testFile && _debugPatterns.any((r) => r.hasMatch(text))) {
        flag(RiskKind.debugOutput);
      }
    }
  }
  if (!deleted && removedTests > addedTests) file(RiskKind.fewerTests);

  flags.sort((a, b) {
    final s = riskSeverity(b.kind).index - riskSeverity(a.kind).index;
    if (s != 0) return s;
    final l = (a.newLine ?? -1) - (b.newLine ?? -1);
    if (l != 0) return l;
    return a.kind.index - b.kind.index;
  });
  return flags;
}

RiskSeverity? maxSeverity(List<RiskFlag> flags) {
  RiskSeverity? best;
  for (final f in flags) {
    final s = riskSeverity(f.kind);
    if (best == null || s.index > best.index) best = s;
  }
  return best;
}
