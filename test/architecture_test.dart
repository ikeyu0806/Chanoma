import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

/// Where a file under lib/ belongs: `app`, `shared`, or `features/<name>`.
String _area(String path) {
  final parts = p.split(p.relative(path, from: 'lib'));
  return parts.first == 'features' ? 'features/${parts[1]}' : parts.first;
}

void main() {
  test('imports go one way: app -> features -> shared', () {
    final import = RegExp(
      r'''^(?:import|export)\s+['"]([^'"]+)['"]''',
      multiLine: true,
    );
    final violations = <String>[];
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || p.extension(file.path) != '.dart') continue;
      final from = _area(file.path);
      if (from != 'shared' && !from.startsWith('features/')) continue;
      for (final match in import.allMatches(file.readAsStringSync())) {
        final uri = match.group(1)!;
        final String target;
        if (uri.startsWith('package:ma/')) {
          target = p.join('lib', uri.substring('package:ma/'.length));
        } else if (uri.contains(':')) {
          continue;
        } else {
          target = p.normalize(p.join(p.dirname(file.path), uri));
        }
        final to = _area(target);
        if (to != from && to != 'shared') {
          violations.add('${file.path} -> $target');
        }
      }
    }
    expect(violations, isEmpty);
  });
}
