import 'package:flutter_test/flutter_test.dart';
import 'package:ma/shared/git/changed_file.dart';
import 'package:ma/shared/git/diff_parser.dart';
import 'package:ma/features/review/risk_detector.dart';

ParsedDiff diffOf({List<String> added = const [], List<String> removed = const []}) {
  final b = StringBuffer('@@ -1,${removed.length} +1,${added.length} @@\n');
  for (final r in removed) {
    b.writeln('-$r');
  }
  for (final a in added) {
    b.writeln('+$a');
  }
  return parseUnifiedDiff(b.toString());
}

Set<RiskKind> kinds(String path, ParsedDiff d,
        [ChangeKind kind = ChangeKind.modified]) =>
    detectRisks(path, kind, d).map((f) => f.kind).toSet();

void main() {
  test('secret patterns on added lines', () {
    expect(kinds('a.dart', diffOf(added: ['k = "AKIAABCDEFGHIJKLMNOP"'])),
        contains(RiskKind.secret));
    expect(kinds('a.dart', diffOf(added: ['-----BEGIN RSA PRIVATE KEY-----'])),
        contains(RiskKind.secret));
    expect(kinds('a.dart', diffOf(added: ["final apiKey = 'abcdefgh12345';"])),
        contains(RiskKind.secret));
    expect(kinds('a.dart', diffOf(added: ["password: 'short'"])),
        isNot(contains(RiskKind.secret)));
    expect(kinds('a.dart', diffOf(removed: ["password = 'longpassword1'"])),
        isNot(contains(RiskKind.secret)));
  });

  test('secret files', () {
    expect(kinds('.env', ParsedDiff.empty), contains(RiskKind.secret));
    expect(kinds('cfg/.env.local', ParsedDiff.empty), contains(RiskKind.secret));
    expect(kinds('keys/id_rsa', ParsedDiff.empty), contains(RiskKind.secret));
    expect(kinds('a.pem', ParsedDiff.empty), contains(RiskKind.secret));
    expect(kinds('.env.example', ParsedDiff.empty),
        isNot(contains(RiskKind.secret)));
    expect(kinds('.env.example', ParsedDiff.empty),
        contains(RiskKind.ciConfig));
    expect(kinds('.env', ParsedDiff.empty, ChangeKind.deleted),
        isNot(contains(RiskKind.secret)));
  });

  test('test related', () {
    expect(kinds('test/a_test.dart', ParsedDiff.empty, ChangeKind.deleted),
        contains(RiskKind.deletedTest));
    expect(kinds('lib/a.dart', ParsedDiff.empty, ChangeKind.deleted),
        isNot(contains(RiskKind.deletedTest)));
    expect(
        kinds('test/a_test.dart',
            diffOf(removed: ["test('a', () {});", "test('b', () {});"], added: ["test('a', () {});"])),
        contains(RiskKind.fewerTests));
    expect(
        kinds('test/a_test.dart',
            diffOf(removed: ["test('a', () {});"], added: ["test('a2', () {});"])),
        isNot(contains(RiskKind.fewerTests)));
    expect(kinds('test/a_test.dart', diffOf(added: ["test('a', () {}, skip: true);"])),
        contains(RiskKind.skippedTest));
    expect(kinds('a.test.js', diffOf(added: ["it.skip('x', () => 1);"])),
        contains(RiskKind.skippedTest));
    expect(kinds('a.py', diffOf(added: ['@pytest.mark.skip'])),
        contains(RiskKind.skippedTest));
  });

  test('lint, todo, debug', () {
    expect(kinds('a.dart', diffOf(added: ['// ignore: unused_import'])),
        contains(RiskKind.lintSuppressed));
    expect(kinds('a.ts', diffOf(added: ['// @ts-ignore'])),
        contains(RiskKind.lintSuppressed));
    expect(kinds('a.py', diffOf(added: ['import x  # noqa'])),
        contains(RiskKind.lintSuppressed));
    expect(kinds('a.dart', diffOf(added: ['// TODO: later'])),
        contains(RiskKind.todo));
    expect(kinds('a.dart', diffOf(added: ['// TODOS'])),
        isNot(contains(RiskKind.todo)));
    expect(kinds('lib/a.dart', diffOf(added: ["print('x');"])),
        contains(RiskKind.debugOutput));
    expect(kinds('a.js', diffOf(added: ['console.log(1)'])),
        contains(RiskKind.debugOutput));
    expect(kinds('test/a_test.dart', diffOf(added: ["print('x');"])),
        isNot(contains(RiskKind.debugOutput)));
    expect(kinds('lib/a.dart', diffOf(removed: ["print('x');"])),
        isNot(contains(RiskKind.debugOutput)));
  });

  test('file level kinds', () {
    expect(kinds('pubspec.yaml', ParsedDiff.empty),
        contains(RiskKind.dependency));
    expect(kinds('pubspec.lock', ParsedDiff.empty),
        contains(RiskKind.dependency));
    expect(kinds('db/migrations/001.rb', ParsedDiff.empty),
        contains(RiskKind.migration));
    expect(kinds('schema.sql', ParsedDiff.empty), contains(RiskKind.migration));
    expect(kinds('.github/workflows/ci.yml', ParsedDiff.empty),
        contains(RiskKind.ciConfig));
    expect(kinds('app/Dockerfile.dev', ParsedDiff.empty),
        contains(RiskKind.ciConfig));
    expect(kinds('macos/Runner/Info.plist', ParsedDiff.empty),
        contains(RiskKind.ciConfig));
    expect(kinds('lib/a.dart', ParsedDiff.empty), isEmpty);
  });

  test('largeChange threshold', () {
    final big = diffOf(added: List.generate(401, (i) => 'x$i'));
    final edge = diffOf(added: List.generate(400, (i) => 'x$i'));
    expect(kinds('lib/a.dart', big), contains(RiskKind.largeChange));
    expect(kinds('lib/a.dart', edge), isNot(contains(RiskKind.largeChange)));
    expect(kinds('pubspec.lock', big), isNot(contains(RiskKind.largeChange)));
  });

  test('ordering, line numbers and maxSeverity', () {
    final flags = detectRisks(
      'lib/a.dart',
      ChangeKind.modified,
      diffOf(added: ['// TODO x', "k = 'AKIAABCDEFGHIJKLMNOP'", '// ignore: foo']),
    );
    expect(flags.map((f) => f.kind),
        [RiskKind.secret, RiskKind.lintSuppressed, RiskKind.todo]);
    expect(flags.first.newLine, 2);
    expect(maxSeverity(flags), RiskSeverity.high);
    expect(maxSeverity([const RiskFlag(kind: RiskKind.todo)]), RiskSeverity.low);
    expect(maxSeverity(const []), isNull);
    expect(riskLabel(RiskKind.secret), 'possible secret');
    expect(riskSeverity(RiskKind.dependency), RiskSeverity.medium);
  });
}
