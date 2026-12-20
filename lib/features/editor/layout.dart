import 'dart:ui' show Rect;

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

/// How a split lays out its two children.
///
/// [horizontal] puts them side by side (first on the left); [vertical] stacks
/// them (first on top).
enum SplitAxis { horizontal, vertical }

enum GroupDirection { left, right, up, down }

const double kMinSplitRatio = 0.15;
const double kMaxSplitRatio = 0.85;

double clampRatio(double r) => r.clamp(kMinSplitRatio, kMaxSplitRatio);

/// What an editor shows: the diff of a changed file (path relative to the
/// repository) or a plain file (absolute path).
enum EditorKind { diff, file }

/// One open editor (a tab of an editor group).
class EditorTab {
  EditorTab({
    required this.id,
    required this.kind,
    required this.path,
    this.pinned = false,
  });

  final String id;
  final EditorKind kind;
  final String path;

  /// An unpinned tab is a preview: the next preview replaces it.
  bool pinned;

  bool get isPreview => !pinned;
  String get basename => p.basename(path);

  Map<String, Object?> toJson() => {
    'id': id,
    'kind': kind.name,
    'path': path,
    'pinned': pinned,
  };

  static EditorTab? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final path = json['path'];
    if (id is! String || path is! String || path.isEmpty) return null;
    final kind = EditorKind.values
        .where((k) => k.name == json['kind'])
        .firstOrNull;
    if (kind == null) return null;
    return EditorTab(
      id: id,
      kind: kind,
      path: path,
      pinned: json['pinned'] == true,
    );
  }
}

/// A short directory hint for [tab] when another tab of [all] has the same
/// file name but a different path, else null.
String? editorHint(EditorTab tab, Iterable<EditorTab> all) {
  final clash = all.any(
    (o) => o.id != tab.id && o.basename == tab.basename && o.path != tab.path,
  );
  if (!clash) return null;
  final parts = p.split(p.dirname(tab.path));
  final tail = parts.where((s) => s != '.' && s != '/' && s.isNotEmpty);
  final list = tail.toList();
  if (list.isEmpty) return '.';
  return list.sublist(list.length > 2 ? list.length - 2 : 0).join('/');
}

sealed class GroupNode {
  const GroupNode();

  Iterable<EditorGroup> get groups;

  Map<String, Object?> toJson();

  static GroupNode? fromJson(Object? json) {
    if (json is! Map) return null;
    switch (json['type']) {
      case 'group':
        final id = json['id'];
        if (id is! String) return null;
        final raw = json['editors'];
        final editors = <EditorTab>[
          if (raw is List)
            for (final e in raw) ?EditorTab.fromJson(e),
        ];
        final active = json['active'];
        return EditorGroup(
          id,
          editors: editors,
          activeId: editors.any((e) => e.id == active)
              ? active as String
              : (editors.isEmpty ? null : editors.first.id),
        );
      case 'split':
        final first = fromJson(json['first']);
        final second = fromJson(json['second']);
        if (first == null || second == null) return null;
        final ratio = json['ratio'];
        return GroupSplit(
          json['axis'] == 'v' ? SplitAxis.vertical : SplitAxis.horizontal,
          ratio is num ? clampRatio(ratio.toDouble()) : 0.5,
          first,
          second,
        );
    }
    return null;
  }
}

/// An editor group: a tab bar's worth of editors, one of them active.
class EditorGroup extends GroupNode {
  EditorGroup(this.id, {List<EditorTab>? editors, this.activeId})
    : editors = editors ?? [];

  final String id;
  final List<EditorTab> editors;
  String? activeId;

  @override
  Iterable<EditorGroup> get groups => [this];

  EditorTab? get active {
    for (final e in editors) {
      if (e.id == activeId) return e;
    }
    return null;
  }

  int get activeIndex => editors.indexWhere((e) => e.id == activeId);

  EditorTab? find(EditorKind kind, String path) {
    for (final e in editors) {
      if (e.kind == kind && e.path == path) return e;
    }
    return null;
  }

  EditorTab? get preview {
    for (final e in editors) {
      if (e.isPreview) return e;
    }
    return null;
  }

  @override
  Map<String, Object?> toJson() => {
    'type': 'group',
    'id': id,
    if (activeId != null) 'active': activeId,
    'editors': [for (final e in editors) e.toJson()],
  };
}

class GroupSplit extends GroupNode {
  GroupSplit(this.axis, this.ratio, this.first, this.second);

  final SplitAxis axis;

  /// Share of the space given to [first]. Mutable so dragging is cheap.
  double ratio;
  final GroupNode first;
  final GroupNode second;

  @override
  Iterable<EditorGroup> get groups sync* {
    yield* first.groups;
    yield* second.groups;
  }

  @override
  Map<String, Object?> toJson() => {
    'type': 'split',
    'axis': axis == SplitAxis.vertical ? 'v' : 'h',
    'ratio': ratio,
    'first': first.toJson(),
    'second': second.toJson(),
  };
}

/// What was closed, so it can be reopened.
class ClosedEditor {
  const ClosedEditor({
    required this.kind,
    required this.path,
    required this.pinned,
    required this.groupId,
    required this.index,
  });

  final EditorKind kind;
  final String path;
  final bool pinned;
  final String groupId;
  final int index;
}

/// The editor area of a window: editor groups in a split tree.
class EditorLayout extends ChangeNotifier {
  EditorLayout({GroupNode? root, String? activeGroupId, int nextId = 1})
    // ignore: prefer_initializing_formals
    : _nextId = nextId {
    final r = root ?? EditorGroup(_newId('g'));
    _root = r;
    for (final g in r.groups) {
      _bumpPast(g.id);
      for (final e in g.editors) {
        _bumpPast(e.id);
      }
    }
    _active = r.groups.any((g) => g.id == activeGroupId)
        ? activeGroupId!
        : r.groups.first.id;
  }

  late GroupNode _root;
  late String _active;
  int _nextId;
  final List<ClosedEditor> _closed = [];

  GroupNode get root => _root;
  String get activeGroupId => _active;
  List<EditorGroup> get groups => _root.groups.toList();
  bool get hasClosed => _closed.isNotEmpty;

  EditorGroup get activeGroup => groupById(_active) ?? groups.first;
  EditorTab? get activeEditor => activeGroup.active;

  /// Total number of open editors.
  int get editorCount => groups.fold(0, (n, g) => n + g.editors.length);

  EditorGroup? groupById(String id) {
    for (final g in _root.groups) {
      if (g.id == id) return g;
    }
    return null;
  }

  void _bumpPast(String id) {
    final n = int.tryParse(id.replaceFirst(RegExp(r'^\D+'), ''));
    if (n != null && n >= _nextId) _nextId = n + 1;
  }

  String _newId(String prefix) => '$prefix${_nextId++}';

  /// Replaces everything (a restored layout).
  void replaceWith(EditorLayout other) {
    _root = other._root;
    _active = other._active;
    _nextId = other._nextId;
    _closed.clear();
    notifyListeners();
  }

  /// One empty group, nothing remembered.
  void reset() => replaceWith(EditorLayout());

  // ---- Opening, activating, pinning ----

  /// Opens [path] in [groupId] (default: the active group) and focuses the
  /// group. A preview open replaces the group's preview tab; a normal open
  /// pins. An existing tab for the same file is activated instead.
  EditorTab open(
    EditorKind kind,
    String path, {
    bool preview = false,
    String? groupId,
  }) {
    final g = groupById(groupId ?? _active) ?? activeGroup;
    _active = g.id;
    var tab = g.find(kind, path);
    if (tab != null) {
      if (!preview) tab.pinned = true;
    } else {
      tab = EditorTab(
        id: _newId('e'),
        kind: kind,
        path: path,
        pinned: !preview,
      );
      final existing = preview ? g.preview : null;
      if (existing != null) {
        g.editors[g.editors.indexOf(existing)] = tab;
      } else {
        final at = g.activeIndex + 1;
        g.editors.insert(at.clamp(0, g.editors.length), tab);
      }
    }
    g.activeId = tab.id;
    notifyListeners();
    return tab;
  }

  void activate(String groupId, String editorId) {
    final g = groupById(groupId);
    if (g == null || !g.editors.any((e) => e.id == editorId)) return;
    if (g.activeId == editorId && _active == groupId) return;
    g.activeId = editorId;
    _active = groupId;
    notifyListeners();
  }

  void pin(String groupId, String editorId) {
    final tab = groupById(groupId)?.editors
        .where((e) => e.id == editorId)
        .firstOrNull;
    if (tab == null || tab.pinned) return;
    tab.pinned = true;
    notifyListeners();
  }

  /// Keeps (pins) the active editor of the active group.
  bool keepActive() {
    final tab = activeEditor;
    if (tab == null) return false;
    pin(_active, tab.id);
    return true;
  }

  void focusGroup(String groupId) {
    if (_active == groupId || groupById(groupId) == null) return;
    _active = groupId;
    notifyListeners();
  }

  /// Focuses the [index]th group (0-based, in layout order).
  bool focusGroupAt(int index) {
    final all = groups;
    if (index < 0 || index >= all.length) return false;
    focusGroup(all[index].id);
    return true;
  }

  /// Moves focus to the nearest group lying in [dir] of the active one,
  /// judged by the measured [rects]. Returns whether focus moved.
  bool focusDirection(GroupDirection dir, Map<String, Rect> rects) {
    final from = rects[_active];
    if (from == null) return false;
    String? best;
    var bestScore = double.infinity;
    for (final g in _root.groups) {
      if (g.id == _active) continue;
      final r = rects[g.id];
      if (r == null) continue;
      final double gap;
      final double overlap;
      switch (dir) {
        case GroupDirection.left:
          gap = from.left - r.right;
          overlap = _overlap(from.top, from.bottom, r.top, r.bottom);
        case GroupDirection.right:
          gap = r.left - from.right;
          overlap = _overlap(from.top, from.bottom, r.top, r.bottom);
        case GroupDirection.up:
          gap = from.top - r.bottom;
          overlap = _overlap(from.left, from.right, r.left, r.right);
        case GroupDirection.down:
          gap = r.top - from.bottom;
          overlap = _overlap(from.left, from.right, r.left, r.right);
      }
      if (gap < -1 || overlap <= 0) continue;
      final score = gap.clamp(0, double.infinity) * 10000 - overlap;
      if (score < bestScore) {
        bestScore = score;
        best = g.id;
      }
    }
    if (best == null) return false;
    _active = best;
    notifyListeners();
    return true;
  }

  static double _overlap(double a0, double a1, double b0, double b1) =>
      (a1 < b1 ? a1 : b1) - (a0 > b0 ? a0 : b0);

  /// Activates the next/previous editor of the active group (wrapping).
  bool stepEditor(int delta) {
    final g = activeGroup;
    if (g.editors.length < 2) return false;
    final i = g.activeIndex < 0 ? 0 : g.activeIndex;
    final n = g.editors.length;
    g.activeId = g.editors[(i + delta + n) % n].id;
    notifyListeners();
    return true;
  }

  /// Activates the [index]th editor (0-based) of the active group.
  bool activateAt(int index) {
    final g = activeGroup;
    if (index < 0 || index >= g.editors.length) return false;
    g.activeId = g.editors[index].id;
    notifyListeners();
    return true;
  }

  /// The file at [from] was saved as [to]: its editors show [to] instead.
  void replaceFile(String from, String to) {
    for (final g in groups) {
      for (var i = 0; i < g.editors.length; i++) {
        final old = g.editors[i];
        if (old.kind != EditorKind.file || old.path != from) continue;
        final tab = EditorTab(
          id: _newId('e'),
          kind: EditorKind.file,
          path: to,
          pinned: true,
        );
        g.editors[i] = tab;
        if (g.activeId == old.id) g.activeId = tab.id;
      }
    }
    forgetClosed(from);
    notifyListeners();
  }

  /// [path] is gone for good: it can't be reopened.
  void forgetClosed(String path) => _closed.removeWhere(
    (c) => c.kind == EditorKind.file && c.path == path,
  );

  /// Closed editors for which [test] is true can't be reopened.
  void forgetClosedWhere(bool Function(ClosedEditor c) test) =>
      _closed.removeWhere(test);

  // ---- Closing ----

  void _remember(EditorGroup g, EditorTab t, int index) {
    _closed.add(
      ClosedEditor(
        kind: t.kind,
        path: t.path,
        pinned: t.pinned,
        groupId: g.id,
        index: index,
      ),
    );
    if (_closed.length > 30) _closed.removeAt(0);
  }

  /// Closes an editor; its right neighbour (else left) becomes active. An
  /// emptied group closes too, unless it is the only one.
  bool close(String groupId, String editorId) {
    final g = groupById(groupId);
    if (g == null) return false;
    final i = g.editors.indexWhere((e) => e.id == editorId);
    if (i < 0) return false;
    final tab = g.editors.removeAt(i);
    _remember(g, tab, i);
    if (g.activeId == tab.id) {
      g.activeId = g.editors.isEmpty
          ? null
          : g.editors[i < g.editors.length ? i : g.editors.length - 1].id;
    }
    if (g.editors.isEmpty) _dropGroup(g.id);
    notifyListeners();
    return true;
  }

  bool closeActive() {
    final tab = activeEditor;
    return tab != null && close(_active, tab.id);
  }

  /// Closes every editor of a group (and the group, unless it is the last).
  bool closeGroupEditors(String groupId) {
    final g = groupById(groupId);
    if (g == null || g.editors.isEmpty) return false;
    for (var i = 0; i < g.editors.length; i++) {
      _remember(g, g.editors[i], i);
    }
    g.editors.clear();
    g.activeId = null;
    _dropGroup(g.id);
    notifyListeners();
    return true;
  }

  /// Closes every editor in every group, leaving one empty group.
  bool closeAll() {
    if (editorCount == 0 && groups.length == 1) return false;
    for (final g in groups) {
      for (var i = 0; i < g.editors.length; i++) {
        _remember(g, g.editors[i], i);
      }
    }
    _root = EditorGroup(_newId('g'));
    _active = (_root as EditorGroup).id;
    notifyListeners();
    return true;
  }

  /// Reopens the most recently closed editor. Returns false when none.
  bool reopenClosed() {
    if (_closed.isEmpty) return false;
    final c = _closed.removeLast();
    final g = groupById(c.groupId) ?? activeGroup;
    _active = g.id;
    final existing = g.find(c.kind, c.path);
    if (existing != null) {
      g.activeId = existing.id;
    } else {
      final tab = EditorTab(
        id: _newId('e'),
        kind: c.kind,
        path: c.path,
        pinned: c.pinned,
      );
      g.editors.insert(c.index.clamp(0, g.editors.length), tab);
      g.activeId = tab.id;
    }
    notifyListeners();
    return true;
  }

  /// Removes editors for which [keep] is false (no undo), and groups that
  /// end up empty while others remain.
  void prune(bool Function(EditorTab) keep) {
    var changed = false;
    for (final g in groups) {
      final before = g.editors.length;
      g.editors.removeWhere((e) => !keep(e));
      if (g.editors.length != before) {
        changed = true;
        if (g.active == null) {
          g.activeId = g.editors.isEmpty ? null : g.editors.first.id;
        }
      }
    }
    for (final g in groups) {
      if (g.editors.isEmpty) _dropGroup(g.id);
    }
    if (changed) notifyListeners();
  }

  /// Removes group [id] from the tree (its sibling takes its place) unless it
  /// is the only group.
  void _dropGroup(String id) {
    if (_root is EditorGroup) return;
    String? next;
    GroupNode remove(GroupNode n) {
      if (n is EditorGroup) return n;
      final s = n as GroupSplit;
      if (s.first is EditorGroup && (s.first as EditorGroup).id == id) {
        next = s.second.groups.first.id;
        return s.second;
      }
      if (s.second is EditorGroup && (s.second as EditorGroup).id == id) {
        next = s.first.groups.last.id;
        return s.first;
      }
      final first = remove(s.first);
      final second = remove(s.second);
      if (identical(first, s.first) && identical(second, s.second)) return s;
      return GroupSplit(s.axis, s.ratio, first, second);
    }

    _root = remove(_root);
    if (_active == id || groupById(_active) == null) {
      _active = next ?? _root.groups.first.id;
    }
  }

  // ---- Splitting ----

  /// Duplicates the active editor into a new group beside (right: [axis]
  /// horizontal) or below (vertical) the active group, and focuses it.
  EditorGroup split(SplitAxis axis) {
    final g = activeGroup;
    final created = EditorGroup(_newId('g'));
    final a = g.active;
    if (a != null) {
      final copy = EditorTab(
        id: _newId('e'),
        kind: a.kind,
        path: a.path,
        pinned: true,
      );
      created.editors.add(copy);
      created.activeId = copy.id;
    }
    _root = _replaceGroup(
      _root,
      g.id,
      (leaf) => GroupSplit(axis, 0.5, leaf, created),
    );
    _active = created.id;
    notifyListeners();
    return created;
  }

  void setRatio(GroupSplit split, double ratio) {
    final next = clampRatio(ratio);
    if (next == split.ratio) return;
    split.ratio = next;
    notifyListeners();
  }

  static GroupNode _replaceGroup(
    GroupNode node,
    String id,
    GroupNode Function(EditorGroup) fn,
  ) {
    if (node is EditorGroup) return node.id == id ? fn(node) : node;
    final s = node as GroupSplit;
    final first = _replaceGroup(s.first, id, fn);
    final second = _replaceGroup(s.second, id, fn);
    if (identical(first, s.first) && identical(second, s.second)) return s;
    return GroupSplit(s.axis, s.ratio, first, second);
  }

  // ---- Persistence ----

  Map<String, Object?> toJson() => {
    'version': 2,
    'active': _active,
    'nextId': _nextId,
    'root': _root.toJson(),
  };

  static EditorLayout? fromJson(Object? json) {
    if (json is! Map) return null;
    final root = GroupNode.fromJson(json['root']);
    if (root == null) return null;
    final active = json['active'];
    final nextId = json['nextId'];
    return EditorLayout(
      root: root,
      activeGroupId: active is String ? active : null,
      nextId: nextId is int ? nextId : 1,
    );
  }
}
