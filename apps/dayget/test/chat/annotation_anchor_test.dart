import 'package:dayget/chat/annotation.dart';
import 'package:dayget/chat/annotation_anchor.dart';
import 'package:dayget/chat/content_block.dart';
import 'package:flutter_test/flutter_test.dart';

ContentBlock block(String id, String text) =>
    ContentBlock(id: id, type: BlockType.paragraph, plainText: text);

Annotation makeOn({
  required String blockId,
  required String text,
  required int start,
  required int end,
  String? question,
}) =>
    Annotation.create(
      id: 'a1',
      messageId: 'm1',
      blockId: blockId,
      blockText: text,
      start: start,
      end: end,
      question: question,
    );

void main() {
  test('级联 1：blockId 精确且偏移/quote 一致 → 保持 active 原偏移', () {
    const text = 'hello world foo';
    final a = makeOn(blockId: 'b0', text: text, start: 6, end: 11);
    final result = AnnotationAnchor.anchor(
      annotation: a,
      blocks: [block('b0', text)],
    );
    expect(result.state, AnnotationState.active);
    expect(result.blockId, 'b0');
    expect(result.start, 6);
    expect(result.end, 11);
  });

  test('级联 2：块内原文前移导致偏移失效 → quote+prefix/suffix 重找', () {
    const oldText = 'hello world foo';
    final a = makeOn(
      blockId: 'b0',
      text: oldText,
      start: 6,
      end: 11,
      question: '什么意思？',
    );
    const newText = '前缀 hello world foo';
    final result = AnnotationAnchor.anchor(
      annotation: a,
      blocks: [block('b0', newText)],
    );
    final expectedStart = newText.indexOf('world');
    expect(result.state, AnnotationState.active);
    expect(result.blockId, 'b0');
    expect(result.start, expectedStart);
    expect(result.end, expectedStart + 5);
    expect(result.quote, 'world');
    expect(result.question, '什么意思？');
    // 上下文按新位置更新。
    expect(result.prefix.endsWith('hello '), isTrue);
    expect(result.suffix.startsWith(' foo'), isTrue);
  });

  test('级联 2：blockId 不存在 → 跨块按 prefix/suffix 消歧选唯一最佳块', () {
    const oldText = 'the quick brown fox jumps';
    final a = makeOn(blockId: 'old-block', text: oldText, start: 10, end: 15);
    final weak = block('bA', 'x brown y');
    final strong = block('bB', 'the quick brown fox changed');
    final result = AnnotationAnchor.anchor(
      annotation: a,
      blocks: [weak, strong],
    );
    expect(result.state, AnnotationState.active);
    expect(result.blockId, 'bB');
    expect(result.start, strong.plainText.indexOf('brown'));
  });

  test('级联 2：多个候选同分（歧义）→ orphan，不错锚', () {
    const text = 'cat dog cat dog';
    // 无前后文上下文（prefix/suffix 均为空）：两个 cat 候选同分并列。
    const a = Annotation(
      id: 'a1',
      messageId: 'm1',
      blockId: 'gone',
      start: 0,
      end: 3,
      quote: 'cat',
      prefix: '',
      suffix: '',
    );
    final result = AnnotationAnchor.anchor(
      annotation: a,
      blocks: [block('b0', text)],
    );
    expect(result.state, AnnotationState.orphan);
    // 保留原字段供「未定位标注」展示。
    expect(result.quote, 'cat');
    expect(result.blockId, 'gone');
  });

  test('级联 3：quote 找不到 → orphan 且不丢字段', () {
    final a = makeOn(
      blockId: 'b0',
      text: 'abcdef',
      start: 1,
      end: 3,
      question: '问题',
    );
    final result = AnnotationAnchor.anchor(
      annotation: a,
      blocks: [block('b0', '完全不同的内容')],
    );
    expect(result.state, AnnotationState.orphan);
    expect(result.quote, 'bc');
    expect(result.question, '问题');
    expect(result.blockId, 'b0');
    expect(result.start, 1);
    expect(result.end, 3);
  });

  test('级联 3：块为空 / 无块 → orphan', () {
    final a = makeOn(blockId: 'b0', text: 'abc', start: 0, end: 2);
    expect(
      AnnotationAnchor.anchor(annotation: a, blocks: const []).state,
      AnnotationState.orphan,
    );
    expect(
      AnnotationAnchor.anchor(annotation: a, blocks: [block('b0', '')]).state,
      AnnotationState.orphan,
    );
  });

  test('anchorAll 顺序不变，逐条独立判定', () {
    final exact = makeOn(blockId: 'b0', text: 'abcdef', start: 1, end: 3);
    final gone = makeOn(blockId: 'missing', text: 'xyz', start: 0, end: 2);
    final result = AnnotationAnchor.anchorAll(
      [exact, gone],
      [block('b0', 'abcdef')],
    );
    expect(result.length, 2);
    expect(result[0].id, exact.id);
    expect(result[0].state, AnnotationState.active);
    expect(result[1].state, AnnotationState.orphan);
  });
}
