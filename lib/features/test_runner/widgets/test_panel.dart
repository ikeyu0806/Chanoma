import 'package:material_ui/material_ui.dart';

import '../../../shared/theme/ma_colors.dart';
import '../../../shared/theme/ma_theme.dart';
import '../test_runner.dart';

class TestPanel extends StatefulWidget {
  const TestPanel({
    super.key,
    required this.runner,
    required this.command,
    required this.onRun,
    required this.onEditCommand,
    required this.onClose,
  });

  final TestRunner runner;
  final String? command;
  final VoidCallback onRun;
  final VoidCallback onEditCommand;
  final VoidCallback onClose;

  @override
  State<TestPanel> createState() => _TestPanelState();
}

class _TestPanelState extends State<TestPanel> {
  final ScrollController _scroll = ScrollController();
  bool _stickToBottom = true;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (!_scroll.hasClients) return;
      final p = _scroll.position;
      _stickToBottom = p.maxScrollExtent - p.pixels < 24;
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  String _elapsed(TestRunner r) {
    final d = r.elapsed ??
        (r.status == TestRunStatus.running && r.startedAt != null
            ? DateTime.now().difference(r.startedAt!)
            : null);
    if (d == null) return '';
    return '${(d.inMilliseconds / 1000).toStringAsFixed(1)}s';
  }

  Widget _statusIcon(TestRunStatus status) {
    switch (status) {
      case TestRunStatus.running:
        return SizedBox(
          width: 12,
          height: 12,
          child: CircularProgressIndicator(
            strokeWidth: 1.5,
            color: MaColors.accent,
          ),
        );
      case TestRunStatus.passed:
        return Icon(
          Icons.check_circle_outline,
          size: 15,
          color: MaColors.accent,
        );
      case TestRunStatus.failed:
        return Icon(
          Icons.error_outline,
          size: 15,
          color: MaColors.removed,
        );
      case TestRunStatus.stopped:
      case TestRunStatus.idle:
        return Icon(
          Icons.science_outlined,
          size: 15,
          color: MaColors.textMuted,
        );
    }
  }

  static bool _isErrorLine(String line) {
    final l = line.toLowerCase();
    return l.contains('fail') ||
        l.contains('error') ||
        l.contains('✗') ||
        l.contains('exception');
  }

  Widget _iconButton(
    IconData icon,
    String tooltip,
    VoidCallback? onPressed, {
    Key? key,
  }) {
    return IconButton(
      key: key,
      iconSize: 14,
      visualDensity: VisualDensity.compact,
      color: MaColors.textSecondary,
      tooltip: tooltip,
      icon: Icon(icon),
      onPressed: onPressed,
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.runner;
    return ListenableBuilder(
      listenable: r,
      builder: (context, _) {
        final running = r.status == TestRunStatus.running;
        if (running && _stickToBottom) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (_scroll.hasClients) {
              _scroll.jumpTo(_scroll.position.maxScrollExtent);
            }
          });
        }
        final lines = r.output.split('\n');
        final base = codeTextStyle(fontSize: 12).copyWith(height: 1.5);
        return Container(
          height: 240,
          decoration: BoxDecoration(
            color: MaColors.codeBlock,
            border: Border(
              top: BorderSide(color: MaColors.border, width: 0.5),
            ),
          ),
          child: Column(
            children: [
              SizedBox(
                height: 34,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Row(
                    children: [
                      _statusIcon(r.status),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          widget.command ?? 'No test command found',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: codeTextStyle(fontSize: 12),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        _elapsed(r),
                        style: TextStyle(
                          fontSize: 11,
                          color: MaColors.textMuted,
                        ),
                      ),
                      const Spacer(),
                      _iconButton(
                        Icons.edit_outlined,
                        'change command',
                        widget.onEditCommand,
                      ),
                      _iconButton(
                        running ? Icons.stop : Icons.play_arrow,
                        running ? 'stop' : 'run ⌘R',
                        running ? r.stop : widget.onRun,
                        key: const Key('test-run-button'),
                      ),
                      _iconButton(Icons.close, 'Close', widget.onClose),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                  child: SizedBox(
                    width: double.infinity,
                    child: SelectableText.rich(
                      TextSpan(
                        style: base,
                        children: [
                          for (var i = 0; i < lines.length; i++)
                            TextSpan(
                              text: i == lines.length - 1
                                  ? lines[i]
                                  : '${lines[i]}\n',
                              style: _isErrorLine(lines[i])
                                  ? base.copyWith(color: MaColors.removed)
                                  : null,
                            ),
                        ],
                      ),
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
}
