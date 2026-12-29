import 'package:dayget/chat/conversation_controller.dart';
import 'package:dayget/chat/dayget_skill.dart';
import 'package:dayget/chat/dayget_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart' show JsonCodec, MemoryEntityStore, MemoryStorageBackend;
import 'package:kit_agent/kit_agent.dart';

DayGetStorage _storage() => DayGetStorage(
  chatMessages: MemoryEntityStore(const JsonCodec()),
  aiConsent: MemoryStorageBackend(),
);

void main() {
  test('rebind：换运行时后下一轮走新运行时，保留旧消息', () async {
    final first = FakeAgentRuntime(
      replies: [const FakeReply.text('来自旧运行时')],
    );
    final controller = ConversationController(
      runtime: first,
      store: _storage().chatMessages,
    );
    addTearDown(controller.dispose);

    await controller.send('第一问');
    expect(controller.messages.last.text, '来自旧运行时');
    expect(first.inputs, ['第一问']);

    final second = FakeAgentRuntime(
      replies: [const FakeReply.text('来自新运行时')],
    );
    controller.rebind(
      runtime: second,
      skill: dayGetChatSkillWithModel('claude-sonnet-5-5'),
    );
    await controller.send('第二问');

    expect(second.inputs, ['第二问']);
    expect(first.inputs, ['第一问']);
    expect(controller.messages.any((m) => m.text == '来自旧运行时'), isTrue);
    expect(controller.messages.last.text, '来自新运行时');
  });

  test('dayGetChatSkillWithModel：保留契约并写入所选模型，空模型回退 null', () {
    final withModel = dayGetChatSkillWithModel('claude-haiku-5-5');
    expect(withModel.id, dayGetChatSkill.id);
    expect(withModel.systemPrompt, dayGetChatSkill.systemPrompt);
    expect(withModel.model, 'claude-haiku-5-5');
    expect(dayGetChatSkillWithModel('  ').model, isNull);
    expect(dayGetChatSkillWithModel(null).model, isNull);
  });
}
