import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../highlight/code_highlighter.dart';
import '../highlight/language_detector.dart';
import '../theme/ma_colors.dart';
import '../theme/ma_theme.dart';

class MarkdownView extends StatelessWidget {
  const MarkdownView({super.key, required this.data, required this.filePath});

  final String data;
  final String filePath;

  @override
  Widget build(BuildContext context) {
    return Markdown(
      data: data,
      selectable: true,
      padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 28),
      imageDirectory: p.dirname(filePath),
      styleSheet: maMarkdownStyleSheet(),
      builders: maMarkdownBuilders(),
      onTapLink: (text, href, title) {},
    );
  }
}

/// Builders shared by every markdown rendering in the app.
Map<String, MarkdownElementBuilder> maMarkdownBuilders() =>
    {'pre': _CodeBlockBuilder()};

MarkdownStyleSheet maMarkdownStyleSheet() {
  final body = TextStyle(
    fontFamily: kProseFontFamily,
    fontFamilyFallback: kProseFontFallback,
    fontSize: 15,
    height: 1.8,
    color: MaColors.text,
  );
  final heading = TextStyle(
    fontFamily: kProseFontFamily,
    fontFamilyFallback: kProseFontFallback,
    fontWeight: FontWeight.w500,
    height: 1.5,
    color: MaColors.text,
  );
  const headingPadding = EdgeInsets.only(top: 16, bottom: 4);
  return MarkdownStyleSheet(
    a: TextStyle(
      color: MaColors.accentText,
      decoration: TextDecoration.underline,
    ),
    p: body,
    pPadding: const EdgeInsets.only(bottom: 12),
    code: codeTextStyle(fontSize: 13).copyWith(
      backgroundColor: MaColors.selection,
    ),
    h1: heading.copyWith(fontSize: 24),
    h1Padding: headingPadding,
    h2: heading.copyWith(fontSize: 20),
    h2Padding: headingPadding,
    h3: heading.copyWith(fontSize: 17),
    h3Padding: headingPadding,
    h4: heading.copyWith(fontSize: 15),
    h5: heading.copyWith(fontSize: 15),
    h6: heading.copyWith(fontSize: 15),
    em: const TextStyle(
      fontFamily: kProseFontFamily,
      fontFamilyFallback: kProseFontFallback,
      fontStyle: FontStyle.italic,
    ),
    strong: const TextStyle(
      fontFamily: kProseFontFamily,
      fontFamilyFallback: kProseFontFallback,
      fontWeight: FontWeight.w500,
    ),
    del: const TextStyle(decoration: TextDecoration.lineThrough),
    blockquote: body.copyWith(color: MaColors.textSecondary),
    img: body,
    checkbox: body,
    listBullet: body,
    tableHead: body.copyWith(fontWeight: FontWeight.w500),
    tableBody: body,
    tableBorder: TableBorder.all(color: MaColors.border, width: 0.5),
    tableCellsPadding:
        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    blockquotePadding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
    blockquoteDecoration: BoxDecoration(
      color: MaColors.accentSoft.withValues(alpha: 0.45),
      border: Border(
        left: BorderSide(color: MaColors.accent, width: 3),
      ),
    ),
    codeblockPadding: const EdgeInsets.all(16),
    codeblockDecoration: BoxDecoration(
      color: MaColors.codeBlock,
      borderRadius: BorderRadius.circular(12),
    ),
    horizontalRuleDecoration: BoxDecoration(
      border: Border(top: BorderSide(color: MaColors.border)),
    ),
    blockSpacing: 12,
  );
}

class _CodeBlockBuilder extends MarkdownElementBuilder {
  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    String? lang;
    final children = element.children;
    if (children != null && children.isNotEmpty) {
      final first = children.first;
      if (first is md.Element && first.tag == 'code') {
        final cls = first.attributes['class'];
        if (cls != null && cls.startsWith('language-')) {
          lang = languageForFenceTag(cls.substring('language-'.length));
        }
      }
    }
    var text = element.textContent;
    if (text.endsWith('\n')) text = text.substring(0, text.length - 1);
    final lines = codeHighlighter.highlightLines(
      text,
      lang,
      base: codeTextStyle(),
    );
    final spans = <TextSpan>[];
    for (var i = 0; i < lines.length; i++) {
      if (i > 0) spans.add(const TextSpan(text: '\n'));
      spans.addAll(lines[i]);
    }
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: MaColors.codeBlock,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Stack(
        children: [
          Text.rich(TextSpan(style: codeTextStyle(), children: spans)),
          if (lang != null)
            Positioned(
              top: 0,
              right: 0,
              child: Text(
                lang,
                style: TextStyle(fontSize: 11, color: MaColors.textMuted),
              ),
            ),
        ],
      ),
    );
  }
}
