import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ma/review/review_controller.dart';
import 'package:path/path.dart' as p;

void git(Directory dir, List<String> args) {
  final r = Process.runSync('git', [
    '-c',
    'user.email=t@example.com',
    '-c',
    'user.name=t',
    ...args,
  ], workingDirectory: dir.path);
  if (r.exitCode != 0) throw StateError('git $args failed: ${r.stderr}');
}

void write(Directory dir, String name, String content) =>
    File(p.join(dir.path, name)).writeAsStringSync(content);

void main() {
  late Directory dir;
  late ReviewController c;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('ma_review_');
    git(dir, ['init', '-q']);
    write(dir, 'a.txt', 'a\n');
    write(dir, 'b.txt', 'b\n');
    git(dir, ['add', '.']);
    git(dir, ['commit', '-q', '-m', 'init']);
    write(dir, 'a.txt', 'a\nA2\n');
    write(dir, 'b.txt', 'b\nB2\n');
    c = ReviewController();
  });

  tearDown(() {
    c.dispose();
    dir.deleteSync(recursive: true);
  });

  test('review flow', () async {
    await c.open(dir.path);
    expect(c.isRepo, isTrue);
    expect(c.totalCount, 2);
    expect(c.selectedPath, 'a.txt');
    expect(c.additionsOf('a.txt'), 1);

    c.toggleReviewed('a.txt');
    expect(c.reviewedCount, 1);
    expect(c.progress, 0.5);

    write(dir, 'a.txt', 'a\nA2\nA3\n');
    await c.refresh();
    expect(c.isReviewed('a.txt'), isFalse);
    expect(c.reviewedCount, 0);

    c.markReviewedAndNext();
    expect(c.isReviewed('a.txt'), isTrue);
    expect(c.selectedPath, 'b.txt');

    write(dir, 'b.txt', 'b\n');
    await c.refresh();
    expect(c.changes.map((f) => f.path), ['a.txt']);
    expect(c.totalCount, 1);
  });

  test('restores reviewed state and navigates', () async {
    await c.open(dir.path);
    c.toggleReviewed('a.txt');
    final hashes = c.reviewedHashes;
    expect(hashes['a.txt'], hasLength(16));

    final c2 = ReviewController();
    addTearDown(c2.dispose);
    await c2.open(dir.path, reviewed: hashes);
    expect(c2.isReviewed('a.txt'), isTrue);
    expect(c2.isReviewed('b.txt'), isFalse);
    expect(c2.selectedPath, 'b.txt');

    final c3 = ReviewController();
    addTearDown(c3.dispose);
    await c3.open(dir.path, reviewed: {'a.txt': 'deadbeefdeadbeef'});
    expect(c3.isReviewed('a.txt'), isFalse);

    c.selectPrevious();
    expect(c.selectedPath, 'a.txt');
    c.selectNext();
    expect(c.selectedPath, 'b.txt');
    c.selectNext();
    expect(c.selectedPath, 'b.txt');
  });
}
