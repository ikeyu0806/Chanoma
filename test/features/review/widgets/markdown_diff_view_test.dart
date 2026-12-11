import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ma/features/review/widgets/markdown_diff_view.dart';

Widget _app(String old, String neu) => MaterialApp(
      home: Scaffold(
        body: MarkdownDiffView(
          loadOld: () async => old,
          loadNew: () async => neu,
          path: 'README.md',
        ),
      ),
    );

void main() {
  testWidgets('shows added and removed blocks with legend', (tester) async {
    await tester.pumpWidget(_app('keep\n\nold paragraph', 'keep\n\nnew paragraph'));
    await tester.pumpAndSettle();
    expect(find.text('old paragraph'), findsOneWidget);
    expect(find.text('new paragraph'), findsOneWidget);
    expect(find.text('keep'), findsOneWidget);
    expect(find.text('added'), findsOneWidget);
    expect(find.text('removed'), findsOneWidget);
    expect(find.text('compared paragraph by paragraph'), findsOneWidget);
  });

  testWidgets('shows empty state when unchanged', (tester) async {
    await tester.pumpWidget(_app('same', 'same'));
    await tester.pumpAndSettle();
    expect(find.text('document unchanged'), findsOneWidget);
  });
}
