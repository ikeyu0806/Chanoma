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

  factory ReviewComment.fromJson(Map<String, dynamic> json) {
    final side = json['side'];
    return ReviewComment(
      id: json['id'] as String,
      path: json['path'] as String,
      side: side == 'new'
          ? CommentSide.newSide
          : side == 'old'
          ? CommentSide.oldSide
          : null,
      line: json['line'] as int?,
      lineText: json['lineText'] as String?,
      body: json['body'] as String,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'path': path,
    'side': switch (side) {
      CommentSide.newSide => 'new',
      CommentSide.oldSide => 'old',
      null => null,
    },
    'line': line,
    'lineText': lineText,
    'body': body,
  };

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
