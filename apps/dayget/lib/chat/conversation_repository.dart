import 'package:kit/kit.dart' show EntityStore, StoredEntity;

import 'annotation.dart';
import 'annotation_migration.dart';
import 'answer_document.dart';
import 'conversation_message.dart';
import 'detached_annotation.dart';

/// 对话消息的持久化仓库：复用底座 `EntityStore`（`FileEntityStore` /
/// `MemoryEntityStore`，测试用内存实现），每条消息一个实体（`{id}.json`）。
///
/// 只落「终态」消息：流式中的半截助手气泡不写盘（与 kit-agent
/// `ChatLogPersistence` 的语义一致），重启后不会看到半截回复。
/// 标注与批问答案挂在消息实体字段里，随消息一起落盘。
///
/// 兼容读取旧数据：旧版把回答拆成块、标注带 `blockId` 且偏移相对单块；解码时
/// 用 [AnnotationMigration] 迁移到连续文本范围（不丢已有标注与答案）。
class ConversationRepository {
  const ConversationRepository(this._store);

  static const String subdir = 'messages';

  /// 被截断回答上的标注快照（与消息分开存：消息实体删了标注记录仍在）。
  static const String detachedSubdir = 'detached_annotations';

  final EntityStore _store;

  /// 读出全部消息并按 [ConversationMessage.seq] 排序；坏条目跳过不抛。
  Future<List<ConversationMessage>> loadAll() async {
    final entities = await _store.loadAll(subdir);
    final out = <ConversationMessage>[];
    for (final entity in entities) {
      final message = decode(entity);
      if (message != null) out.add(message);
    }
    out.sort((a, b) {
      final bySeq = a.seq.compareTo(b.seq);
      return bySeq != 0 ? bySeq : a.id.compareTo(b.id);
    });
    return out;
  }

  /// 写入（新建或覆盖）一条消息。
  Future<void> save(ConversationMessage message) {
    return _store.write(
      subdir,
      StoredEntity(
        id: message.id,
        body: message.text,
        fields: <String, dynamic>{
          'seq': message.seq,
          'role': message.role.name,
          'complete': message.complete,
          'annotations': [for (final a in message.annotations) a.toJson()],
          'answers': [for (final a in message.answers) a.toJson()],
          'attachmentName': message.attachmentName,
          'attachmentFormat': message.attachmentFormat,
          'attachmentNote': message.attachmentNote,
          'documentActive': message.documentActive,
          'createdAt': message.createdAt?.toIso8601String(),
          'readAnnotationIds': message.readAnnotationIds.toList(),
          'conversationId': message.conversationId,
          'referenceDocumentId': message.referenceDocumentId,
        },
      ),
    );
  }

  /// 删除全部消息与标注快照（数据删除入口用）；返回删除条数。
  Future<int> deleteAll() async {
    final ids = await _store.listIds(subdir);
    var deleted = 0;
    for (final id in ids) {
      if (await _store.delete(subdir, id)) deleted++;
    }
    final detachedIds = await _store.listIds(detachedSubdir);
    for (final id in detachedIds) {
      if (await _store.delete(detachedSubdir, id)) deleted++;
    }
    return deleted;
  }

  /// 读出全部被截断回答上的标注快照；坏条目跳过不抛。
  Future<List<DetachedAnnotation>> loadDetached() async {
    final entities = await _store.loadAll(detachedSubdir);
    final out = <DetachedAnnotation>[];
    for (final entity in entities) {
      final item = DetachedAnnotation.fromJson(entity.fields);
      if (item != null) out.add(item);
    }
    return out;
  }

  /// 写入（新建或覆盖）一条标注快照。
  Future<void> saveDetached(DetachedAnnotation detached) {
    return _store.write(
      detachedSubdir,
      StoredEntity(
        id: detached.key,
        body: detached.annotation.quote,
        fields: detached.toJson(),
      ),
    );
  }

  /// 删除一条标注快照；本来不存在返回 false。
  Future<bool> deleteDetached(String key) => _store.delete(detachedSubdir, key);

  /// 删除若干条消息（按对话删除时用）；返回删除条数。
  Future<int> deleteByIds(Iterable<String> ids) async {
    var deleted = 0;
    for (final id in ids) {
      if (await _store.delete(subdir, id)) deleted++;
    }
    return deleted;
  }

  /// 读一条消息；不存在返回 null。
  Future<ConversationMessage?> read(String id) async {
    final entity = await _store.read(subdir, id);
    return entity == null ? null : decode(entity);
  }

  /// 实体 → 消息；结构不对返回 null（优雅降级，不抛）。
  static ConversationMessage? decode(StoredEntity entity) {
    final roleName = entity.fields['role'];
    final role = MessageRole.values
        .where((r) => r.name == roleName)
        .firstOrNull;
    if (role == null) return null;
    final seqRaw = entity.fields['seq'];
    final completeRaw = entity.fields['complete'];
    final complete = completeRaw is bool ? completeRaw : true;

    // 连续文本始终由正文确定解析出（确定性块 id 兼容旧标注迁移）。
    // 外部文档（播客文稿等）：正文就是连续文稿原样（不再按 Markdown 解析），
    // 保证标注偏移与朗读切句的句子范围逐码元一致。
    final conversationIdRaw = entity.fields['conversationId'];
    final isExternal =
        conversationIdRaw is String &&
        conversationIdRaw.startsWith(kExternalConversationPrefix);
    final document = role == MessageRole.assistant
        ? (isExternal
              ? AnswerDocument(plainText: entity.body)
              : AnswerDocument.parse(entity.body, messageId: entity.id))
        : AnswerDocument.empty;

    final annotationsRaw = entity.fields['annotations'];
    final annotations = <Annotation>[];
    if (annotationsRaw is List) {
      for (final item in annotationsRaw) {
        final Annotation? annotation;
        if (item is Map &&
            item['blockId'] is String &&
            item['anchorVersion'] != annotationAnchorVersion) {
          annotation = AnnotationMigration.fromLegacyJson(
            item,
            document: document,
          );
        } else {
          annotation = Annotation.fromJson(item);
        }
        if (annotation != null) annotations.add(annotation);
      }
    }

    final answersRaw = entity.fields['answers'];
    final answers = <AnnotationAnswer>[];
    if (answersRaw is List) {
      for (final item in answersRaw) {
        final answer = AnnotationAnswer.fromJson(item);
        if (answer != null) answers.add(answer);
      }
    }

    final attachmentName = entity.fields['attachmentName'];
    final attachmentFormatRaw = entity.fields['attachmentFormat'];
    var attachmentFormat = attachmentFormatRaw is String
        ? attachmentFormatRaw
        : null;
    final attachmentNoteRaw = entity.fields['attachmentNote'];
    var attachmentNote = attachmentNoteRaw is String ? attachmentNoteRaw : null;
    // 旧数据（build 6 及以前）：attachmentNote 存的是 `txt · 52 字` 这种
    // 「格式 · 字数」行，字数是导入当时缓存的、口径与正文可能不一致。
    // 这里拆出格式、丢掉旧字数缓存，展示时统一按正文重算（同一文件同一数字）。
    if (attachmentFormat == null &&
        attachmentNote != null &&
        role == MessageRole.document) {
      final legacy = RegExp(r'^([A-Za-z]+) · ').firstMatch(attachmentNote);
      if (legacy != null) {
        attachmentFormat = legacy.group(1);
        attachmentNote = null;
      }
    }
    final documentActiveRaw = entity.fields['documentActive'];
    // 旧数据没有 documentActive：文档消息默认视为当前参考资料，
    // 控制器取最新一份生效，与旧行为一致；用户移除后字段落盘为 false。
    final documentActive = documentActiveRaw is bool
        ? documentActiveRaw
        : role == MessageRole.document;
    final createdAtRaw = entity.fields['createdAt'];
    final createdAt = createdAtRaw is String
        ? DateTime.tryParse(createdAtRaw)
        : null;
    final readRaw = entity.fields['readAnnotationIds'];
    final annotationIds = {for (final a in annotations) a.id};
    final readAnnotationIds = <String>{
      if (readRaw is List)
        for (final item in readRaw)
          if (item is String && annotationIds.contains(item)) item,
    };
    final conversationRaw = entity.fields['conversationId'];
    final referenceRaw = entity.fields['referenceDocumentId'];
    return ConversationMessage(
      conversationId: conversationRaw is String && conversationRaw.isNotEmpty
          ? conversationRaw
          : ConversationMessage.legacyConversationId,
      id: entity.id,
      seq: seqRaw is int ? seqRaw : 0,
      role: role,
      text: entity.body,
      complete: complete,
      document: document,
      annotations: List<Annotation>.unmodifiable(annotations),
      answers: List<AnnotationAnswer>.unmodifiable(answers),
      attachmentName: attachmentName is String ? attachmentName : null,
      attachmentFormat: attachmentFormat,
      attachmentNote: attachmentNote,
      documentActive: documentActive,
      createdAt: createdAt,
      readAnnotationIds: Set<String>.unmodifiable(readAnnotationIds),
      referenceDocumentId: referenceRaw is String && referenceRaw.isNotEmpty
          ? referenceRaw
          : null,
    );
  }
}
