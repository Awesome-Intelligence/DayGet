import 'package:dayget/chat/block_parser.dart';
import 'package:dayget/chat/content_block.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('解析标题/段落/列表/代码/表格块，ID 稳定', () {
    const text = '''
# 标题 **重点**

这是第一段
有 **粗体** 和 *斜体* 和 `代码` 和 ~~删~~ 和 [链接](https://x)。

- 项目一 **粗**
1. 第二项

```dart
final a = 1;
```

| a | b |
|---|---|
| 1 | 2 |
''';
    final blocks = BlockParser.parse(text, messageId: 'm1');
    expect(
      blocks.map((b) => b.type).toList(),
      [
        BlockType.heading,
        BlockType.paragraph,
        BlockType.listItem,
        BlockType.listItem,
        BlockType.code,
        BlockType.table,
      ],
    );
    expect(blocks.map((b) => b.id).toList(), [
      'm1-b0',
      'm1-b1',
      'm1-b2',
      'm1-b3',
      'm1-b4',
      'm1-b5',
    ]);
    expect(blocks[0].plainText, '标题 重点');
    expect(blocks[1].plainText, '这是第一段\n有 粗体 和 斜体 和 代码 和 删 和 链接。');
    expect(blocks[2].plainText, '项目一 粗');
    expect(blocks[3].plainText, '第二项');
    expect(blocks[4].plainText, 'final a = 1;');
    expect(blocks[5].plainText, '| a | b |\n|---|---|\n| 1 | 2 |');

    // 表格/代码 V1 降级纯文本，仍可标注（plainText 完整）。
    expect(blocks[4].inlineStyles, isEmpty);
    expect(blocks[5].inlineStyles, isEmpty);

    // 同一文本重复解析块 id 与 plainText 一致。
    final again = BlockParser.parse(text, messageId: 'm1');
    expect(
      again.map((b) => '${b.id}|${b.type.name}|${b.plainText}').toList(),
      blocks.map((b) => '${b.id}|${b.type.name}|${b.plainText}').toList(),
    );
  });

  test('行内样式区间落在去掉标记后的 plainText 坐标上', () {
    const text = '有 **粗体** 和 *斜体* 和 `代码` 和 ~~删~~ 和 [链接](https://x)。';
    final blocks = BlockParser.parse(text, messageId: 'm');
    expect(blocks.length, 1);
    final b = blocks.single;
    expect(b.plainText, '有 粗体 和 斜体 和 代码 和 删 和 链接。');
    String slice(InlineStyle style) => b.inlineStyles
        .where((s) => s.style == style)
        .map((s) => b.plainText.substring(s.start, s.end))
        .join('|');
    expect(slice(InlineStyle.bold), '粗体');
    expect(slice(InlineStyle.italic), '斜体');
    expect(slice(InlineStyle.code), '代码');
    expect(slice(InlineStyle.strikethrough), '删');
    expect(slice(InlineStyle.link), '链接');
  });

  test('嵌套样式各自成区间', () {
    final blocks = BlockParser.parse('**粗 *斜* 粗**', messageId: 'm');
    final b = blocks.single;
    expect(b.plainText, '粗 斜 粗');
    final bold = b.inlineStyles.firstWhere((s) => s.style == InlineStyle.bold);
    final italic =
        b.inlineStyles.firstWhere((s) => s.style == InlineStyle.italic);
    expect(b.plainText.substring(bold.start, bold.end), '粗 斜 粗');
    expect(b.plainText.substring(italic.start, italic.end), '斜');
  });

  test('未闭合代码围栏 / 空文本 / 纯空白优雅处理', () {
    expect(BlockParser.parse('   \n\n  ', messageId: 'm'), isEmpty);
    final blocks = BlockParser.parse('前言\n```\nline1\nline2', messageId: 'm');
    expect(blocks.length, 2);
    expect(blocks[1].type, BlockType.code);
    expect(blocks[1].plainText, 'line1\nline2');
  });

  test('ContentBlock 序列化往返与容错', () {
    const b = ContentBlock(
      id: 'm1-b0',
      type: BlockType.paragraph,
      plainText: 'abc',
      inlineStyles: [
        InlineStyleRange(start: 0, end: 2, style: InlineStyle.bold),
      ],
    );
    final round = ContentBlock.fromJson(b.toJson())!;
    expect(round.id, b.id);
    expect(round.type, b.type);
    expect(round.plainText, b.plainText);
    expect(round.inlineStyles.single.start, 0);
    expect(round.inlineStyles.single.end, 2);
    expect(round.inlineStyles.single.style, InlineStyle.bold);
    expect(ContentBlock.fromJson({'id': 'x'}), isNull);
  });
}
