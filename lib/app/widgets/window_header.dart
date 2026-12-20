import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../features/test_runner/test_runner.dart';
import '../../shared/theme/ma_colors.dart';
import '../../shared/theme/ma_theme_scope.dart';
import '../../shared/theme/theme_controller.dart';
import '../../shared/widgets/zen/brush_marks.dart';
import '../../shared/widgets/zen/enso.dart';

enum SidebarMode { changes, files }

/// The one header of the window: ensō, folder, branch, review actions, theme
/// and open / close folder.
class WindowHeader extends StatelessWidget {
  const WindowHeader({
    super.key,
    required this.root,
    required this.branch,
    required this.mode,
    required this.unsentNotes,
    required this.tests,
    required this.onToggleTestPanel,
    required this.onSummary,
    required this.onCopyNotes,
    required this.onMode,
    required this.onMemo,
    required this.onOpenFolder,
    required this.onCloseFolder,
  });

  final String? root;
  final String? branch;
  final SidebarMode mode;
  final int unsentNotes;
  final TestRunner tests;
  final VoidCallback onToggleTestPanel;
  final VoidCallback onSummary;
  final VoidCallback onCopyNotes;
  final ValueChanged<SidebarMode> onMode;
  final VoidCallback onMemo;
  final VoidCallback onOpenFolder;
  final VoidCallback onCloseFolder;

  static String shortPath(String path) {
    final home = Platform.environment['HOME'];
    if (home != null && home.isNotEmpty) {
      if (path == home) return '~';
      if (path.startsWith('$home/')) return '~${path.substring(home.length)}';
    }
    return path;
  }

  @override
  Widget build(BuildContext context) {
    final themeController = MaThemeScope.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        final labels = w >= 980;
        final showBranch = w >= 560;
        final showActions = w >= 640;
        final showTheme = w >= 440;
        return Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              const EnsoMark(20),
              const SizedBox(width: 8),
              Flexible(
                flex: 2,
                child: Text(
                  root == null ? 'chanoma' : shortPath(root!),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: root == null
                      ? TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          letterSpacing: 13 * 0.3,
                          color: MaColors.text,
                        )
                      : TextStyle(fontSize: 12, color: MaColors.textMuted),
                ),
              ),
              if (root != null)
                IconButton(
                  key: const Key('close-folder-button'),
                  iconSize: 14,
                  visualDensity: VisualDensity.compact,
                  color: MaColors.textMuted,
                  icon: const Icon(Icons.close),
                  tooltip: 'Close folder (⌘K F)',
                  onPressed: onCloseFolder,
                ),
              if (showBranch && root != null && branch != null) ...[
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    '⎇ $branch',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: MaColors.accent),
                  ),
                ),
              ],
              const SizedBox(width: 8),
              Flexible(
                flex: 5,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Tooltip(
                          message: 'Write a memo (⌘N)',
                          child: TextButton.icon(
                            key: const Key('memo-button'),
                            style: TextButton.styleFrom(
                              foregroundColor: MaColors.textSecondary,
                              textStyle: const TextStyle(fontSize: 12),
                              minimumSize: const Size(0, 28),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                              shape: const StadiumBorder(),
                            ),
                            icon: const Icon(Icons.edit_note, size: 16),
                            label: const Text('memo'),
                            onPressed: onMemo,
                          ),
                        ),
                        const SizedBox(width: 6),
                        if (root != null) ...[
                          _testPill(),
                          if (mode == SidebarMode.changes && showActions) ...[
                            _headerButton(
                              icon: Icons.summarize_outlined,
                              label: 'summary',
                              showLabel: labels,
                              tooltip: 'Review summary (⌘⇧S)',
                              onPressed: onSummary,
                            ),
                            const SizedBox(width: 6),
                            _headerButton(
                              icon: Icons.content_copy,
                              label: 'copy notes ($unsentNotes)',
                              showLabel: labels,
                              tooltip: 'Copy $unsentNotes notes (⌘⇧C)',
                              highlight: unsentNotes > 0,
                              onPressed: onCopyNotes,
                            ),
                            const SizedBox(width: 12),
                          ],
                          _modeTab(
                            'changes',
                            mode == SidebarMode.changes,
                            () => onMode(SidebarMode.changes),
                          ),
                          const SizedBox(width: 4),
                          _modeTab(
                            'files',
                            mode == SidebarMode.files,
                            () => onMode(SidebarMode.files),
                          ),
                          const SizedBox(width: 12),
                        ],
                        if (showTheme)
                          IconButton(
                            iconSize: 18,
                            icon: Icon(switch (themeController.mode) {
                              MaThemeMode.auto =>
                                Icons.brightness_auto_outlined,
                              MaThemeMode.day => Icons.light_mode_outlined,
                              MaThemeMode.night => Icons.dark_mode_outlined,
                            }),
                            tooltip:
                                'Theme: ${themeModeLabel(themeController.mode)} (⌘⇧L)',
                            onPressed: themeController.cycleMode,
                          ),
                        const SizedBox(width: 4),
                        _headerButton(
                          icon: Icons.folder_open_outlined,
                          label: 'open folder',
                          showLabel: labels,
                          tooltip: 'Open folder (⌘O)',
                          onPressed: onOpenFolder,
                          plain: true,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _testPill() {
    return ListenableBuilder(
      listenable: tests,
      builder: (context, _) {
        final String label;
        final Color bg;
        final Color fg;
        switch (tests.status) {
          case TestRunStatus.passed:
            label = 'tests ✓';
            bg = MaColors.accentSoft;
            fg = MaColors.accentText;
          case TestRunStatus.failed:
            label = 'tests ✗';
            bg = MaColors.removedBg;
            fg = MaColors.removed;
          case TestRunStatus.running:
            label = 'running tests…';
            bg = MaColors.selection;
            fg = MaColors.selectionText;
          case TestRunStatus.idle:
          case TestRunStatus.stopped:
            return const SizedBox.shrink();
        }
        return Padding(
          padding: const EdgeInsets.only(right: 12),
          child: TextButton(
            style: TextButton.styleFrom(
              backgroundColor: bg,
              foregroundColor: fg,
              textStyle: const TextStyle(fontSize: 12),
              minimumSize: const Size(0, 28),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              shape: const StadiumBorder(),
            ),
            onPressed: onToggleTestPanel,
            child: Text(label),
          ),
        );
      },
    );
  }

  Widget _headerButton({
    required IconData icon,
    required String label,
    required bool showLabel,
    required String tooltip,
    required VoidCallback onPressed,
    bool highlight = false,
    bool plain = false,
  }) {
    if (!showLabel) {
      return IconButton(
        iconSize: 16,
        tooltip: tooltip,
        color: highlight ? MaColors.accentText : MaColors.textSecondary,
        icon: Icon(icon),
        onPressed: onPressed,
      );
    }
    return TextButton.icon(
      style: plain
          ? null
          : TextButton.styleFrom(
              backgroundColor: highlight ? MaColors.accentSoft : null,
              foregroundColor: highlight
                  ? MaColors.accentText
                  : (label.startsWith('copy')
                        ? MaColors.textMuted
                        : MaColors.textSecondary),
              textStyle: const TextStyle(fontSize: 12),
              minimumSize: const Size(0, 28),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              shape: const StadiumBorder(),
            ),
      icon: Icon(icon, size: plain ? 16 : 14),
      label: Text(label),
      onPressed: onPressed,
    );
  }

  Widget _modeTab(String label, bool selected, VoidCallback onTap) {
    return TextButton(
      style: TextButton.styleFrom(
        foregroundColor: selected ? MaColors.text : MaColors.textSecondary,
        textStyle: const TextStyle(fontSize: 12),
        minimumSize: const Size(0, 28),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        shape: const RoundedRectangleBorder(),
      ),
      onPressed: onTap,
      child: Stack(
        alignment: Alignment.bottomCenter,
        clipBehavior: Clip.none,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Text(label),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: -6,
            height: 6,
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: selected ? 1.0 : 0.0),
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutCubic,
              builder: (context, v, _) => CustomPaint(
                painter: BrushUnderlinePainter(
                  color: MaColors.accent,
                  progress: v,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
