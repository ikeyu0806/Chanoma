import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ma/features/test_runner/test_command.dart';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('ma_tc_'));
  tearDown(() => dir.deleteSync(recursive: true));

  void write(String name, [String content = '']) =>
      File('${dir.path}/$name').writeAsStringSync(content);

  test('flutter / dart', () async {
    write('pubspec.yaml', 'dependencies:\n  flutter:\n    sdk: flutter\n');
    expect(await detectTestCommand(dir.path), 'flutter test');
    write('pubspec.yaml', 'name: x\n');
    expect(await detectTestCommand(dir.path), 'dart test');
  });

  test('package.json runners', () async {
    write('package.json', '{"scripts": {"test": "jest"}}');
    expect(await detectTestCommand(dir.path), 'npm test');
    write('yarn.lock');
    expect(await detectTestCommand(dir.path), 'yarn test');
    write('pnpm-lock.yaml');
    expect(await detectTestCommand(dir.path), 'pnpm test');
  });

  test('bun and empty scripts', () async {
    write('package.json', '{"scripts": {"test": "x"}}');
    write('bun.lockb');
    expect(await detectTestCommand(dir.path), 'bun test');
    File('${dir.path}/bun.lockb').deleteSync();
    write('package.json', '{"scripts": {}}');
    expect(await detectTestCommand(dir.path), isNull);
  });

  test('go and cargo', () async {
    write('go.mod');
    expect(await detectTestCommand(dir.path), 'go test ./...');
    File('${dir.path}/go.mod').deleteSync();
    write('Cargo.toml');
    expect(await detectTestCommand(dir.path), 'cargo test');
  });

  test('pytest needs a tests dir', () async {
    write('pyproject.toml');
    expect(await detectTestCommand(dir.path), isNull);
    Directory('${dir.path}/tests').createSync();
    expect(await detectTestCommand(dir.path), 'pytest');
  });

  test('make test and none', () async {
    expect(await detectTestCommand(dir.path), isNull);
    write('Makefile', 'build:\n\tx\ntest:\n\ty\n');
    expect(await detectTestCommand(dir.path), 'make test');
  });
}
