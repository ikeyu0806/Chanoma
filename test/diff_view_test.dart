import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ma/git/diff_parser.dart';
import 'package:ma/review/comment_store.dart';
import 'package:ma/review/review_comment.dart';
import 'package:ma/widgets/diff_view.dart';

const _diff = '''@@ -1,2 +1,3 @@
 first
+second
 third
''';

Widget _app(CommentStore store, int request) => MaterialApp(
      home: Scaffold(
        body: DiffView(
          diff: parseUnifiedDiff(_diff),
          path: 'a.dart',
          comments: store,
          fileCommentRequest: request,
        ),
      ),
    );

void main() {
  testWidgets('adds line and file comments', (tester) async {
    final store = CommentStore();
    await tester.pumpWidget(_app(store, 0));
    await tester.tap(find.byKey(const Key('gutter-new-2')));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'fix this');
    await tester.tap(find.text('コメント  ⌘⏎'));
    await tester.pump();
    expect(store.count, 1);
    final c = store.all.single;
    expect(c.side, CommentSide.newSide);
    expect(c.line, 2);
    expect(c.lineText, 'second');
    expect(find.text('fix this'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);

    await tester.pumpWidget(_app(store, 1));
    await tester.pump();
    expect(find.byType(TextField), findsOneWidget);
  });
}
