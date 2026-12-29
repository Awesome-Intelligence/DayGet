import 'package:kit/kit.dart' show EntityStore, StoredEntity;

import 'conversation_message.dart';

/// 对话消息的持久化仓库：复用底座 `EntityStore`（`FileEntityStore` /
/// `MemoryEntityStore`，测试用内存实现），每条消息一个实体（`{id}.json`）。
///
/// 只落「终态」消息：流式中的半截助手气泡不写盘（与 kit-agent
/// `ChatLogPersistence` 的语义一致），重启后不会看到半截回复。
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
    final seq = entity.fields['seq'];
    final complete = entity.fields['complete'];
    return ConversationMessage(
      id: entity.id,
      seq: seq is int ? seq : 0,
      role: role,
      text: entity.body,
      complete: complete is bool ? complete : true,
    );
  }
}
