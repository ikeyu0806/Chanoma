import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../features/editor/edit_buffer.dart';
import '../../shared/theme/ma_colors.dart';

enum _Choice { save, discard }

/// Asks what to do with unsaved changes before quitting, and saves them if
/// asked to. Returns whether the app may quit.
Future<bool> confirmQuit(BuildContext context, EditBuffers buffers) async {
  final dirty = buffers.dirtyBuffers.toList();
  if (dirty.isEmpty) return true;
  final choice = await showDialog<_Choice>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: MaColors.surface,
      title: Text(
        'Save changes before quitting?',
        style: TextStyle(fontSize: 16, color: MaColors.text),
      ),
      content: Text(
        dirty.map((b) => p.basename(b.path)).join('\n'),
        maxLines: 10,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 13, color: MaColors.textSecondary),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(_Choice.discard),
          child: const Text('don\'t save'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('cancel'),
        ),
        FilledButton(
          autofocus: true,
          onPressed: () => Navigator.of(context).pop(_Choice.save),
          child: const Text('save'),
        ),
      ],
    ),
  );
  if (choice == null) return false;
  if (choice == _Choice.discard) return true;
  var saved = true;
  for (final b in dirty) {
    saved = await b.save() && saved;
  }
  return saved;
}
