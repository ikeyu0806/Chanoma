import 'package:flutter/foundation.dart';

/// Reading text size for the content pane, in 10% steps from 80% to 160%.
class TextScaleController extends ChangeNotifier {
  TextScaleController({double scale = 1.0}) : _step = _stepOf(scale);

  static const int minStep = 8;
  static const int maxStep = 16;
  static const int defaultStep = 10;

  int _step;

  static int _stepOf(double scale) =>
      (scale * 10).round().clamp(minStep, maxStep);

  double get scale => _step / 10;
  int get percent => _step * 10;
  String get label => '$percent%';
  bool get canDecrease => _step > minStep;
  bool get canIncrease => _step < maxStep;

  /// Sets the scale (e.g. when restored from settings), snapped to a step.
  void setScale(double scale) => _set(_stepOf(scale));

  void increase() => _set(_step + 1);
  void decrease() => _set(_step - 1);
  void reset() => _set(defaultStep);

  void _set(int step) {
    final next = step.clamp(minStep, maxStep);
    if (next == _step) return;
    _step = next;
    notifyListeners();
  }
}
