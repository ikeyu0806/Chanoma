import 'package:material_ui/material_ui.dart';

import '../../../shared/theme/ma_colors.dart';
import '../risk_detector.dart';

/// Chips summarising a file's risk flags (one per kind, with line numbers).
class RiskChips extends StatelessWidget {
  const RiskChips(this.flags, {super.key});

  final List<RiskFlag> flags;

  @override
  Widget build(BuildContext context) {
    final byKind = <RiskKind, List<RiskFlag>>{};
    for (final f in flags) {
      byKind.putIfAbsent(f.kind, () => []).add(f);
    }
    final kinds = byKind.keys.toList()
      ..sort((a, b) {
        final s = riskSeverity(b).index - riskSeverity(a).index;
        return s != 0 ? s : a.index - b.index;
      });
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final k in kinds) _chip(k, byKind[k]!),
      ],
    );
  }

  Widget _chip(RiskKind kind, List<RiskFlag> list) {
    final low = riskSeverity(kind) == RiskSeverity.low;
    final lines = [
      for (final f in list)
        if (f.newLine != null) f.newLine!,
    ];
    var text = riskLabel(kind);
    if (low && list.length > 1) text += ' ×${list.length}';
    if (lines.isNotEmpty) {
      text += ' ${lines.take(3).map((n) => 'L$n').join(', ')}';
      if (lines.length > 3) text += '…';
    }
    return Container(
      key: Key('risk-chip-${kind.name}'),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: low ? MaColors.selection : MaColors.warningBg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          color: low ? MaColors.selectionText : MaColors.warning,
        ),
      ),
    );
  }
}
