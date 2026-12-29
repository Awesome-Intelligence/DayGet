import 'package:dayget/chat/conversation_controller.dart';
import 'package:dayget/chat/conversation_message.dart';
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
    expect(controller.messages[1].text, '网络断开，请稍后重试');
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
