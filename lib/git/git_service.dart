import 'dart:convert';
import 'dart:io';

import 'changed_file.dart';
import 'review_range.dart';

const String _emptyTree = '4b825dc642cb6eb9a060e54bf8d69288fbee4904';

/// The revision used as the base when there is nothing to compare against.
const String emptyTreeRevision = _emptyTree;

class GitService {
  GitService({this.executable = 'git'});

  final String executable;

  Future<ProcessResult> _run(List<String> args, String workingDirectory) {
    return Process.run(
      executable,
      ['--no-optional-locks', '-c', 'core.quotepath=false', ...args],
      workingDirectory: workingDirectory,
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    );
  }

  Future<String?> repoRoot(String dir) async {
    try {
      final r = await _run(['rev-parse', '--show-toplevel'], dir);
      if (r.exitCode != 0) return null;
      final out = (r.stdout as String).trim();
      return out.isEmpty ? null : out;
    } on ProcessException {
      return null;
    }
  }

  Future<bool> hasHead(String root) async {
    try {
      final r = await _run(['rev-parse', '--verify', '--quiet', 'HEAD'], root);
      return r.exitCode == 0;
    } on ProcessException {
      return false;
    }
  }

  Future<List<ChangedFile>> changedFiles(String root) async {
    final ProcessResult r;
    try {
      r = await _run(
        ['status', '--porcelain=v1', '-z', '--untracked-files=all'],
        root,
      );
    } on ProcessException {
      return const [];
    }
    if (r.exitCode != 0) return const [];
    final fields = (r.stdout as String).split('\x00');
    final result = <ChangedFile>[];
    var i = 0;
    while (i < fields.length) {
      final entry = fields[i++];
      if (entry.length < 4) continue;
      final x = entry[0];
      final y = entry[1];
      final path = entry.substring(3);
      String? oldPath;
      if (x == 'R' || x == 'C' || y == 'R' || y == 'C') {
        if (i < fields.length) oldPath = fields[i++];
      }
      if (x == '!' && y == '!') continue;
      final ChangeKind kind;
      if (x == '?' && y == '?') {
        kind = ChangeKind.untracked;
      } else if (x == 'R' || y == 'R') {
        kind = ChangeKind.renamed;
      } else if (x == 'D' || y == 'D') {
        kind = ChangeKind.deleted;
      } else if (x == 'A') {
        kind = ChangeKind.added;
      } else {
        kind = ChangeKind.modified;
      }
      result.add(ChangedFile(path: path, kind: kind, oldPath: oldPath));
    }
    result.sort((a, b) => a.path.compareTo(b.path));
    return result;
  }

  /// The base revision to diff against for [range], or null when it cannot be
  /// resolved (e.g. no common ancestor with the chosen branch).
  Future<String?> resolveBase(String root, ReviewRange range) async {
    try {
      switch (range.kind) {
        case ReviewRangeKind.uncommitted:
          return await hasHead(root) ? 'HEAD' : _emptyTree;
        case ReviewRangeKind.lastCommits:
          final r = await _run(
            ['rev-parse', '--verify', '--quiet', 'HEAD~${range.count}'],
            root,
          );
          if (r.exitCode != 0) return _emptyTree;
          final out = (r.stdout as String).trim();
          return out.isEmpty ? _emptyTree : out;
        case ReviewRangeKind.sinceBranch:
          final r = await _run(['merge-base', 'HEAD', range.branch!], root);
          if (r.exitCode != 0) return null;
          final out = (r.stdout as String).trim();
          return out.isEmpty ? null : out;
      }
    } on ProcessException {
      return null;
    }
  }

  /// Name of the checked-out branch (`HEAD` when detached), or null when
  /// it can't be determined.
  Future<String?> currentBranch(String root) async {
    try {
      var r = await _run(['rev-parse', '--abbrev-ref', 'HEAD'], root);
      if (r.exitCode != 0) {
        // Fresh repository without commits.
        r = await _run(['symbolic-ref', '--short', '-q', 'HEAD'], root);
      }
      if (r.exitCode != 0) return null;
      final out = (r.stdout as String).trim();
      return out.isEmpty ? null : out;
    } on ProcessException {
      return null;
    }
  }

  Future<List<String>> defaultBranchCandidates(String root) async {
    try {
      final cur = await _run(['rev-parse', '--abbrev-ref', 'HEAD'], root);
      final current = cur.exitCode == 0 ? (cur.stdout as String).trim() : '';
      final result = <String>[];
      for (final b in const ['main', 'master', 'develop']) {
        if (b == current) continue;
        final r = await _run(
          ['rev-parse', '--verify', '--quiet', 'refs/heads/$b'],
          root,
        );
        if (r.exitCode == 0) result.add(b);
      }
      return result;
    } on ProcessException {
      return const [];
    }
  }

  Future<List<CommitInfo>> commitsInRange(String root, String base) async {
    try {
      final r = await _run([
        'log',
        '--format=%h%x00%s%x00%an%x00%ar',
        if (base == _emptyTree) 'HEAD' else '$base..HEAD',
      ], root);
      if (r.exitCode != 0) return const [];
      final result = <CommitInfo>[];
      for (final line in (r.stdout as String).split('\n')) {
        final parts = line.split('\x00');
        if (parts.length < 4) continue;
        result.add(CommitInfo(
          shortHash: parts[0],
          subject: parts[1],
          author: parts[2],
          relativeDate: parts[3],
        ));
      }
      return result;
    } on ProcessException {
      return const [];
    }
  }

  /// Files that differ between [base] and the working tree, plus untracked
  /// files.
  Future<List<ChangedFile>> changedFilesSince(String root, String base) async {
    final byPath = <String, ChangedFile>{};
    try {
      final r = await _run(
        ['diff', '--name-status', '-z', '-M', '--no-ext-diff', base],
        root,
      );
      if (r.exitCode == 0) {
        final f = (r.stdout as String).split('\x00');
        var i = 0;
        while (i < f.length) {
          final status = f[i++];
          if (status.isEmpty) continue;
          final letter = status[0];
          if (letter == 'R' || letter == 'C') {
            if (i + 1 >= f.length) break;
            final oldPath = f[i++];
            final path = f[i++];
            byPath[path] = ChangedFile(
              path: path,
              kind: letter == 'R' ? ChangeKind.renamed : ChangeKind.added,
              oldPath: letter == 'R' ? oldPath : null,
            );
          } else {
            if (i >= f.length) break;
            final path = f[i++];
            final ChangeKind kind;
            switch (letter) {
              case 'A':
                kind = ChangeKind.added;
              case 'D':
                kind = ChangeKind.deleted;
              default:
                kind = ChangeKind.modified;
            }
            byPath[path] = ChangedFile(path: path, kind: kind);
          }
        }
      }
      final u = await _run(
        ['ls-files', '--others', '--exclude-standard', '-z'],
        root,
      );
      if (u.exitCode == 0) {
        for (final path in (u.stdout as String).split('\x00')) {
          if (path.isEmpty) continue;
          byPath[path] = ChangedFile(path: path, kind: ChangeKind.untracked);
        }
      }
    } on ProcessException {
      return const [];
    }
    final result = byPath.values.toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    return result;
  }

  Future<String> diffFor(
    String root,
    ChangedFile file, {
    required bool hasHead,
    String? base,
  }) async {
    try {
      final List<String> args;
      if (file.kind == ChangeKind.untracked) {
        args = [
          'diff', '--no-color', '--no-ext-diff', '--no-index', '--',
          '/dev/null', file.path,
        ];
      } else {
        final diffBase = base ?? (hasHead ? 'HEAD' : _emptyTree);
        final paths = file.kind == ChangeKind.renamed && file.oldPath != null
            ? [file.oldPath!, file.path]
            : [file.path];
        args = ['diff', '--no-color', '--no-ext-diff', '-M', diffBase, '--', ...paths];
      }
      final r = await _run(args, root);
      if (r.exitCode != 0 && r.exitCode != 1) return '';
      return r.stdout as String;
    } on ProcessException {
      return '';
    }
  }

  /// Contents of [path] at [rev] (`git show rev:path`), or null on failure.
  Future<String?> showFile(String root, String rev, String path) async {
    try {
      final r = await _run(['show', '$rev:$path'], root);
      if (r.exitCode != 0) return null;
      return r.stdout as String;
    } on ProcessException {
      return null;
    }
  }
}
