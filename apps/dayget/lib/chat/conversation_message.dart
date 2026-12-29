import 'annotation.dart';
import 'content_block.dart';

/// 对话里一条消息的角色。
enum MessageRole { user, assistant, system, error, document }

/// DayGet 对话的一条消息（应用层展示/持久化模型）。
///
/// 为什么不直接用 `kit_agent.ChatLog` 的消息：落盘需要稳定的 `messageId`
/// （标注要挂在消息上），而且 AI 回复完成后要结构化成块（blockId +
/// plainText 坐标系）。运行时仍复用 kit-agent 的 `AgentEvent` 流与
/// `AIOutputCleaner`。
class ConversationMessage {
  const ConversationMessage({
    required this.id,
    required this.seq,
    required this.role,
    required this.text,
    this.complete = true,
    this.blocks = const <ContentBlock>[],
    this.annotations = const <Annotation>[],
    this.answers = const <AnnotationAnswer>[],
    this.attachmentName,
    this.attachmentNote,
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

  /// 助手回答完成后的结构化块（流式阶段为空）。
  final List<ContentBlock> blocks;

  /// 挂在这条消息上的标注（含 orphan）；随消息一起落盘。
  final List<Annotation> annotations;

  /// 批问回填的答案记录（`Annotation.answerId` 指向这里）。
  final List<AnnotationAnswer> answers;

  /// 导入文档消息（`role == document`）的文件名。
  final String? attachmentName;

  /// 导入文档的截断/字数提示。
  final String? attachmentNote;

  bool get isAssistant => role == MessageRole.assistant;

  /// 只有已完成且正文非空的助手消息可以标注。
  bool get annotatable =>
      role == MessageRole.assistant && complete && blocks.isNotEmpty;

  /// 查某条标注的答案记录；没有回填返回 null。
  AnnotationAnswer? answerFor(Annotation annotation) {
    final id = annotation.answerId;
    if (id == null) return null;
    return answers.where((a) => a.id == id).firstOrNull;
  }

  ConversationMessage copyWith({
    String? text,
    bool? complete,
    List<ContentBlock>? blocks,
    List<Annotation>? annotations,
    List<AnnotationAnswer>? answers,
    String? attachmentName,
    String? attachmentNote,
  }) {
    return ConversationMessage(
      id: id,
      seq: seq,
      role: role,
      text: text ?? this.text,
      complete: complete ?? this.complete,
      blocks: blocks ?? this.blocks,
      annotations: annotations ?? this.annotations,
      answers: answers ?? this.answers,
      attachmentName: attachmentName ?? this.attachmentName,
      attachmentNote: attachmentNote ?? this.attachmentNote,
    );
  }
}
