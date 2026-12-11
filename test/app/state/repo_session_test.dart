import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ma/app/state/app_state_store.dart';
import 'package:ma/features/review/review_controller.dart';
import 'package:ma/app/state/repo_session.dart';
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

void main() {
  late Directory repo;
  late Directory state;
  late AppStateStore store;
  late RepoSessions sessions;

  setUp(() {
    repo = Directory.systemTemp.createTempSync('ma_session_repo_');
    state = Directory.systemTemp.createTempSync('ma_session_state_');
    git(repo, ['init', '-q']);
    File(p.join(repo.path, 'a.txt')).writeAsStringSync('a\n');
    git(repo, ['add', '.']);
    git(repo, ['commit', '-q', '-m', 'init']);
    File(p.join(repo.path, 'a.txt')).writeAsStringSync('a\nA2\n');
    Directory(p.join(repo.path, 'sub')).createSync();
    store = AppStateStore(baseDir: state);
    sessions = RepoSessions(store);
  });

  tearDown(() {
    repo.deleteSync(recursive: true);
    state.deleteSync(recursive: true);
  });

  test('two panes on one repo share one session', () async {
    final a = await sessions.acquire(repo.path);
    // A subfolder of the repo is the same repository.
    final b = await sessions.acquire(p.join(repo.path, 'sub'));
    expect(identical(a, b), isTrue);
    expect(a.refs, 2);
    sessions.release(a);
    expect(sessions.openCount, 1);
    sessions.release(b);
    expect(sessions.openCount, 0);
  });

  test('a reviewed mark and a note made in one pane show in the other', () async {
    final sa = await sessions.acquire(repo.path);
    final sb = await sessions.acquire(repo.path);
    final ca = ReviewController();
    final cb = ReviewController();
    await ca.open(repo.path, marks: sa.marks);
    await cb.open(repo.path, marks: sb.marks);
    var notified = 0;
    cb.addListener(() => notified++);

    expect(cb.isReviewed('a.txt'), isFalse);
    ca.toggleReviewed('a.txt');
    expect(cb.isReviewed('a.txt'), isTrue);
    expect(notified, greaterThan(0));

    sa.comments.add(path: 'a.txt', body: 'look here');
    expect(sb.comments.count, 1);

    // Pane B refreshing must not drop the mark made in pane A.
    await cb.refresh();
    expect(ca.isReviewed('a.txt'), isTrue);

    ca.dispose();
    cb.dispose();
    sessions.release(sa);
    sessions.release(sb);
  });

  test('saves once, with both panes\' changes, and restores them', () async {
    final sa = await sessions.acquire(repo.path);
    final sb = await sessions.acquire(repo.path);
    final ca = ReviewController();
    await ca.open(repo.path, marks: sa.marks);
    ca.toggleReviewed('a.txt');
    sb.comments.add(path: 'a.txt', body: 'from pane b');
    sessions.release(sa);
    sessions.release(sb); // last release flushes
    ca.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 200));

    final again = await RepoSessions(store).acquire(repo.path);
    expect(again.marks.hashes.keys, ['a.txt']);
    expect(again.comments.all.single.body, 'from pane b');
  });
}
