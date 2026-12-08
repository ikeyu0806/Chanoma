enum ChangeKind { modified, added, deleted, renamed, untracked }

class ChangedFile {
  const ChangedFile({required this.path, required this.kind, this.oldPath});

  /// Relative to the repository root, '/' separated.
  final String path;
  final ChangeKind kind;

  /// Previous path, for renames.
  final String? oldPath;
}

String changeKindLabel(ChangeKind k) {
  switch (k) {
    case ChangeKind.modified:
      return 'M';
    case ChangeKind.added:
      return 'A';
    case ChangeKind.deleted:
      return 'D';
    case ChangeKind.renamed:
      return 'R';
    case ChangeKind.untracked:
      return 'U';
  }
}
