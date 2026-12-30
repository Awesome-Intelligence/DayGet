import 'package:dayget/chat/conversation_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit_agent/kit_agent.dart';

import 'conversation_test_support.dart';

void main() {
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
