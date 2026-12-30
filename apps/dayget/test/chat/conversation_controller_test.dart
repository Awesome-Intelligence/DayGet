import 'dart:async';
import 'dart:convert';

import 'package:dayget/chat/annotation.dart';
import 'package:dayget/chat/answer_document.dart';
import 'package:dayget/chat/conversation_controller.dart';
import 'package:dayget/chat/conversation_message.dart';
import 'package:dayget/chat/conversation_repository.dart';
import 'package:dayget/chat/document_import.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart' show JsonCodec, MemoryEntityStore;
import 'package:kit_agent/kit_agent.dart';

void main() {
  MemoryEntityStore newStore() => MemoryEntityStore(const JsonCodec());

  ConversationController controllerOn(
    EntityStorePowered store, {
    required AgentRuntime runtime,
  }) {
    var counter = 0;
    return ConversationController(
      runtime: runtime,
      store: store.store,
      idGenerator: () => 'id-${counter++}',
    );
  }

  test('发送 → 流式增量 → 完成，终态消息落盘', () async {
    final store = newStore();
    final runtime = FakeAgentRuntime(
      replies: [const FakeReply.text('第一句。第二句。第三句。', chunkSize: 2)],
    );
    final controller = controllerOn(EntityStorePowered(store), runtime: runtime);
    await controller.load();

    final seen = <ConversationMessage>[];
    controller.addListener(() {
      if (controller.messages.isNotEmpty) {
        seen.add(controller.messages.last);
      }
    });

    await controller.send('你好');

    expect(runtime.inputs, ['你好']);
    expect(controller.busy, isFalse);
    expect(controller.messages.length, 2);
    expect(controller.messages[0].role, MessageRole.user);
    expect(controller.messages[0].text, '你好');
    final reply = controller.messages[1];
    expect(reply.role, MessageRole.assistant);
    expect(reply.complete, isTrue);
    expect(reply.text, '第一句。第二句。第三句。');

    // 流式阶段确实有「未完成 + 文本递增」的中间态。
    final streaming = seen.where(
      (m) => m.role == MessageRole.assistant && !m.complete && m.text.isNotEmpty,
    );
    expect(streaming, isNotEmpty);
    expect(streaming.first.text.length, lessThan(reply.text.length));

    // 落盘：已完成的两条消息都在 EntityStore 里。
    final saved = await store.loadAll('messages');
    expect(saved.map((e) => e.id), containsAll(['id-0', 'id-1']));
    controller.dispose();
  });

  test('历史重载恢复消息、顺序与完成态', () async {
    final store = newStore();
    final first = controllerOn(
      EntityStorePowered(store),
      runtime: FakeAgentRuntime(
        replies: [const FakeReply.text('回答内容')],
      ),
    );
    await first.send('问题一');
    await first.send('问题二');
    expect(first.messages.length, 4);
    first.dispose();

    // 新控制器（模拟重启）从同一份存储恢复。
    final second = controllerOn(
      EntityStorePowered(store),
      runtime: FakeAgentRuntime(),
    );
    await second.load();
    expect(second.loaded, isTrue);
    expect(second.messages.length, 4);
    expect(
      second.messages.map((m) => m.text).toList(),
      ['问题一', '回答内容', '问题二', '回答内容'],
    );
    expect(second.messages.map((m) => m.seq).toList(), [1, 2, 3, 4]);
    expect(second.messages.every((m) => m.complete), isTrue);
    second.dispose();
  });

  test('运行时 error 事件：丢弃半截助手气泡，落 Error 终态消息', () async {
    final store = newStore();
    final controller = controllerOn(
      EntityStorePowered(store),
      runtime: FakeAgentRuntime(
        replies: [const FakeReply.failure('网络断开，请稍后重试')],
      ),
    );
    await controller.send('你好');

    expect(controller.messages.length, 2);
    expect(controller.messages[0].role, MessageRole.user);
    expect(controller.messages[1].role, MessageRole.error);
    expect(controller.messages[1].text, '网络连接失败，请检查网络后重试');
    expect(
      controller.messages.where((m) => m.role == MessageRole.assistant),
      isEmpty,
    );
    final saved = await store.loadAll('messages');
    expect(saved.length, 2);
    controller.dispose();
  });

  test('空回复不假装成功：落明确错误提示', () async {
    final store = newStore();
    final controller = controllerOn(
      EntityStorePowered(store),
      runtime: FakeAgentRuntime(replies: [const FakeReply.text('')]),
    );
    await controller.send('你好');
    expect(controller.messages.last.role, MessageRole.error);
    expect(controller.messages.last.text, 'AI 没有返回内容，请重试');
    controller.dispose();
  });

  test('失败后重试：不重复落用户消息，成功后错误消息消失', () async {
    final store = newStore();
    final runtime = FakeAgentRuntime(
      replies: [
        const FakeReply.failure('429 Too Many Requests'),
        const FakeReply.text('重试成功'),
      ],
    );
    final controller = controllerOn(EntityStorePowered(store), runtime: runtime);
    await controller.send('你好');
    expect(controller.messages.last.role, MessageRole.error);
    expect(controller.messages.last.text, contains('请求太频繁'));

    await controller.retryLastFailed();
    expect(controller.messages.where((m) => m.role == MessageRole.user).length, 1);
    expect(controller.messages.where((m) => m.role == MessageRole.error), isEmpty);
    expect(controller.messages.last.text, '重试成功');
    expect(runtime.inputs, ['你好', '你好']);
    controller.dispose();
  });

  test('停止生成：已生成部分保留为完成消息', () async {
    final store = newStore();
    final runtime = _GatedRuntime();
    final controller = controllerOn(EntityStorePowered(store), runtime: runtime);
    final sending = controller.send('你好');
    await Future<void>.delayed(Duration.zero);
    runtime.events.add(const AgentEventText('半截回复'));
    await Future<void>.delayed(Duration.zero);

    controller.stopGenerating();
    await sending;
    expect(controller.busy, isFalse);
    expect(controller.messages.last.role, MessageRole.assistant);
    expect(controller.messages.last.complete, isTrue);
    expect(controller.messages.last.text, '半截回复');
    controller.dispose();
  });

  test('流式阶段不生成文本文档、不可标注；完成后结构化出连续文本', () async {
    final store = newStore();
    final runtime = _GatedRuntime();
    final controller = controllerOn(EntityStorePowered(store), runtime: runtime);
    final sending = controller.send('你好');
    await Future<void>.delayed(Duration.zero);

    runtime.events.add(const AgentEventText('半截回复'));
    await Future<void>.delayed(Duration.zero);
    final streaming = controller.messages.last;
    expect(streaming.complete, isFalse);
    expect(streaming.document.isEmpty, isTrue);
    expect(streaming.annotatable, isFalse);
    expect(
      controller.addAnnotation(
        messageId: streaming.id,
        start: 0,
        end: 2,
      ),
      isNull,
      reason: '流式阶段不允许标注',
    );

    runtime.events.add(const AgentEventResult('半截回复'));
    await runtime.events.close();
    await sending;
    final done = controller.messages.last;
    expect(done.complete, isTrue);
    expect(done.annotatable, isTrue);
    expect(done.document.plainText, '半截回复');
    expect(done.document.blocks.single.end, 4);
    controller.dispose();
  });

  test('添加标注：整段范围截取上下文、随消息落盘，重载恢复', () async {
    final store = newStore();
    final runtime = FakeAgentRuntime(
      replies: [const FakeReply.text('第一段内容。\n\n第二段内容。')],
    );
    final controller = controllerOn(EntityStorePowered(store), runtime: runtime);
    await controller.send('讲讲看');
    final reply = controller.messages.last;
    expect(reply.document.blocks.length, 2);
    expect(reply.document.plainText, '第一段内容。\n\n第二段内容。');

    final annotation = controller.addAnnotation(
      messageId: reply.id,
      start: 0,
      end: 3,
      question: ' 这段什么意思？ ',
    )!;
    expect(annotation.quote, '第一段');
    expect(annotation.prefix, '');
    expect(annotation.suffix, '内容。\n\n第二段内容。');
    expect(annotation.question, '这段什么意思？');
    final secondStart = reply.document.plainText.indexOf('第二段');
    final pure = controller.addAnnotation(
      messageId: reply.id,
      start: secondStart,
      end: secondStart + 3,
      question: '   ',
    )!;
    expect(pure.hasQuestion, isFalse);
    expect(pure.quote, '第二段');
    expect(controller.messages.last.annotations.length, 2);

    // 无效选区返回 null；跨段范围允许。
    expect(
      controller.addAnnotation(
        messageId: reply.id,
        start: 3,
        end: 3,
      ),
      isNull,
    );
    expect(
      controller.addAnnotation(
        messageId: reply.id,
        start: -1,
        end: 2,
      ),
      isNull,
    );
    expect(
      controller.addAnnotation(
        messageId: reply.id,
        start: 0,
        end: 999,
      ),
      isNull,
    );
    final across = controller.addAnnotation(
      messageId: reply.id,
      start: 5,
      end: secondStart + 3,
      question: '跨段问题',
    )!;
    expect(across.quote, '。\n\n第二段');
    expect(controller.orderedActive(controller.messages.last).length, 3);

    await Future<void>.delayed(Duration.zero);
    final reloaded = controllerOn(
      EntityStorePowered(store),
      runtime: FakeAgentRuntime(),
    );
    await reloaded.load();
    final restored = reloaded.messages.last;
    expect(restored.document.blocks.length, 2);
    expect(restored.annotations.length, 3);
    expect(restored.annotations.first.id, annotation.id);
    expect(restored.annotations.first.question, '这段什么意思？');
    expect(restored.annotations.first.state, AnnotationState.active);
    controller.dispose();
    reloaded.dispose();
  });

  test('重叠标注：两条重叠标注都保留且按起点排序编号', () async {
    final store = newStore();
    final runtime = FakeAgentRuntime(
      replies: [const FakeReply.text('光合作用是植物利用光能的过程。')],
    );
    final controller = controllerOn(EntityStorePowered(store), runtime: runtime);
    await controller.send('讲');
    final reply = controller.messages.last;
    final first = controller.addAnnotation(
      messageId: reply.id,
      start: 0,
      end: 6,
      question: '问题一',
    )!;
    final second = controller.addAnnotation(
      messageId: reply.id,
      start: 4,
      end: 10,
      question: '问题二',
    )!;
    expect(first.quote, '光合作用是植');
    expect(second.quote, '是植物利用光');
    final ordered = controller.orderedActive(controller.messages.last);
    expect(ordered.map((a) => a.id).toList(), [first.id, second.id]);
    expect(ordered.every((a) => a.isActive), isTrue);

    await Future<void>.delayed(Duration.zero);
    final reloaded = controllerOn(
      EntityStorePowered(store),
      runtime: FakeAgentRuntime(),
    );
    await reloaded.load();
    final restored = reloaded.messages.last.annotations;
    expect(restored.length, 2);
    expect(restored.every((a) => a.isActive), isTrue);
    controller.dispose();
    reloaded.dispose();
  });

  test('删除标注：移除标注与回填答案并落盘', () async {
    final store = newStore();
    final runtime = FakeAgentRuntime(
      replies: [const FakeReply.text('一段回答。')],
    );
    final controller = controllerOn(EntityStorePowered(store), runtime: runtime);
    await controller.send('讲');
    final reply = controller.messages.last;
    final a1 = controller.addAnnotation(
      messageId: reply.id,
      start: 0,
      end: 2,
      question: '问题',
    )!;
    // 手动挂一个回填答案，验证删除时一起清掉。
    final index = controller.messages.indexWhere((m) => m.id == reply.id);
    final updated = controller.messages[index].copyWith(
      annotations: [
        for (final a in controller.messages[index].annotations)
          a.id == a1.id ? a.withAnswer('ans1') : a,
      ],
      answers: const [AnnotationAnswer(id: 'ans1', text: '答案')],
    );
    // 通过重新落盘/加载模拟已有答案的消息。
    await ConversationRepository(store).save(updated);
    final reloaded = controllerOn(
      EntityStorePowered(store),
      runtime: FakeAgentRuntime(),
    );
    await reloaded.load();
    expect(reloaded.messages.last.answerFor(
      reloaded.messages.last.annotations.single,
    )?.text, '答案');
    expect(
      reloaded.removeAnnotation(
        messageId: reply.id,
        annotationId: a1.id,
      ),
      isTrue,
    );
    expect(reloaded.messages.last.annotations, isEmpty);
    expect(reloaded.messages.last.answers, isEmpty);
    expect(
      reloaded.removeAnnotation(
        messageId: reply.id,
        annotationId: a1.id,
      ),
      isFalse,
    );
    await Future<void>.delayed(Duration.zero);
    final third = controllerOn(
      EntityStorePowered(store),
      runtime: FakeAgentRuntime(),
    );
    await third.load();
    expect(third.messages.last.annotations, isEmpty);
    controller.dispose();
    reloaded.dispose();
    third.dispose();
  });

  test('重载时锚定级联：原文变化后偏移重找 / 失配标 orphan', () async {
    final store = newStore();
    const text = '前缀 hello world foo';
    final document = AnswerDocument.parse(text, messageId: 'm1');
    final stale = Annotation(
      id: 'a1',
      messageId: 'm1',
      start: 6,
      end: 11,
      quote: 'world',
      prefix: 'hello ',
      suffix: ' foo',
    );
    final missing = Annotation(
      id: 'a2',
      messageId: 'm1',
      start: 0,
      end: 2,
      quote: '不存在',
      prefix: '',
      suffix: '',
      question: '还在吗？',
    );
    await ConversationRepository(store).save(
      ConversationMessage(
        id: 'm1',
        seq: 1,
        role: MessageRole.assistant,
        text: text,
        document: document,
        annotations: [stale, missing],
      ),
    );
    final controller = controllerOn(
      EntityStorePowered(store),
      runtime: FakeAgentRuntime(),
    );
    await controller.load();
    final loaded = controller.messages.single;
    final reanchored = loaded.annotations[0];
    expect(reanchored.state, AnnotationState.active);
    expect(reanchored.start, text.indexOf('world'));
    expect(reanchored.end, text.indexOf('world') + 5);
    final orphan = loaded.annotations[1];
    expect(orphan.state, AnnotationState.orphan);
    expect(orphan.quote, '不存在');
    expect(controller.orphanAnnotations(loaded).single.id, 'a2');
    controller.dispose();
  });

  test('批问：一次请求按序号组装（纯高亮不进），答案按 annotationId 回填并落盘', () async {
    final store = newStore();
    final runtime = FakeAgentRuntime(
      replies: [
        const FakeReply.text('光合作用发生在叶绿体。\n\n线粒体负责呼吸作用。'),
        const FakeReply.text(
          '[{"annotationId":"id-2","answer":"叶绿体里完成光反应"},'
          '{"annotationId":"id-3","answer":"线粒体产生能量"}]',
          chunkSize: 10,
        ),
      ],
    );
    final controller = controllerOn(EntityStorePowered(store), runtime: runtime);
    await controller.send('讲解一下');
    final reply = controller.messages.last;
    final secondStart = reply.document.plainText.indexOf('线粒体');
    final a1 = controller.addAnnotation(
      messageId: reply.id,
      start: 0,
      end: 4,
      question: '这是什么？',
    )!;
    final a2 = controller.addAnnotation(
      messageId: reply.id,
      start: secondStart,
      end: secondStart + 3,
      question: '为什么？',
    )!;
    final pure = controller.addAnnotation(
      messageId: reply.id,
      start: 7,
      end: 9,
    )!;
    expect(a1.id, 'id-2');
    expect(a2.id, 'id-3');
    expect(pure.id, 'id-4');

    final outcome = await controller.askBatch(reply.id);
    expect(outcome.ok, isTrue);
    expect(outcome.answered, 2);
    expect(outcome.missing, 0);
    expect(runtime.inputs.length, 2, reason: '对话一次 + 批问一次，无重试');
    final prompt = runtime.inputs[1];
    expect(prompt, contains('annotationId=id-2'));
    expect(prompt, contains('annotationId=id-3'));
    expect(prompt, contains('问题：这是什么？'));
    expect(prompt, contains('问题：为什么？'));
    expect(prompt, isNot(contains('id-4')), reason: '纯高亮不进批问');
    expect(controller.batchInfoFor(reply.id), contains('已回填 2 条'));

    final updated = controller.messages.last;
    expect(updated.annotations.length, 3);
    for (final a in [a1, a2]) {
      final current = updated.annotations.firstWhere((x) => x.id == a.id);
      expect(current.answerId, isNotNull);
      expect(updated.answerFor(current)?.text,
          a.id == 'id-2' ? '叶绿体里完成光反应' : '线粒体产生能量');
    }
    final pureNow = updated.annotations.firstWhere((x) => x.id == pure.id);
    expect(pureNow.answerId, isNull);

    // 落盘 + 重载恢复答案。
    await Future<void>.delayed(Duration.zero);
    final reloaded = controllerOn(
      EntityStorePowered(store),
      runtime: FakeAgentRuntime(),
    );
    await reloaded.load();
    final restored = reloaded.messages.last;
    expect(restored.answers.length, 2);
    final restoredA1 = restored.annotations.firstWhere((x) => x.id == a1.id);
    expect(restored.answerFor(restoredA1)?.text, '叶绿体里完成光反应');
    controller.dispose();
    reloaded.dispose();
  });

  test('批问缺条：已回填的写入，缺条保留未回填并提示', () async {
    final store = newStore();
    final runtime = FakeAgentRuntime(
      replies: [
        const FakeReply.text('第一段。\n\n第二段。'),
        const FakeReply.text('[{"annotationId":"id-2","answer":"只答了第一条"}]'),
      ],
    );
    final controller = controllerOn(EntityStorePowered(store), runtime: runtime);
    await controller.send('讲');
    final reply = controller.messages.last;
    final secondStart = reply.document.plainText.indexOf('第二段');
    final a1 = controller.addAnnotation(
      messageId: reply.id,
      start: 0,
      end: 1,
      question: '问题一',
    )!;
    final a2 = controller.addAnnotation(
      messageId: reply.id,
      start: secondStart,
      end: secondStart + 1,
      question: '问题二',
    )!;
    final outcome = await controller.askBatch(reply.id);
    expect(outcome.ok, isTrue);
    expect(outcome.answered, 1);
    expect(outcome.missing, 1);
    expect(controller.batchInfoFor(reply.id), contains('缺少 1 条'));
    final updated = controller.messages.last;
    expect(updated.annotations.firstWhere((a) => a.id == a1.id).answerId, isNotNull);
    expect(updated.annotations.firstWhere((a) => a.id == a2.id).answerId, isNull);
    controller.dispose();
  });

  test('批问失败（429）：保留标注与问题、明确提示、不自动重试', () async {
    final store = newStore();
    final runtime = FakeAgentRuntime(
      replies: [
        const FakeReply.text('一段回答。'),
        const FakeReply.failure('429 Too Many Requests'),
      ],
    );
    final controller = controllerOn(EntityStorePowered(store), runtime: runtime);
    await controller.send('讲');
    final reply = controller.messages.last;
    final a1 = controller.addAnnotation(
      messageId: reply.id,
      start: 0,
      end: 2,
      question: '问题一',
    )!;
    final outcome = await controller.askBatch(reply.id);
    expect(outcome.ok, isFalse);
    expect(outcome.error, contains('批问失败'));
    expect(outcome.error, contains('请求太频繁'));
    expect(outcome.error, contains('已保留'));
    expect(runtime.inputs.length, 2, reason: '失败后不静默重试');
    final updated = controller.messages.last;
    expect(updated.annotations.single.id, a1.id);
    expect(updated.annotations.single.question, '问题一');
    expect(updated.annotations.single.answerId, isNull);
    expect(updated.answers, isEmpty);
    expect(controller.batchErrorFor(reply.id), contains('请求太频繁'));
    controller.dispose();
  });

  test('批问响应无法解析：按失败提示并保留标注', () async {
    final store = newStore();
    final runtime = FakeAgentRuntime(
      replies: [
        const FakeReply.text('一段回答。'),
        const FakeReply.text('抱歉，我没有理解。'),
      ],
    );
    final controller = controllerOn(EntityStorePowered(store), runtime: runtime);
    await controller.send('讲');
    final reply = controller.messages.last;
    controller.addAnnotation(
      messageId: reply.id,
      start: 0,
      end: 2,
      question: '问题一',
    );
    final outcome = await controller.askBatch(reply.id);
    expect(outcome.ok, isFalse);
    expect(outcome.error, contains('无法解析批问结果'));
    expect(outcome.error, contains('已保留'));
    expect(controller.messages.last.annotations.single.answerId, isNull);
    expect(runtime.inputs.length, 2);
    controller.dispose();
  });

  test('只有纯高亮时批问不发请求', () async {
    final store = newStore();
    final runtime = FakeAgentRuntime(
      replies: [const FakeReply.text('一段回答。')],
    );
    final controller = controllerOn(EntityStorePowered(store), runtime: runtime);
    await controller.send('讲');
    final reply = controller.messages.last;
    controller.addAnnotation(
      messageId: reply.id,
      start: 0,
      end: 2,
    );
    final outcome = await controller.askBatch(reply.id);
    expect(outcome.ok, isFalse);
    expect(outcome.error, contains('还没有带问题的标注'));
    expect(runtime.inputs.length, 1);
    controller.dispose();
  });

  test('导入文档：作为上下文消息落盘恢复，send 请求带最新文档内容', () async {
    final store = newStore();
    final runtime = FakeAgentRuntime(
      replies: [const FakeReply.text('根据资料回答')],
    );
    final controller = controllerOn(EntityStorePowered(store), runtime: runtime);
    final outcome = DocumentImporter.importBytes(
      name: 'notes.txt',
      bytes: utf8.encode('光合作用是植物利用光能合成有机物的过程。'),
    );
    expect(outcome.ok, isTrue);
    final docMsg = controller.addDocument(outcome.document!);
    expect(docMsg.role, MessageRole.document);
    expect(docMsg.attachmentName, 'notes.txt');
    expect(docMsg.attachmentNote, contains('txt · 20 字'));
    expect(controller.activeDocument()?.id, docMsg.id);

    await controller.send('请总结资料');
    expect(runtime.inputs.length, 1);
    final prompt = runtime.inputs.single;
    expect(prompt, contains('notes.txt'));
    expect(prompt, contains('<<<文档开始>>>'));
    expect(prompt, contains('光合作用是植物利用光能合成有机物的过程。'));
    expect(prompt, contains('用户问题：请总结资料'));
    // 界面上的用户消息只保存问题本身。
    final userMsg = controller.messages.firstWhere((m) => m.role == MessageRole.user);
    expect(userMsg.text, '请总结资料');

    await Future<void>.delayed(Duration.zero);
    final reloaded = controllerOn(
      EntityStorePowered(store),
      runtime: FakeAgentRuntime(),
    );
    await reloaded.load();
    final restoredDoc = reloaded.activeDocument();
    expect(restoredDoc, isNotNull);
    expect(restoredDoc!.attachmentName, 'notes.txt');
    expect(restoredDoc.text, '光合作用是植物利用光能合成有机物的过程。');
    expect(restoredDoc.attachmentNote, contains('txt · 20 字'));
    controller.dispose();
    reloaded.dispose();
  });

  test('移除参考资料后提问不再附带文档，重启后仍不附带', () async {
    final store = newStore();
    final runtime = FakeAgentRuntime(
      replies: [const FakeReply.text('回答一'), const FakeReply.text('回答二')],
    );
    final controller = controllerOn(EntityStorePowered(store), runtime: runtime);
    final outcome = DocumentImporter.importBytes(
      name: 'notes.txt',
      bytes: utf8.encode('光合作用是植物利用光能合成有机物的过程。'),
    );
    controller.addDocument(outcome.document!);
    expect(controller.activeDocument(), isNotNull);

    controller.removeActiveDocument();
    expect(controller.activeDocument(), isNull);
    await controller.send('天空为什么是蓝的？');
    expect(runtime.inputs.single, '天空为什么是蓝的？');

    await Future<void>.delayed(Duration.zero);
    final reloaded = controllerOn(
      EntityStorePowered(store),
      runtime: FakeAgentRuntime(),
    );
    await reloaded.load();
    expect(reloaded.activeDocument(), isNull);
    controller.dispose();
    reloaded.dispose();
  });

  test('多轮上下文：send 把此前完成的问答作为 history 交给 kit-agent', () async {
    final store = newStore();
    final runtime = FakeAgentRuntime(
      replies: [
        const FakeReply.text('第一轮回答'),
        const FakeReply.text('第二轮回答'),
      ],
    );
    final controller = controllerOn(EntityStorePowered(store), runtime: runtime);
    await controller.send('第一轮问题');
    expect(runtime.sentHistories[0], isEmpty, reason: '首轮没有历史');

    await controller.send('第二轮问题');
    expect(runtime.inputs, ['第一轮问题', '第二轮问题']);
    expect(runtime.sentHistories[1], const [
      AgentTurn.user('第一轮问题'),
      AgentTurn.assistant('第一轮回答'),
    ]);

    // 系统提示 / 导入文档 / 错误消息不进模型历史。
    controller.addSystemMessage('系统提示不算历史');
    final doc = DocumentImporter.importBytes(
      name: 'notes.txt',
      bytes: utf8.encode('导入资料正文'),
    );
    controller.addDocument(doc.document!);
    await controller.send('第三轮问题');
    expect(runtime.sentHistories[2], const [
      AgentTurn.user('第一轮问题'),
      AgentTurn.assistant('第一轮回答'),
      AgentTurn.user('第二轮问题'),
      AgentTurn.assistant('第二轮回答'),
    ]);
    controller.dispose();
  });

  test('批问也带多轮历史，答案回填后仍可继续追问', () async {
    final store = newStore();
    final runtime = FakeAgentRuntime(
      replies: [
        const FakeReply.text('光合作用发生在叶绿体。'),
        const FakeReply.text('[{"annotationId":"id-2","answer":"叶绿体完成光反应"}]'),
        const FakeReply.text('追问回答'),
      ],
    );
    final controller = controllerOn(EntityStorePowered(store), runtime: runtime);
    await controller.send('讲讲光合作用');
    final reply = controller.messages.last;
    final annotation = controller.addAnnotation(
      messageId: reply.id,
      start: 0,
      end: 4,
      question: '在哪里发生？',
    )!;
    expect(annotation.id, 'id-2');

    final outcome = await controller.askBatch(reply.id);
    expect(outcome.ok, isTrue);
    expect(runtime.sentHistories[1], const [
      AgentTurn.user('讲讲光合作用'),
      AgentTurn.assistant('光合作用发生在叶绿体。'),
    ]);

    await controller.send('继续讲讲');
    expect(runtime.sentHistories[2], const [
      AgentTurn.user('讲讲光合作用'),
      AgentTurn.assistant('光合作用发生在叶绿体。'),
    ]);
    controller.dispose();
  });

  test('系统提示可追加并落盘', () async {
    final store = newStore();
    final controller = controllerOn(
      EntityStorePowered(store),
      runtime: FakeAgentRuntime(),
    );
    controller.addSystemMessage('AI 尚未配置，请先填写 API Key');
    expect(controller.messages.single.role, MessageRole.system);
    await Future<void>.delayed(Duration.zero);
    final saved = await store.loadAll('messages');
    expect(saved.single.body, 'AI 尚未配置，请先填写 API Key');
    controller.dispose();
  });
}

/// 小包装避免 helper 参数名与 `kit` 的 `EntityStore` 冲突。
class EntityStorePowered {
  EntityStorePowered(this.store);
  final MemoryEntityStore store;
}

class _GatedRuntime implements AgentRuntime {
  final StreamController<AgentEvent> events = StreamController<AgentEvent>();

  @override
  AgentSession session(SkillDefinition skill, {ToolApprover? approver}) =>
      _GatedSession(events);
}

class _GatedSession implements AgentSession {
  _GatedSession(this.events);
  final StreamController<AgentEvent> events;

  @override
  Stream<AgentEvent> send(String input, {List<AgentTurn>? history}) =>
      events.stream;

  @override
  void dispose() {}
  test('多对话隔离：新建/切换互不影响，旧数据归入 legacy', () async {
    final store = newStore();
    final runtime = FakeAgentRuntime(replies: [const FakeReply.text('好。')]);
    final controller = controllerOn(EntityStorePowered(store), runtime: runtime);
    await controller.load();
    controller.addSystemMessage('旧对话消息');
    expect(controller.currentConversationId, 'legacy');

    controller.newConversation();
    expect(controller.messages, isEmpty);
    controller.addSystemMessage('新对话消息');
    expect(controller.messages.single.text, '新对话消息');
    expect(controller.allMessages.length, 2);

    controller.switchConversation('legacy');
    expect(controller.messages.single.text, '旧对话消息');

    await controller.deleteAllData();
    expect(controller.allMessages, isEmpty);
    expect(await ConversationRepository(store).loadAll(), isEmpty);
  });

}
