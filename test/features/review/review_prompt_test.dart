import 'package:flutter_test/flutter_test.dart';
import 'package:ma/features/review/review_comment.dart';
import 'package:ma/features/review/review_prompt.dart';

void main() {
  test('empty list yields empty string', () {
    expect(buildReviewPrompt(const []), '');
  });

  test('formats comments exactly', () {
    final out = buildReviewPrompt(const [
      ReviewComment(id: 'c1', path: 'app.py', body: '全体的に見直して'),
      ReviewComment(
        id: 'c2',
        path: 'app.py',
        side: CommentSide.newSide,
        line: 3,
        lineText: '    return f"hello {name}"',
        body: 'f文字列は不要',
      ),
      ReviewComment(
        id: 'c3',
        path: 'app.py',
        side: CommentSide.oldSide,
        line: 3,
        lineText: 'return "hi " + name',
        body: '1行目\n2行目',
      ),
      ReviewComment(id: 'c4', path: 'b.py', body: 'a\nb'),
    ]);
    expect(out, '''Please address the following review notes.

## app.py

- Whole file: 全体的に見直して

- `app.py:3`
  > return f"hello {name}"

  f文字列は不要

- `app.py` removed line (old line 3)
  > return "hi " + name

  1行目
  2行目

## b.py

- Whole file: a
  b
''');
  });
}
