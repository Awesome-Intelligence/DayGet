import 'package:dayget/chat/answer_document.dart';
import 'package:dayget/chat/content_block.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('连续文档：段落/标题/列表/代码/表格拼成一份 plainText 与块区间', () {
    const text = '''
# 标题 **重点**

第一段
有 **粗体** 和 `代码`。

- 项目一
1. 第二项

```dart
final a = 1;
```

| a | b |
|---|---|
| 1 | 2 |
''';
    final doc = AnswerDocument.parse(text, messageId: 'm1');
    expect(
      doc.plainText,
      '标题 重点\n\n'
      '第一段\n有 粗体 和 代码。\n'
      '• 项目一\n'
      '1. 第二项\n\n'
      'final a = 1;\n\n'
      '| a | b |\n|---|---|\n| 1 | 2 |',
    );
    expect(
      doc.blocks.map((b) => b.type).toList(),
      [
        BlockType.heading,
        BlockType.paragraph,
        BlockType.listItem,
        BlockType.listItem,
        BlockType.code,
        BlockType.table,
      ],
    );
    // 块区间落在连续文本坐标上，且列表块不含项目符号/编号前缀。
    for (final block in doc.blocks) {
      expect(block.start >= 0 && block.end > block.start, isTrue);
      expect(block.end <= doc.plainText.length, isTrue);
    }
    final listBlocks = doc.blocks
        .where((b) => b.type == BlockType.listItem)
        .toList();
    expect(
      doc.plainText.substring(listBlocks[0].start, listBlocks[0].end),
      '项目一',
    );
    expect(
      doc.plainText.substring(listBlocks[1].start, listBlocks[1].end),
      '第二项',
    );
    expect(doc.blocks[0].id, 'm1-b0');
    expect(
      doc.plainText.substring(doc.blocks[0].start, doc.blocks[0].end),
      '标题 重点',
    );
  });

  test('行内样式区间换算到全局坐标', () {
    const text = '第一段 **粗体**。\n\n第二段 *斜体*。';
    final doc = AnswerDocument.parse(text, messageId: 'm');
    String slice(InlineStyle style) => doc.inlineStyles
        .where((s) => s.style == style)
        .map((s) => doc.plainText.substring(s.start, s.end))
        .join('|');
    expect(slice(InlineStyle.bold), '粗体');
    expect(slice(InlineStyle.italic), '斜体');
    expect(doc.plainText, '第一段 粗体。\n\n第二段 斜体。');
  });

  test('空文本 / 纯空白解析为空文档', () {
    expect(AnswerDocument.parse('   \n\n ', messageId: 'm').isEmpty, isTrue);
    expect(AnswerDocument.parse('', messageId: 'm').plainText, '');
  });

  test('同一份文本重复解析结果一致（确定性）', () {
    const text = '- 甲\n- 乙\n\n段落 **粗**';
    final a = AnswerDocument.parse(text, messageId: 'm1');
    final b = AnswerDocument.parse(text, messageId: 'm1');
    expect(a.plainText, b.plainText);
    expect(
      a.blocks.map((x) => '${x.id}|${x.type.name}|${x.start}|${x.end}').toList(),
      b.blocks.map((x) => '${x.id}|${x.type.name}|${x.start}|${x.end}').toList(),
    );
    expect(
      a.inlineStyles.map((x) => '${x.style.name}|${x.start}|${x.end}').toList(),
      b.inlineStyles.map((x) => '${x.style.name}|${x.start}|${x.end}').toList(),
    );
  });
}
