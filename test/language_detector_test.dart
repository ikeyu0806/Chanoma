import 'package:flutter_test/flutter_test.dart';
import 'package:ma/highlight/language_detector.dart';

void main() {
  test('languageForPath', () {
    expect(languageForPath('/a/b/main.dart'), 'dart');
    expect(languageForPath('A.TS'), 'typescript');
    expect(languageForPath('x.tsx'), 'typescript');
    expect(languageForPath('x.py'), 'python');
    expect(languageForPath('x.yml'), 'yaml');
    expect(languageForPath('x.plist'), 'xml');
    expect(languageForPath('x.unknown'), isNull);
    expect(languageForPath('Makefile'), isNull);
  });

  test('languageForFenceTag', () {
    expect(languageForFenceTag('ts'), 'typescript');
    expect(languageForFenceTag('py'), 'python');
    expect(languageForFenceTag('golang'), 'go');
    expect(languageForFenceTag('Dart'), 'dart');
    expect(languageForFenceTag('unknown'), isNull);
  });

  test('isMarkdownPath', () {
    expect(isMarkdownPath('README.md'), isTrue);
    expect(isMarkdownPath('a.MARKDOWN'), isTrue);
    expect(isMarkdownPath('a.dart'), isFalse);
  });
}
