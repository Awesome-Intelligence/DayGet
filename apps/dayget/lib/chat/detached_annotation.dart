import 'annotation.dart';

/// 被截断删除的回答上挂过的标注快照。
///
/// 标注原本内嵌在消息实体里随消息落盘；回答被截断删除后不能顺手把用户的
/// 标注记录也无声删掉，也不能留一个指向已删消息的死链。这里保留标注的文字
/// 快照（引用句 / 提问 / 批问答案 / 主题），标注清单据此优雅呈现
/// 「来源回答已删除」，可展开阅读与删除，不再提供「定位原文」。
class DetachedAnnotation {
  const DetachedAnnotation({
    required this.key,
    required this.messageId,
    required this.conversationId,
    required this.messageSeq,
    required this.annotation,
    this.answerText,
    this.topic,
    this.createdAt,
  });

  /// 持久化实体 id（`{messageId}_{annotationId}`），同一消息同一标注唯一。
  final String key;

  /// 原回答消息 id（该消息已被删除，不再存在于消息仓库）。
  final String messageId;

  final String conversationId;

  /// 原回答的序号（无对话主题时回退「对话 #seq」分组名）。
  final int messageSeq;

  /// 标注本身（quote / question / 偏移等快照）。
  final Annotation annotation;

  /// 批问回填答案的文字快照；没答过为 null。
  final String? answerText;

  /// 截断删除时该回答的对话主题（原回答前最近一条用户提问），可空。
  final String? topic;

  final DateTime? createdAt;

  bool get hasQuestion => annotation.hasQuestion;

  static String keyFor(String messageId, String annotationId) =>
      '${messageId}_$annotationId';

  Map<String, Object?> toJson() => {
    'key': key,
    'messageId': messageId,
    'conversationId': conversationId,
    'messageSeq': messageSeq,
    'annotation': annotation.toJson(),
    'answerText': answerText,
    'topic': topic,
    'createdAt': createdAt?.toIso8601String(),
  };

  static DetachedAnnotation? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final key = raw['key'];
    final messageId = raw['messageId'];
    final conversationId = raw['conversationId'];
    final messageSeq = raw['messageSeq'];
    final annotation = Annotation.fromJson(raw['annotation']);
    if (key is! String ||
        messageId is! String ||
        conversationId is! String ||
        annotation == null) {
      return null;
    }
    final answerText = raw['answerText'];
    final topic = raw['topic'];
    final createdAtRaw = raw['createdAt'];
    return DetachedAnnotation(
      key: key,
      messageId: messageId,
      conversationId: conversationId,
      messageSeq: messageSeq is int ? messageSeq : 0,
      annotation: annotation,
      answerText: answerText is String ? answerText : null,
      topic: topic is String ? topic : null,
      createdAt: createdAtRaw is String
          ? DateTime.tryParse(createdAtRaw)
          : null,
    );
  }
}
