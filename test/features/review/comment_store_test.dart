import 'package:flutter_test/flutter_test.dart';
import 'package:ma/features/review/comment_store.dart';
import 'package:ma/features/review/review_comment.dart';

void main() {
  test('ordering, counts and mutations', () {
    final s = CommentStore();
    var notified = 0;
    s.addListener(() => notified++);
    s.add(path: 'b.dart', side: CommentSide.newSide, line: 1, body: ' b1 ');
    s.add(path: 'a.dart', side: CommentSide.newSide, line: 5, body: 'a5n');
    s.add(path: 'a.dart', side: CommentSide.oldSide, line: 5, body: 'a5o');
    s.add(path: 'a.dart', side: CommentSide.newSide, line: 2, body: 'a2');
    final file = s.add(path: 'a.dart', body: 'file');
    expect(notified, 5);
    expect(s.all.map((c) => c.body), ['file', 'a2', 'a5o', 'a5n', 'b1']);
    expect(file.id, 'c5');
    expect(s.forPath('a.dart').length, 4);
    expect(s.countFor('b.dart'), 1);
    expect(s.count, 5);

    s.update('c1', 'new');
    expect(s.forPath('b.dart').single.body, 'new');
    s.remove('c1');
    expect(s.count, 4);
    s.clear();
    expect(s.count, 0);
    expect(notified, 8);
  });

  test('replaceAll keeps ids unique', () {
    final s = CommentStore();
    s.replaceAll(const [
      ReviewComment(id: 'c3', path: 'a', body: 'x'),
      ReviewComment(id: 'c12', path: 'a', body: 'y'),
    ]);
    expect(s.count, 2);
    final added = s.add(path: 'a', body: 'z');
    expect(added.id, 'c13');
  });

  test('markSent, setResolved and unsent', () {
    final s = CommentStore();
    final a = s.add(path: 'a', line: 1, side: CommentSide.newSide, body: 'x');
    final b = s.add(path: 'b', body: 'y');
    expect(s.unsent.map((c) => c.id), [a.id, b.id]);
    s.markSent([a.id], (path) => 'hash-$path');
    final sent = s.all.firstWhere((c) => c.id == a.id);
    expect(sent.status, CommentStatus.sent);
    expect(sent.sentFileHash, 'hash-a');
    expect(sent.sentAt, isNotNull);
    expect(s.unsent.map((c) => c.id), [b.id]);

    s.setResolved(a.id, true);
    expect(s.all.firstWhere((c) => c.id == a.id).status,
        CommentStatus.resolved);
    s.setResolved(a.id, false);
    expect(s.all.firstWhere((c) => c.id == a.id).status, CommentStatus.sent);
    s.setResolved(b.id, true);
    s.setResolved(b.id, false);
    expect(s.all.firstWhere((c) => c.id == b.id).status, CommentStatus.open);
  });

  test('JSON round-trip with status and missing fields', () {
    final at = DateTime.utc(2026, 1, 2, 3, 4, 5);
    final c = ReviewComment(
      id: 'c1',
      path: 'a',
      body: 'x',
      status: CommentStatus.sent,
      sentAt: at,
      sentFileHash: 'h',
    );
    final back = ReviewComment.fromJson(c.toJson());
    expect(back.status, CommentStatus.sent);
    expect(back.sentAt, at);
    expect(back.sentFileHash, 'h');
    final old = ReviewComment.fromJson({'id': 'c2', 'path': 'a', 'body': 'y'});
    expect(old.status, CommentStatus.open);
    expect(old.sentAt, isNull);
    expect(old.sentFileHash, isNull);
    expect(
      ReviewComment.fromJson({...c.toJson(), 'status': 'resolved'}).status,
      CommentStatus.resolved,
    );
  });
}
