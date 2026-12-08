import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ma/git/changed_file.dart';
import 'package:ma/git/diff_parser.dart';
import 'package:ma/git/git_service.dart';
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
}
