import 'package:dayget/chat/annotation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Annotation.create 截取 quote 与 ≤32 的 prefix/suffix', () {
    final text = '${'前' * 40}重点内容${'后' * 40}';
    final start = 40;
    final end = 44;
    final a = Annotation.create(
      id: 'a1',
      messageId: 'm1',
      documentText: text,
      start: start,
      end: end,
      question: '  ',
    );
    expect(a.quote, '重点内容');
    expect(a.prefix.length, annotationContextLimit);
    expect(a.suffix.length, annotationContextLimit);
    expect(a.prefix, '前' * 32);
    expect(a.suffix, '后' * 32);
    expect(a.question, isNull, reason: '空白问题归一为纯高亮');
    expect(a.hasQuestion, isFalse);
    expect(a.state, AnnotationState.active);
  });

  test('选区贴近文档边界时 prefix/suffix 不足 32 不越界', () {
    final a = Annotation.create(
      id: 'a1',
      messageId: 'm1',
      documentText: 'abcdef',
      start: 1,
      end: 5,
      question: '  这是什么？ ',
    );
    expect(a.prefix, 'a');
    expect(a.suffix, 'f');
    expect(a.quote, 'bcde');
    expect(a.question, '这是什么？');
    expect(a.hasQuestion, isTrue);
  });

  test('空选区抛 ArgumentError', () {
    expect(
      () => Annotation.create(
        id: 'a1',
        messageId: 'm1',
        documentText: 'abc',
        start: 2,
        end: 2,
      ),
      throwsArgumentError,
    );
  });

  test('可跨段选择：quote 含换行，偏移直接落在整段文本上', () {
    const text = '第一段。\n\n第二段。';
    final a = Annotation.create(
      id: 'a1',
      messageId: 'm1',
      documentText: text,
      start: 3,
      end: 9,
    );
    expect(a.quote, '。\n\n第二段');
    expect(text.substring(a.start, a.end), a.quote);
  });

  test('序列化往返：范围锚定字段完整、不写 blockId、带 anchorVersion', () {
    final full = Annotation(
      id: 'a1',
      messageId: 'm1',
      start: 2,
      end: 5,
      quote: 'cde',
      prefix: 'ab',
      suffix: 'fg',
      question: '为什么？',
      answerId: 'ans1',
      state: AnnotationState.orphan,
    );
    final json = full.toJson();
    expect(json['blockId'], isNull);
    expect(json['anchorVersion'], annotationAnchorVersion);
    final round = Annotation.fromJson(json)!;
    expect(round.id, full.id);
    expect(round.messageId, full.messageId);
    expect(round.start, full.start);
    expect(round.end, full.end);
    expect(round.quote, full.quote);
    expect(round.prefix, full.prefix);
    expect(round.suffix, full.suffix);
    expect(round.question, full.question);
    expect(round.answerId, full.answerId);
    expect(round.state, AnnotationState.orphan);

    final pure = Annotation(
      id: 'a2',
      messageId: 'm1',
      start: 0,
      end: 1,
      quote: 'a',
      prefix: '',
      suffix: '',
    );
    final pureRound = Annotation.fromJson(pure.toJson())!;
    expect(pureRound.question, isNull);
    expect(pureRound.answerId, isNull);
    expect(pureRound.state, AnnotationState.active);
  });

  test('旧块模型条目不走 fromJson（交给迁移层）', () {
    final legacy = {
      'id': 'a1',
      'messageId': 'm1',
      'blockId': 'm1-b0',
      'start': 0,
      'end': 2,
      'quote': '光合',
      'prefix': '',
      'suffix': '作用',
    };
    expect(Annotation.fromJson(legacy), isNull);
  });

  test('反序列化容错：坏条目返回 null；超长 prefix/suffix 截回 32', () {
    expect(Annotation.fromJson('bad'), isNull);
    expect(Annotation.fromJson({'id': 'a'}), isNull);
    final a = Annotation.fromJson({
      'id': 'a1',
      'messageId': 'm1',
      'anchorVersion': annotationAnchorVersion,
      'start': 0,
      'end': 1,
      'quote': 'x',
      'prefix': 'p' * 100,
      'suffix': 's' * 100,
      'state': 'unknownState',
    })!;
    expect(a.prefix.length, 32);
    expect(a.suffix.length, 32);
    expect(a.state, AnnotationState.active);
  });

  test('AnnotationAnswer 序列化往返与容错', () {
    const answer = AnnotationAnswer(id: 'ans1', text: '答案');
    final round = AnnotationAnswer.fromJson(answer.toJson())!;
    expect(round.id, 'ans1');
    expect(round.text, '答案');
    expect(AnnotationAnswer.fromJson({'id': 1}), isNull);
  });

  test('批问答案回填 withAnswer 保留其余字段', () {
    final a = Annotation.create(
      id: 'a1',
      messageId: 'm1',
      documentText: 'abcdef',
      start: 0,
      end: 2,
      question: '问题',
    );
    final answered = a.withAnswer('ans9');
    expect(answered.answerId, 'ans9');
    expect(answered.question, '问题');
    expect(answered.quote, a.quote);
  });

  test('circledNumber 覆盖 1–50 与兜底', () {
    expect(circledNumber(1), '①');
    expect(circledNumber(20), '⑳');
    expect(circledNumber(21), '㉑');
    expect(circledNumber(35), '㉟');
    expect(circledNumber(36), '㊱');
    expect(circledNumber(50), '㊿');
    expect(circledNumber(51), '(51)');
  });
}
