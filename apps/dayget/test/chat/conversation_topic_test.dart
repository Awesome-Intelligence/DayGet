import 'package:dayget/chat/conversation_message.dart';
import 'package:dayget/chat/conversation_topic.dart';
import 'package:flutter_test/flutter_test.dart';

ConversationMessage msg(String id, int seq, MessageRole role, String text) =>
    ConversationMessage(id: id, seq: seq, role: role, text: text);

void main() {
  test('取回答之前最近一条用户消息作为主题（跳过系统/文档消息）', () {
    final messages = [
      msg('u1', 1, MessageRole.user, '光合作用是怎么回事？'),
      msg('d1', 2, MessageRole.document, '导入文档'),
      msg('m1', 3, MessageRole.assistant, '光合作用回答'),
    ];
    expect(conversationTopicFor(messages, messages[2]), '光合作用是怎么回事？');
  });

  test('空白压缩 + 超长按字符截断加省略号', () {
    final long = '这是  一个\n很长的问题${'啊' * 30}';
    final messages = [
      msg('u1', 1, MessageRole.user, long),
      msg('m1', 2, MessageRole.assistant, '回答'),
    ];
    final topic = conversationTopicFor(messages, messages[1], maxLength: 10);
    expect(topic, '这是 一个 很长的问…');
  });

  test('没有用户消息 / 上一条是助手 → null（展示层兜底对话 #seq）', () {
    final onlyAssistant = [msg('m1', 1, MessageRole.assistant, '回答')];
    expect(conversationTopicFor(onlyAssistant, onlyAssistant[0]), isNull);

    final twoAssistants = [
      msg('m1', 1, MessageRole.assistant, '回答一'),
      msg('m2', 2, MessageRole.assistant, '回答二'),
    ];
    expect(conversationTopicFor(twoAssistants, twoAssistants[1]), isNull);
  });
}
