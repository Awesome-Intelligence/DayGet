import 'package:dayget/chat/annotation.dart';
import 'package:dayget/chat/answer_document.dart';
import 'package:dayget/chat/conversation_controller.dart';
import 'package:dayget/chat/conversation_message.dart';
import 'package:dayget/chat/conversation_repository.dart';
import 'package:dayget/chat/document_import.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart' show MemoryEntityStore;
import 'package:kit_agent/kit_agent.dart';

import 'conversation_test_support.dart';

/// 批 B 控制器层回归：重新生成 / 编辑提问截断重答 / 附件上下文保留 /
/// 截断落盘（重进不复活）/ 被截断标注快照持久化与删除。
ConversationController _ctrl(
  MemoryEntityStore store,
  AgentRuntime runtime, {
  String prefix = 'n',
}) {
  var counter = 0;
  return ConversationController(
    runtime: runtime,
    store: store,
    idGenerator: () => '$prefix-${counter++}',
  );
}

void main() {
  test('重新生成最后一条回答：替换旧回答并落盘，重载后是新回答，问题不重复', () async {
    final store = newStore();
    final runtime = FakeAgentRuntime(
      replies: [const FakeReply.text('旧回答。'), const FakeReply.text('新回答。')],
    );
    final controller = _ctrl(store, runtime);
    await controller.load();
    await controller.send('问题一');
    final oldAnswer = controller.messages[1];
    expect(oldAnswer.text, '旧回答。');
    expect(controller.messagesAfterCount(oldAnswer.id), 0);

    final ok = await controller.regenerateAnswer(oldAnswer.id);
    expect(ok, isTrue);
    expect(controller.messages.length, 2);
    expect(controller.messages[0].role, MessageRole.user);
    expect(controller.messages[0].text, '问题一');
    expect(controller.messages[1].role, MessageRole.assistant);
    expect(controller.messages[1].text, '新回答。');
    expect(controller.messages[1].id, isNot(oldAnswer.id));
    expect(runtime.inputs, ['问题一', '问题一']);
    expect(runtime.sentHistories.last, isEmpty, reason: '首问重生成历史为空');

    // 落盘：旧回答实体已删，重进对话看到的是新回答。
    final saved = await ConversationRepository(store).loadAll();
    expect(saved.map((m) => m.text).toList(), ['问题一', '新回答。']);
    final reloaded = _ctrl(store, FakeAgentRuntime(), prefix: 'r');
    await reloaded.load();
    expect(reloaded.messages.map((m) => m.text).toList(), ['问题一', '新回答。']);
    controller.dispose();
    reloaded.dispose();
  });

  test('重新生成带后续消息：后续全部截断并落盘，历史只含提问之前', () async {
    final store = newStore();
    final runtime = FakeAgentRuntime(
      replies: [
        const FakeReply.text('回答一。'),
        const FakeReply.text('回答二。'),
        const FakeReply.text('新回答一。'),
      ],
    );
    final controller = _ctrl(store, runtime);
    await controller.load();
    await controller.send('问题一');
    await controller.send('问题二');
    expect(controller.messages.length, 4);
    final firstAnswer = controller.messages[1];
    expect(controller.messagesAfterCount(firstAnswer.id), 2);

    final ok = await controller.regenerateAnswer(firstAnswer.id);
    expect(ok, isTrue);
    expect(controller.messages.map((m) => m.text).toList(), ['问题一', '新回答一。']);
    expect(runtime.inputs, ['问题一', '问题二', '问题一']);
    expect(runtime.sentHistories.last, isEmpty, reason: '问题之前没有历史');

    // 重进对话：后续问答与新回答之前的旧回答都不复活。
    final reloaded = _ctrl(store, FakeAgentRuntime(), prefix: 'r');
    await reloaded.load();
    expect(reloaded.messages.map((m) => m.text).toList(), ['问题一', '新回答一。']);
    controller.dispose();
    reloaded.dispose();
  });

  test('生成出错的消息可重新生成：错误删除并替换为正常回答', () async {
    final store = newStore();
    final runtime = FakeAgentRuntime(
      replies: [
        const FakeReply.failure('网络断开'),
        const FakeReply.text('恢复回答。'),
      ],
    );
    final controller = _ctrl(store, runtime);
    await controller.load();
    await controller.send('问题一');
    expect(controller.messages.last.role, MessageRole.error);
    final error = controller.messages.last;

    final ok = await controller.regenerateFailed(error.id);
    expect(ok, isTrue);
    expect(controller.messages.length, 2);
    expect(controller.messages.last.role, MessageRole.assistant);
    expect(controller.messages.last.text, '恢复回答。');

    final reloaded = _ctrl(store, FakeAgentRuntime(), prefix: 'r');
    await reloaded.load();
    expect(reloaded.messages.map((m) => m.role).toList(), [
      MessageRole.user,
      MessageRole.assistant,
    ]);
    expect(reloaded.messages.last.text, '恢复回答。');
    controller.dispose();
    reloaded.dispose();
  });

  test('编辑提问：改文字、截断后续全部消息并落盘、立即重答；空内容不可提交', () async {
    final store = newStore();
    final runtime = FakeAgentRuntime(
      replies: [
        const FakeReply.text('原回答。'),
        const FakeReply.text('后续回答。'),
        const FakeReply.text('编辑后回答。'),
      ],
    );
    final controller = _ctrl(store, runtime);
    await controller.load();
    await controller.send('原问题');
    await controller.send('后续问题');
    expect(controller.messages.length, 4);
    final question = controller.messages[0];
    expect(controller.messagesAfterCount(question.id), 3);

    // 空内容 / 不存在的提问：拒绝且不改任何数据。
    expect(await controller.editQuestion(question.id, '   '), isFalse);
    expect(await controller.editQuestion('missing', '新问题'), isFalse);
    expect(controller.messages.length, 4);
    expect(runtime.inputs.length, 2);

    final ok = await controller.editQuestion(question.id, '  修改后的问题  ');
    expect(ok, isTrue);
    expect(controller.messages.length, 2);
    expect(controller.messages[0].id, question.id, reason: '原提问消息替换原文');
    expect(controller.messages[0].text, '修改后的问题');
    expect(controller.messages[1].role, MessageRole.assistant);
    expect(controller.messages[1].text, '编辑后回答。');
    expect(runtime.inputs.last, '修改后的问题');
    expect(runtime.sentHistories.last, isEmpty);

    // 落盘截断：重进对话不复活旧回答与后续问答。
    final reloaded = _ctrl(store, FakeAgentRuntime(), prefix: 'r');
    await reloaded.load();
    expect(
      reloaded.messages.map((m) => m.text).toList(),
      ['修改后的问题', '编辑后回答。'],
    );
    controller.dispose();
    reloaded.dispose();
  });

  test('编辑中间一轮提问：重答历史只含该提问之前完成的问答', () async {
    final store = newStore();
    final runtime = FakeAgentRuntime(
      replies: [
        const FakeReply.text('第一轮回答。'),
        const FakeReply.text('第二轮回答。'),
        const FakeReply.text('第二轮重答。'),
      ],
    );
    final controller = _ctrl(store, runtime);
    await controller.load();
    await controller.send('第一问');
    await controller.send('第二问');
    final secondQuestion = controller.messages[2];
    final ok = await controller.editQuestion(secondQuestion.id, '第二问（改）');
    expect(ok, isTrue);
    expect(
      controller.messages.map((m) => m.text).toList(),
      ['第一问', '第一轮回答。', '第二问（改）', '第二轮重答。'],
    );
    expect(runtime.sentHistories.last, const [
      AgentTurn.user('第一问'),
      AgentTurn.assistant('第一轮回答。'),
    ]);
    controller.dispose();
  });

  test('编辑 / 重生成带附件提问：保留原附件上下文（referenceDocumentId 落盘 + 旧数据回退）', () async {
    final store = newStore();
    final runtime = FakeAgentRuntime(
      replies: [
        const FakeReply.text('读文档回答。'),
        const FakeReply.text('编辑后仍带文档。'),
        const FakeReply.text('重生成仍带文档。'),
      ],
    );
    final controller = _ctrl(store, runtime);
    await controller.load();
    final doc = controller.addDocument(
      const ImportedDocument(
        name: 'notes.txt',
        format: 'txt',
        content: '光合作用笔记内容',
        originalLength: 8,
        truncated: false,
      ),
    );
    await controller.send('总结一下');
    final question = controller.messages[1];
    expect(question.role, MessageRole.user);
    expect(question.referenceDocumentId, doc.id);
    expect(runtime.inputs.first, contains('光合作用笔记内容'));
    expect(controller.activeDocument(), isNull, reason: '发送成功后文档不再待发送');

    // 编辑重答：仍按原附件上下文发送，文档卡片保留在对话里。
    expect(await controller.editQuestion(question.id, '再总结一下'), isTrue);
    expect(runtime.inputs.last, contains('光合作用笔记内容'));
    expect(runtime.inputs.last, contains('再总结一下'));
    expect(
      controller.messages.where((m) => m.role == MessageRole.document),
      hasLength(1),
    );
    final answer = controller.messages.last;
    expect(answer.role, MessageRole.assistant);

    // 重新生成：仍带原附件上下文。
    expect(await controller.regenerateAnswer(answer.id), isTrue);
    expect(runtime.inputs.last, contains('光合作用笔记内容'));

    // referenceDocumentId 已落盘：重载后仍能找回附件。
    final reloaded = _ctrl(store, FakeAgentRuntime(), prefix: 'r');
    await reloaded.load();
    final reloadedQuestion = reloaded.messages
        .where((m) => m.role == MessageRole.user)
        .single;
    expect(reloadedQuestion.referenceDocumentId, doc.id);
    controller.dispose();
    reloaded.dispose();
  });

  test('旧数据（无 referenceDocumentId）编辑重答回退到提问前最近的文档消息', () async {
    final store = newStore();
    final repo = ConversationRepository(store);
    await repo.save(
      const ConversationMessage(
        id: 'doc1',
        seq: 1,
        role: MessageRole.document,
        text: '旧版附带的参考资料正文',
        attachmentName: 'old.txt',
        attachmentFormat: 'txt',
        documentActive: false,
      ),
    );
    await repo.save(
      const ConversationMessage(
        id: 'u1',
        seq: 2,
        role: MessageRole.user,
        text: '旧问题',
      ),
    );
    final runtime = FakeAgentRuntime(
      replies: [const FakeReply.text('旧数据编辑后的回答。')],
    );
    final controller = _ctrl(store, runtime);
    await controller.load();
    expect(controller.messages[1].referenceDocumentId, isNull);

    final ok = await controller.editQuestion('u1', '旧问题改');
    expect(ok, isTrue);
    expect(runtime.inputs.last, contains('旧版附带的参考资料正文'));
    expect(runtime.inputs.last, contains('旧问题改'));
    controller.dispose();
  });

  test('没有附件的提问重生成 / 编辑不凭空附带资料', () async {
    final store = newStore();
    final runtime = FakeAgentRuntime(
      replies: [const FakeReply.text('普通回答。'), const FakeReply.text('普通重答。')],
    );
    final controller = _ctrl(store, runtime);
    await controller.load();
    await controller.send('普通问题');
    expect(controller.messages[0].referenceDocumentId, isNull);
    expect(await controller.regenerateAnswer(controller.messages[1].id), isTrue);
    expect(runtime.inputs.last, '普通问题');
    controller.dispose();
  });

  test('截断带标注的回答：标注保留文字快照并持久化，可单独删除，重进不消失', () async {
    final store = newStore();
    final repo = ConversationRepository(store);
    const answerText = '光合作用是植物利用光能合成有机物的过程。';
    final document = AnswerDocument.parse(answerText, messageId: 'a1');
    final annQ = Annotation.create(
      id: 'ann-q',
      messageId: 'a1',
      documentText: document.plainText,
      start: 0,
      end: 4,
      question: '什么是光合作用？',
    ).withAnswer('ans-1');
    final lightIndex = document.plainText.indexOf('光能');
    final annH = Annotation.create(
      id: 'ann-h',
      messageId: 'a1',
      documentText: document.plainText,
      start: lightIndex,
      end: lightIndex + 2,
    );
    final now = DateTime(2027, 1, 2, 10);
    await repo.save(
      ConversationMessage(
        id: 'u1',
        seq: 1,
        role: MessageRole.user,
        text: '光合作用是什么？',
        createdAt: now,
      ),
    );
    await repo.save(
      ConversationMessage(
        id: 'a1',
        seq: 2,
        role: MessageRole.assistant,
        text: answerText,
        document: document,
        annotations: [annQ, annH],
        answers: const [AnnotationAnswer(id: 'ans-1', text: '叶绿体把光能转成化学能。')],
        createdAt: now,
      ),
    );
    await repo.save(
      ConversationMessage(
        id: 'u2',
        seq: 3,
        role: MessageRole.user,
        text: '追问',
        createdAt: now,
      ),
    );
    final controller = _ctrl(
      store,
      FakeAgentRuntime(replies: [const FakeReply.text('新回答。')]),
    );
    await controller.load();
    expect(controller.detachedAnnotations, isEmpty);

    expect(await controller.editQuestion('u1', '光合作用是什么（改）'), isTrue);
    expect(controller.detachedAnnotations, hasLength(2));
    final q = controller.detachedAnnotations.firstWhere(
      (d) => d.annotation.id == 'ann-q',
    );
    expect(q.messageId, 'a1');
    expect(q.annotation.quote, '光合作用');
    expect(q.annotation.question, '什么是光合作用？');
    expect(q.answerText, '叶绿体把光能转成化学能。');
    expect(q.topic, '光合作用是什么？');
    expect(q.createdAt, now);
    final h = controller.detachedAnnotations.firstWhere(
      (d) => d.annotation.id == 'ann-h',
    );
    expect(h.annotation.quote, '光能');
    expect(h.hasQuestion, isFalse);
    expect(h.answerText, isNull);
    // 标注快照计入标注提问计数与「有标注」判断。
    expect(controller.hasAnyAnnotation, isTrue);
    expect(controller.annotationQuestionCounts, (pending: 0, answered: 1));
    // 原消息实体已删，快照独立落盘。
    final saved = await repo.loadAll();
    expect(saved.map((m) => m.id), isNot(contains('a1')));

    // 重进对话：快照仍在。
    final reloaded = _ctrl(store, FakeAgentRuntime(), prefix: 'r');
    await reloaded.load();
    expect(reloaded.detachedAnnotations, hasLength(2));
    final reloadedQ = reloaded.detachedAnnotations.firstWhere(
      (d) => d.annotation.id == 'ann-q',
    );
    expect(reloadedQ.annotation.quote, '光合作用');
    expect(reloadedQ.answerText, '叶绿体把光能转成化学能。');

    // 删除一条快照并落盘。
    expect(await reloaded.removeDetachedAnnotation(q.key), isTrue);
    expect(reloaded.detachedAnnotations, hasLength(1));
    final again = _ctrl(store, FakeAgentRuntime(), prefix: 'x');
    await again.load();
    expect(again.detachedAnnotations.map((d) => d.annotation.id), ['ann-h']);
    controller.dispose();
    reloaded.dispose();
    again.dispose();
  });

  test('重新生成带标注的最后一条回答：旧标注转快照，新回答无旧标注', () async {
    final store = newStore();
    final repo = ConversationRepository(store);
    const answerText = '光反应发生在类囊体薄膜上。';
    final document = AnswerDocument.parse(answerText, messageId: 'a1');
    final ann = Annotation.create(
      id: 'a1-ann',
      messageId: 'a1',
      documentText: document.plainText,
      start: 0,
      end: 3,
      question: '发生在哪里？',
    );
    await repo.save(
      const ConversationMessage(
        id: 'u1',
        seq: 1,
        role: MessageRole.user,
        text: '光反应在哪里？',
      ),
    );
    await repo.save(
      ConversationMessage(
        id: 'a1',
        seq: 2,
        role: MessageRole.assistant,
        text: answerText,
        document: document,
        annotations: [ann],
      ),
    );
    final controller = _ctrl(
      store,
      FakeAgentRuntime(replies: [const FakeReply.text('新回答。')]),
    );
    await controller.load();
    expect(await controller.regenerateAnswer('a1'), isTrue);
    expect(controller.messages.map((m) => m.text).toList(), ['光反应在哪里？', '新回答。']);
    expect(controller.messages.last.annotations, isEmpty);
    expect(controller.detachedAnnotations, hasLength(1));
    expect(controller.detachedAnnotations.single.annotation.quote, '光反应');
    expect(controller.detachedAnnotations.single.topic, '光反应在哪里？');
    controller.dispose();
  });

  test('删除对话连带删除其标注快照；编辑首个提问同步更新默认题目', () async {
    final store = newStore();
    final repo = ConversationRepository(store);
    const answerText = '回答正文。';
    final document = AnswerDocument.parse(answerText, messageId: 'a1');
    final ann = Annotation.create(
      id: 'a1-ann',
      messageId: 'a1',
      documentText: document.plainText,
      start: 0,
      end: 2,
    );
    await repo.save(
      const ConversationMessage(
        id: 'u1',
        seq: 1,
        role: MessageRole.user,
        text: '很长很长的第一个提问内容会变成题目',
      ),
    );
    await repo.save(
      ConversationMessage(
        id: 'a1',
        seq: 2,
        role: MessageRole.assistant,
        text: answerText,
        document: document,
        annotations: [ann],
      ),
    );
    final controller = _ctrl(
      store,
      FakeAgentRuntime(replies: [const FakeReply.text('新回答。')]),
    );
    await controller.load();
    expect(controller.currentConversationTitle, '很长很长的第一个提问内容会变成题目');
    expect(await controller.editQuestion('u1', '改后的首问标题'), isTrue);
    expect(controller.detachedAnnotations, hasLength(1));

    final deleted = await controller.deleteConversation(
      controller.currentConversationId,
    );
    expect(deleted, isTrue);
    expect(controller.detachedAnnotations, isEmpty);
    expect(await repo.loadDetached(), isEmpty);
    controller.dispose();
  });
}
