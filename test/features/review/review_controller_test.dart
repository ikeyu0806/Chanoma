import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ma/shared/git/review_range.dart';
import 'package:ma/features/review/review_controller.dart';
import 'package:ma/features/review/risk_detector.dart';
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

  test('close forgets the repository', () async {
    final shared = ReviewedMarks({'a.txt': 'x'});
    final other = ReviewController(marks: shared);
    await c.open(dir.path, marks: shared);
    expect(c.changes, isNotEmpty);
    c.close();
    expect(c.isRepo, isFalse);
    expect(c.repoRoot, isNull);
    expect(c.changes, isEmpty);
    expect(c.selectedPath, isNull);
    expect(shared.users, 1, reason: 'the marks stay with the other pane');
    other.dispose();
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

  test('setRange shows committed changes', () async {
    git(dir, ['commit', '-q', '-am', 'second']);
    write(dir, 'c.txt', 'c\n');
    await c.open(dir.path);
    expect(c.changes.map((f) => f.path), ['c.txt']);
    expect(c.commits, isEmpty);

    await c.setRange(const ReviewRange.lastCommits(1));
    expect(c.range, const ReviewRange.lastCommits(1));
    expect(c.changes.map((f) => f.path), ['a.txt', 'b.txt', 'c.txt']);
    expect(c.commits.map((x) => x.subject), ['second']);
    expect(c.additionsOf('a.txt'), 1);

    await c.setRange(const ReviewRange.sinceBranch('nope'));
    expect(c.rangeError, contains('nope'));
    expect(c.changes, isEmpty);
  });

  test('generated files sort last and can be bulk reviewed', () async {
    write(dir, 'pubspec.lock', 'x\n');
    write(dir, 'z.txt', 'z\n');
    await c.open(dir.path);
    expect(c.changes.map((f) => f.path),
        ['a.txt', 'b.txt', 'z.txt', 'pubspec.lock']);
    c.markAllGeneratedReviewed();
    expect(c.isReviewed('pubspec.lock'), isTrue);
    expect(c.isReviewed('a.txt'), isFalse);
  });

  test('risky files sort first among non-generated', () async {
    write(dir, 'aaa.txt', 'plain\n');
    write(dir, 'zzz.dart', "const k = 'AKIAABCDEFGHIJKLMNOP';\n");
    await c.open(dir.path);
    final paths = c.changes.map((f) => f.path).toList();
    expect(paths.first, 'zzz.dart');
    expect(c.risksOf('zzz.dart').first.kind, RiskKind.secret);
    expect(c.highRiskCount, 1);
    expect(c.riskFileCount, 1);
    expect(c.risksOf('a.txt'), isEmpty);
  });

  test('oldContentOf / newContentOf', () async {
    write(dir, 'new.txt', 'brand new\n');
    File(p.join(dir.path, 'b.txt')).deleteSync();
    await c.open(dir.path);
    expect(await c.oldContentOf('a.txt'), 'a\n');
    expect(await c.newContentOf('a.txt'), 'a\nA2\n');
    expect(await c.oldContentOf('new.txt'), '');
    expect(await c.newContentOf('new.txt'), 'brand new\n');
    expect(await c.oldContentOf('b.txt'), 'b\n');
    expect(await c.newContentOf('b.txt'), '');
  });

  test('onReviewed counts newly reviewed files', () async {
    final counts = <int>[];
    c.onReviewed = counts.add;
    await c.open(dir.path);
    c.toggleReviewed('a.txt');
    expect(counts, [1]);
    c.toggleReviewed('a.txt');
    expect(counts, [1]);
    c.toggleReviewed('a.txt');
    expect(counts, [1, 1]);
    // a.txt is already reviewed, so nothing new.
    c.select('a.txt');
    c.markReviewedAndNext();
    expect(counts, [1, 1]);
    c.select('b.txt');
    c.markReviewedAndNext();
    expect(counts, [1, 1, 1]);
    c.markAllGeneratedReviewed();
    expect(counts, [1, 1, 1]);
  });

  test('markAllGeneratedReviewed reports newly marked count', () async {
    write(dir, 'pubspec.lock', 'x\n');
    write(dir, 'package-lock.json', 'y\n');
    final counts = <int>[];
    c.onReviewed = counts.add;
    await c.open(dir.path);
    c.markAllGeneratedReviewed();
    expect(counts, [2]);
    c.markAllGeneratedReviewed();
    expect(counts, [2]);
  });
}
