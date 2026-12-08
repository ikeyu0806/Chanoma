import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../highlight/language_detector.dart';
import '../theme/ma_colors.dart';
import '../widgets/code_view.dart';
import '../widgets/empty_state.dart';
import '../widgets/file_tree_view.dart';
import '../widgets/markdown_view.dart';
import 'workspace_controller.dart';

class WorkspaceScreen extends StatefulWidget {
  const WorkspaceScreen({super.key});

  @override
  State<WorkspaceScreen> createState() => _WorkspaceScreenState();
}

class _WorkspaceScreenState extends State<WorkspaceScreen> {
  late final WorkspaceController _controller;
  bool _showMarkdownSource = false;
  String? _lastSelectedPath;

  @override
  void initState() {
    super.initState();
    _controller = WorkspaceController();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _openFolder() async {
    final path = await getDirectoryPath(confirmButtonText: '開く');
    if (path != null) {
      await _controller.openFolder(path);
    }
  }

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyO, meta: true):
            _openFolder,
      },
      child: Focus(
        autofocus: true,
        child: ListenableBuilder(
          listenable: _controller,
          builder: (context, _) {
            if (_controller.selectedPath != _lastSelectedPath) {
              _lastSelectedPath = _controller.selectedPath;
              _showMarkdownSource = false;
            }
            final root = _controller.rootPath;
            return Scaffold(
              backgroundColor: MaColors.background,
              body: Column(
                children: [
                  Container(
                    height: 44,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        const Text(
                          'MA',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            letterSpacing: 1.2,
                            color: MaColors.text,
                          ),
                        ),
                        const SizedBox(width: 12),
                        if (root != null)
                          Text(
                            p.basename(root),
                            style: const TextStyle(
                              fontSize: 12,
                              color: MaColors.textSecondary,
                            ),
                          ),
                        const Spacer(),
                        TextButton.icon(
                          icon: const Icon(Icons.folder_open_outlined, size: 16),
                          label: const Text('フォルダを開く'),
                          onPressed: _openFolder,
                        ),
                      ],
                    ),
                  ),
                  Container(height: 3, color: MaColors.track),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 240,
                            child: FileTreeView(_controller),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Container(
                              decoration: BoxDecoration(
                                color: MaColors.surface,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: _buildContent(),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildContent() {
    final c = _controller;
    final selected = c.selectedPath;
    if (c.rootPath == null) {
      return EmptyState(
        title: 'フォルダを開いてレビューを始めましょう',
        message: '⌘O でもフォルダを開けます',
        actionLabel: 'フォルダを開く',
        onAction: _openFolder,
      );
    }
    if (selected == null) {
      return const EmptyState(
        title: 'ファイルを選んでください',
        message: '左のツリーから確認したいファイルを選びます',
      );
    }
    if (c.isLoadingFile) {
      return const Center(
        child: SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: MaColors.accent,
          ),
        ),
      );
    }
    final error = c.fileError;
    if (error != null) {
      return EmptyState(title: error, message: c.relativePath(selected));
    }
    final content = c.fileContent ?? '';
    final isMd = isMarkdownPath(selected);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
          child: Row(
            children: [
              Text(
                c.relativePath(selected) ?? selected,
                style: const TextStyle(
                  fontSize: 12,
                  color: MaColors.textSecondary,
                ),
              ),
              const Spacer(),
              if (isMd) ...[
                _toggleButton('プレビュー', !_showMarkdownSource, false),
                const SizedBox(width: 4),
                _toggleButton('ソース', _showMarkdownSource, true),
              ],
            ],
          ),
        ),
        Expanded(
          child: isMd && !_showMarkdownSource
              ? MarkdownView(data: content, filePath: selected)
              : CodeView(code: content, path: selected),
        ),
      ],
    );
  }

  Widget _toggleButton(String label, bool active, bool source) {
    return TextButton(
      style: TextButton.styleFrom(
        backgroundColor: active ? MaColors.selection : null,
        foregroundColor:
            active ? MaColors.selectionText : MaColors.textSecondary,
        textStyle: const TextStyle(fontSize: 12),
        minimumSize: const Size(0, 28),
        padding: const EdgeInsets.symmetric(horizontal: 12),
      ),
      onPressed: () => setState(() => _showMarkdownSource = source),
      child: Text(label),
    );
  }
}
