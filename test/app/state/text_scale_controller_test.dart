import 'package:flutter_test/flutter_test.dart';
import 'package:ma/app/state/text_scale_controller.dart';

void main() {
  test('defaults to 100%', () {
    final c = TextScaleController();
    expect(c.scale, 1.0);
    expect(c.label, '100%');
  });

  test('steps up and down by 10% without drift', () {
    final c = TextScaleController();
    for (var i = 0; i < 3; i++) {
      c.increase();
    }
    expect(c.scale, 1.3);
    expect(c.label, '130%');
    c.decrease();
    expect(c.scale, 1.2);
  });

  test('clamps to 80%..160%', () {
    final c = TextScaleController();
    for (var i = 0; i < 20; i++) {
      c.increase();
    }
    expect(c.label, '160%');
    expect(c.canIncrease, isFalse);
    for (var i = 0; i < 20; i++) {
      c.decrease();
    }
    expect(c.label, '80%');
    expect(c.canDecrease, isFalse);
  });

  test('reset returns to 100% and notifies only on change', () {
    final c = TextScaleController(scale: 1.4);
    var n = 0;
    c.addListener(() => n++);
    c.reset();
    expect(c.label, '100%');
    c.reset();
    expect(n, 1);
  });

  test('setScale snaps and clamps', () {
    final c = TextScaleController()..setScale(2.0);
    expect(c.scale, 1.6);
    c.setScale(1.04);
    expect(c.scale, 1.0);
  });
}
