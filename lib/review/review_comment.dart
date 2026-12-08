enum CommentSide { newSide, oldSide }

class ReviewComment {
  const ReviewComment({
    required this.id,
    required this.path,
    this.side,
    this.line,
    this.lineText,
    required this.body,
  });

  final String id;
  final String path;
  final CommentSide? side;
  final int? line;
  final String? lineText;
  final String body;

  bool get isFileLevel => line == null;

  ReviewComment copyWith({String? body}) => ReviewComment(
        id: id,
        path: path,
        side: side,
        line: line,
        lineText: lineText,
        body: body ?? this.body,
      );
}
