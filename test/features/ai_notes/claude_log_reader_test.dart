import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ma/features/ai_notes/claude_log_reader.dart';

String line(Map<String, dynamic> m) => jsonEncode(m);

Map<String, dynamic> user(String ts, Object content, {bool meta = false}) => {
  'type': 'user',
  'timestamp': ts,
  if (meta) 'isMeta': true,
  'message': {'role': 'user', 'content': content},
};

Map<String, dynamic> assistant(String ts, List<Map<String, dynamic>> blocks) =>
    {
      'type': 'assistant',
      'timestamp': ts,
      'message': {'role': 'assistant', 'content': blocks},
    };

Map<String, dynamic> edit(String path, {String name = 'Edit'}) => {
  'type': 'tool_use',
  'name': name,
  'input': {'file_path': path},
};

void main() {
  late Directory tmp;
  late String root;
  late String claudeDir;
  late Directory projectDir;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('ma_claude_');
    root = '${tmp.path}/my proj';
    claudeDir = '${tmp.path}/claude';
    projectDir = Directory('$claudeDir/projects/${claudeProjectSlug(root)}')
      ..createSync(recursive: true);

    File('${projectDir.path}/s1.jsonl').writeAsStringSync(
      [
        line(user('2026-12-01T01:00:00.000Z', 'first prompt')),
        line(
          assistant('2026-12-01T01:00:05.000Z', [
            {'type': 'thinking', 'thinking': 'hidden'},
            {'type': 'text', 'text': 'explaining first edit'},
            edit('$root/lib/a.dart'),
          ]),
        ),
        line(
          user('2026-12-01T01:00:06.000Z', [
            {'type': 'tool_result', 'content': 'ok'},
          ]),
        ),
        line(
          assistant('2026-12-01T01:00:07.000Z', [
            edit('/elsewhere/other.dart', name: 'Write'),
          ]),
        ),
        line(user('2026-12-01T01:00:08.000Z', 'meta text', meta: true)),
        line(
          user(
            '2026-12-01T01:00:09.000Z',
            '<system-reminder>only a reminder</system-reminder>',
          ),
        ),
        'not json {{{',
        line(
          user('2026-12-01T02:00:00.000Z', [
            {'type': 'text', 'text': 'second prompt'},
          ]),
        ),
        line(
          assistant('2026-12-01T02:00:05.000Z', [
            {'type': 'text', 'text': 'explaining second edit'},
            edit('$root/lib/a.dart', name: 'Write'),
          ]),
        ),
      ].join('\n'),
    );

    final sub = Directory('${projectDir.path}/s1/subagents')
      ..createSync(recursive: true);
    File('${sub.path}/agent-x.jsonl').writeAsStringSync(
      [
        line(user('2026-12-01T03:00:00.000Z', 'subagent task')),
        line(assistant('2026-12-01T03:00:05.000Z', [edit('$root/lib/b.dart')])),
      ].join('\n'),
    );
  });

  tearDown(() => tmp.deleteSync(recursive: true));

  test('slug replaces non-alphanumerics', () {
    expect(claudeProjectSlug('/Users/me/work/my app'), '-Users-me-work-my-app');
  });

  test('extracts notes newest first', () async {
    final notes = await loadAiEditNotes(root, claudeDir: claudeDir);
    expect(notes.keys.toSet(), {'lib/a.dart', 'lib/b.dart'});
    final a = notes['lib/a.dart']!;
    expect(a.length, 2);
    expect(a[0].prompt, 'second prompt');
    expect(a[0].explanation, 'explaining second edit');
    expect(a[0].tool, 'Write');
    expect(a[0].sessionId, 's1');
    expect(a[0].isSubagent, isFalse);
    expect(a[1].prompt, 'first prompt');
    expect(a[1].explanation, 'explaining first edit');
    final b = notes['lib/b.dart']!.single;
    expect(b.isSubagent, isTrue);
    expect(b.prompt, 'subagent task');
    expect(b.explanation, '');
    expect(b.sessionId, 's1');
  });

  test('perPath caps notes', () async {
    final notes = await loadAiEditNotes(root, claudeDir: claudeDir, perPath: 1);
    final a = notes['lib/a.dart']!;
    expect(a.length, 1);
    expect(a.single.prompt, 'second prompt');
  });

  test('maxAge filters old files', () async {
    final f = File('${projectDir.path}/s1.jsonl');
    f.setLastModifiedSync(DateTime.now().subtract(const Duration(days: 30)));
    final notes = await loadAiEditNotes(root, claudeDir: claudeDir);
    expect(notes.keys.toSet(), {'lib/b.dart'});
  });

  test('missing directory gives empty map', () async {
    expect(await loadAiEditNotes('/nope/x', claudeDir: claudeDir), isEmpty);
  });

  test('background loader works', () async {
    final notes = await loadAiEditNotesInBackground(root, claudeDir: claudeDir);
    expect(notes['lib/a.dart'], isNotNull);
  });
}
