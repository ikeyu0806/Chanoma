import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/theme/ma_colors.dart';
import '../../../shared/widgets/markdown_view.dart';

Future<void> showReviewSummaryDialog(BuildContext context, String markdown) {
  return showDialog<void>(
    context: context,
    builder: (_) => _ReviewSummaryDialog(markdown),
  );
}

class _ReviewSummaryDialog extends StatelessWidget {
  const _ReviewSummaryDialog(this.markdown);

  final String markdown;

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.of(context).size.height * 0.8;
    return Dialog(
      backgroundColor: MaColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 640, maxHeight: maxHeight),
        child: SizedBox(
          width: 640,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 12, 12, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'summary',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                          color: MaColors.text,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      iconSize: 18,
                      color: MaColors.textSecondary,
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: MarkdownBody(
                    data: markdown,
                    styleSheet: maMarkdownStyleSheet(),
                    selectable: true,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: MaColors.accentSoft,
                        foregroundColor: MaColors.accentText,
                        shape: const StadiumBorder(),
                        elevation: 0,
                        textStyle: const TextStyle(fontSize: 12),
                        minimumSize: const Size(0, 28),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                      ),
                      icon: const Icon(Icons.content_copy, size: 14),
                      label: const Text('copy markdown'),
                      onPressed: () async {
                        final messenger = ScaffoldMessenger.of(context);
                        await Clipboard.setData(ClipboardData(text: markdown));
                        messenger
                          ..hideCurrentSnackBar()
                          ..showSnackBar(
                            SnackBar(
                              content: Text(
                                'Copied the summary.',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: MaColors.surface,
                                ),
                              ),
                              behavior: SnackBarBehavior.floating,
                              backgroundColor: MaColors.text,
                              width: 460,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                              duration: const Duration(seconds: 4),
                            ),
                          );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
