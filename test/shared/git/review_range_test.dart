import 'package:flutter_test/flutter_test.dart';
import 'package:ma/shared/git/review_range.dart';

void main() {
  test('labels', () {
    expect(const ReviewRange.uncommitted().label, 'uncommitted');
    expect(const ReviewRange.lastCommits(3).label, 'last 3 commits');
    expect(const ReviewRange.sinceBranch('main').label, 'since main');
  });

  test('json round-trip', () {
    for (final r in const [
      ReviewRange.uncommitted(),
      ReviewRange.lastCommits(5),
      ReviewRange.sinceBranch('develop'),
    ]) {
      expect(ReviewRange.fromJson(r.toJson()), r);
    }
    expect(ReviewRange.fromJson({'kind': 'bogus'}),
        const ReviewRange.uncommitted());
    expect(ReviewRange.fromJson({'kind': 'lastCommits', 'count': 'x'}),
        const ReviewRange.uncommitted());
  });

  test('equality', () {
    expect(const ReviewRange.lastCommits(1), const ReviewRange.lastCommits(1));
    expect(const ReviewRange.lastCommits(1) == const ReviewRange.lastCommits(3),
        isFalse);
    expect(const ReviewRange.lastCommits(1).hashCode,
        const ReviewRange.lastCommits(1).hashCode);
    expect(const ReviewRange.sinceBranch('a') == const ReviewRange.sinceBranch('b'),
        isFalse);
  });
}
