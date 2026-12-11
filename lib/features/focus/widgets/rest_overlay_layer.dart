import 'package:material_ui/material_ui.dart';

import '../focus_timer.dart';
import 'rest_overlay.dart';

/// Covers the window with [RestOverlay] during a break, until dismissed.
class RestOverlayLayer extends StatefulWidget {
  const RestOverlayLayer({super.key, required this.timer});

  final FocusTimer timer;

  @override
  State<RestOverlayLayer> createState() => _RestOverlayLayerState();
}

class _RestOverlayLayerState extends State<RestOverlayLayer> {
  bool _dismissed = false;
  late FocusPhase _lastPhase;

  @override
  void initState() {
    super.initState();
    _lastPhase = widget.timer.phase;
    widget.timer.addListener(_onTimerChange);
  }

  @override
  void dispose() {
    widget.timer.removeListener(_onTimerChange);
    super.dispose();
  }

  void _onTimerChange() {
    setState(() {
      if (widget.timer.phase == _lastPhase) return;
      _lastPhase = widget.timer.phase;
      _dismissed = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.timer;
    final show = t.isRunning && t.phase != FocusPhase.focus && !_dismissed;
    if (!show) return const SizedBox.shrink();
    return RestOverlay(
      timer: t,
      onDismiss: () => setState(() => _dismissed = true),
    );
  }
}
