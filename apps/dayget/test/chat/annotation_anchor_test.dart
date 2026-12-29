import 'package:dayget/chat/annotation.dart';
import 'package:dayget/chat/annotation_anchor.dart';
import 'package:flutter_test/flutter_test.dart';

Annotation makeOn({
  required String text,
  required int start,
  required int end,
  String? question,
  String? id,
}) =>
    Annotation.create(
      id: id ?? 'a1',
      messageId: 'm1',
      documentText: text,
      start: start,
      end: end,
      question: question,
    );

void main() {
  test('级联 1：偏移 + quote 一致 → 保持 active 原偏移', () {
    const text = 'hello world foo';
    final a = makeOn(text: text, start: 6, end: 11);
    final result = AnnotationAnchor.anchor(annotation: a, text: text);
    expect(result.state, AnnotationState.active);
    expect(result.start, 6);
    expect(result.end, 11);
  });

  test('级联 1：跨段范围（含换行）原文未变保持 active', () {
    const text = '第一段。\n\n第二段。';
    final a = makeOn(text: text, start: 3, end: 9);
    final result = AnnotationAnchor.anchor(annotation: a, text: text);
    expect(result.state, AnnotationState.active);
    expect(result.quote, '。\n\n第二段');
    expect(result.start, 3);
    expect(result.end, 9);
  });

  test('级联 2：原文前移导致偏移失效 → quote+prefix/suffix 重找', () {
    const oldText = 'hello world foo';
    final a = makeOn(
      text: oldText,
      start: 6,
      end: 11,
      question: '什么意思？',
    );
    const newText = '前缀 hello world foo';
    final result = AnnotationAnchor.anchor(annotation: a, text: newText);
    final expectedStart = newText.indexOf('world');
    expect(result.state, AnnotationState.active);
    expect(result.start, expectedStart);
    expect(result.end, expectedStart + 5);
    expect(result.quote, 'world');
    expect(result.question, '什么意思？');
    // 上下文按新位置更新。
    expect(result.prefix.endsWith('hello '), isTrue);
    expect(result.suffix.startsWith(' foo'), isTrue);
  });

  test('级联 2：重复片段按前后文消歧选唯一最佳位置', () {
    const text = 'the quick brown fox jumps';
    final a = makeOn(text: text, start: 10, end: 15);
    // 原文变成两次 brown，只有第二处上下文对得上（"the quick " / " fox changed"）。
    const newText = 'a brown x the quick brown fox changed';
    final result = AnnotationAnchor.anchor(annotation: a, text: newText);
    expect(result.state, AnnotationState.active);
    expect(result.start, newText.lastIndexOf('brown'));
    expect(newText.substring(result.start, result.end), 'brown');
  });

  test('级联 2：多个候选同分（歧义）→ orphan，不错锚', () {
    const text = 'cat dog cat dog';
    // 偏移与 quote 不一致（跳过精确分支），两个 cat 无上下文区分同分并列。
    const a = Annotation(
      id: 'a1',
      messageId: 'm1',
      start: 1,
      end: 4,
      quote: 'cat',
      prefix: '',
      suffix: '',
    );
    final result = AnnotationAnchor.anchor(annotation: a, text: text);
    expect(result.state, AnnotationState.orphan);
    // 保留原字段供「未定位标注」展示。
    expect(result.quote, 'cat');
    expect(result.start, 1);
  });

  test('级联 3：quote 找不到 → orphan 且不丢字段', () {
    final a = makeOn(
      text: 'abcdef',
      start: 1,
      end: 3,
      question: '问题',
    );
    final result = AnnotationAnchor.anchor(
      annotation: a,
      text: '完全不同的内容',
    );
    expect(result.state, AnnotationState.orphan);
    expect(result.quote, 'bc');
    expect(result.question, '问题');
    expect(result.start, 1);
    expect(result.end, 3);
  });

  test('级联 3：文本为空 / quote 为空 → orphan', () {
    final a = makeOn(text: 'abc', start: 0, end: 2);
    expect(
      AnnotationAnchor.anchor(annotation: a, text: '').state,
      AnnotationState.orphan,
    );
    const emptyQuote = Annotation(
      id: 'a1',
      messageId: 'm1',
      start: 0,
      end: 0,
      quote: '',
      prefix: '',
      suffix: '',
    );
    expect(
      AnnotationAnchor.anchor(annotation: emptyQuote, text: 'abc').state,
      AnnotationState.orphan,
    );
  });

  test('重叠标注：两条互相重叠的标注独立锚定、互不影响', () {
    const text = '光合作用是植物利用光能合成有机物的过程。';
    final first = makeOn(
      text: text,
      start: 0,
      end: 6,
      id: 'a1',
      question: '问题一',
    );
    final second = makeOn(
      text: text,
      start: 4,
      end: 10,
      id: 'a2',
      question: '问题二',
    );
    expect(first.quote, '光合作用是植');
    expect(second.quote, '是植物利用光');
    final anchored = AnnotationAnchor.anchorAll([first, second], text);
    expect(anchored.length, 2);
    expect(anchored[0].state, AnnotationState.active);
    expect(anchored[1].state, AnnotationState.active);
    expect(anchored[0].start, 0);
    expect(anchored[0].end, 6);
    expect(anchored[1].start, 4);
    expect(anchored[1].end, 10);

    // 文本前移后两条都能按 quote+上下文重找到新位置。
    const shifted = '补充说明 $text';
    final shiftedAnchored = AnnotationAnchor.anchorAll(anchored, shifted);
    final offset = shifted.indexOf(text);
    expect(shiftedAnchored[0].state, AnnotationState.active);
    expect(shiftedAnchored[0].start, offset);
    expect(shiftedAnchored[0].end, offset + 6);
    expect(shiftedAnchored[1].state, AnnotationState.active);
    expect(shiftedAnchored[1].start, offset + 4);
    expect(shiftedAnchored[1].end, offset + 10);
  });

  test('anchorAll 顺序不变，逐条独立判定', () {
    final exact = makeOn(text: 'abcdef', start: 1, end: 3, id: 'a1');
    final gone = Annotation(
      id: 'a2',
      messageId: 'm1',
      start: 0,
      end: 2,
      quote: 'xyz',
      prefix: '',
      suffix: '',
    );
    final result = AnnotationAnchor.anchorAll([exact, gone], 'abcdef');
    expect(result.length, 2);
    expect(result[0].id, exact.id);
    expect(result[0].state, AnnotationState.active);
    expect(result[1].id, 'a2');
    expect(result[1].state, AnnotationState.orphan);
  });
}
