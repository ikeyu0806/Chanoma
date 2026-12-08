import 'dart:ui' show Rect;

import 'package:flutter_test/flutter_test.dart';
import 'package:ma/workspace/layout.dart';

void main() {
  group('split and close', () {
    test('split right: new leaf inherits the folder and takes focus', () {
      final m = LayoutModel.single(folder: '/work/repo');
      final first = m.activeTab.focusedLeafId;
      final leaf = m.splitFocused(SplitAxis.horizontal);
      expect(leaf.folder, '/work/repo');
      expect(leaf.id, isNot(first));
      final tab = m.activeTab;
      expect(tab.focusedLeafId, leaf.id);
      final root = tab.root as PaneSplit;
      expect(root.axis, SplitAxis.horizontal);
      expect(root.ratio, 0.5);
      expect((root.first as PaneLeaf).id, first);
      expect((root.second as PaneLeaf).id, leaf.id);
    });

    test('close pane: sibling takes its place and focus', () {
      final m = LayoutModel.single(folder: '/a');
      final first = m.activeTab.focusedLeafId;
      final second = m.splitFocused(SplitAxis.vertical);
      final closed = m.closeFocusedPane();
      expect(closed, isA<ClosedPane>());
      expect(m.activeTab.root, isA<PaneLeaf>());
      expect(m.activeTab.focusedLeafId, first);
      expect((closed as ClosedPane).anchorLeafId, first);
      expect(closed.folder, '/a');
      expect(m.activeTab.leafById(second.id), isNull);
    });

    test('closing the last pane closes the tab; the last tab leaves an empty one', () {
      final m = LayoutModel.single(folder: '/a');
      m.addTab(folder: '/b');
      expect(m.tabs.length, 2);
      final closed = m.closeFocusedPane();
      expect(closed, isA<ClosedTab>());
      expect(m.tabs.length, 1);
      expect(m.activeTab.focusedLeaf.folder, '/a');
      m.closeFocusedPane();
      expect(m.tabs.length, 1);
      expect(m.activeTab.focusedLeaf.folder, isNull);
      expect(m.activeTab.title, 'new tab');
    });

    test('reopen brings back a closed pane beside its sibling', () {
      final m = LayoutModel.single(folder: '/a');
      m.splitFocused(SplitAxis.horizontal);
      final closed = m.closeFocusedPane();
      m.reopen(closed);
      expect(m.activeTab.leaves.length, 2);
      expect(m.activeTab.focusedLeaf.folder, '/a');
    });

    test('reopen brings back a closed tab', () {
      final m = LayoutModel.single(folder: '/a');
      m.addTab(folder: '/b');
      final closed = m.closeTab(1);
      expect(m.tabs.length, 1);
      m.reopen(closed);
      expect(m.tabs.length, 2);
      expect(m.activeTab.focusedLeaf.folder, '/b');
    });
  });

  group('focus', () {
    LayoutModel three() {
      // [A | [B / C]]
      final m = LayoutModel.single(folder: '/a');
      m.splitFocused(SplitAxis.horizontal); // B focused
      m.splitFocused(SplitAxis.vertical); // C focused
      return m;
    }

    test('next and previous go in order and wrap', () {
      final m = three();
      final ids = m.activeTab.leaves.map((l) => l.id).toList();
      m.activeTab.focusedLeafId = ids[0];
      m.activeTab.focusNext();
      expect(m.activeTab.focusedLeafId, ids[1]);
      m.activeTab.focusNext();
      m.activeTab.focusNext();
      expect(m.activeTab.focusedLeafId, ids[0]);
      m.activeTab.focusPrevious();
      expect(m.activeTab.focusedLeafId, ids[2]);
    });

    test('focus by direction picks the nearest leaf in that direction', () {
      final m = three();
      final ids = m.activeTab.leaves.map((l) => l.id).toList();
      final rects = {
        ids[0]: const Rect.fromLTWH(0, 0, 100, 100),
        ids[1]: const Rect.fromLTWH(100, 0, 100, 50),
        ids[2]: const Rect.fromLTWH(100, 50, 100, 50),
      };
      final t = m.activeTab;
      t.focusedLeafId = ids[2];
      expect(t.focusDirection(PaneDirection.up, rects), isTrue);
      expect(t.focusedLeafId, ids[1]);
      expect(t.focusDirection(PaneDirection.up, rects), isFalse);
      expect(t.focusDirection(PaneDirection.left, rects), isTrue);
      expect(t.focusedLeafId, ids[0]);
      expect(t.focusDirection(PaneDirection.right, rects), isTrue);
      expect(t.focusedLeafId, ids[1]); // top-right first: it is nearer the top
      expect(t.focusDirection(PaneDirection.down, rects), isTrue);
      expect(t.focusedLeafId, ids[2]);
    });
  });

  group('resize, equalize, zoom', () {
    test('resize moves the nearest split on that axis and clamps', () {
      final m = LayoutModel.single(folder: '/a');
      m.splitFocused(SplitAxis.horizontal);
      final t = m.activeTab;
      final root = t.root as PaneSplit;
      expect(t.resize(PaneDirection.right), isTrue);
      expect(root.ratio, closeTo(0.55, 1e-9));
      expect(t.resize(PaneDirection.left), isTrue);
      expect(t.resize(PaneDirection.left), isTrue);
      expect(root.ratio, closeTo(0.45, 1e-9));
      for (var i = 0; i < 20; i++) {
        t.resize(PaneDirection.left);
      }
      expect(root.ratio, kMinSplitRatio);
      for (var i = 0; i < 40; i++) {
        t.resize(PaneDirection.right);
      }
      expect(root.ratio, kMaxSplitRatio);
      // No vertical split here.
      expect(t.resize(PaneDirection.down), isFalse);
    });

    test('resize uses the nearest ancestor on the axis', () {
      final m = LayoutModel.single(folder: '/a');
      m.splitFocused(SplitAxis.horizontal);
      m.splitFocused(SplitAxis.vertical);
      final t = m.activeTab;
      final outer = t.root as PaneSplit;
      final inner = outer.second as PaneSplit;
      t.resize(PaneDirection.down);
      expect(inner.ratio, closeTo(0.55, 1e-9));
      expect(outer.ratio, 0.5);
      t.resize(PaneDirection.right);
      expect(outer.ratio, closeTo(0.55, 1e-9));
    });

    test('equalize resets every ratio', () {
      final m = LayoutModel.single(folder: '/a');
      m.splitFocused(SplitAxis.horizontal);
      m.splitFocused(SplitAxis.vertical);
      final t = m.activeTab;
      t.resize(PaneDirection.down);
      t.resize(PaneDirection.right);
      t.equalize();
      final outer = t.root as PaneSplit;
      expect(outer.ratio, 0.5);
      expect((outer.second as PaneSplit).ratio, 0.5);
    });

    test('zoom toggles only with several panes', () {
      final m = LayoutModel.single(folder: '/a');
      m.activeTab.toggleZoom();
      expect(m.activeTab.zoomed, isFalse);
      m.splitFocused(SplitAxis.horizontal);
      m.activeTab.toggleZoom();
      expect(m.activeTab.zoomed, isTrue);
      m.activeTab.toggleZoom();
      expect(m.activeTab.zoomed, isFalse);
    });
  });

  group('tabs', () {
    test('title: custom, else folder name, else "new tab"', () {
      final m = LayoutModel.single(folder: '/work/chanoma');
      expect(m.activeTab.title, 'chanoma');
      m.renameTab(m.activeTab.id, 'review');
      expect(m.activeTab.title, 'review');
      m.renameTab(m.activeTab.id, '  ');
      expect(m.activeTab.title, 'chanoma');
      m.addTab();
      expect(m.activeTab.title, 'new tab');
    });

    test('navigation wraps and selects', () {
      final m = LayoutModel.single(folder: '/a');
      m.addTab(folder: '/b');
      m.addTab(folder: '/c');
      expect(m.activeIndex, 2);
      m.nextTab();
      expect(m.activeIndex, 0);
      m.previousTab();
      expect(m.activeIndex, 2);
      m.selectTab(1);
      expect(m.activeIndex, 1);
      m.selectLastTab();
      expect(m.activeIndex, 2);
    });
  });

  group('json', () {
    test('round trip keeps tabs, tree, ratios, titles, focus and zoom', () {
      final m = LayoutModel.single(folder: '/a');
      m.splitFocused(SplitAxis.horizontal);
      m.splitFocused(SplitAxis.vertical);
      m.activeTab.resize(PaneDirection.down);
      m.activeTab.toggleZoom();
      m.renameTab(m.activeTab.id, 'work');
      m.addTab(folder: '/b');
      m.selectTab(0);

      final restored = LayoutModel.fromJson(m.toJson())!;
      expect(restored.toJson(), m.toJson());
      expect(restored.activeIndex, 0);
      expect(restored.tabs.length, 2);
      expect(restored.tabs[0].customTitle, 'work');
      expect(restored.tabs[0].zoomed, isTrue);
      expect(restored.tabs[0].focusedLeafId, m.tabs[0].focusedLeafId);
      final inner = ((restored.tabs[0].root as PaneSplit).second as PaneSplit);
      expect(inner.axis, SplitAxis.vertical);
      expect(inner.ratio, closeTo(0.55, 1e-9));
      expect(restored.tabs[1].focusedLeaf.folder, '/b');
      // New ids never collide with restored ones.
      final ids = restored.allLeaves.map((l) => l.id).toSet();
      final fresh = restored.splitFocused(SplitAxis.horizontal);
      expect(ids.contains(fresh.id), isFalse);
    });

    test('bad input yields null', () {
      expect(LayoutModel.fromJson(null), isNull);
      expect(LayoutModel.fromJson({'tabs': []}), isNull);
      expect(LayoutModel.fromJson({'tabs': [1, 2]}), isNull);
    });
  });
}
