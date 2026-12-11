import 'package:flutter_test/flutter_test.dart';
import 'package:ma/shared/find/find_controller.dart';

void main() {
  test('next and previous wrap around', () {
    final c = FindController()..setMatchCount(3);
    c.next();
    c.next();
    expect(c.currentIndex, 2);
    c.next();
    expect(c.currentIndex, 0);
    c.previous();
    expect(c.currentIndex, 2);
  });

  test('setMatchCount clamps the index', () {
    final c = FindController()..setMatchCount(5);
    c.next();
    c.next();
    c.next();
    c.next();
    expect(c.currentIndex, 4);
    c.setMatchCount(2);
    expect(c.currentIndex, 1);
    c.setMatchCount(0);
    expect(c.currentIndex, 0);
  });

  test('open, setQuery and close', () {
    final c = FindController()..open();
    expect(c.visible, isTrue);
    c.setMatchCount(2);
    c.next();
    c.setQuery('x');
    expect(c.currentIndex, 0);
    c.close();
    expect(c.visible, isFalse);
    expect(c.query, '');
  });
}
