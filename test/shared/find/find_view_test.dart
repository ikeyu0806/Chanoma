import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ma/shared/git/diff_parser.dart';
import 'package:ma/features/review/comment_store.dart';
import 'package:ma/shared/find/find_controller.dart';
import 'package:ma/features/editor/widgets/code_view.dart';
import 'package:ma/features/review/widgets/diff_view.dart';
import 'package:ma/shared/find/find_bar.dart';

void main() {
  testWidgets('CodeView counts matches and FindBar navigates', (tester) async {
    final fc = FindController();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              ListenableBuilder(
                listenable: fc,
                builder: (_, _) =>
                    fc.visible ? FindBar(fc) : const SizedBox.shrink(),
              ),
              Expanded(
                child: CodeView(
                  code: 'foo bar\nFoo baz\nnothing',
                  path: 'a.txt',
                  find: fc,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    fc.open();
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'foo');
    await tester.pumpAndSettle();
    expect(fc.matchCount, 2);
    expect(fc.currentIndex, 0);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(fc.currentIndex, 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(fc.visible, isFalse);
  });

  testWidgets('DiffView counts matches in both layouts', (tester) async {
    final fc = FindController()..open();
    fc.setQuery('second');
    for (final sbs in [false, true]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DiffView(
              diff: parseUnifiedDiff(
                '@@ -1,2 +1,3 @@\n first\n+second\n third\n',
              ),
              path: 'a.dart',
              comments: CommentStore(),
              sideBySide: sbs,
              find: fc,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(fc.matchCount, 1);
    }
  });
}
