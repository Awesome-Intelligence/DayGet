part of 'conversation_controller.dart';

/// 外部文档（播客文稿等）上的标注 / 批问复用同一套管线：
/// 以「已完成助手消息」的形态挂进消息仓库（conversationId 以
/// [kExternalConversationPrefix] 开头），沿用 [Annotation] 模型、
/// [ConversationRepository] 落盘与 [ConversationControllerAnnotations.askBatch]
/// 批问；不进对话列表 / 侧栏 / 标注清单，也不参与模型多轮上下文。
extension ConversationControllerExternal on ConversationController {
  /// 已载入的外部文档消息（按 messageId）；没登记过返回 null。
  ConversationMessage? externalMessage(String messageId) =>
      _external[messageId];

  /// 当前内存里的全部外部文档消息（只读视图）。
  List<ConversationMessage> get externalMessages =>
      List<ConversationMessage>.unmodifiable(_external.values);

  bool isExternalMessage(String messageId) => _external.containsKey(messageId);

  /// 登记 / 更新一份外部文档（幂等）：
  /// - 已有同 id 且文稿一致 → 直接复用（保留已有标注与答案）；
  /// - 已有同 id 但文稿变了 → 重建文档并用 [AnnotationAnchor.anchorAll]
  ///   重锚已有标注（失配的收进 orphan，不静默丢、不错锚）；
  /// - 首次 → 新建一条已完成助手消息并落盘（文档 = 原文连续文本，偏移
  ///   与朗读切句的句子范围逐码元一致）。
  Future<ConversationMessage> ensureExternalDocument({
    required String messageId,
    required String conversationId,
    required String text,
    DateTime? createdAt,
  }) async {
    // 启动时 `unawaited(_chat.load())` 可能还没读完盘：先等历史恢复完成，
    // 避免刚登记的外部文档被 `_load → _groupConversations` 的 `_external.clear()`
    // 从内存里清掉（磁盘仍在，但播放页会退化成无标注能力的纯文本）。
    await load();
    final fullConversationId =
        conversationId.startsWith(kExternalConversationPrefix)
        ? conversationId
        : '$kExternalConversationPrefix$conversationId';
    final existing = _external[messageId];
    if (existing != null) {
      if (existing.document.plainText == text) return existing;
      final document = AnswerDocument(plainText: text);
      final anchored = AnnotationAnchor.anchorAll(existing.annotations, text);
      final updated = existing.copyWith(
        text: text,
        complete: true,
        document: document,
        annotations: anchored,
      );
      _external[messageId] = updated;
      unawaited(_safeSave(updated));
      _notify();
      return updated;
    }
    final message = ConversationMessage(
      id: messageId,
      seq: _nextSeq++,
      role: MessageRole.assistant,
      text: text,
      complete: true,
      document: AnswerDocument(plainText: text),
      createdAt: createdAt ?? DateTime.now(),
      conversationId: fullConversationId,
    );
    _external[messageId] = message;
    unawaited(_safeSave(message));
    _notify();
    return message;
  }

  /// 统一查找消息：当前对话 → 其它对话 → 外部文档；找不到返回 null。
  ConversationMessage? _lookupMessage(String messageId) {
    for (final m in _messages) {
      if (m.id == messageId) return m;
    }
    for (final list in _otherConversations.values) {
      for (final m in list) {
        if (m.id == messageId) return m;
      }
    }
    return _external[messageId];
  }

  /// 统一写回（就地替换并落盘）；消息不存在返回 false。
  bool _storeMessage(ConversationMessage updated) {
    final currentIndex = _messages.indexWhere((m) => m.id == updated.id);
    if (currentIndex >= 0) {
      _messages[currentIndex] = updated;
    } else {
      var stored = false;
      for (final list in _otherConversations.values) {
        final i = list.indexWhere((m) => m.id == updated.id);
        if (i >= 0) {
          list[i] = updated;
          stored = true;
          break;
        }
      }
      if (!stored) {
        if (!_external.containsKey(updated.id)) return false;
        _external[updated.id] = updated;
      }
    }
    unawaited(_safeSave(updated));
    return true;
  }

  /// 启动恢复后给外部文档的标注重锚（文稿未变时等价原样，仅补前缀/后缀消歧）。
  void _anchorExternalAnnotations() {
    for (final entry in _external.entries.toList()) {
      final message = entry.value;
      if (message.annotations.isEmpty) continue;
      final anchored = AnnotationAnchor.anchorAll(
        message.annotations,
        message.document.plainText,
      );
      if (!ConversationController._sameAnchors(message.annotations, anchored)) {
        final updated = message.copyWith(annotations: anchored);
        _external[entry.key] = updated;
        unawaited(_safeSave(updated));
      }
    }
  }
}
