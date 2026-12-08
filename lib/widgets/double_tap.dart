/// Tells a second tap on the same target from a first one, without delaying
/// the first (unlike a double-tap gesture recognizer). Used so a single click
/// can open a preview at once while a double click pins it.
class DoubleTapTracker {
  DoubleTapTracker({
    this.window = const Duration(milliseconds: 400),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final Duration window;
  final DateTime Function() _now;
  Object? _last;
  DateTime _at = DateTime.fromMillisecondsSinceEpoch(0);

  /// Records a tap on [target]; true when it is the second of a double tap.
  bool tap(Object target) {
    final now = _now();
    final second = _last == target && now.difference(_at) <= window;
    _last = second ? null : target;
    _at = now;
    return second;
  }
}
