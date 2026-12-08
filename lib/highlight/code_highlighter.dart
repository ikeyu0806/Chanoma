import 'package:material_ui/material_ui.dart';
import 'package:re_highlight/languages/bash.dart';
import 'package:re_highlight/languages/css.dart';
import 'package:re_highlight/languages/dart.dart';
import 'package:re_highlight/languages/go.dart';
import 'package:re_highlight/languages/javascript.dart';
import 'package:re_highlight/languages/json.dart';
import 'package:re_highlight/languages/kotlin.dart';
import 'package:re_highlight/languages/markdown.dart';
import 'package:re_highlight/languages/python.dart';
import 'package:re_highlight/languages/rust.dart';
import 'package:re_highlight/languages/sql.dart';
import 'package:re_highlight/languages/swift.dart';
import 'package:re_highlight/languages/typescript.dart';
import 'package:re_highlight/languages/xml.dart';
import 'package:re_highlight/languages/yaml.dart';
import 'package:re_highlight/re_highlight.dart';

import '../theme/syntax_theme.dart';

const int _kMaxHighlightLength = 500000;

class CodeHighlighter {
  CodeHighlighter() {
    _highlight.registerLanguages({
      'typescript': langTypescript,
      'javascript': langJavascript,
      'python': langPython,
      'go': langGo,
      'dart': langDart,
      'json': langJson,
      'yaml': langYaml,
      'bash': langBash,
      'markdown': langMarkdown,
      'swift': langSwift,
      'kotlin': langKotlin,
      'rust': langRust,
      'sql': langSql,
      'css': langCss,
      'xml': langXml,
    });
  }

  final Highlight _highlight = Highlight();

  List<List<TextSpan>> highlightLines(
    String code,
    String? language, {
    required TextStyle base,
    Map<String, TextStyle> theme = maSyntaxTheme,
  }) {
    var normalized = code.replaceAll('\r\n', '\n');
    if (normalized.endsWith('\n')) {
      normalized = normalized.substring(0, normalized.length - 1);
    }
    if (language == null ||
        _highlight.getLanguage(language) == null ||
        normalized.length > _kMaxHighlightLength) {
      return _plainLines(normalized, base);
    }
    try {
      final result = _highlight.highlight(
        code: normalized,
        language: language,
        ignoreIllegals: true,
      );
      final renderer = _LineSpanRenderer(base, theme);
      result.render(renderer);
      return renderer.lines;
    } catch (_) {
      return _plainLines(normalized, base);
    }
  }

  List<List<TextSpan>> _plainLines(String normalized, TextStyle base) {
    return [
      for (final line in normalized.split('\n'))
        line.isEmpty ? <TextSpan>[] : [TextSpan(text: line, style: base)],
    ];
  }
}

class _LineSpanRenderer implements HighlightRenderer {
  _LineSpanRenderer(this.base, this.theme);

  final TextStyle base;
  final Map<String, TextStyle> theme;
  final List<List<TextSpan>> lines = [<TextSpan>[]];
  final List<String?> _stack = [];

  @override
  void openNode(DataNode node) => _stack.add(node.scope);

  @override
  void closeNode(DataNode node) {
    if (_stack.isNotEmpty) _stack.removeLast();
  }

  @override
  void addText(String text) {
    final style = _styleForStack();
    final pieces = text.split('\n');
    for (var i = 0; i < pieces.length; i++) {
      if (i > 0) lines.add(<TextSpan>[]);
      if (pieces[i].isNotEmpty) {
        lines.last.add(TextSpan(text: pieces[i], style: style));
      }
    }
  }

  TextStyle _styleForStack() {
    for (var i = _stack.length - 1; i >= 0; i--) {
      final scope = _stack[i];
      if (scope == null) continue;
      final hit = theme[scope] ?? theme[scope.split('.').first];
      if (hit != null) return base.merge(hit);
    }
    return base;
  }
}

final CodeHighlighter codeHighlighter = CodeHighlighter();
