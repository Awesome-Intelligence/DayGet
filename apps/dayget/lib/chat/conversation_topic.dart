import 'conversation_message.dart';

/// 标注清单分组用的「对话主题」：取该助手回答之前最近一条用户消息作为标题
/// （真实数据，不编造）；没有可用主题返回 null，由展示层回退到「对话 #seq」。
///
/// - 多行/多余空白压成单个空格，超长按字符数截断并加省略号（不拆代理对）；
/// - 助手回答前若遇到上一条助手消息（结构异常）或没有用户消息 → null。
String? conversationTopicFor(
  List<ConversationMessage> messages,
  ConversationMessage target, {
  int maxLength = 18,
}) {
  final index = messages.indexWhere((m) => m.id == target.id);
  if (index < 0) return null;
  for (var i = index - 1; i >= 0; i--) {
    final message = messages[i];
    if (message.role == MessageRole.assistant) return null;
    if (message.role != MessageRole.user) continue;
    final normalized = message.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (normalized.isEmpty) continue;
    final runes = normalized.runes.toList(growable: false);
    if (runes.length <= maxLength) return normalized;
    return '${String.fromCharCodes(runes.take(maxLength))}…';
  }
  return null;
}
