import 'dart:convert';
import 'dart:io';

import 'changed_file.dart';

const String _emptyTree = '4b825dc642cb6eb9a060e54bf8d69288fbee4904';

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

  Future<String> diffFor(
    String root,
    ChangedFile file, {
    required bool hasHead,
  }) async {
    try {
      final List<String> args;
      if (file.kind == ChangeKind.untracked) {
        args = [
          'diff', '--no-color', '--no-ext-diff', '--no-index', '--',
          '/dev/null', file.path,
        ];
      } else {
        final base = hasHead ? 'HEAD' : _emptyTree;
        final paths = file.kind == ChangeKind.renamed && file.oldPath != null
            ? [file.oldPath!, file.path]
            : [file.path];
        args = ['diff', '--no-color', '--no-ext-diff', '-M', base, '--', ...paths];
      }
      final r = await _run(args, root);
      if (r.exitCode != 0 && r.exitCode != 1) return '';
      return r.stdout as String;
    } on ProcessException {
      return '';
    }
  }
}
