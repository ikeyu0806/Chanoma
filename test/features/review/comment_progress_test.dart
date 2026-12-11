import 'package:flutter_test/flutter_test.dart';
import 'package:ma/features/review/comment_progress.dart';
import 'package:ma/features/review/review_comment.dart';

ReviewComment _c(CommentStatus status, {String? hash}) => ReviewComment(
  id: 'c1',
  path: 'a',
  body: 'x',
  status: status,
  sentFileHash: hash,
);

void main() {
  test('derives the four states', () {
    expect(commentStateOf(_c(CommentStatus.open), 'h'), CommentState.unsent);
    expect(
      commentStateOf(_c(CommentStatus.resolved, hash: 'h'), 'h2'),
      CommentState.resolved,
    );
    expect(
      commentStateOf(_c(CommentStatus.sent, hash: 'h'), 'h'),
      CommentState.waiting,
    );
    expect(
      commentStateOf(_c(CommentStatus.sent, hash: 'h'), 'h2'),
      CommentState.addressed,
    );
  });

  test('path no longer changed counts as addressed', () {
    expect(
      commentStateOf(_c(CommentStatus.sent, hash: 'h'), null),
      CommentState.addressed,
    );
  });

  test('labels', () {
    expect(commentStateLabel(CommentState.unsent), 'unsent');
    expect(commentStateLabel(CommentState.waiting), 'waiting');
    expect(commentStateLabel(CommentState.addressed), 'addressed');
    expect(commentStateLabel(CommentState.resolved), 'resolved');
  });
}
