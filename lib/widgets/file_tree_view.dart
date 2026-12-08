import 'package:material_ui/material_ui.dart';

import '../theme/ma_colors.dart';
import '../workspace/workspace_controller.dart';

class FileTreeView extends StatelessWidget {
  const FileTreeView(this.controller, {super.key});

  final WorkspaceController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        if (controller.rootPath == null) return const SizedBox();
        final rows = controller.visibleRows();
        return ListView.builder(
          padding: const EdgeInsets.symmetric(vertical: 6),
          itemCount: rows.length,
          itemBuilder: (context, i) {
            final row = rows[i];
            final node = row.node;
            final selected =
                !node.isDirectory && node.path == controller.selectedPath;
            final radius = BorderRadius.circular(14);
            return SizedBox(
              height: 28,
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  borderRadius: radius,
                  hoverColor: MaColors.selection.withValues(alpha: 0.6),
                  onTap: () {
                    if (node.isDirectory) {
                      controller.toggleDirectory(node.path);
                    } else {
                      controller.selectFile(node.path);
                    }
                  },
                  child: Ink(
                    decoration: BoxDecoration(
                      color: selected ? MaColors.selection : null,
                      borderRadius: radius,
                    ),
                    padding: EdgeInsets.only(
                      left: 8.0 + row.depth * 14,
                      right: 8,
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 16,
                          child: node.isDirectory
                              ? Icon(
                                  controller.isExpanded(node.path)
                                      ? Icons.expand_more
                                      : Icons.chevron_right,
                                  size: 16,
                                  color: MaColors.textSecondary,
                                )
                              : const Icon(
                                  Icons.description_outlined,
                                  size: 14,
                                  color: MaColors.textMuted,
                                ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            node.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              color: selected
                                  ? MaColors.selectionText
                                  : MaColors.text,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
