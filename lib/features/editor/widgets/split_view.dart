import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../shared/theme/ma_colors.dart';
import '../layout.dart';

/// Width of the draggable strip around a divider.
const double kDividerHit = 6;

/// Two panes with a 1px divider that can be dragged to resize.
class SplitView extends StatelessWidget {
  const SplitView({
    super.key,
    required this.axis,
    required this.ratio,
    required this.first,
    required this.second,
    required this.onRatioChanged,
  });

  final SplitAxis axis;
  final double ratio;
  final Widget first;
  final Widget second;
  final ValueChanged<double> onRatioChanged;

  @override
  Widget build(BuildContext context) {
    final horizontal = axis == SplitAxis.horizontal;
    return LayoutBuilder(
      builder: (context, box) {
        final total = horizontal ? box.maxWidth : box.maxHeight;
        final avail = math.max(1.0, total - kDividerHit);
        final firstSize = avail * ratio;
        final divider = MouseRegion(
          cursor: horizontal
              ? SystemMouseCursors.resizeColumn
              : SystemMouseCursors.resizeRow,
          child: GestureDetector(
            key: Key('split-divider-${horizontal ? 'h' : 'v'}'),
            behavior: HitTestBehavior.opaque,
            onHorizontalDragUpdate: horizontal
                ? (d) => onRatioChanged(ratio + d.delta.dx / avail)
                : null,
            onVerticalDragUpdate: horizontal
                ? null
                : (d) => onRatioChanged(ratio + d.delta.dy / avail),
            child: SizedBox(
              width: horizontal ? kDividerHit : null,
              height: horizontal ? null : kDividerHit,
              child: Center(
                child: Container(
                  width: horizontal ? 1 : null,
                  height: horizontal ? null : 1,
                  color: MaColors.border,
                ),
              ),
            ),
          ),
        );
        final children = <Widget>[
          SizedBox(
            width: horizontal ? firstSize : null,
            height: horizontal ? null : firstSize,
            child: first,
          ),
          divider,
          Expanded(child: second),
        ];
        return horizontal
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              );
      },
    );
  }
}
