import 'package:kit/kit.dart' show EntityStore, StoredEntity;

import 'annotation.dart';
import 'block_parser.dart';
import 'content_block.dart';
import 'conversation_message.dart';

/// 对话消息的持久化仓库：复用底座 `EntityStore`（`FileEntityStore` /
/// `MemoryEntityStore`，测试用内存实现），每条消息一个实体（`{id}.json`）。
///
/// 只落「终态」消息：流式中的半截助手气泡不写盘（与 kit-agent
/// `ChatLogPersistence` 的语义一致），重启后不会看到半截回复。
/// 标注与批问答案挂在消息实体字段里，随消息一起落盘。
class ConversationRepository {
  const ConversationRepository(this._store);

  static const String subdir = 'messages';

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
          'blocks': [for (final b in message.blocks) b.toJson()],
          'annotations': [for (final a in message.annotations) a.toJson()],
          'answers': [for (final a in message.answers) a.toJson()],
          'attachmentName': message.attachmentName,
          'attachmentNote': message.attachmentNote,
        },
      ),
    );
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

    final blocksRaw = entity.fields['blocks'];
    final blocks = <ContentBlock>[];
    if (blocksRaw is List) {
      for (final item in blocksRaw) {
        final block = ContentBlock.fromJson(item);
        if (block != null) blocks.add(block);
      }
    }
    // 老数据 / 缺块：从正文重新结构化（确定性块 id）。
    final effectiveBlocks = blocks.isEmpty && role == MessageRole.assistant
        ? BlockParser.parse(entity.body, messageId: entity.id)
        : List<ContentBlock>.unmodifiable(blocks);

    final annotationsRaw = entity.fields['annotations'];
    final annotations = <Annotation>[];
    if (annotationsRaw is List) {
      for (final item in annotationsRaw) {
        final annotation = Annotation.fromJson(item);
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
    final attachmentNote = entity.fields['attachmentNote'];
    return ConversationMessage(
      id: entity.id,
      seq: seqRaw is int ? seqRaw : 0,
      role: role,
      text: entity.body,
      complete: complete,
      blocks: effectiveBlocks,
      annotations: List<Annotation>.unmodifiable(annotations),
      answers: List<AnnotationAnswer>.unmodifiable(answers),
      attachmentName: attachmentName is String ? attachmentName : null,
      attachmentNote: attachmentNote is String ? attachmentNote : null,
    );
  }
}
