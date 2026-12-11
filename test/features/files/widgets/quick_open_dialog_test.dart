import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ma/features/files/widgets/quick_open_dialog.dart';

void main() {
  testWidgets('typing filters and Enter returns the top result', (tester) async {
    String? result;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async {
            result = await showQuickOpenDialog(
              context,
              loadFiles: () async => [
                'lib/main.dart',
                'lib/workspace/workspace_screen.dart',
                'README.md',
              ],
              changedPaths: {'README.md'},
            );
          },
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('workspace_screen.dart'), findsOneWidget);
    expect(find.text('changed'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'wsc');
    await tester.pump();
    expect(find.text('main.dart'), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(result, 'lib/workspace/workspace_screen.dart');
  });

  testWidgets('arrows move selection and Esc closes', (tester) async {
    String? result = 'unset';
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async {
            result = await showQuickOpenDialog(
              context,
              loadFiles: () async => ['a.txt', 'ab.txt'],
              changedPaths: {},
            );
          },
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'a');
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(result, 'ab.txt');
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(result, isNull);
  });
}
