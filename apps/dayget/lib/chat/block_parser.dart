import 'content_block.dart';

/// 把 AI 完成的回答文本结构化为块（`blockId` / 类型 / `plainText` / 行内样式区间）。
///
/// 约定：
/// - 块 id 由 `messageId-b{index}` 稳定生成，同一文本恢复后块 id 不变；
/// - 渲染与标注都只认 `plainText` 坐标（不包含 Markdown 标记符）；
/// - 代码块（``` 围栏）与表格（连续 `|...|` 行）V1 降级为纯文本块，仍可标注。
abstract final class BlockParser {
  static List<ContentBlock> parse(String text, {required String messageId}) {
    final normalized = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final lines = normalized.split('\n');
    final blocks = <ContentBlock>[];
    final paragraph = <String>[];

    void addBlock(
      BlockType type,
      String plainText,
      List<InlineStyleRange> styles, {
      String? marker,
    }) {
      if (plainText.trim().isEmpty) return;
      blocks.add(
        ContentBlock(
          id: '$messageId-b${blocks.length}',
          type: type,
          plainText: plainText,
          inlineStyles: styles,
          marker: marker,
        ),
      );
    }

    void flushParagraph() {
      if (paragraph.isEmpty) return;
      final raw = paragraph.join('\n').trim();
      paragraph.clear();
      final parsed = _parseInline(raw);
      addBlock(BlockType.paragraph, parsed.text, parsed.styles);
    }

    var i = 0;
    while (i < lines.length) {
      final line = lines[i];
      final trimmed = line.trim();

      if (trimmed.isEmpty) {
        flushParagraph();
        i++;
        continue;
      }

      // 围栏代码块：```lang ... ```（未闭合则吃到文末）。
      if (trimmed.startsWith('```')) {
        flushParagraph();
        final code = <String>[];
        i++;
        while (i < lines.length && !lines[i].trim().startsWith('```')) {
          code.add(lines[i]);
          i++;
        }
        if (i < lines.length) i++; // 跳过闭合围栏
        addBlock(BlockType.code, code.join('\n'), const <InlineStyleRange>[]);
        continue;
      }

      // 表格：连续的 |...| 行降级成一个纯文本块。
      if (_isTableLine(trimmed)) {
        flushParagraph();
        final rows = <String>[];
        while (i < lines.length && _isTableLine(lines[i].trim())) {
          rows.add(lines[i].trimRight());
          i++;
        }
        addBlock(BlockType.table, rows.join('\n'), const <InlineStyleRange>[]);
        continue;
      }

      // 标题：`#{1,6} 内容`，plainText 不含 `#` 前缀。
      final heading = RegExp(r'^#{1,6}\s+(.*)$').firstMatch(trimmed);
      if (heading != null) {
        flushParagraph();
        final parsed = _parseInline(heading.group(1)!.trim());
        addBlock(BlockType.heading, parsed.text, parsed.styles);
        i++;
        continue;
      }

      // 列表项：`- / * / + / 1.` 后接内容，plainText 不含项目符号，
      // 原始记号记在 marker 里供连续文档渲染保留列表编号/圆点。
      final list = RegExp(r'^(?:([-*+])|(\d+)\.)\s+(.*)$').firstMatch(trimmed);
      if (list != null) {
        flushParagraph();
        final marker = list.group(2) != null ? '${list.group(2)}. ' : '• ';
        final parsed = _parseInline(list.group(3)!.trim());
        addBlock(BlockType.listItem, parsed.text, parsed.styles, marker: marker);
        i++;
        continue;
      }

      paragraph.add(line);
      i++;
    }
    flushParagraph();
    return List<ContentBlock>.unmodifiable(blocks);
  }

  static bool _isTableLine(String trimmed) =>
      trimmed.length >= 2 && trimmed.startsWith('|') && trimmed.endsWith('|');
}

/// 行内解析结果：去标记后的文本 + 样式区间。
class _ParsedInline {
  _ParsedInline(this.text, this.styles);
  final String text;
  final List<InlineStyleRange> styles;
}

_ParsedInline _parseInline(String raw) {
  final builder = _InlineBuilder();
  builder.parse(raw, null);
  return _ParsedInline(builder.text, List.unmodifiable(builder.styles));
}

/// 逐字符扫描行内 Markdown 标记：`**粗**` / `*斜*` / `` `代码` `` /
/// `~~删除线~~` / `[链接](url)`。标记符不进入 plainText，样式区间落在
/// 去标记后的坐标上（嵌套样式各记一段，渲染时叠加）。
class _InlineBuilder {
  final StringBuffer _out = StringBuffer();
  final List<InlineStyleRange> styles = <InlineStyleRange>[];

  String get text => _out.toString();
  int get _length => _out.length;

  void parse(String s, InlineStyle? inherited) {
    var i = 0;
    while (i < s.length) {
      final ch = s[i];
      if (ch == '`') {
        final end = s.indexOf('`', i + 1);
        if (end > i + 1) {
          _styled(InlineStyle.code, s.substring(i + 1, end), inherited);
          i = end + 1;
          continue;
        }
      } else if (ch == '*' && i + 1 < s.length && s[i + 1] == '*') {
        final end = s.indexOf('**', i + 2);
        if (end > i + 2) {
          _styled(InlineStyle.bold, s.substring(i + 2, end), inherited);
          i = end + 2;
          continue;
        }
      } else if (ch == '~' && i + 1 < s.length && s[i + 1] == '~') {
        final end = s.indexOf('~~', i + 2);
        if (end > i + 2) {
          _styled(InlineStyle.strikethrough, s.substring(i + 2, end), inherited);
          i = end + 2;
          continue;
        }
      } else if (ch == '*') {
        final end = s.indexOf('*', i + 1);
        if (end > i + 1) {
          _styled(InlineStyle.italic, s.substring(i + 1, end), inherited);
          i = end + 1;
          continue;
        }
      } else if (ch == '[') {
        final mid = s.indexOf('](', i + 1);
        final end = mid < 0 ? -1 : s.indexOf(')', mid + 2);
        if (mid > i && end > mid + 2) {
          _styled(InlineStyle.link, s.substring(i + 1, mid), inherited);
          i = end + 1;
          continue;
        }
      }
      _appendChar(s, i);
      i += _charLength(s, i);
    }
  }

  void _styled(InlineStyle style, String inner, InlineStyle? inherited) {
    final start = _length;
    parse(inner, style);
    final end = _length;
    if (end > start) {
      styles.add(InlineStyleRange(start: start, end: end, style: style));
    }
  }

  void _appendChar(String s, int i) {
    final len = _charLength(s, i);
    _out.write(s.substring(i, i + len));
  }

  static int _charLength(String s, int i) {
    final unit = s.codeUnitAt(i);
    if (unit >= 0xD800 &&
        unit <= 0xDBFF &&
        i + 1 < s.length &&
        s.codeUnitAt(i + 1) >= 0xDC00 &&
        s.codeUnitAt(i + 1) <= 0xDFFF) {
      return 2;
    }
    return 1;
  }
}
