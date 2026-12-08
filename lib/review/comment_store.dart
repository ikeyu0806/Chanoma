import 'package:flutter/foundation.dart';

import 'review_comment.dart';

class CommentStore extends ChangeNotifier {
  final List<ReviewComment> _items = [];
  int _counter = 0;

  static int _compare(
    MapEntry<int, ReviewComment> a,
    MapEntry<int, ReviewComment> b,
  ) {
    final x = a.value;
    final y = b.value;
    final byPath = x.path.compareTo(y.path);
    if (byPath != 0) return byPath;
    if (x.isFileLevel != y.isFileLevel) return x.isFileLevel ? -1 : 1;
    if (!x.isFileLevel) {
      final byLine = x.line!.compareTo(y.line!);
      if (byLine != 0) return byLine;
      if (x.side != y.side) return x.side == CommentSide.oldSide ? -1 : 1;
    }
    return a.key.compareTo(b.key);
  }

  List<ReviewComment> _sorted(Iterable<ReviewComment> source) {
    final entries = source.toList().asMap().entries.toList()..sort(_compare);
    return [for (final e in entries) e.value];
  }

  List<ReviewComment> get all => _sorted(_items);

  List<ReviewComment> forPath(String path) =>
      _sorted(_items.where((c) => c.path == path));

  int countFor(String path) => _items.where((c) => c.path == path).length;

  int get count => _items.length;

  List<ReviewComment> get unsent =>
      _sorted(_items.where((c) => c.status == CommentStatus.open));

  void markSent(Iterable<String> ids, String? Function(String path) fileHashOf) {
    final wanted = ids.toSet();
    final now = DateTime.now();
    var changed = false;
    for (var i = 0; i < _items.length; i++) {
      final c = _items[i];
      if (!wanted.contains(c.id)) continue;
      _items[i] = c.copyWith(
        status: CommentStatus.sent,
        sentAt: now,
        sentFileHash: fileHashOf(c.path),
      );
      changed = true;
    }
    if (changed) notifyListeners();
  }

  void setResolved(String id, bool resolved) {
    final i = _items.indexWhere((c) => c.id == id);
    if (i < 0) return;
    final c = _items[i];
    _items[i] = c.copyWith(
      status: resolved
          ? CommentStatus.resolved
          : (c.sentAt != null ? CommentStatus.sent : CommentStatus.open),
    );
    notifyListeners();
  }

  ReviewComment add({
    required String path,
    CommentSide? side,
    int? line,
    String? lineText,
    required String body,
  }) {
    _counter++;
    final comment = ReviewComment(
      id: 'c$_counter',
      path: path,
      side: side,
      line: line,
      lineText: lineText,
      body: body.trim(),
    );
    _items.add(comment);
    notifyListeners();
    return comment;
  }

  void update(String id, String body) {
    final i = _items.indexWhere((c) => c.id == id);
    if (i < 0) return;
    _items[i] = _items[i].copyWith(body: body.trim());
    notifyListeners();
  }

  void remove(String id) {
    final before = _items.length;
    _items.removeWhere((c) => c.id == id);
    if (_items.length != before) notifyListeners();
  }

  void replaceAll(List<ReviewComment> comments) {
    _items
      ..clear()
      ..addAll(comments);
    var max = 0;
    for (final c in comments) {
      final n = int.tryParse(c.id.replaceFirst(RegExp(r'^\D+'), ''));
      if (n != null && n > max) max = n;
    }
    _counter = max;
    notifyListeners();
  }

  void clear() {
    if (_items.isEmpty) return;
    _items.clear();
    notifyListeners();
  }
}
