import 'package:material_ui/material_ui.dart';

import '../../../shared/theme/ma_colors.dart';
import '../new_file.dart';

/// Asks for a path under [root] and creates it. [start] pre-fills the
/// field (usually the active file's folder). A trailing `/` makes a folder.
/// With [content] it saves that text as a new file instead.
Future<NewEntry?> showNewFileDialog(
  BuildContext context, {
  required String root,
  String start = '',
  String? content,
}) {
  return showDialog<NewEntry>(
    context: context,
    barrierColor: Colors.black26,
    builder: (context) => _NewFileDialog(
      root: root,
      start: start,
      content: content,
    ),
  );
}

class _NewFileDialog extends StatefulWidget {
  const _NewFileDialog({
    required this.root,
    required this.start,
    this.content,
  });

  final String root;
  final String start;
  final String? content;

  @override
  State<_NewFileDialog> createState() => _NewFileDialogState();
}

class _NewFileDialogState extends State<_NewFileDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.start,
  );
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() => _busy = true);
    final (entry, error) = await createEntry(
      widget.root,
      _controller.text,
      content: widget.content,
    );
    if (!mounted) return;
    if (entry != null) {
      Navigator.of(context).pop(entry);
    } else {
      setState(() {
        _error = error;
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final muted = TextStyle(fontSize: 11, color: MaColors.textMuted);
    return Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.only(top: 80),
        child: Material(
          color: MaColors.surface,
          borderRadius: BorderRadius.circular(16),
          child: SizedBox(
            width: 420,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    key: const Key('new-file-field'),
                    controller: _controller,
                    autofocus: true,
                    autocorrect: false,
                    style: TextStyle(fontSize: 14, color: MaColors.text),
                    decoration: InputDecoration(
                      hintText: widget.content != null
                          ? 'save as, e.g. notes/todo.md'
                          : 'new file, e.g. lib/foo.dart',
                      hintStyle: TextStyle(
                        fontSize: 14,
                        color: MaColors.textMuted,
                      ),
                      border: InputBorder.none,
                    ),
                    onChanged: (_) {
                      if (_error != null) setState(() => _error = null);
                    },
                    onSubmitted: (_) => _submit(),
                  ),
                  Text(
                    _error ??
                        (widget.content != null
                            ? 'enter saves it'
                            : 'enter creates it · end with / for a folder'),
                    key: const Key('new-file-hint'),
                    style: _error != null
                        ? muted.copyWith(color: MaColors.removed)
                        : muted,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
