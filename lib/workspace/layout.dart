import 'dart:ui' show Rect;

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

/// How a split lays out its two children.
///
/// [horizontal] puts them side by side (first on the left); [vertical] stacks
/// them (first on top).
enum SplitAxis { horizontal, vertical }

enum PaneDirection { left, right, up, down }

const double kMinSplitRatio = 0.15;
const double kMaxSplitRatio = 0.85;
const double kResizeStep = 0.05;

double clampRatio(double r) => r.clamp(kMinSplitRatio, kMaxSplitRatio);

sealed class PaneNode {
  const PaneNode();

  Iterable<PaneLeaf> get leaves;

  Map<String, Object?> toJson();

  static PaneNode? fromJson(Object? json) {
    if (json is! Map) return null;
    switch (json['type']) {
      case 'leaf':
        final id = json['id'];
        if (id is! String) return null;
        final folder = json['folder'];
        return PaneLeaf(id, folder is String ? folder : null);
      case 'split':
        final first = fromJson(json['first']);
        final second = fromJson(json['second']);
        if (first == null || second == null) return null;
        final ratio = json['ratio'];
        return PaneSplit(
          json['axis'] == 'v' ? SplitAxis.vertical : SplitAxis.horizontal,
          ratio is num ? clampRatio(ratio.toDouble()) : 0.5,
          first,
          second,
        );
    }
    return null;
  }
}

class PaneLeaf extends PaneNode {
  const PaneLeaf(this.id, [this.folder]);

  final String id;

  /// Folder shown in this pane, or null for an empty pane.
  final String? folder;

  @override
  Iterable<PaneLeaf> get leaves => [this];

  PaneLeaf withFolder(String? folder) => PaneLeaf(id, folder);

  @override
  Map<String, Object?> toJson() => {
    'type': 'leaf',
    'id': id,
    if (folder != null) 'folder': folder,
  };
}

class PaneSplit extends PaneNode {
  PaneSplit(this.axis, this.ratio, this.first, this.second);

  final SplitAxis axis;

  /// Share of the space given to [first], within [kMinSplitRatio] and
  /// [kMaxSplitRatio]. Mutable so dragging a divider is cheap.
  double ratio;
  final PaneNode first;
  final PaneNode second;

  @override
  Iterable<PaneLeaf> get leaves sync* {
    yield* first.leaves;
    yield* second.leaves;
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

/// What [TabModel.closeLeaf] removed, so it can be reopened.
class ClosedPane {
  const ClosedPane({
    required this.tabId,
    required this.folder,
    required this.axis,
    required this.anchorLeafId,
    required this.wasFirst,
    required this.ratio,
  });

  final String tabId;
  final String? folder;
  final SplitAxis axis;

  /// A leaf of the sibling subtree the closed pane sat beside.
  final String anchorLeafId;
  final bool wasFirst;
  final double ratio;
}

class ClosedTab {
  const ClosedTab({
    required this.tab,
    required this.index,
    this.leftEmptyTab = false,
  });

  /// Closing it left a fresh empty tab in its place (it was the last one).
  final bool leftEmptyTab;

  final TabModel tab;
  final int index;
}

class TabModel {
  TabModel({
    required this.id,
    required this.root,
    required this.focusedLeafId,
    this.zoomed = false,
    this.customTitle,
  });

  final String id;
  PaneNode root;
  String focusedLeafId;
  bool zoomed;
  String? customTitle;

  List<PaneLeaf> get leaves => root.leaves.toList();

  PaneLeaf? leafById(String id) {
    for (final l in root.leaves) {
      if (l.id == id) return l;
    }
    return null;
  }

  PaneLeaf get focusedLeaf =>
      leafById(focusedLeafId) ?? root.leaves.first;

  /// The tab's label: its custom title, else the focused folder's name.
  String get title {
    final custom = customTitle;
    if (custom != null && custom.isNotEmpty) return custom;
    final folder = focusedLeaf.folder;
    if (folder == null) return 'new tab';
    final name = p.basename(folder);
    return name.isEmpty ? folder : name;
  }

  /// Splits the focused leaf; the new leaf (given [newId]) gets the same
  /// folder and focus. Returns it.
  PaneLeaf splitFocused(SplitAxis axis, String newId) {
    final target = focusedLeaf;
    final created = PaneLeaf(newId, target.folder);
    root = _replace(
      root,
      target.id,
      (leaf) => PaneSplit(axis, 0.5, leaf, created),
    );
    focusedLeafId = created.id;
    zoomed = false;
    return created;
  }

  /// Inserts a new leaf beside [anchorId] (used when reopening a pane).
  PaneLeaf insertBeside(
    String anchorId,
    SplitAxis axis,
    String newId,
    String? folder, {
    bool before = false,
    double ratio = 0.5,
  }) {
    final created = PaneLeaf(newId, folder);
    root = _replace(
      root,
      anchorId,
      (leaf) => before
          ? PaneSplit(axis, clampRatio(ratio), created, leaf)
          : PaneSplit(axis, clampRatio(1 - ratio), leaf, created),
    );
    focusedLeafId = created.id;
    zoomed = false;
    return created;
  }

  /// Removes a leaf; its sibling takes its place. Returns null when it is the
  /// only leaf (the caller closes the tab instead).
  ClosedPane? closeLeaf(String id) {
    final node = root;
    if (node is PaneLeaf) return null;
    ClosedPane? closed;
    String? nextFocus;
    PaneNode remove(PaneNode n) {
      if (n is PaneLeaf) return n;
      final s = n as PaneSplit;
      if (s.first is PaneLeaf && (s.first as PaneLeaf).id == id) {
        final leaf = s.first as PaneLeaf;
        closed = ClosedPane(
          tabId: this.id,
          folder: leaf.folder,
          axis: s.axis,
          anchorLeafId: s.second.leaves.first.id,
          wasFirst: true,
          ratio: s.ratio,
        );
        nextFocus = s.second.leaves.first.id;
        return s.second;
      }
      if (s.second is PaneLeaf && (s.second as PaneLeaf).id == id) {
        final leaf = s.second as PaneLeaf;
        closed = ClosedPane(
          tabId: this.id,
          folder: leaf.folder,
          axis: s.axis,
          anchorLeafId: s.first.leaves.last.id,
          wasFirst: false,
          ratio: s.ratio,
        );
        nextFocus = s.first.leaves.last.id;
        return s.first;
      }
      final first = remove(s.first);
      final second = remove(s.second);
      if (identical(first, s.first) && identical(second, s.second)) return s;
      return PaneSplit(s.axis, s.ratio, first, second);
    }

    final next = remove(node);
    if (closed == null) return null;
    root = next;
    zoomed = false;
    if (focusedLeafId == id || leafById(focusedLeafId) == null) {
      focusedLeafId = nextFocus!;
    }
    return closed;
  }

  void setFolder(String leafId, String? folder) {
    root = _replace(root, leafId, (leaf) => leaf.withFolder(folder));
  }

  void focusNext() => _focusOffset(1);

  void focusPrevious() => _focusOffset(-1);

  void _focusOffset(int delta) {
    final all = leaves;
    if (all.length < 2) return;
    final i = all.indexWhere((l) => l.id == focusedLeafId);
    focusedLeafId = all[((i < 0 ? 0 : i) + delta) % all.length].id;
  }

  /// Moves focus to the nearest leaf lying in [dir] of the focused one,
  /// judged by the measured [rects]. Returns whether focus moved.
  bool focusDirection(PaneDirection dir, Map<String, Rect> rects) {
    final from = rects[focusedLeafId];
    if (from == null) return false;
    String? best;
    var bestScore = double.infinity;
    for (final leaf in root.leaves) {
      if (leaf.id == focusedLeafId) continue;
      final r = rects[leaf.id];
      if (r == null) continue;
      final double gap;
      final double overlap;
      switch (dir) {
        case PaneDirection.left:
          gap = from.left - r.right;
          overlap = _overlap(from.top, from.bottom, r.top, r.bottom);
        case PaneDirection.right:
          gap = r.left - from.right;
          overlap = _overlap(from.top, from.bottom, r.top, r.bottom);
        case PaneDirection.up:
          gap = from.top - r.bottom;
          overlap = _overlap(from.left, from.right, r.left, r.right);
        case PaneDirection.down:
          gap = r.top - from.bottom;
          overlap = _overlap(from.left, from.right, r.left, r.right);
      }
      if (gap < -1 || overlap <= 0) continue;
      // Nearest first; among equals, the one sharing the most edge.
      final score = gap.clamp(0, double.infinity) * 10000 - overlap;
      if (score < bestScore) {
        bestScore = score;
        best = leaf.id;
      }
    }
    if (best == null) return false;
    focusedLeafId = best;
    return true;
  }

  static double _overlap(double a0, double a1, double b0, double b1) =>
      (a1 < b1 ? a1 : b1) - (a0 > b0 ? a0 : b0);

  /// Moves the divider of the nearest ancestor split on [dir]'s axis.
  /// Right/down grow the first child, left/up shrink it.
  bool resize(PaneDirection dir, {double step = kResizeStep}) {
    final axis = switch (dir) {
      PaneDirection.left || PaneDirection.right => SplitAxis.horizontal,
      _ => SplitAxis.vertical,
    };
    final sign = (dir == PaneDirection.right || dir == PaneDirection.down)
        ? 1
        : -1;
    PaneSplit? nearest;
    bool visit(PaneNode n) {
      if (n is PaneLeaf) return n.id == focusedLeafId;
      final s = n as PaneSplit;
      final inFirst = visit(s.first);
      final inSecond = !inFirst && visit(s.second);
      if ((inFirst || inSecond) && nearest == null && s.axis == axis) {
        nearest = s;
      }
      return inFirst || inSecond;
    }

    visit(root);
    final s = nearest;
    if (s == null) return false;
    s.ratio = clampRatio(s.ratio + sign * step);
    return true;
  }

  void equalize() {
    void visit(PaneNode n) {
      if (n is PaneSplit) {
        n.ratio = 0.5;
        visit(n.first);
        visit(n.second);
      }
    }

    visit(root);
  }

  void toggleZoom() {
    if (leaves.length < 2) {
      zoomed = false;
      return;
    }
    zoomed = !zoomed;
  }

  static PaneNode _replace(
    PaneNode node,
    String leafId,
    PaneNode Function(PaneLeaf) fn,
  ) {
    if (node is PaneLeaf) return node.id == leafId ? fn(node) : node;
    final s = node as PaneSplit;
    final first = _replace(s.first, leafId, fn);
    final second = _replace(s.second, leafId, fn);
    if (identical(first, s.first) && identical(second, s.second)) return s;
    return PaneSplit(s.axis, s.ratio, first, second);
  }

  Map<String, Object?> toJson() => {
    'id': id,
    if (customTitle != null) 'title': customTitle,
    'focused': focusedLeafId,
    'zoomed': zoomed,
    'root': root.toJson(),
  };

  static TabModel? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final root = PaneNode.fromJson(json['root']);
    if (id is! String || root == null) return null;
    final focused = json['focused'];
    final ids = root.leaves.map((l) => l.id).toSet();
    final title = json['title'];
    return TabModel(
      id: id,
      root: root,
      focusedLeafId: focused is String && ids.contains(focused)
          ? focused
          : root.leaves.first.id,
      zoomed: json['zoomed'] == true && ids.length > 1,
      customTitle: title is String && title.isNotEmpty ? title : null,
    );
  }
}

/// All tabs of a window.
class LayoutModel extends ChangeNotifier {
  LayoutModel({List<TabModel>? tabs, int active = 0, int nextId = 1})
    // ignore: prefer_initializing_formals
    : _nextId = nextId {
    _tabs = tabs == null || tabs.isEmpty ? [_makeTab(null)] : tabs;
    _active = active.clamp(0, _tabs.length - 1);
    // Never reuse an id that is already in the restored layout.
    for (final t in _tabs) {
      _bumpPast(t.id);
      for (final l in t.root.leaves) {
        _bumpPast(l.id);
      }
    }
  }

  factory LayoutModel.single({String? folder}) {
    final model = LayoutModel();
    final tab = model._tabs.first;
    if (folder != null) tab.setFolder(tab.focusedLeafId, folder);
    return model;
  }

  late List<TabModel> _tabs;
  late int _active;
  int _nextId;

  List<TabModel> get tabs => List.unmodifiable(_tabs);
  int get activeIndex => _active;
  TabModel get activeTab => _tabs[_active];

  /// Every leaf of every tab.
  Iterable<PaneLeaf> get allLeaves => _tabs.expand((t) => t.root.leaves);

  void _bumpPast(String id) {
    final n = int.tryParse(id.replaceFirst(RegExp(r'^\D+'), ''));
    if (n != null && n >= _nextId) _nextId = n + 1;
  }

  String _newId(String prefix) => '$prefix${_nextId++}';

  TabModel _makeTab(String? folder) {
    final leaf = PaneLeaf(_newId('p'), folder);
    return TabModel(id: _newId('t'), root: leaf, focusedLeafId: leaf.id);
  }

  /// Replaces everything (e.g. when a saved layout is restored).
  void replaceWith(LayoutModel other) {
    _tabs = other._tabs;
    _active = other._active;
    _nextId = other._nextId;
    notifyListeners();
  }

  TabModel addTab({String? folder, int? at}) {
    final tab = _makeTab(folder);
    final index = (at ?? _active + 1).clamp(0, _tabs.length);
    _tabs.insert(index, tab);
    _active = index;
    notifyListeners();
    return tab;
  }

  /// Closes a tab; closing the last one leaves a single empty tab.
  ClosedTab closeTab(int index) {
    final tab = _tabs.removeAt(index);
    final leftEmpty = _tabs.isEmpty;
    if (_tabs.isEmpty) {
      _tabs.add(_makeTab(null));
      _active = 0;
    } else if (index < _active || _active >= _tabs.length) {
      _active = (_active - 1).clamp(0, _tabs.length - 1);
    }
    notifyListeners();
    return ClosedTab(tab: tab, index: index, leftEmptyTab: leftEmpty);
  }

  /// Closes the focused pane of the active tab (or the tab, if it was the
  /// last pane). Returns what to reopen later.
  Object closeFocusedPane() {
    final tab = activeTab;
    final closed = tab.closeLeaf(tab.focusedLeafId);
    if (closed != null) {
      notifyListeners();
      return closed;
    }
    return closeTab(_active);
  }

  void selectTab(int index) {
    if (index < 0 || index >= _tabs.length || index == _active) return;
    _active = index;
    notifyListeners();
  }

  void selectLastTab() => selectTab(_tabs.length - 1);

  void nextTab() {
    if (_tabs.length < 2) return;
    selectTab((_active + 1) % _tabs.length);
  }

  void previousTab() {
    if (_tabs.length < 2) return;
    selectTab((_active - 1 + _tabs.length) % _tabs.length);
  }

  void renameTab(String tabId, String? title) {
    final tab = _tabs.where((t) => t.id == tabId).firstOrNull;
    if (tab == null) return;
    final t = title?.trim();
    tab.customTitle = t == null || t.isEmpty ? null : t;
    notifyListeners();
  }

  PaneLeaf splitFocused(SplitAxis axis) {
    final leaf = activeTab.splitFocused(axis, _newId('p'));
    notifyListeners();
    return leaf;
  }

  void focusLeaf(String leafId) {
    final tab = activeTab;
    if (tab.focusedLeafId == leafId || tab.leafById(leafId) == null) return;
    tab.focusedLeafId = leafId;
    notifyListeners();
  }

  void setLeafFolder(String leafId, String? folder) {
    for (final t in _tabs) {
      final leaf = t.leafById(leafId);
      if (leaf != null) {
        if (leaf.folder == folder) return;
        t.setFolder(leafId, folder);
        notifyListeners();
        return;
      }
    }
  }

  void setRatio(PaneSplit split, double ratio) {
    final next = clampRatio(ratio);
    if (next == split.ratio) return;
    split.ratio = next;
    notifyListeners();
  }

  /// Applies a mutation of the active tab and notifies.
  void mutateActive(void Function(TabModel tab) fn) {
    fn(activeTab);
    notifyListeners();
  }

  /// Brings back a closed pane or tab (as returned by [closeTab] or
  /// [closeFocusedPane]).
  void reopen(Object closed) {
    if (closed is ClosedTab) {
      final index = closed.index.clamp(0, _tabs.length);
      final onlyEmpty =
          closed.leftEmptyTab &&
          _tabs.length == 1 &&
          _tabs.first.root is PaneLeaf &&
          (_tabs.first.root as PaneLeaf).folder == null;
      if (onlyEmpty) _tabs.clear();
      _tabs.insert(onlyEmpty ? 0 : index, closed.tab);
      _active = onlyEmpty ? 0 : index;
      notifyListeners();
    } else if (closed is ClosedPane) {
      final tab = _tabs.where((t) => t.id == closed.tabId).firstOrNull;
      if (tab != null && tab.leafById(closed.anchorLeafId) != null) {
        tab.insertBeside(
          closed.anchorLeafId,
          closed.axis,
          _newId('p'),
          closed.folder,
          before: closed.wasFirst,
          ratio: closed.ratio,
        );
        _active = _tabs.indexOf(tab);
        notifyListeners();
      } else if (tab != null) {
        tab.splitFocused(closed.axis, _newId('p'));
        tab.setFolder(tab.focusedLeafId, closed.folder);
        _active = _tabs.indexOf(tab);
        notifyListeners();
      } else {
        addTab(folder: closed.folder);
      }
    }
  }

  Map<String, Object?> toJson() => {
    'version': 1,
    'active': _active,
    'nextId': _nextId,
    'tabs': [for (final t in _tabs) t.toJson()],
  };

  static LayoutModel? fromJson(Object? json) {
    if (json is! Map) return null;
    final rawTabs = json['tabs'];
    if (rawTabs is! List) return null;
    final tabs = <TabModel>[
      for (final t in rawTabs)
        ?TabModel.fromJson(t),
    ];
    if (tabs.isEmpty) return null;
    final active = json['active'];
    final nextId = json['nextId'];
    return LayoutModel(
      tabs: tabs,
      active: active is int ? active : 0,
      nextId: nextId is int ? nextId : 1,
    );
  }
}
