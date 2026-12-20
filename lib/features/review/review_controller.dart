import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../../shared/git/changed_file.dart';
import '../../shared/git/diff_parser.dart';
import '../../shared/git/git_service.dart';
import '../../shared/git/review_range.dart';
import '../../shared/utils/stable_hash.dart';
import 'generated_files.dart';
import 'risk_detector.dart';

/// The "reviewed" marks of one repository (path -> hash of the reviewed
/// diff). Panes showing the same repository share one instance, so a mark
/// made in one pane shows up in the others and is saved once.
class ReviewedMarks extends ChangeNotifier {
  ReviewedMarks([Map<String, String> initial = const {}])
    : _hashes = Map.of(initial);

  final Map<String, String> _hashes;
  int _users = 0;

  Map<String, String> get hashes => Map.unmodifiable(_hashes);

  /// Number of controllers currently showing these marks.
  int get users => _users;

  void replace(Map<String, String> hashes) {
    _hashes
      ..clear()
      ..addAll(hashes);
    notifyListeners();
  }

  /// Tells every listener the marks changed.
  void touch() => notifyListeners();
}

class ReviewController extends ChangeNotifier {
  ReviewController({GitService? git, ReviewedMarks? marks})
    : _git = git ?? GitService(),
      _marks = marks ?? ReviewedMarks() {
    _attach(_marks);
  }

  final GitService _git;
  ReviewedMarks _marks;

  /// The marks this controller reads and writes.
  ReviewedMarks get marks => _marks;

  void _attach(ReviewedMarks marks) {
    marks._users++;
    marks.addListener(notifyListeners);
  }

  void _detach(ReviewedMarks marks) {
    marks._users--;
    marks.removeListener(notifyListeners);
  }

  @override
  void dispose() {
    // Refreshes still running drop their results instead of notifying.
    _generation++;
    _detach(_marks);
    super.dispose();
  }

  /// Called with the number of files newly marked as reviewed.
  void Function(int count)? onReviewed;

  String? _repoRoot;
  bool _isRepo = false;
  bool _isRefreshing = false;
  bool _pending = false;
  int _generation = 0;
  List<ChangedFile> _changes = const [];
  String? _selectedPath;
  ParsedDiff? _selectedDiff;
  ReviewRange _range = const ReviewRange.uncommitted();
  List<CommitInfo> _commits = const [];
  List<String> _branchCandidates = const [];
  String? _rangeError;

  final Map<String, String> _rawDiffs = {};
  final Map<String, ParsedDiff> _parsed = {};
  final Map<String, String> _diffHashes = {};
  final Map<String, List<RiskFlag>> _risks = {};
  Map<String, String> get _reviewedHash => _marks._hashes;
  String? _base;

  String? get repoRoot => _repoRoot;
  bool get isRepo => _isRepo;

  String? _branch;

  /// Checked-out branch of the repository, or null outside a repo.
  String? get branch => _branch;
  bool get isRefreshing => _isRefreshing;
  List<ChangedFile> get changes => _changes;
  String? get selectedPath => _selectedPath;
  ParsedDiff? get selectedDiff => _selectedDiff;
  ReviewRange get range => _range;
  List<CommitInfo> get commits => _commits;
  List<String> get branchCandidates => _branchCandidates;
  String? get rangeError => _rangeError;

  /// The parsed diff of a changed file, or null when it is not changed.
  ParsedDiff? diffOf(String path) => _parsed[path];

  int additionsOf(String path) => _parsed[path]?.additions ?? 0;
  int deletionsOf(String path) => _parsed[path]?.deletions ?? 0;

  /// Current stable hash of the file's raw diff, or null when the path is no
  /// longer changed.
  String? diffHashOf(String path) => _diffHashes[path];

  List<RiskFlag> risksOf(String path) => _risks[path] ?? const [];

  /// Number of files whose highest risk severity is high.
  int get highRiskCount => _changes
      .where((c) => maxSeverity(risksOf(c.path)) == RiskSeverity.high)
      .length;

  /// Number of files with any medium or high risk flag.
  int get riskFileCount => _changes.where((c) {
    final s = maxSeverity(risksOf(c.path));
    return s != null && s != RiskSeverity.low;
  }).length;

  bool isReviewed(String path) {
    final h = _reviewedHash[path];
    return h != null && h == _diffHashes[path];
  }

  Map<String, String> get reviewedHashes => Map.unmodifiable(_reviewedHash);

  void restoreReviewed(Map<String, String> hashes) => _marks.replace(hashes);

  int get reviewedCount => _changes.where((c) => isReviewed(c.path)).length;
  int get totalCount => _changes.length;
  double get progress => totalCount == 0 ? 0 : reviewedCount / totalCount;

  /// Opens [folder]. With [marks], the reviewed marks are shared with other
  /// controllers; otherwise a fresh set seeded from [reviewed] is used.
  Future<void> open(
    String folder, {
    Map<String, String> reviewed = const {},
    ReviewedMarks? marks,
    ReviewRange range = const ReviewRange.uncommitted(),
  }) async {
    final next = marks ?? ReviewedMarks(reviewed);
    if (!identical(next, _marks)) {
      _detach(_marks);
      _marks = next;
      _attach(next);
    }
    _clear(range);
    final gen = _generation;
    final root = await _git.repoRoot(folder);
    if (gen != _generation) return;
    _repoRoot = root;
    _isRepo = root != null;
    if (root != null) {
      final candidates = await _git.defaultBranchCandidates(root);
      if (gen != _generation) return;
      _branchCandidates = candidates;
      final branch = await _git.currentBranch(root);
      if (gen != _generation) return;
      _branch = branch;
    }
    notifyListeners();
    if (_isRepo) await refresh();
  }

  /// Shows no folder: no repository, no changes, marks shared with no one.
  void close() {
    if (_marks.users > 1) {
      _detach(_marks);
      _marks = ReviewedMarks();
      _attach(_marks);
    }
    _clear(const ReviewRange.uncommitted());
    notifyListeners();
  }

  void _clear(ReviewRange range) {
    _generation++;
    _range = range;
    _commits = const [];
    _branchCandidates = const [];
    _rangeError = null;
    _repoRoot = null;
    _isRepo = false;
    _branch = null;
    _isRefreshing = false;
    _pending = false;
    _changes = const [];
    _selectedPath = null;
    _selectedDiff = null;
    _rawDiffs.clear();
    _parsed.clear();
    _diffHashes.clear();
    _risks.clear();
    _base = null;
  }

  Future<void> setRange(ReviewRange r) async {
    _range = r;
    _selectedPath = null;
    _selectedDiff = null;
    notifyListeners();
    await refresh();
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
    final branch = await _git.currentBranch(root);
    if (gen == _generation) _branch = branch;
    final range = _range;
    final base = await _git.resolveBase(root, range);
    var changes = base == null
        ? const <ChangedFile>[]
        : await _git.changedFilesSince(root, base);
    changes = [...changes]
      ..sort((a, b) {
        final ga = isGeneratedPath(a.path);
        final gb = isGeneratedPath(b.path);
        if (ga != gb) return ga ? 1 : -1;
        return a.path.compareTo(b.path);
      });
    final commits = base == null || range.kind == ReviewRangeKind.uncommitted
        ? const <CommitInfo>[]
        : await _git.commitsInRange(root, base);
    final rawDiffs = <String, String>{};
    final parsed = <String, ParsedDiff>{};
    final targets = changes.take(300).toList();
    for (var i = 0; i < targets.length; i += 8) {
      final chunk = targets.skip(i).take(8).toList();
      final results = await Future.wait(
        chunk.map((f) => _git.diffFor(root, f, hasHead: head, base: base)),
      );
      for (var j = 0; j < chunk.length; j++) {
        rawDiffs[chunk[j].path] = results[j];
        parsed[chunk[j].path] = parseUnifiedDiff(results[j]);
      }
    }
    if (gen != _generation) return;

    final risks = <String, List<RiskFlag>>{
      for (final c in changes)
        c.path: detectRisks(c.path, c.kind, parsed[c.path] ?? ParsedDiff.empty),
    };
    int rank(ChangedFile c) {
      if (isGeneratedPath(c.path)) return 3;
      switch (maxSeverity(risks[c.path] ?? const [])) {
        case RiskSeverity.high:
          return 0;
        case RiskSeverity.medium:
          return 1;
        default:
          return 2;
      }
    }

    changes = [...changes]
      ..sort((a, b) {
        final ra = rank(a);
        final rb = rank(b);
        if (ra != rb) return ra.compareTo(rb);
        return a.path.compareTo(b.path);
      });

    _base = base;
    _risks
      ..clear()
      ..addAll(risks);
    _rangeError = base == null && range.kind == ReviewRangeKind.sinceBranch
        ? 'No common ancestor with branch ${range.branch}'
        : null;
    _commits = commits;
    _changes = changes;
    _rawDiffs
      ..clear()
      ..addAll(rawDiffs);
    _parsed
      ..clear()
      ..addAll(parsed);
    _diffHashes
      ..clear()
      ..addAll({for (final e in rawDiffs.entries) e.key: stableHash(e.value)});
    final paths = changes.map((c) => c.path).toSet();
    // Only prune when nobody else shares the marks: another pane may show a
    // different range, where these paths are still changed.
    if (_marks.users <= 1) {
      _reviewedHash.removeWhere((path, _) => !paths.contains(path));
    }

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

  void selectNext() => _selectOffset(1);

  void selectPrevious() => _selectOffset(-1);

  void _selectOffset(int delta) {
    if (_changes.isEmpty) return;
    final index = _changes.indexWhere((c) => c.path == _selectedPath);
    if (index < 0) {
      select(_changes.first.path);
      return;
    }
    final next = index + delta;
    if (next < 0 || next >= _changes.length) return;
    select(_changes[next].path);
  }

  void toggleReviewed(String path) {
    if (isReviewed(path)) {
      _reviewedHash.remove(path);
    } else {
      final h = _diffHashes[path];
      if (h != null) {
        _reviewedHash[path] = h;
        onReviewed?.call(1);
      }
    }
    _marks.touch();
  }

  void markAllGeneratedReviewed() {
    var newly = 0;
    for (final c in _changes) {
      if (!isGeneratedPath(c.path)) continue;
      final h = _diffHashes[c.path];
      if (h == null) continue;
      if (!isReviewed(c.path)) newly++;
      _reviewedHash[c.path] = h;
    }
    if (newly > 0) onReviewed?.call(newly);
    _marks.touch();
  }

  void markReviewedAndNext() {
    final path = _selectedPath;
    if (path == null) return;
    final h = _diffHashes[path];
    if (h != null) {
      final already = isReviewed(path);
      _reviewedHash[path] = h;
      if (!already) onReviewed?.call(1);
    }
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
    _marks.touch();
  }

  /// The file's content on the base side of the current range ('' when it did
  /// not exist there).
  Future<String> oldContentOf(String path) async {
    final root = _repoRoot;
    final base = _base;
    if (root == null || base == null || base == emptyTreeRevision) return '';
    ChangedFile? file;
    for (final c in _changes) {
      if (c.path == path) file = c;
    }
    if (file != null &&
        (file.kind == ChangeKind.added || file.kind == ChangeKind.untracked)) {
      return '';
    }
    final oldPath = file?.kind == ChangeKind.renamed
        ? (file!.oldPath ?? path)
        : path;
    return await _git.showFile(root, base, oldPath) ?? '';
  }

  /// The file's current working-tree content ('' when deleted or unreadable).
  Future<String> newContentOf(String path) async {
    final root = _repoRoot;
    if (root == null) return '';
    for (final c in _changes) {
      if (c.path == path && c.kind == ChangeKind.deleted) return '';
    }
    try {
      return await File(p.join(root, path)).readAsString();
    } catch (_) {
      return '';
    }
  }

  String absolutePath(String relative) => p.join(_repoRoot!, relative);
}
