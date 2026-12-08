import 'package:material_ui/material_ui.dart';

import '../highlight/code_highlighter.dart';
import '../highlight/language_detector.dart';
import '../theme/ma_colors.dart';
import '../theme/ma_theme.dart';

class CodeView extends StatefulWidget {
  const CodeView({super.key, required this.code, required this.path});

  final String code;
  final String path;

  @override
  State<CodeView> createState() => _CodeViewState();
}

class _CodeViewState extends State<CodeView> {
  late List<List<TextSpan>> _lines;

  @override
  void initState() {
    super.initState();
    _highlight();
  }

  @override
  void didUpdateWidget(CodeView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.code != widget.code || oldWidget.path != widget.path) {
      _highlight();
    }
  }

  void _highlight() {
    _lines = codeHighlighter.highlightLines(
      widget.code,
      languageForFile(
        widget.path,
        firstLine: widget.code.split('\n').first,
      ),
      base: codeTextStyle(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final gutterWidth = _lines.length.toString().length * 8.0 + 28;
    return SelectionArea(
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(0, 4, 24, 24),
        itemCount: _lines.length,
        itemBuilder: (context, i) {
          final line = _lines[i];
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SelectionContainer.disabled(
                child: SizedBox(
                  width: gutterWidth,
                  child: Text(
                    '${i + 1}',
                    textAlign: TextAlign.right,
                    style:
                        codeTextStyle().copyWith(color: MaColors.lineNumber),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    style: codeTextStyle(),
                    children: line.isEmpty ? [const TextSpan(text: ' ')] : line,
                  ),
                  softWrap: true,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
