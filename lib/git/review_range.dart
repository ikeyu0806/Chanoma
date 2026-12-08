enum ReviewRangeKind { uncommitted, lastCommits, sinceBranch }

class ReviewRange {
  const ReviewRange.uncommitted()
      : kind = ReviewRangeKind.uncommitted,
        count = 0,
        branch = null;
  const ReviewRange.lastCommits(this.count)
      : kind = ReviewRangeKind.lastCommits,
        branch = null;
  const ReviewRange.sinceBranch(this.branch)
      : kind = ReviewRangeKind.sinceBranch,
        count = 0;

  final ReviewRangeKind kind;
  final int count;
  final String? branch;

  String get label {
    switch (kind) {
      case ReviewRangeKind.uncommitted:
        return 'uncommitted';
      case ReviewRangeKind.lastCommits:
        return 'last $count ${count == 1 ? 'commit' : 'commits'}';
      case ReviewRangeKind.sinceBranch:
        return 'since $branch';
    }
  }

  Map<String, dynamic> toJson() {
    switch (kind) {
      case ReviewRangeKind.uncommitted:
        return {'kind': 'uncommitted'};
      case ReviewRangeKind.lastCommits:
        return {'kind': 'lastCommits', 'count': count};
      case ReviewRangeKind.sinceBranch:
        return {'kind': 'sinceBranch', 'branch': branch};
    }
  }

  factory ReviewRange.fromJson(Map<String, dynamic> json) {
    switch (json['kind']) {
      case 'lastCommits':
        final n = json['count'];
        if (n is int && n > 0) return ReviewRange.lastCommits(n);
      case 'sinceBranch':
        final b = json['branch'];
        if (b is String && b.isNotEmpty) return ReviewRange.sinceBranch(b);
    }
    return const ReviewRange.uncommitted();
  }

  @override
  bool operator ==(Object other) =>
      other is ReviewRange &&
      other.kind == kind &&
      other.count == count &&
      other.branch == branch;

  @override
  int get hashCode => Object.hash(kind, count, branch);
}

class CommitInfo {
  const CommitInfo({
    required this.shortHash,
    required this.subject,
    required this.author,
    required this.relativeDate,
  });

  final String shortHash;
  final String subject;
  final String author;
  final String relativeDate;
}
