import 'package:dayget/chat/annotation.dart';
import 'package:dayget/chat/batch_question.dart';
import 'package:flutter_test/flutter_test.dart';

Annotation annotation({
  required String id,
  required String quote,
  String? question,
  AnnotationState state = AnnotationState.active,
}) =>
    Annotation(
      id: id,
      messageId: 'm1',
      start: 0,
      end: quote.length,
      quote: quote,
      prefix: '',
      suffix: '',
      question: question,
      state: state,
    );

void main() {
  final a1 = annotation(id: 'a1', quote: '光合作用', question: '这是什么？');
  final pure = annotation(id: 'a2', quote: '纯高亮片段');
  final orphan = annotation(
    id: 'a3',
    quote: '失配片段',
    question: '还在吗？',
    state: AnnotationState.orphan,
  );
  final a4 = annotation(id: 'a4', quote: '线粒体', question: '为什么？');

  test('candidates：只收 active 且有非空问题的标注；纯高亮/orphan 不进批问', () {
    final picked = BatchQuestion.candidates([a1, pure, orphan, a4]);
    expect(picked.map((a) => a.id).toList(), ['a1', 'a4']);
  });

  test('buildPrompt：按序号逐条列出 annotationId/片段/问题，约定 JSON 返回', () {
    final prompt = BatchQuestion.buildPrompt(
      answerText: '光合作用发生在叶绿体，线粒体负责呼吸作用。',
      annotations: [a1, a4],
    );
    expect(prompt, contains('1. annotationId=a1'));
    expect(prompt, contains('2. annotationId=a4'));
    expect(prompt, contains('片段：「光合作用」'));
    expect(prompt, contains('问题：这是什么？'));
    expect(prompt, contains('片段：「线粒体」'));
    expect(prompt, contains('问题：为什么？'));
    expect(prompt, contains('JSON 数组'));
    expect(prompt, contains('"annotationId"'));
    // 回答增量：提示词要求解释/补充原文没有的信息，不复述原文。
    expect(prompt, contains('补充原文没有的信息'));
    expect(prompt, contains('不要复述或改写原文句子'));
    // 回答展示分层：先一句通俗结论，再给依据。
    expect(prompt, contains('先用一句通俗的话直接给结论'));
    expect(prompt, contains('给依据或例子'));
    expect(prompt, isNot(contains('a2')));
    expect(prompt, isNot(contains('a3')));
    expect(prompt, isNot(contains('纯高亮片段')));
    // 序号顺序与传入顺序一致。
    expect(prompt.indexOf('annotationId=a1'), lessThan(prompt.indexOf('annotationId=a4')));
  });

  test('buildPrompt：超长原文节选截断，但标注片段/问题完整保留', () {
    final prompt = BatchQuestion.buildPrompt(
      answerText: 'x' * 7000,
      annotations: [a1],
    );
    expect(prompt, contains('仅节选前 6000 字'));
    expect(prompt.length, lessThan(7000));
    expect(prompt, contains('问题：这是什么？'));
  });

  test('parse：标准 JSON 数组按 annotationId 回填', () {
    const response = '[{"annotationId":"a1","answer":"答案一"},'
        '{"annotationId":"a4","answer":"答案四"}]';
    final result = BatchQuestion.parse(response, [a1, a4]);
    expect(result.answersByAnnotationId, {'a1': '答案一', 'a4': '答案四'});
    expect(result.missingIds, isEmpty);
    expect(result.ignoredExtra, 0);
  });

  test('parse：缺条保留 missing，多条忽略并计数（含未知 id）', () {
    const response = '[{"annotationId":"a1","answer":"答案一"},'
        '{"annotationId":"unknown","answer":"多出来的"}]';
    final result = BatchQuestion.parse(response, [a1, a4]);
    expect(result.answersByAnnotationId, {'a1': '答案一'});
    expect(result.missingIds, ['a4']);
    expect(result.ignoredExtra, 1);
  });

  test('parse：容忍 ```json 围栏、前后说明文字与 answers 包装 / index 别名', () {
    const fenced = '好的：\n```json\n[{"annotationId":"a1","answer":"甲"},'
        '{"annotationId":"a4","answer":"乙"}]\n```\n完毕';
    final r1 = BatchQuestion.parse(fenced, [a1, a4]);
    expect(r1.answersByAnnotationId, {'a1': '甲', 'a4': '乙'});

    const wrapped = '{"answers":[{"index":1,"answer":"甲的答案"},'
        '{"index":2,"answer":"乙的答案"}]}';
    final r2 = BatchQuestion.parse(wrapped, [a1, a4]);
    expect(r2.answersByAnnotationId, {'a1': '甲的答案', 'a4': '乙的答案'});

    const prose = '结果如下：[{"id":"a1","text":"甲的答案"}]。';
    final r3 = BatchQuestion.parse(prose, [a1, a4]);
    expect(r3.answersByAnnotationId, {'a1': '甲的答案'});
    expect(r3.missingIds, ['a4']);
  });

  test('parse：非 JSON 回退按序号纯文本解析（含多行与越界多余条）', () {
    const response = '1. 第一条答案\n继续补充\n2. 第二条答案\n3. 多出来的';
    final result = BatchQuestion.parse(response, [a1, a4]);
    expect(result.answersByAnnotationId['a1'], '第一条答案\n继续补充');
    expect(result.answersByAnnotationId['a4'], '第二条答案');
    expect(result.ignoredExtra, 1);
    expect(result.missingIds, isEmpty);
  });

  test('parse：[1]/【1】/① 编号格式都能识别', () {
    expect(
      BatchQuestion.parse('[1] 甲\n【2】 乙', [a1, a4]).answersByAnnotationId,
      {'a1': '甲', 'a4': '乙'},
    );
    expect(
      BatchQuestion.parse('① 甲\n② 乙', [a1, a4]).answersByAnnotationId,
      {'a1': '甲', 'a4': '乙'},
    );
  });

  test('parse：完全无法解析 → 全 missing，不抛异常', () {
    final result = BatchQuestion.parse('抱歉，我不太明白你的意思。', [a1, a4]);
    expect(result.answersByAnnotationId, isEmpty);
    expect(result.missingIds, ['a1', 'a4']);
  });
}
