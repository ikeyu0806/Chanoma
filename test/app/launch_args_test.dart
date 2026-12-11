import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ma/main.dart';

void main() {
  test('initialFolderFromArgs picks the first existing directory', () {
    final dir = Directory.systemTemp.createTempSync('ma_args');
    addTearDown(() => dir.deleteSync(recursive: true));
    expect(
      initialFolderFromArgs(
          ['-NSDocumentRevisionsDebugMode', 'YES', '/no/such/dir', dir.path]),
      dir.absolute.path,
    );
    expect(initialFolderFromArgs([]), isNull);
  });
}
