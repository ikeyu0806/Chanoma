import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../git/changed_file.dart';
import '../git/diff_parser.dart';
import '../git/git_service.dart';

class ReviewController extends ChangeNotifier {
  ReviewController({GitService? git}) : _git = git ?? GitService();

  final GitService _git;

  String? _repoRoot;
  bool _isRepo = false;
  bool _isRefreshing = false;
  bool _pending = false;
  int _generation = 0;
  List<ChangedFile> _changes = const [];
  String? _selectedPath;
  ParsedDiff? _selectedDiff;

  final Map<String, String> _rawDiffs = {};
  final Map<String, ParsedDiff> _parsed = {};
  final Map<String, int> _reviewedHash = {};

  String? get repoRoot => _repoRoot;
  bool get isRepo => _isRepo;
  bool get isRefreshing => _isRefreshing;
  List<ChangedFile> get changes => _changes;
  String? get selectedPath => _selectedPath;
  ParsedDiff? get selectedDiff => _selectedDiff;

  int additionsOf(String path) => _parsed[path]?.additions ?? 0;
  int deletionsOf(String path) => _parsed[path]?.deletions ?? 0;

  bool isReviewed(String path) {
    final h = _reviewedHash[path];
    return h != null && h == _rawDiffs[path]?.hashCode;
  }

  int get reviewedCount => _changes.where((c) => isReviewed(c.path)).length;
  int get totalCount => _changes.length;
  double get progress => totalCount == 0 ? 0 : reviewedCount / totalCount;

  Future<void> open(String folder) async {
    _generation++;
    _repoRoot = null;
    _isRepo = false;
    _isRefreshing = false;
    _pending = false;
    _changes = const [];
    _selectedPath = null;
    _selectedDiff = null;
    _rawDiffs.clear();
    _parsed.clear();
    _reviewedHash.clear();
    final gen = _generation;
    final root = await _git.repoRoot(folder);
    if (gen != _generation) return;
    _repoRoot = root;
    _isRepo = root != null;
    notifyListeners();
    if (_isRepo) await refresh();
  }

  Future<void> refresh() async {
    if (_repoRoot == null) return;
    if (_isRefreshing) {
      _pending = true;
      return;
    }
    final gen = _generation;
    _isRefreshing = true;
    do {
      _pending = false;
      await _refreshOnce(gen);
      if (gen != _generation) return;
    } while (_pending);
    _isRefreshing = false;
    notifyListeners();
  }

  Future<void> _refreshOnce(int gen) async {
    final root = _repoRoot;
    if (root == null) return;
    final head = await _git.hasHead(root);
    final changes = await _git.changedFiles(root);
    final rawDiffs = <String, String>{};
    final parsed = <String, ParsedDiff>{};
    final targets = changes.take(300).toList();
    for (var i = 0; i < targets.length; i += 8) {
      final chunk = targets.skip(i).take(8).toList();
      final results = await Future.wait(
        chunk.map((f) => _git.diffFor(root, f, hasHead: head)),
      );
      for (var j = 0; j < chunk.length; j++) {
        rawDiffs[chunk[j].path] = results[j];
        parsed[chunk[j].path] = parseUnifiedDiff(results[j]);
      }
    }
    if (gen != _generation) return;

    _changes = changes;
    _rawDiffs
      ..clear()
      ..addAll(rawDiffs);
    _parsed
      ..clear()
      ..addAll(parsed);
    final paths = changes.map((c) => c.path).toSet();
    _reviewedHash.removeWhere((path, _) => !paths.contains(path));

    if (_selectedPath == null || !paths.contains(_selectedPath)) {
      _selectedPath = null;
      for (final c in changes) {
        if (!isReviewed(c.path)) {
          _selectedPath = c.path;
          break;
        }
      }
      _selectedPath ??= changes.isEmpty ? null : changes.first.path;
    }
    _selectedDiff = _selectedPath == null ? null : _parsed[_selectedPath];
    notifyListeners();
  }

  void select(String path) {
    _selectedPath = path;
    _selectedDiff = _parsed[path] ?? ParsedDiff.empty;
    notifyListeners();
  }

  void toggleReviewed(String path) {
    if (isReviewed(path)) {
      _reviewedHash.remove(path);
    } else {
      final h = _rawDiffs[path]?.hashCode;
      if (h != null) _reviewedHash[path] = h;
    }
    notifyListeners();
  }

  void markReviewedAndNext() {
    final path = _selectedPath;
    if (path == null) return;
    final h = _rawDiffs[path]?.hashCode;
    if (h != null) _reviewedHash[path] = h;
    final index = _changes.indexWhere((c) => c.path == path);
    if (index >= 0) {
      for (var step = 1; step < _changes.length; step++) {
        final c = _changes[(index + step) % _changes.length];
        if (!isReviewed(c.path)) {
          _selectedPath = c.path;
          _selectedDiff = _parsed[c.path] ?? ParsedDiff.empty;
          break;
        }
      }
    }
    notifyListeners();
  }

  String absolutePath(String relative) => p.join(_repoRoot!, relative);
}
