import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ma/shared/git/changed_file.dart';
import 'package:ma/shared/git/diff_parser.dart';
import 'package:ma/shared/git/git_service.dart';
import 'package:ma/shared/git/review_range.dart';
import 'package:path/path.dart' as p;

void git(Directory dir, List<String> args) {
  final r = Process.runSync(
    'git',
    ['-c', 'user.email=t@example.com', '-c', 'user.name=t', ...args],
    workingDirectory: dir.path,
  );
  if (r.exitCode != 0) throw StateError('git $args failed: ${r.stderr}');
}

void write(Directory dir, String name, String content) =>
    File(p.join(dir.path, name)).writeAsStringSync(content);

void main() {
  late Directory dir;
  final service = GitService();

  setUp(() => dir = Directory.systemTemp.createTempSync('ma_git_'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('changedFiles and diffFor', () async {
    git(dir, ['init', '-q']);
    write(dir, 'a.txt', 'a1\na2\n');
    write(dir, 'b.txt', 'b\n');
    write(dir, 'c.txt', 'c line one\nc line two\nc line three\n');
    git(dir, ['add', '.']);
    git(dir, ['commit', '-q', '-m', 'init']);

    write(dir, 'a.txt', 'a1\na2\na3\n');
    File(p.join(dir.path, 'b.txt')).deleteSync();
    git(dir, ['mv', 'c.txt', 'd.txt']);
    write(dir, 'new.txt', 'n1\nn2\n');

    final root = (await service.repoRoot(dir.path))!;
    expect(Directory(root).resolveSymbolicLinksSync(),
        dir.resolveSymbolicLinksSync());

    final changes = await service.changedFiles(root);
    final byPath = {for (final c in changes) c.path: c};
    expect(byPath['a.txt']!.kind, ChangeKind.modified);
    expect(byPath['b.txt']!.kind, ChangeKind.deleted);
    expect(byPath['d.txt']!.kind, ChangeKind.renamed);
    expect(byPath['d.txt']!.oldPath, 'c.txt');
    expect(byPath['new.txt']!.kind, ChangeKind.untracked);
    expect(changes.length, 4);

    expect(await service.hasHead(root), isTrue);
    final a = parseUnifiedDiff(
        await service.diffFor(root, byPath['a.txt']!, hasHead: true));
    expect(a.additions, greaterThanOrEqualTo(1));
    final n = parseUnifiedDiff(
        await service.diffFor(root, byPath['new.txt']!, hasHead: true));
    expect(n.additions, 2);
    expect(n.deletions, 0);
  });

  test('non-repo returns null', () async {
    expect(await service.repoRoot(dir.path), isNull);
  });

  test('repo without commits', () async {
    git(dir, ['init', '-q']);
    write(dir, 'x.txt', 'x\n');
    final root = (await service.repoRoot(dir.path))!;
    expect(await service.hasHead(root), isFalse);
    final changes = await service.changedFiles(root);
    expect(changes.single.kind, ChangeKind.untracked);
    expect(changes.single.path, 'x.txt');
  });

  group('review ranges', () {
    const emptyTree = '4b825dc642cb6eb9a060e54bf8d69288fbee4904';

    Future<String> twoCommits() async {
      git(dir, ['init', '-q', '-b', 'main']);
      write(dir, 'a.txt', 'a1\n');
      write(dir, 'b.txt', 'b1\n');
      git(dir, ['add', '.']);
      git(dir, ['commit', '-q', '-m', 'first']);
      write(dir, 'a.txt', 'a1\na2\n');
      git(dir, ['commit', '-q', '-am', 'second']);
      return (await service.repoRoot(dir.path))!;
    }

    test('changedFilesSince', () async {
      final root = await twoCommits();
      write(dir, 'b.txt', 'b1\nb2\n');
      write(dir, 'new.txt', 'n\n');
      final base = (await service.resolveBase(
          root, const ReviewRange.lastCommits(1)))!;
      expect(base, isNot(emptyTree));
      final changes = await service.changedFilesSince(root, base);
      final byPath = {for (final c in changes) c.path: c};
      expect(byPath.keys.toList(), ['a.txt', 'b.txt', 'new.txt']);
      expect(byPath['new.txt']!.kind, ChangeKind.untracked);

      final head = await service.changedFilesSince(root, 'HEAD');
      expect(head.map((c) => c.path), ['b.txt', 'new.txt']);

      final d = parseUnifiedDiff(await service.diffFor(
          root, byPath['a.txt']!,
          hasHead: true, base: base));
      expect(d.additions, 1);
    });

    test('resolveBase', () async {
      final root = await twoCommits();
      expect(await service.resolveBase(root, const ReviewRange.uncommitted()),
          'HEAD');
      expect(await service.resolveBase(root, const ReviewRange.lastCommits(5)),
          emptyTree);
      git(dir, ['checkout', '-q', '-b', 'feature']);
      write(dir, 'f.txt', 'f\n');
      git(dir, ['add', '.']);
      git(dir, ['commit', '-q', '-m', 'feat']);
      final mb = Process.runSync('git', ['merge-base', 'HEAD', 'main'],
              workingDirectory: dir.path)
          .stdout
          .toString()
          .trim();
      expect(await service.resolveBase(root, const ReviewRange.sinceBranch('main')),
          mb);
      expect(
          await service.resolveBase(root, const ReviewRange.sinceBranch('nope')),
          isNull);
      expect(await service.defaultBranchCandidates(root), ['main']);
      final commits = await service.commitsInRange(root, mb);
      expect(commits.map((c) => c.subject), ['feat']);
      final all = await service.commitsInRange(root, emptyTree);
      expect(all.map((c) => c.subject), ['feat', 'second', 'first']);
    });

    test('defaultBranchCandidates excludes current', () async {
      final root = await twoCommits();
      expect(await service.defaultBranchCandidates(root), isEmpty);
    });
  });
}
