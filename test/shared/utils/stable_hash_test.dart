import 'package:flutter_test/flutter_test.dart';
import 'package:ma/shared/utils/stable_hash.dart';

void main() {
  test('known vectors', () {
    expect(stableHash(''), 'cbf29ce484222325');
    expect(stableHash('a'), 'af63dc4c8601ec8c');
  });

  test('deterministic and distinct', () {
    expect(stableHash('hello'), stableHash('hello'));
    expect(stableHash('hello'), isNot(stableHash('hellp')));
    expect(stableHash('日本語'), hasLength(16));
  });
}
