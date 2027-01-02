import 'package:dayget/chat/annotation.dart';
import 'package:dayget/chat/answer_document.dart';
import 'package:dayget/chat/conversation_controller.dart';
import 'package:dayget/chat/conversation_message.dart';
import 'package:dayget/chat/conversation_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart' show MemoryStorageBackend;
import 'package:kit_agent/kit_agent.dart';

import 'conversation_test_support.dart';

ConversationController _controller(
  EntityStorePowered store,
  MemoryStorageBackend conversations,
  AgentRuntime runtime,
) {
  var counter = 0;
  return ConversationController(
    runtime: runtime,
    store: store.store,
    conversationsStore: conversations,
    idGenerator: () => 'id-${counter++}',
  );
}

void main() {
  test('真实历史：空占位不计、按更新时间排序；发送后标题/更新时间真实更新并落盘', () async {
    final store = newStore();
    final meta = MemoryStorageBackend();
    final runtime = FakeAgentRuntime(
      replies: [const FakeReply.text('回答。')],
    );
    final controller = _controller(EntityStorePowered(store), meta, runtime);
    await controller.load();
    // 初始只有一个空占位「新对话」，不算真实对话历史。
    expect(controller.historyConversations, isEmpty);

    await controller.send('第一个问题：光合作用是什么？');
    expect(controller.historyConversations.length, 1);
    final first = controller.historyConversations.single;
    expect(first.title, '第一个问题：光合作用是什么？');
    expect(first.updatedAt.millisecondsSinceEpoch, greaterThan(0));
    expect(first.pinned, isFalse);

    // 新建对话（空占位）仍未进历史；发消息后成为最新一条。
    final firstId = first.id;
    controller.newConversation();
    expect(controller.historyConversations.length, 1);
    await controller.send('第二个问题');
    final history = controller.historyConversations;
    expect(history.length, 2);
    expect(history.first.title, '第二个问题');
    expect(history.last.id, firstId);

    // 重启（新控制器读同一份存储）：标题、顺序、置顶状态都恢复。
    final restarted = _controller(
      EntityStorePowered(store),
      meta,
      FakeAgentRuntime(),
    );
    await restarted.load();
    expect(restarted.historyConversations.map((c) => c.title), [
      '第二个问题',
      '第一个问题：光合作用是什么？',
    ]);
    controller.dispose();
    restarted.dispose();
  });

  test('置顶 / 取消置顶：置顶优先排序并落盘', () async {
    final store = newStore();
    final meta = MemoryStorageBackend();
    final runtime = FakeAgentRuntime(
      replies: [
        const FakeReply.text('答复一'),
        const FakeReply.text('答复二'),
      ],
    );
    final controller = _controller(EntityStorePowered(store), meta, runtime);
    await controller.load();
    await controller.send('旧对话');
    final oldId = controller.currentConversationId;
    controller.newConversation();
    await controller.send('新对话');
    expect(controller.historyConversations.first.title, '新对话');

    controller.setPinned(oldId, true);
    expect(controller.historyConversations.first.id, oldId);
    expect(controller.historyConversations.first.pinned, isTrue);

    // 落盘：新控制器恢复置顶。
    final restarted = _controller(
      EntityStorePowered(store),
      meta,
      FakeAgentRuntime(),
    );
    await restarted.load();
    expect(restarted.historyConversations.first.id, oldId);
    expect(restarted.historyConversations.first.pinned, isTrue);

    restarted.setPinned(oldId, false);
    expect(
      restarted.historyConversations.first.id,
      isNot(oldId),
      reason: '取消置顶后按更新时间新 → 旧排，不再排最前',
    );
    controller.dispose();
    restarted.dispose();
  });

  test('重命名：空名忽略、有变更落盘；搜索匹配标题或消息正文', () async {
    final store = newStore();
    final meta = MemoryStorageBackend();
    final runtime = FakeAgentRuntime(
      replies: [
        const FakeReply.text('叶绿体是光合作用的场所。'),
        const FakeReply.text('好的。'),
      ],
    );
    final controller = _controller(EntityStorePowered(store), meta, runtime);
    await controller.load();
    await controller.send('光合作用发生在哪里？');
    final bioId = controller.currentConversationId;
    await controller.send('嗯');
    controller.newConversation();
    await controller.send('劳动合同试用期多久？');
    final laborId = controller.currentConversationId;

    controller.renameConversation(bioId, '   ');
    expect(
      controller.historyConversations.firstWhere((c) => c.id == bioId).title,
      '光合作用发生在哪里？',
      reason: '空标题忽略',
    );
    controller.renameConversation(bioId, '生物复习');
    expect(
      controller.historyConversations.firstWhere((c) => c.id == bioId).title,
      '生物复习',
    );

    // 标题搜索。
    expect(
      controller.searchConversations('生物').map((c) => c.id).toList(),
      [bioId],
    );
    // 正文搜索（标题里没有「叶绿体」，正文里有）。
    expect(
      controller.searchConversations('叶绿体').map((c) => c.id).toList(),
      [bioId],
    );
    expect(
      controller.searchConversations('试用期').map((c) => c.id).toList(),
      [laborId],
    );
    expect(controller.searchConversations('不存在的词'), isEmpty);
    expect(controller.searchConversations('  ').length, 2);

    // 落盘恢复新标题。
    final restarted = _controller(
      EntityStorePowered(store),
      meta,
      FakeAgentRuntime(),
    );
    await restarted.load();
    expect(
      restarted.historyConversations.firstWhere((c) => c.id == bioId).title,
      '生物复习',
    );
    controller.dispose();
    restarted.dispose();
  });

  test('删除：移除该对话消息与列表项；删除当前对话切到剩余，删光新建空对话', () async {
    final store = newStore();
    final meta = MemoryStorageBackend();
    final runtime = FakeAgentRuntime(
      replies: [
        const FakeReply.text('答复一'),
        const FakeReply.text('答复二'),
      ],
    );
    final controller = _controller(EntityStorePowered(store), meta, runtime);
    await controller.load();
    await controller.send('第一条对话');
    final firstId = controller.currentConversationId;
    controller.newConversation();
    await controller.send('第二条对话');
    final secondId = controller.currentConversationId;

    // 删除非当前对话：消息从存储移除，历史只剩当前。
    expect(await controller.deleteConversation(firstId), isTrue);
    expect(controller.historyConversations.map((c) => c.id), [secondId]);
    final saved = await ConversationRepository(store).loadAll();
    expect(saved.every((m) => m.conversationId != firstId), isTrue);

    // 删除当前对话（最后一条）：没有剩余则新建空对话（空占位不算历史）。
    expect(await controller.deleteConversation(secondId), isTrue);
    expect(controller.historyConversations, isEmpty);
    expect(controller.messages, isEmpty);
    expect(controller.currentConversationId, isNot(secondId));
    expect(await ConversationRepository(store).loadAll(), isEmpty);

    // 不存在的 id：返回 false 不崩。
    expect(await controller.deleteConversation('nope'), isFalse);
    controller.dispose();
  });

  test('删除当前对话：有剩余时切到剩余最近一条', () async {
    final store = newStore();
    final meta = MemoryStorageBackend();
    final runtime = FakeAgentRuntime(
      replies: [
        const FakeReply.text('答复一'),
        const FakeReply.text('答复二'),
      ],
    );
    final controller = _controller(EntityStorePowered(store), meta, runtime);
    await controller.load();
    await controller.send('较早的对话');
    final olderId = controller.currentConversationId;
    controller.newConversation();
    await controller.send('较新的对话');
    final newerId = controller.currentConversationId;

    expect(await controller.deleteConversation(newerId), isTrue);
    expect(controller.currentConversationId, olderId);
    expect(controller.messages.map((m) => m.text), contains('较早的对话'));
    controller.dispose();
  });

  test('标注提问计数：只数有提问的标注（还没答 / 已回答），纯高亮不计', () async {
    final store = newStore();
    final document = AnswerDocument.parse(
      '光合作用是植物利用光能合成有机物的过程。呼吸作用释放能量。',
      messageId: 'm1',
    );
    final text = document.plainText;
    final answered = Annotation.create(
      id: 'a1',
      messageId: 'm1',
      documentText: text,
      start: 0,
      end: 4,
      question: '什么是光合作用？',
    ).withAnswer('ans1');
    final start = text.indexOf('呼吸作用');
    final pending = Annotation.create(
      id: 'a2',
      messageId: 'm1',
      documentText: text,
      start: start,
      end: start + 4,
      question: '呼吸作用是什么？',
    );
    final highlight = Annotation.create(
      id: 'a3',
      messageId: 'm1',
      documentText: text,
      start: 0,
      end: 2,
    );
    await ConversationRepository(store).save(
      ConversationMessage(
        id: 'm1',
        seq: 1,
        role: MessageRole.assistant,
        text: text,
        document: document,
        annotations: [answered, pending, highlight],
        answers: const [AnnotationAnswer(id: 'ans1', text: '光合作用是…')],
        createdAt: DateTime(2027, 1, 1, 9),
      ),
    );
    final controller = _controller(
      EntityStorePowered(store),
      MemoryStorageBackend(),
      FakeAgentRuntime(),
    );
    await controller.load();
    final counts = controller.annotationQuestionCounts;
    expect(counts.answered, 1);
    expect(counts.pending, 1);

    // 没有标注的新控制器：两个计数都为 0。
    final empty = _controller(
      EntityStorePowered(newStore()),
      MemoryStorageBackend(),
      FakeAgentRuntime(),
    );
    await empty.load();
    expect(empty.annotationQuestionCounts, (pending: 0, answered: 0));
    controller.dispose();
    empty.dispose();
  });

  test('顶栏标题：空对话占位「新对话」→ 首问题目 → 重命名跟随；切换对话跟着换', () async {
    final store = newStore();
    final runtime = FakeAgentRuntime(
      replies: [
        const FakeReply.text('回答一'),
        const FakeReply.text('回答二'),
      ],
    );
    final controller = _controller(
      EntityStorePowered(store),
      MemoryStorageBackend(),
      runtime,
    );
    await controller.load();
    // 空对话：显示「新对话」占位。
    expect(controller.currentConversationTitle, '新对话');

    // 首问后：题目取首问（≤100 grapheme 原样）。
    await controller.send('光合作用是什么？');
    expect(controller.currentConversationTitle, '光合作用是什么？');
    final firstId = controller.currentConversationId;

    // 重命名后：显示新题目。
    controller.renameConversation(firstId, '生物复习：光合作用');
    expect(controller.currentConversationTitle, '生物复习：光合作用');

    // 新建对话：回到「新对话」占位；首问保留完整标题，不再按 20 字定长砍死
    // （展示层按实际宽度单行省略，见 title_width_test）。
    controller.newConversation();
    expect(controller.currentConversationTitle, '新对话');
    await controller.send('光合作用发生在叶绿体的哪个部位以及需要哪些条件才能进行？');
    expect(
      controller.currentConversationTitle,
      '光合作用发生在叶绿体的哪个部位以及需要哪些条件才能进行？',
    );

    // 切回旧对话：标题跟着换回重命名后的题目。
    controller.switchConversation(firstId);
    expect(controller.currentConversationTitle, '生物复习：光合作用');
    controller.dispose();
  });

  test('顶栏标题：存盘题目只有占位名（老对话）时取首条用户提问', () async {
    final store = newStore();
    final repo = ConversationRepository(store);
    await repo.save(
      ConversationMessage(
        id: 'u1',
        seq: 1,
        role: MessageRole.user,
        text: '  这是老对话的第一条提问\n带换行  ',
        createdAt: DateTime(2026, 12, 30),
      ),
    );
    final meta = MemoryStorageBackend();
    await meta.write(
      '[{"id":"legacy","title":"历史对话","updatedAt":"","pinned":false}]',
    );
    final controller = _controller(
      EntityStorePowered(store),
      meta,
      FakeAgentRuntime(),
    );
    await controller.load();
    expect(controller.currentConversationTitle, '这是老对话的第一条提问 带换行');
    controller.dispose();
  });
}
