import 'package:material_ui/material_ui.dart';

import '../ai/claude_log_reader.dart';
import '../theme/ma_colors.dart';

String _two(int n) => n.toString().padLeft(2, '0');

String _timeLabel(AiEditNote n, {DateTime? now}) {
  final t = n.timestamp;
  final today = now ?? DateTime.now();
  final hm = '${_two(t.hour)}:${_two(t.minute)}';
  final sameDay =
      t.year == today.year && t.month == today.month && t.day == today.day;
  final base = sameDay ? hm : '${t.month}/${t.day} $hm';
  return n.isSubagent ? '$base · サブエージェント' : base;
}

/// What the AI was asked and how it explained its edit to the shown file.
class AiNotesPanel extends StatefulWidget {
  const AiNotesPanel({super.key, required this.notes});

  final List<AiEditNote> notes;

  @override
  State<AiNotesPanel> createState() => _AiNotesPanelState();
}

class _AiNotesPanelState extends State<AiNotesPanel> {
  bool _expanded = false;
  bool _showOlder = false;

  @override
  Widget build(BuildContext context) {
    if (widget.notes.isEmpty) return const SizedBox.shrink();
    final newest = widget.notes.first;
    final older = widget.notes.skip(1).toList();
    final long = newest.prompt.length > 80 || newest.explanation.length > 160;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
      decoration: BoxDecoration(
        color: MaColors.accentSoft.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.smart_toy_outlined,
                size: 14,
                color: MaColors.accentText,
              ),
              const SizedBox(width: 6),
              const Text(
                'AIのメモ',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: MaColors.accentText,
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  _timeLabel(newest),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    color: MaColors.textMuted,
                  ),
                ),
              ),
              const Spacer(),
              if (older.isNotEmpty)
                TextButton(
                  style: TextButton.styleFrom(
                    textStyle: const TextStyle(fontSize: 11),
                    minimumSize: const Size(0, 24),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  onPressed: () => setState(() => _showOlder = !_showOlder),
                  child: Text('他${older.length}件'),
                ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            '依頼',
            style: TextStyle(fontSize: 11, color: MaColors.textMuted),
          ),
          const SizedBox(height: 2),
          Text(
            newest.prompt,
            maxLines: _expanded ? null : 2,
            overflow: _expanded ? TextOverflow.visible : TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12.5, color: MaColors.text),
          ),
          if (newest.explanation.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              newest.explanation,
              maxLines: _expanded ? null : 4,
              overflow: _expanded
                  ? TextOverflow.visible
                  : TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13,
                height: 1.6,
                color: MaColors.text,
              ),
            ),
          ],
          if (long)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                style: TextButton.styleFrom(
                  textStyle: const TextStyle(fontSize: 11),
                  minimumSize: const Size(0, 24),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: () => setState(() => _expanded = !_expanded),
                child: Text(_expanded ? '閉じる' : 'もっと見る'),
              ),
            ),
          if (_showOlder && older.isNotEmpty) ...[
            const SizedBox(height: 6),
            for (var i = 0; i < older.length; i++) ...[
              if (i > 0)
                const Divider(
                  height: 0.5,
                  thickness: 0.5,
                  color: MaColors.border,
                ),
              _OlderNote(older[i]),
            ],
          ],
        ],
      ),
    );
  }
}

String _firstLines(String s, int n) =>
    s.split('\n').where((l) => l.trim().isNotEmpty).take(n).join('\n');

class _OlderNote extends StatelessWidget {
  const _OlderNote(this.note);

  final AiEditNote note;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _timeLabel(note),
            style: const TextStyle(fontSize: 11, color: MaColors.textMuted),
          ),
          const SizedBox(height: 2),
          Text(
            _firstLines(note.prompt, 1),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, color: MaColors.text),
          ),
          if (note.explanation.isNotEmpty)
            Text(
              _firstLines(note.explanation, 2),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                color: MaColors.textSecondary,
              ),
            ),
        ],
      ),
    );
  }
}
