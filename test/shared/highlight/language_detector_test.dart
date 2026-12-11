import 'package:flutter_test/flutter_test.dart';
import 'package:ma/shared/highlight/code_highlighter.dart';
import 'package:ma/shared/highlight/language_detector.dart';

void main() {
  test('languageForPath by extension', () {
    expect(languageForPath('/a/b/main.dart'), 'dart');
    expect(languageForPath('A.TS'), 'typescript');
    expect(languageForPath('x.tsx'), 'typescript');
    expect(languageForPath('x.py'), 'python');
    expect(languageForPath('x.go'), 'go');
    expect(languageForPath('x.yml'), 'yaml');
    expect(languageForPath('x.plist'), 'xml');
    expect(languageForPath('x.unknown'), isNull);
  });

  test('covers every file type in this project', () {
    expect(languageForPath('macos/Runner/Configs/Debug.xcconfig'), 'c');
    expect(languageForPath('macos/Runner/Release.entitlements'), 'xml');
    expect(languageForPath('Runner.xcscheme'), 'xml');
    expect(languageForPath('contents.xcworkspacedata'), 'xml');
    expect(languageForPath('Base.lproj/MainMenu.xib'), 'xml');
    expect(languageForPath('project.pbxproj'), 'c');
    expect(languageForPath('AppDelegate.swift'), 'swift');
    expect(languageForPath('.gitignore'), 'bash');
    expect(languageForPath('macos/.gitignore'), 'bash');
    expect(languageForPath('.metadata'), 'yaml');
    expect(languageForPath('pubspec.lock'), 'yaml');
    expect(languageForPath('scripts/install.sh'), 'bash');
    expect(languageForPath('ma.iml'), 'xml');
  });

  test('languageForPath by file name', () {
    expect(languageForPath('Dockerfile'), 'dockerfile');
    expect(languageForPath('docker/Dockerfile.dev'), 'dockerfile');
    expect(languageForPath('Makefile'), 'makefile');
    expect(languageForPath('Podfile'), 'ruby');
    expect(languageForPath('.env.local'), 'bash');
    expect(languageForPath('Cargo.lock'), 'ini');
  });

  test('languageForFile falls back to the shebang', () {
    expect(languageForFile('bin/ma', firstLine: '#!/bin/zsh'), 'bash');
    expect(
      languageForFile('tool', firstLine: '#!/usr/bin/env python3'),
      'python',
    );
    expect(
      languageForFile('run', firstLine: '#!/usr/bin/env -S node --x'),
      'javascript',
    );
    expect(languageForFile('notes', firstLine: 'hello'), isNull);
    expect(languageForFile('x.dart', firstLine: '#!/bin/sh'), 'dart');
  });

  test('every detected language is registered in the highlighter', () {
    for (final language in supportedLanguages) {
      expect(codeHighlighter.supports(language), isTrue, reason: language);
    }
  });

  test('languageForFenceTag', () {
    expect(languageForFenceTag('ts'), 'typescript');
    expect(languageForFenceTag('py'), 'python');
    expect(languageForFenceTag('golang'), 'go');
    expect(languageForFenceTag('toml'), 'ini');
    expect(languageForFenceTag('Dockerfile'), 'dockerfile');
    expect(languageForFenceTag('unknown'), isNull);
  });

  test('isMarkdownPath', () {
    expect(isMarkdownPath('README.md'), isTrue);
    expect(isMarkdownPath('doc.MARKDOWN'), isTrue);
    expect(isMarkdownPath('a.dart'), isFalse);
  });
}
