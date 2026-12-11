import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ma/features/review/comment_progress.dart';
import 'package:ma/features/review/review_comment.dart';
import 'package:ma/features/review/widgets/comment_widgets.dart';

void main() {
  testWidgets('template chip inserts text, appending on a new line', (
    tester,
  ) async {
    var edited = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CommentEditor(
            templates: const ['A', 'B'],
            onEditTemplates: () => edited++,
            onSubmit: (_) {},
            onCancel: () {},
          ),
        ),
      ),
    );
    await tester.tap(find.text('A'));
    await tester.pump();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'A',
    );
    await tester.tap(find.text('B'));
    await tester.pump();
    final c = tester.widget<TextField>(find.byType(TextField)).controller!;
    expect(c.text, 'A\nB');
    expect(c.selection.baseOffset, 3);
    await tester.tap(find.text('edit templates'));
    expect(edited, 1);
  });

  testWidgets('resolved card is collapsed with a restore button', (
    tester,
  ) async {
    bool? resolved;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CommentCard(
            comment: const ReviewComment(id: 'c1', path: 'a', body: 'body'),
            state: CommentState.resolved,
            onResolved: (v) => resolved = v,
            onEdit: () {},
            onDelete: () {},
          ),
        ),
      ),
    );
    expect(find.text('reopen'), findsOneWidget);
    expect(find.byIcon(Icons.edit_outlined), findsNothing);
    await tester.tap(find.text('reopen'));
    expect(resolved, false);
  });

  testWidgets('sent card offers resolve', (tester) async {
    bool? resolved;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CommentCard(
            comment: const ReviewComment(id: 'c1', path: 'a', body: 'body'),
            state: CommentState.addressed,
            onResolved: (v) => resolved = v,
            onEdit: () {},
            onDelete: () {},
          ),
        ),
      ),
    );
    expect(find.text('addressed'), findsOneWidget);
    await tester.tap(find.text('resolve'));
    expect(resolved, true);
  });
}
