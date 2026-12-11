import 'package:flutter_test/flutter_test.dart';
import 'package:ma/features/review/generated_files.dart';

void main() {
  test('generated paths', () {
    for (final p in [
      'lib/a.g.dart',
      'lib/model.freezed.dart',
      'lib/r.gr.dart',
      'test/x.mocks.dart',
      'lib/m.pb.dart',
      'macos/Flutter/GeneratedPluginRegistrant.swift',
      'pubspec.lock',
      'web/package-lock.json',
      'yarn.lock',
      'pnpm-lock.yaml',
      'ios/Podfile.lock',
      'Cargo.lock',
      'poetry.lock',
      'static/app.min.js',
      'static/app.min.css',
      'Runner.xcodeproj/project.pbxproj',
      '.dart_tool/package_config.json',
      'app/build/out.txt',
      'dist/index.js',
      'ios/Generated/x.swift',
    ]) {
      expect(isGeneratedPath(p), isTrue, reason: p);
    }
  });

  test('normal paths', () {
    for (final p in [
      'lib/a.dart',
      'lib/build.dart',
      'src/builder/x.dart',
      'README.md',
      'pubspec.yaml',
      'lib/distance/x.dart',
      'app.js',
    ]) {
      expect(isGeneratedPath(p), isFalse, reason: p);
    }
  });
}
