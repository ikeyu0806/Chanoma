import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ma/shared/git/diff_parser.dart';
import 'package:ma/features/review/comment_store.dart';
import 'package:ma/features/review/review_comment.dart';
import 'package:ma/shared/theme/ma_colors.dart';
import 'package:ma/features/review/widgets/diff_view.dart';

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
    await tester.tap(find.text('add note  ⌘⏎'));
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

  const sbs = '''@@ -1,3 +1,3 @@
 ctx
-old line
+new line
 tail
''';

  Widget view({
    bool sideBySide = false,
    Future<List<String>?> Function()? loader,
    bool collapsed = false,
    String diff = sbs,
  }) =>
      MaterialApp(
        home: Scaffold(
          body: DiffView(
            diff: parseUnifiedDiff(diff),
            path: 'a.dart',
            comments: CommentStore(),
            sideBySide: sideBySide,
            loadNewFileLines: loader,
            collapsedByDefault: collapsed,
          ),
        ),
      );

  testWidgets('side by side pairs removed and added', (tester) async {
    await tester.pumpWidget(view(sideBySide: true));
    expect(find.byKey(const Key('pair-row-0')), findsOneWidget);
    expect(find.byKey(const Key('pair-row-1')), findsOneWidget);
    expect(find.byKey(const Key('pair-row-2')), findsOneWidget);
    expect(find.byKey(const Key('pair-row-3')), findsNothing);
    expect(find.textContaining('old line', findRichText: true), findsOneWidget);
    expect(find.textContaining('new line', findRichText: true), findsOneWidget);
    // Both halves of the changed pair sit on the same row.
    final y1 = tester.getCenter(find.byKey(const Key('gutter-old-2'))).dy;
    final y2 = tester.getCenter(find.byKey(const Key('gutter-new-2'))).dy;
    expect(y1, y2);
  });

  testWidgets('gap row expands with file lines', (tester) async {
    const diff = '''@@ -5,1 +5,1 @@
-x
+y
''';
    final lines = List.generate(10, (i) => 'line${i + 1}');
    lines[4] = 'y';
    await tester.pumpWidget(view(diff: diff, loader: () async => lines));
    expect(find.text('\u22ef 4 unchanged lines \u22ef'), findsOneWidget);
    expect(find.text('\u22ef show more \u22ef'), findsOneWidget);
    await tester.tap(find.byKey(const Key('gap-0')));
    await tester.pumpAndSettle();
    expect(find.textContaining('line3', findRichText: true), findsOneWidget);
    expect(find.text('\u22ef 4 unchanged lines \u22ef'), findsNothing);
    await tester.tap(find.byKey(const Key('gap-1')));
    await tester.pumpAndSettle();
    expect(find.textContaining('line10', findRichText: true), findsOneWidget);
  });

  testWidgets('collapsedByDefault hides until revealed', (tester) async {
    await tester.pumpWidget(view(collapsed: true));
    expect(find.text('generated file'), findsOneWidget);
    expect(find.text('+1 −1 lines'), findsOneWidget);
    expect(find.textContaining('new line', findRichText: true), findsNothing);
    await tester.tap(find.text('show diff'));
    await tester.pump();
    expect(find.textContaining('new line', findRichText: true), findsOneWidget);
  });

  testWidgets('flaggedNewLines marks lines with a warning border',
      (tester) async {
    for (final sideBySide in [false, true]) {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: DiffView(
            diff: parseUnifiedDiff(_diff),
            path: 'a.dart',
            comments: CommentStore(),
            sideBySide: sideBySide,
            flaggedNewLines: const {2},
          ),
        ),
      ));
      final box = tester.widget<Container>(find.byKey(const Key('flag-new-2')));
      final deco = box.decoration! as BoxDecoration;
      expect((deco.border! as Border).left.color, MaColors.warning);
      expect(find.byKey(const Key('flag-new-1')), findsNothing);
      expect(find.byKey(const Key('flag-new-3')), findsNothing);
    }
  });
}
