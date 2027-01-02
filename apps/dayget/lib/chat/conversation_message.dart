import 'annotation.dart';
import 'answer_document.dart';

/// 对话里一条消息的角色。
enum MessageRole { user, assistant, system, error, document }

/// 外部文档消息（播客文稿等）的会话 id 前缀：复用同一套消息/标注/批问模型与
/// 仓库落盘，但不进对话列表 / 侧栏 / 标注清单，也不参与对话多轮上下文。
const String kExternalConversationPrefix = 'ext:';

/// DayGet 对话的一条消息（应用层展示/持久化模型）。
///
/// 为什么落盘不直接用 `kit_agent.ChatLog` 的消息：落盘需要稳定的 `messageId`
/// （标注要挂在消息上），而且 AI 回复完成后要结构化成连续文本文档
/// （整段 `plainText` + 排版区间），标注范围直接落在这套字符偏移上。
class ConversationMessage {
  const ConversationMessage({
    required this.id,
    required this.seq,
    required this.role,
    required this.text,
    this.complete = true,
    this.document = AnswerDocument.empty,
    this.annotations = const <Annotation>[],
    this.answers = const <AnnotationAnswer>[],
    this.attachmentName,
    this.attachmentFormat,
    this.attachmentNote,
    this.documentActive = false,
    this.createdAt,
    this.readAnnotationIds = const <String>{},
    this.conversationId = legacyConversationId,
    this.referenceDocumentId,
  });

  /// 旧单对话数据的默认归属 id（迁移口径：无字段的旧消息全部归入它）。
  static const String legacyConversationId = 'legacy';

  /// 稳定消息 id（标注 `messageId` 指向它）。
  final String id;

  /// 单调递增序号，用于恢复后的排序。
  final int seq;

  final MessageRole role;

  /// 消息正文（助手消息是完整/流式累计文本）。
  final String text;

  /// 助手消息是否已完成流式输出；未完成的消息不落盘、不可标注。
  final bool complete;

  /// 助手回答完成后的连续文本文档（流式阶段为空）。
  final AnswerDocument document;

  /// 挂在这条消息上的标注（含 orphan）；随消息一起落盘。
  final List<Annotation> annotations;

  /// 批问回填的答案记录（`Annotation.answerId` 指向这里）。
  final List<AnnotationAnswer> answers;

  /// 导入文档消息（`role == document`）的文件名。
  final String? attachmentName;

  /// 导入文档的格式（`txt` / `md`）；旧数据缺失时由仓库从旧版
  /// `attachmentNote`（`txt · N 字`）里拆出。
  final String? attachmentFormat;

  /// 导入文档的截断提示；未截断为 null。
  /// 字数不在落盘字段里缓存 —— 展示时统一按正文用
  /// `DocumentImporter.charCount` 重算，保证同一文件任何位置数字相同。
  final String? attachmentNote;

  /// 导入文档是否为当前参考资料（会随提问一起发送）。
  /// 用户移除后置 false 并落盘，重启后不再附带；旧数据无此字段时
  /// 由仓库解码按「最新一份文档为当前参考资料」兼容。
  final bool documentActive;

  /// 消息创建时间（标注清单按日/来源分组用）；旧数据可能缺失。
  final DateTime? createdAt;

  /// 已读过的标注 id（标注清单里「未读」小圆点用）；随消息一起落盘。
  final Set<String> readAnnotationIds;

  /// 所属对话 id；旧数据无此字段时为 [legacyConversationId]。
  final String conversationId;

  /// 用户提问发送时附带的参考资料（文档消息）id。
  ///
  /// 重新生成 / 编辑提问重答时据此找回同一份附件上下文（文档消息此时
  /// `documentActive` 已为 false）；旧数据没有该字段，回退到提问前最近的
  /// 文档消息，避免静默丢附件。
  final String? referenceDocumentId;

  bool get isAssistant => role == MessageRole.assistant;

  /// 只有已完成且正文非空的助手消息可以标注。
  bool get annotatable =>
      role == MessageRole.assistant && complete && !document.isEmpty;

  /// 查某条标注的答案记录；没有回填返回 null。
  AnnotationAnswer? answerFor(Annotation annotation) {
    final id = annotation.answerId;
    if (id == null) return null;
    return answers.where((a) => a.id == id).firstOrNull;
  }

  ConversationMessage copyWith({
    String? text,
    bool? complete,
    AnswerDocument? document,
    List<Annotation>? annotations,
    List<AnnotationAnswer>? answers,
    String? attachmentName,
    String? attachmentFormat,
    String? attachmentNote,
    bool? documentActive,
    DateTime? createdAt,
    Set<String>? readAnnotationIds,
    String? conversationId,
    String? referenceDocumentId,
  }) {
    return ConversationMessage(
      id: id,
      seq: seq,
      role: role,
      text: text ?? this.text,
      complete: complete ?? this.complete,
      document: document ?? this.document,
      annotations: annotations ?? this.annotations,
      answers: answers ?? this.answers,
      attachmentName: attachmentName ?? this.attachmentName,
      attachmentFormat: attachmentFormat ?? this.attachmentFormat,
      attachmentNote: attachmentNote ?? this.attachmentNote,
      documentActive: documentActive ?? this.documentActive,
      createdAt: createdAt ?? this.createdAt,
      readAnnotationIds: readAnnotationIds ?? this.readAnnotationIds,
      conversationId: conversationId ?? this.conversationId,
      referenceDocumentId: referenceDocumentId ?? this.referenceDocumentId,
    );
  }
}
