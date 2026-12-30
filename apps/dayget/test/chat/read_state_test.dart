import 'package:dayget/chat/annotation.dart';
import 'package:dayget/chat/answer_document.dart';
import 'package:dayget/chat/conversation_controller.dart';
import 'package:dayget/chat/conversation_message.dart';
import 'package:dayget/chat/conversation_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart' show JsonCodec, MemoryEntityStore;
import 'package:kit_agent/kit_agent.dart';

void main() {
  MemoryEntityStore newStore() => MemoryEntityStore(const JsonCodec());

  ConversationController controllerOn(
    MemoryEntityStore store, {
    required AgentRuntime runtime,
  }) {
    var counter = 0;
    return ConversationController(
      runtime: runtime,
      store: store,
      idGenerator: () => 'id-${counter++}',
    );
  }

  test('已读状态：只对有答案的标注生效，并随消息落盘恢复', () async {
    final store = newStore();
    const text = '光合作用释放氧气。';
    final doc = AnswerDocument.parse(text, messageId: 'm1');
    final a1 = Annotation.create(
      id: 'a1',
      messageId: 'm1',
      documentText: doc.plainText,
      start: 0,
      end: 4,
      question: '是什么？',
    ).withAnswer('ans1');
    final a2 = Annotation.create(
      id: 'a2',
      messageId: 'm1',
      documentText: doc.plainText,
      start: 5,
      end: 8,
      question: '第二？',
    );
    await ConversationRepository(store).save(
      ConversationMessage(
        id: 'm1',
        seq: 1,
        role: MessageRole.assistant,
        text: text,
        document: doc,
        annotations: [a1, a2],
        answers: const [AnnotationAnswer(id: 'ans1', text: '答案')],
      ),
    );
    final controller = controllerOn(store, runtime: FakeAgentRuntime());
    await controller.load();
    expect(controller.isAnswerRead('m1', 'a1'), isFalse);

    // 没有答案的标注标已读无效。
    controller.markAnswerRead(messageId: 'm1', annotationId: 'a2');
    expect(controller.isAnswerRead('m1', 'a2'), isFalse);

    controller.markAnswerRead(messageId: 'm1', annotationId: 'a1');
    expect(controller.isAnswerRead('m1', 'a1'), isTrue);
    await Future<void>.delayed(Duration.zero);

    // 重新加载（模拟重启）已读状态仍在。
    final reloaded = controllerOn(store, runtime: FakeAgentRuntime());
    await reloaded.load();
    expect(reloaded.isAnswerRead('m1', 'a1'), isTrue);
    expect(reloaded.isAnswerRead('m1', 'a2'), isFalse);
    controller.dispose();
    reloaded.dispose();
  });
}
