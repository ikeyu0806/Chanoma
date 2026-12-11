import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ma/features/ai_notes/claude_log_reader.dart';
import 'package:ma/features/ai_notes/widgets/ai_notes_panel.dart';

AiEditNote note(String prompt, String expl, DateTime t) => AiEditNote(
  path: 'lib/a.dart',
  timestamp: t,
  prompt: prompt,
  explanation: expl,
  tool: 'Edit',
  isSubagent: false,
  sessionId: 's1',
);

void main() {
  testWidgets('shows prompt and explanation, expands older notes', (
    tester,
  ) async {
    final now = DateTime.now();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AiNotesPanel(
            notes: [
              note('newest prompt', 'newest explanation', now),
              note(
                'older prompt',
                'older explanation',
                now.subtract(const Duration(days: 2)),
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.text('claude\'s notes'), findsOneWidget);
    expect(find.text('newest prompt'), findsOneWidget);
    expect(find.text('newest explanation'), findsOneWidget);
    expect(find.text('older prompt'), findsNothing);
    await tester.tap(find.text('1 older'));
    await tester.pump();
    expect(find.text('older prompt'), findsOneWidget);
  });
}
