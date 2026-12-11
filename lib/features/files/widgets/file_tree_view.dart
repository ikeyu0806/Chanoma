import 'package:material_ui/material_ui.dart';

import '../../../shared/theme/ma_colors.dart';
import '../../../shared/widgets/double_tap.dart';
import '../workspace_controller.dart';

class FileTreeView extends StatefulWidget {
  const FileTreeView(
    this.controller, {
    super.key,
    this.activePath,
    this.onOpen,
    this.onNewFile,
  });

  final WorkspaceController controller;

  /// Absolute path of the active editor's file (highlighted).
  final String? activePath;

  /// A file was clicked; [pin] is true on a double click.
  final void Function(String path, {bool pin})? onOpen;

  /// The "new file" button was pressed.
  final VoidCallback? onNewFile;

  @override
  State<FileTreeView> createState() => _FileTreeViewState();
}

class _FileTreeViewState extends State<FileTreeView> {
  final DoubleTapTracker _taps = DoubleTapTracker();
  WorkspaceController get controller => widget.controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        if (controller.rootPath == null) return const SizedBox();
        final rows = controller.visibleRows();
        final onNewFile = widget.onNewFile;
        final list = ListView.builder(
          padding: const EdgeInsets.symmetric(vertical: 6),
          itemCount: rows.length,
          itemBuilder: (context, i) {
            final row = rows[i];
            final node = row.node;
            final selected =
                !node.isDirectory && node.path == widget.activePath;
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
                      widget.onOpen?.call(node.path, pin: _taps.tap(node.path));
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
                              : Icon(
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
        if (onNewFile == null) return list;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Tooltip(
                message: 'new file (⌘⌥N) · end with / for a folder',
                waitDuration: const Duration(milliseconds: 500),
                child: TextButton.icon(
                  key: const Key('new-file-button'),
                  onPressed: onNewFile,
                  icon: Icon(Icons.add, size: 15, color: MaColors.accent),
                  label: Text(
                    'new file',
                    style: TextStyle(
                      fontSize: 12,
                      color: MaColors.textSecondary,
                    ),
                  ),
                  style: TextButton.styleFrom(
                    alignment: Alignment.centerLeft,
                    minimumSize: const Size(0, 28),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
            ),
            Expanded(child: list),
          ],
        );
      },
    );
  }
}
