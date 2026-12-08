enum CommentSide { newSide, oldSide }

enum CommentStatus { open, sent, resolved }

class ReviewComment {
  const ReviewComment({
    required this.id,
    required this.path,
    this.side,
    this.line,
    this.lineText,
    required this.body,
    this.status = CommentStatus.open,
    this.sentAt,
    this.sentFileHash,
  });

  final String id;
  final String path;
  final CommentSide? side;
  final int? line;
  final String? lineText;
  final String body;
  final CommentStatus status;
  final DateTime? sentAt;

  /// The file's diff hash at the time the comment was sent.
  final String? sentFileHash;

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
      status: switch (json['status']) {
        'sent' => CommentStatus.sent,
        'resolved' => CommentStatus.resolved,
        _ => CommentStatus.open,
      },
      sentAt: json['sentAt'] is String
          ? DateTime.tryParse(json['sentAt'] as String)
          : null,
      sentFileHash: json['sentFileHash'] as String?,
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
    'status': switch (status) {
      CommentStatus.open => 'open',
      CommentStatus.sent => 'sent',
      CommentStatus.resolved => 'resolved',
    },
    'sentAt': sentAt?.toIso8601String(),
    'sentFileHash': sentFileHash,
  };

  bool get isFileLevel => line == null;

  ReviewComment copyWith({
    String? body,
    CommentStatus? status,
    DateTime? sentAt,
    String? sentFileHash,
  }) => ReviewComment(
    id: id,
    path: path,
    side: side,
    line: line,
    lineText: lineText,
    body: body ?? this.body,
    status: status ?? this.status,
    sentAt: sentAt ?? this.sentAt,
    sentFileHash: sentFileHash ?? this.sentFileHash,
  );
}
