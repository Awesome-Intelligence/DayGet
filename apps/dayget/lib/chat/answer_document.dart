import 'block_parser.dart';
import 'content_block.dart';

/// 连续回答文档里一个块的范围：`[start, end)` 落在 [AnswerDocument.plainText]
/// 坐标系上，不含列表项前缀（`• ` / `1. `）。
class DocumentBlock {
  const DocumentBlock({
    required this.id,
    required this.type,
    required this.start,
    required this.end,
  });

  final String id;
  final BlockType type;
  final int start;
  final int end;
}

/// AI 回答的连续文本模型：整段回答是一份 `plainText`（去掉 Markdown 标记符），
/// 标注锚定、文字选择、渲染共用同一套字符偏移。
///
/// 排版信息（段落/列表/标题/代码/表格/行内样式）以区间形式叠在 `plainText` 上，
/// 不再把回答拆成多个独立可标注的块。
class AnswerDocument {
  const AnswerDocument({
    required this.plainText,
    this.blocks = const <DocumentBlock>[],
    this.inlineStyles = const <InlineStyleRange>[],
  });

  static const AnswerDocument empty = AnswerDocument(plainText: '');

  final String plainText;
  final List<DocumentBlock> blocks;

  /// 行内样式区间，已换算到 [plainText] 的全局偏移。
  final List<InlineStyleRange> inlineStyles;

  bool get isEmpty => plainText.isEmpty;

  /// 把回答 Markdown 解析成连续文本 + 样式区间。
  ///
  /// 块 id 沿用 `messageId-b{index}`（与旧块模型一致，供旧标注迁移定位）。
  static AnswerDocument parse(String raw, {required String messageId}) {
    final contentBlocks = BlockParser.parse(raw, messageId: messageId);
    if (contentBlocks.isEmpty) return empty;

    final buffer = StringBuffer();
    final blocks = <DocumentBlock>[];
    final styles = <InlineStyleRange>[];
    for (var i = 0; i < contentBlocks.length; i++) {
      final block = contentBlocks[i];
      if (i > 0) {
        buffer.write(_separator(contentBlocks[i - 1], block));
      }
      if (block.type == BlockType.listItem) {
        buffer.write(block.marker ?? '• ');
      }
      final start = buffer.length;
      buffer.write(block.plainText);
      final end = buffer.length;
      blocks.add(
        DocumentBlock(
          id: block.id,
          type: block.type,
          start: start,
          end: end,
        ),
      );
      for (final style in block.inlineStyles) {
        if (style.start >= 0 &&
            style.end <= block.plainText.length &&
            style.end > style.start) {
          styles.add(
            InlineStyleRange(
              start: start + style.start,
              end: start + style.end,
              style: style.style,
            ),
          );
        }
      }
    }
    return AnswerDocument(
      plainText: buffer.toString(),
      blocks: List<DocumentBlock>.unmodifiable(blocks),
      inlineStyles: List<InlineStyleRange>.unmodifiable(styles),
    );
  }

  /// 块间分隔：列表项紧贴前文/彼此用单换行，其余段落/标题/代码/表格用空行。
  static String _separator(ContentBlock prev, ContentBlock next) {
    if (next.type == BlockType.listItem &&
        (prev.type == BlockType.listItem || prev.type == BlockType.paragraph)) {
      return '\n';
    }
    if (prev.type == BlockType.listItem && next.type == BlockType.listItem) {
      return '\n';
    }
    return '\n\n';
  }
}
