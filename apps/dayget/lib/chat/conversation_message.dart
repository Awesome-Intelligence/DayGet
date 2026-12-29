/// 对话里一条消息的角色。
enum MessageRole { user, assistant, system, error }

/// DayGet 对话的一条消息（应用层展示/持久化模型）。
///
/// 为什么不直接用 `kit_agent.ChatLog` 的消息：落盘需要稳定的 `messageId`
/// （标注要挂在消息上），而且 AI 回复完成后要结构化成块（checkpoint 2）。
/// 运行时仍复用 kit-agent 的 `AgentEvent` 流与 `AIOutputCleaner`。
class ConversationMessage {
  const ConversationMessage({
    required this.id,
    required this.seq,
    required this.role,
    required this.text,
    this.complete = true,
  });

  /// 稳定消息 id（标注 `messageId` 指向它）。
  final String id;

  /// 单调递增序号，用于恢复后的排序。
  final int seq;

  final MessageRole role;

  /// 消息正文（助手消息是完整/流式累计文本）。
  final String text;

  /// 助手消息是否已完成流式输出；未完成的消息不落盘、不可标注。
  final bool complete;

  bool get isAssistant => role == MessageRole.assistant;

  ConversationMessage copyWith({
    String? text,
    bool? complete,
  }) {
    return ConversationMessage(
      id: id,
      seq: seq,
      role: role,
      text: text ?? this.text,
      complete: complete ?? this.complete,
    );
  }
}
