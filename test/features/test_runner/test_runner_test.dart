import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ma/features/test_runner/test_runner.dart';

void main() {
  late Directory dir;
  late TestRunner runner;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('ma_tr_');
    runner = TestRunner();
  });
  tearDown(() {
    runner.dispose();
    dir.deleteSync(recursive: true);
  });

  test('passing command', () async {
    await runner.run(dir.path, 'echo hello');
    expect(runner.status, TestRunStatus.passed);
    expect(runner.exitCode, 0);
    expect(runner.output, contains('hello'));
    expect(runner.elapsed, isNotNull);
  });

  test('failing command', () async {
    await runner.run(dir.path, 'exit 3');
    expect(runner.status, TestRunStatus.failed);
    expect(runner.exitCode, 3);
  });

  test('strips ANSI sequences', () async {
    await runner.run(dir.path, r"printf '\033[31mred\033[0m ok'");
    expect(runner.output, endsWith('red ok'));
    expect(runner.output, isNot(contains('\x1B')));
  });

  test('stop marks the run stopped', () async {
    final future = runner.run(dir.path, 'sleep 5');
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(runner.status, TestRunStatus.running);
    runner.stop();
    expect(runner.status, TestRunStatus.stopped);
    await future;
    expect(runner.status, TestRunStatus.stopped);
  });
}
