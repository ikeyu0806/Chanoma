import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;

/// What the AI was asked and how it explained an edit to one file, recovered
/// from Claude Code's local session logs.
class AiEditNote {
  const AiEditNote({
    required this.path,
    required this.timestamp,
    required this.prompt,
    required this.explanation,
    required this.tool,
    required this.isSubagent,
    required this.sessionId,
  });

  /// Relative to the project root, '/' separated.
  final String path;

  /// Local time.
  final DateTime timestamp;

  /// The user/task prompt of the turn (trimmed, max 600 chars + '…').
  final String prompt;

  /// Assistant text written before this edit within the same turn
  /// (max 1200 chars + '…'; '' if none).
  final String explanation;

  /// 'Edit' | 'Write' | 'MultiEdit' | 'NotebookEdit'.
  final String tool;
  final bool isSubagent;
  final String sessionId;
}

/// Claude Code's project directory name: every non-alphanumeric character of
/// the absolute project root becomes '-'.
String claudeProjectSlug(String root) =>
    root.replaceAll(RegExp(r'[^A-Za-z0-9]'), '-');

const _editTools = {'Edit', 'Write', 'MultiEdit', 'NotebookEdit'};
const _maxFileBytes = 80 * 1024 * 1024;
const _maxPromptChars = 600;
const _maxExplanationChars = 1200;

final _wrapperBlock = RegExp(r'<([a-z-]+)>[\s\S]*?</\1>');

String _clip(String s, int max) =>
    s.length > max ? '${s.substring(0, max)}…' : s;

/// Returns the prompt text of a user message, or null if it is not a prompt.
String? _promptOf(Object? content) {
  String text;
  if (content is String) {
    text = content;
  } else if (content is List) {
    final parts = <String>[];
    for (final b in content) {
      if (b is Map && b['type'] == 'text' && b['text'] is String) {
        parts.add(b['text'] as String);
      }
    }
    text = parts.join('\n');
  } else {
    return null;
  }
  text = text.replaceAll(_wrapperBlock, '').trim();
  return text.isEmpty ? null : text;
}

Future<Map<String, List<AiEditNote>>> loadAiEditNotes(
  String root, {
  String? claudeDir,
  Duration maxAge = const Duration(days: 14),
  int maxSessionFiles = 40,
  int perPath = 5,
}) async {
  final base = claudeDir ?? '${Platform.environment['HOME']}/.claude';
  final normRoot = p.normalize(root);
  final projectDir = Directory(
    p.join(base, 'projects', claudeProjectSlug(root)),
  );
  if (!await projectDir.exists()) return {};

  final cutoff = DateTime.now().subtract(maxAge);
  final candidates = <(File, DateTime, bool)>[];

  Future<void> consider(File f, bool sub) async {
    try {
      final stat = await f.stat();
      if (stat.modified.isBefore(cutoff) || stat.size > _maxFileBytes) return;
      candidates.add((f, stat.modified, sub));
    } catch (_) {}
  }

  try {
    await for (final e in projectDir.list(followLinks: false)) {
      if (e is File && e.path.endsWith('.jsonl')) {
        await consider(e, false);
      } else if (e is Directory) {
        final subDir = Directory(p.join(e.path, 'subagents'));
        if (!await subDir.exists()) continue;
        await for (final s in subDir.list(followLinks: false)) {
          if (s is File && s.path.endsWith('.jsonl')) await consider(s, true);
        }
      }
    }
  } catch (_) {}

  candidates.sort((a, b) => b.$2.compareTo(a.$2));
  final result = <String, List<AiEditNote>>{};
  for (final (file, _, sub) in candidates.take(maxSessionFiles)) {
    await _parseFile(file, sub, normRoot, result);
  }
  for (final list in result.values) {
    list.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    if (list.length > perPath) list.removeRange(perPath, list.length);
  }
  return result;
}

Future<void> _parseFile(
  File file,
  bool isSubagent,
  String root,
  Map<String, List<AiEditNote>> out,
) async {
  final sessionId = isSubagent
      ? p.basename(p.dirname(p.dirname(file.path)))
      : p.basenameWithoutExtension(file.path);
  String currentPrompt = '';
  var hasPrompt = false;
  var recentText = '';
  try {
    final lines = file
        .openRead()
        .transform(utf8.decoder)
        .transform(const LineSplitter());
    await for (final line in lines) {
      if (line.isEmpty) continue;
      Object? decoded;
      try {
        decoded = jsonDecode(line);
      } catch (_) {
        continue;
      }
      if (decoded is! Map) continue;
      final type = decoded['type'];
      if (type != 'user' && type != 'assistant') continue;
      if (decoded['isMeta'] == true) continue;
      final message = decoded['message'];
      if (message is! Map) continue;
      final content = message['content'];

      if (type == 'user') {
        final prompt = _promptOf(content);
        if (prompt == null) continue;
        if (isSubagent && hasPrompt) continue;
        currentPrompt = _clip(prompt, _maxPromptChars);
        hasPrompt = true;
        recentText = '';
        continue;
      }

      if (content is! List) continue;
      final ts = DateTime.tryParse('${decoded['timestamp']}')?.toLocal();
      for (final b in content) {
        if (b is! Map) continue;
        final bt = b['type'];
        if (bt == 'text') {
          final t = b['text'];
          if (t is String && t.trim().isNotEmpty) recentText = t.trim();
        } else if (bt == 'tool_use') {
          final name = b['name'];
          if (name is! String || !_editTools.contains(name)) continue;
          final input = b['input'];
          if (input is! Map || ts == null) continue;
          final fp = input['file_path'] ?? input['notebook_path'];
          if (fp is! String || fp.isEmpty) continue;
          final abs = p.normalize(fp);
          if (!p.isAbsolute(abs) || !p.isWithin(root, abs)) continue;
          final rel = p.posix.joinAll(p.split(p.relative(abs, from: root)));
          out
              .putIfAbsent(rel, () => [])
              .add(
                AiEditNote(
                  path: rel,
                  timestamp: ts,
                  prompt: currentPrompt,
                  explanation: _clip(recentText, _maxExplanationChars),
                  tool: name,
                  isSubagent: isSubagent,
                  sessionId: sessionId,
                ),
              );
        }
      }
    }
  } catch (_) {}
}

/// Runs [loadAiEditNotes] in a background isolate.
Future<Map<String, List<AiEditNote>>> loadAiEditNotesInBackground(
  String root, {
  String? claudeDir,
}) => Isolate.run(() => loadAiEditNotes(root, claudeDir: claudeDir));
