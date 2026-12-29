import 'package:dayget/chat/annotation.dart';
import 'package:dayget/chat/answer_document.dart';
import 'package:dayget/chat/block_parser.dart';
import 'package:dayget/chat/conversation_message.dart';
import 'package:dayget/chat/conversation_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart'
    show JsonCodec, MemoryEntityStore, StoredEntity;

const String _answerText =
    '光合作用是植物利用光能合成有机物的过程。\n\n'
    '- 叶绿体是场所\n'
    '- 呼吸作用释放能量';

Future<MemoryEntityStore> seedLegacy({
  required String body,
  required List<Map<String, Object?>> annotations,
  List<Map<String, Object?>> answers = const [],
}) async {
  final store = MemoryEntityStore(const JsonCodec());
  final blocks = BlockParser.parse(body, messageId: 'm1');
  await store.write(
    'messages',
    StoredEntity(
      id: 'm1',
      body: body,
      fields: <String, dynamic>{
        'seq': 1,
        'role': 'assistant',
        'complete': true,
        // 旧块模型字段（带 blockId / 相对单块偏移）。
        'blocks': [for (final b in blocks) b.toJson()],
        'annotations': annotations,
        'answers': answers,
      },
    ),
  );
  return store;
}

void main() {
  test('旧块模型标注迁移到整段文本范围：偏移、上下文、问题、答案、orphan 都不丢', () async {
    final blocks = BlockParser.parse(_answerText, messageId: 'm1');
    final block0 = blocks[0];
    final block1 = blocks[1];
    final store = await seedLegacy(
      body: _answerText,
      annotations: [
        {
          'id': 'a1',
          'messageId': 'm1',
          'blockId': block0.id,
          'start': 0,
          'end': 4,
          'quote': '光合作用',
          'prefix': '',
          'suffix': block0.plainText.substring(4, 4 + 8),
          'question': '什么是光合作用？',
          'answerId': 'ans1',
          'state': 'active',
        },
        {
          'id': 'a2',
          'messageId': 'm1',
          'blockId': block1.id,
          'start': block1.plainText.indexOf('叶绿体'),
          'end': block1.plainText.indexOf('叶绿体') + 3,
          'quote': '叶绿体',
          'prefix': '',
          'suffix': block1.plainText.substring(
            block1.plainText.indexOf('叶绿体') + 3,
          ),
          'question': null,
          'state': 'active',
        },
        {
          // 旧块 id 已不存在 → 用 quote + 上下文在整段文本里重锚。
          'id': 'a3',
          'messageId': 'm1',
          'blockId': 'm1-b99',
          'start': 0,
          'end': 4,
          'quote': '呼吸作用',
          'prefix': '叶绿体是场所\n- ',
          'suffix': '释放能量',
          'question': '呼吸作用是什么？',
          'state': 'active',
        },
        {
          // 原文已经删掉 → orphan，保留 quote/问题。
          'id': 'a4',
          'messageId': 'm1',
          'blockId': 'old-block',
          'start': 0,
          'end': 4,
          'quote': '已经删掉的句子',
          'prefix': '',
          'suffix': '',
          'question': '还有吗？',
          'state': 'orphan',
        },
      ],
      answers: [
        {'id': 'ans1', 'text': '光合作用是…'},
      ],
    );

    final messages = await ConversationRepository(store).loadAll();
    expect(messages.length, 1);
    final message = messages.single;
    final doc = message.document;
    expect(
      doc.plainText,
      '光合作用是植物利用光能合成有机物的过程。\n'
      '• 叶绿体是场所\n• 呼吸作用释放能量',
    );

    final a1 = message.annotations.firstWhere((a) => a.id == 'a1');
    expect(a1.isActive, isTrue);
    expect(doc.plainText.substring(a1.start, a1.end), '光合作用');
    expect(a1.start, 0);
    expect(a1.end, 4);
    expect(a1.question, '什么是光合作用？');
    expect(a1.answerId, 'ans1');
    expect(message.answerFor(a1)?.text, '光合作用是…');

    // 列表块：去掉项目符号后偏移仍对得上原文。
    final a2 = message.annotations.firstWhere((a) => a.id == 'a2');
    expect(a2.isActive, isTrue);
    expect(doc.plainText.substring(a2.start, a2.end), '叶绿体');
    expect(a2.start, doc.plainText.indexOf('叶绿体是场所'));
    expect(a2.question, isNull, reason: '纯高亮保持纯高亮');

    // 块不存在但原文还在：按 quote + 上下文重锚为 active。
    final a3 = message.annotations.firstWhere((a) => a.id == 'a3');
    expect(a3.isActive, isTrue);
    expect(doc.plainText.substring(a3.start, a3.end), '呼吸作用');
    expect(a3.start, doc.plainText.indexOf('呼吸作用'));
    expect(a3.question, '呼吸作用是什么？');

    // 找不到原文：orphan 保留 quote / 问题，进「未定位标注」。
    final a4 = message.annotations.firstWhere((a) => a.id == 'a4');
    expect(a4.state, AnnotationState.orphan);
    expect(a4.quote, '已经删掉的句子');
    expect(a4.question, '还有吗？');
    expect(message.answers.length, 1);
  });

  test('旧标注所在块文本已变化：迁移不丢标注，失配标 orphan', () async {
    const newBody = '回答被完全改写了，原句不在这里。';
    final store = await seedLegacy(
      body: newBody,
      annotations: [
        {
          'id': 'a1',
          'messageId': 'm1',
          'blockId': 'm1-b0',
          'start': 0,
          'end': 4,
          'quote': '光合作用',
          'prefix': '',
          'suffix': '是植物',
          'question': '还在吗？',
          'answerId': 'ans1',
          'state': 'active',
        },
      ],
      answers: [
        {'id': 'ans1', 'text': '旧答案保留'},
      ],
    );
    final message = (await ConversationRepository(store).loadAll()).single;
    final a1 = message.annotations.single;
    expect(a1.state, AnnotationState.orphan);
    expect(a1.quote, '光合作用');
    expect(a1.question, '还在吗？');
    expect(a1.answerId, 'ans1');
    expect(message.answerFor(a1)?.text, '旧答案保留');
  });

  test('旧标注原文在整段里重复且无上下文可区分 → orphan 不错锚', () async {
    const body = '重复词在这。\n\n重复词也在这。';
    final store = await seedLegacy(
      body: body,
      annotations: [
        {
          'id': 'a1',
          'messageId': 'm1',
          'blockId': 'missing-block',
          'start': 0,
          'end': 3,
          'quote': '重复词',
          'prefix': '',
          'suffix': '',
          'state': 'active',
        },
      ],
    );
    final message = (await ConversationRepository(store).loadAll()).single;
    expect(message.annotations.single.state, AnnotationState.orphan);
    expect(message.annotations.single.quote, '重复词');
  });

  test('新格式范围标注直接读取，不经过旧块迁移', () async {
    final store = MemoryEntityStore(const JsonCodec());
    final doc = AnswerDocument.parse(_answerText, messageId: 'm1');
    final a = Annotation.create(
      id: 'a1',
      messageId: 'm1',
      documentText: doc.plainText,
      start: 0,
      end: 4,
      question: '新问题',
    );
    await ConversationRepository(store).save(
      ConversationMessage(
        id: 'm1',
        seq: 1,
        role: MessageRole.assistant,
        text: _answerText,
        document: doc,
        annotations: [a],
      ),
    );
    final message = (await ConversationRepository(store).loadAll()).single;
    final restored = message.annotations.single;
    expect(restored.start, 0);
    expect(restored.end, 4);
    expect(restored.quote, '光合作用');
    expect(restored.question, '新问题');
    expect(restored.isActive, isTrue);
  });
}
