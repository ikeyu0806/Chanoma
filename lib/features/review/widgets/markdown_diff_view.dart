import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/theme/ma_colors.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/markdown_view.dart';
import '../markdown_blocks.dart';

/// Renders a Markdown file's change as formatted blocks: added blocks are
/// highlighted, removed blocks are dimmed.
class MarkdownDiffView extends StatefulWidget {
  const MarkdownDiffView({
    super.key,
    required this.loadOld,
    required this.loadNew,
    required this.path,
    this.revision = 0,
  });

  final Future<String> Function() loadOld;
  final Future<String> Function() loadNew;
  final String path;

  /// Bump to reload the contents (e.g. after the review refreshes).
  final int revision;

  @override
  State<MarkdownDiffView> createState() => _MarkdownDiffViewState();
}

class _MarkdownDiffViewState extends State<MarkdownDiffView> {
  late Future<List<BlockDiff>> _future = _load();

  Future<List<BlockDiff>> _load() async {
    final results = await Future.wait([widget.loadOld(), widget.loadNew()]);
    return diffBlocks(
      splitMarkdownBlocks(results[0]),
      splitMarkdownBlocks(results[1]),
    );
  }

  @override
  void didUpdateWidget(MarkdownDiffView old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path || old.revision != widget.revision) {
      _future = _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<BlockDiff>>(
      future: _future,
      builder: (context, snapshot) {
        final blocks = snapshot.data;
        if (blocks == null) {
          return Center(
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
        if (blocks.every((b) => b.change == BlockChange.same)) {
          return const EmptyState(title: 'document unchanged');
        }
        final styleSheet = maMarkdownStyleSheet();
        final builders = maMarkdownBuilders();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(40, 4, 40, 0),
              child: _Legend(),
            ),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(
                  horizontal: 40,
                  vertical: 28,
                ),
                itemCount: blocks.length,
                itemBuilder: (context, i) =>
                    _block(blocks[i], styleSheet, builders),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _block(
    BlockDiff b,
    MarkdownStyleSheet styleSheet,
    Map<String, MarkdownElementBuilder> builders,
  ) {
    final body = MarkdownBody(
      data: b.text,
      selectable: true,
      styleSheet: styleSheet,
      builders: builders,
    );
    switch (b.change) {
      case BlockChange.same:
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: body,
        );
      case BlockChange.added:
        return Container(
          margin: const EdgeInsets.symmetric(vertical: 3),
          padding: const EdgeInsets.fromLTRB(14, 6, 10, 6),
          decoration: BoxDecoration(
            color: MaColors.addedBg,
            border: Border(left: BorderSide(color: MaColors.added, width: 3)),
          ),
          child: body,
        );
      case BlockChange.removed:
        return Opacity(
          opacity: 0.6,
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 3),
            padding: const EdgeInsets.fromLTRB(14, 6, 10, 6),
            decoration: BoxDecoration(
              color: MaColors.removedBg,
              border: Border(
                left: BorderSide(color: MaColors.removed, width: 3),
              ),
            ),
            child: body,
          ),
        );
    }
  }
}

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(fontSize: 11, color: MaColors.textMuted);
    Widget swatch(Color c, Color border) => Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(
        color: c,
        border: Border.all(color: border, width: 0.5),
      ),
    );
    return Row(
      children: [
        swatch(MaColors.addedBg, MaColors.added),
        const SizedBox(width: 4),
        Text('added', style: style),
        const SizedBox(width: 12),
        swatch(MaColors.removedBg, MaColors.removed),
        const SizedBox(width: 4),
        Text('removed', style: style),
        const SizedBox(width: 16),
        Flexible(
          child: Text(
            'compared paragraph by paragraph',
            style: style,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
