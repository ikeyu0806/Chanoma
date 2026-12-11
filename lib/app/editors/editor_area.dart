import 'package:material_ui/material_ui.dart';

import '../../features/editor/layout.dart';
import '../../features/editor/widgets/split_view.dart';
import '../../shared/theme/ma_colors.dart';
import 'editor_group_view.dart';
import 'editor_views.dart';

/// Every editor group, split as the layout says, with an optional panel
/// below them.
class EditorArea extends StatelessWidget {
  const EditorArea({
    super.key,
    required this.layout,
    required this.env,
    required this.groupKeys,
    required this.zen,
    this.bottomPanel,
  });

  final EditorLayout layout;
  final EditorEnv env;

  /// Keys of the group views by group id, kept in step with the layout.
  final Map<String, GlobalKey<EditorGroupViewState>> groupKeys;
  final bool zen;
  final Widget? bottomPanel;

  GlobalKey<EditorGroupViewState> _keyFor(String id) =>
      groupKeys.putIfAbsent(id, () => GlobalKey<EditorGroupViewState>());

  Widget _buildNode(GroupNode node, int groupCount) {
    if (node is EditorGroup) {
      return EditorGroupView(
        key: _keyFor(node.id),
        group: node,
        layout: layout,
        env: env,
        focused: node.id == layout.activeGroupId,
        showTabBar: !zen,
        showFocus: groupCount > 1,
        onActivated: () => layout.focusGroup(node.id),
        padding: zen
            ? const EdgeInsets.symmetric(horizontal: 56)
            : EdgeInsets.zero,
      );
    }
    final split = node as GroupSplit;
    return SplitView(
      axis: split.axis,
      ratio: split.ratio,
      first: _buildNode(split.first, groupCount),
      second: _buildNode(split.second, groupCount),
      onRatioChanged: (r) => layout.setRatio(split, r),
    );
  }

  @override
  Widget build(BuildContext context) {
    final live = {for (final g in layout.groups) g.id};
    groupKeys.removeWhere((id, _) => !live.contains(id));
    return Container(
      decoration: BoxDecoration(
        color: MaColors.surface,
        borderRadius: BorderRadius.circular(14),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Expanded(child: _buildNode(layout.root, live.length)),
          ?bottomPanel,
        ],
      ),
    );
  }
}
