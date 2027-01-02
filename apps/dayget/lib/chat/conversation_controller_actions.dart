part of 'conversation_controller.dart';

/// 整答操作（复制由界面走剪贴板）/ 重新生成 / 编辑提问截断重答，
/// 以及被截断回答上的标注快照管理。
extension ConversationControllerActions on ConversationController {
  /// 被截断删除的回答上保留的标注快照（跨对话，标注清单展示）。
  List<DetachedAnnotation> get detachedAnnotations =>
      List<DetachedAnnotation>.unmodifiable(_detached);

  /// 某条消息之后还有多少条消息（同当前对话，按界面顺序）；找不到返回 0。
  /// UI 用它决定「重生成 / 编辑重答」前是否需要的删除确认条数。
  int messagesAfterCount(String messageId) {
    final index = _messages.indexWhere((m) => m.id == messageId);
    if (index < 0) return 0;
    return _messages.length - 1 - index;
  }

  /// 重新生成某条已完成的助手回答：用它对应的提问重新流式生成；
  /// 该回答及之后的消息全部截断（先落盘删除，重进对话不复活），
  /// 旧回答上的标注转为快照保留。成功返回 true。
  Future<bool> regenerateAnswer(String answerId) async {
    if (busy || _disposed) return false;
    await load();
    if (busy || _disposed) return false;
    final index = _messages.indexWhere((m) => m.id == answerId);
    if (index < 0) return false;
    final message = _messages[index];
    if (message.role != MessageRole.assistant || !message.complete) {
      return false;
    }
    return _regenerateFrom(index);
  }

  /// 生成出错（Error 消息）后重新生成：删掉错误消息及之后内容，重答原提问。
  Future<bool> regenerateFailed(String errorMessageId) async {
    if (busy || _disposed) return false;
    await load();
    if (busy || _disposed) return false;
    final index = _messages.indexWhere((m) => m.id == errorMessageId);
    if (index < 0 || _messages[index].role != MessageRole.error) return false;
    return _regenerateFrom(index);
  }

  Future<bool> _regenerateFrom(int startIndex) async {
    if (startIndex < 0 || startIndex >= _messages.length) return false;
    // 对应的提问 = 该回答 / 错误消息之前最近的一条用户消息。
    var questionIndex = -1;
    for (var i = startIndex - 1; i >= 0; i--) {
      if (_messages[i].role == MessageRole.user) {
        questionIndex = i;
        break;
      }
    }
    if (questionIndex < 0) return false;

    _busy = true;
    _stopRequested = false;
    final removed = _messages.sublist(startIndex);
    // 标注快照要在消息还在 _messages 里时算主题（原回答前最近一条用户提问）。
    await _detachAndDelete(removed);
    _messages.removeRange(startIndex, _messages.length);
    final question = _messages[questionIndex];
    final history = _modelHistoryUpTo(questionIndex);
    final document = _referenceDocumentFor(question, questionIndex);
    _notify();
    await _streamAssistant(
      prompt: _promptWithDocument(question.text, document),
      history: history,
      commitPendingDocument:
          document != null && document.id == _pendingDocument?.id,
    );
    return true;
  }

  /// 编辑用户提问：改文字、截断该提问之后的全部消息（落盘删除 + 标注转快照），
  /// 替换原文并立即按新提问流式重答；原提问带附件时保留附件上下文。
  /// 空内容 / 找不到提问 / 忙碌返回 false 且不改任何数据。
  Future<bool> editQuestion(String questionId, String newText) async {
    final text = newText.trim();
    if (text.isEmpty || busy || _disposed) return false;
    await load();
    if (busy || _disposed) return false;
    final index = _messages.indexWhere(
      (m) => m.id == questionId && m.role == MessageRole.user,
    );
    if (index < 0) return false;

    _busy = true;
    _stopRequested = false;
    final old = _messages[index];
    final removed = _messages.sublist(index + 1);
    await _detachAndDelete(removed);
    _messages.removeRange(index + 1, _messages.length);
    final updated = old.copyWith(text: text);
    _messages[index] = updated;
    _retitleIfFirstQuestionEdited(index, old);
    unawaited(_safeSave(updated));
    _notify();
    final history = _modelHistoryUpTo(index);
    final document = _referenceDocumentFor(updated, index);
    await _streamAssistant(
      prompt: _promptWithDocument(text, document),
      history: history,
      commitPendingDocument:
          document != null && document.id == _pendingDocument?.id,
    );
    return true;
  }

  /// 删除一条被截断回答上的标注快照（标注清单里手动删除）。
  Future<bool> removeDetachedAnnotation(String key) async {
    if (_disposed) return false;
    final index = _detached.indexWhere((d) => d.key == key);
    if (index < 0) return false;
    _detached.removeAt(index);
    try {
      await _repository.deleteDetached(key);
    } catch (_) {
      // 删除落盘失败不拦界面：内存已移除，避免列表残留。
    }
    _notify();
    return true;
  }

  /// 删除对话时连带删掉它的标注快照。
  Future<void> _deleteDetachedForConversation(String conversationId) async {
    final targets = _detached
        .where((d) => d.conversationId == conversationId)
        .toList();
    for (final d in targets) {
      _detached.removeWhere((x) => x.key == d.key);
      try {
        await _repository.deleteDetached(d.key);
      } catch (_) {}
    }
  }

  /// 先把被删消息上的标注存成快照（持久化），再从仓库删除消息实体。
  Future<void> _detachAndDelete(List<ConversationMessage> removed) async {
    if (removed.isEmpty) return;
    for (final m in removed) {
      if (m.annotations.isEmpty) continue;
      final topic = conversationTopicFor(_messages, m);
      for (final annotation in m.annotations) {
        final snapshot = DetachedAnnotation(
          key: DetachedAnnotation.keyFor(m.id, annotation.id),
          messageId: m.id,
          conversationId: m.conversationId,
          messageSeq: m.seq,
          annotation: annotation,
          answerText: m.answerFor(annotation)?.text,
          topic: topic,
          createdAt: m.createdAt,
        );
        _detached.removeWhere((d) => d.key == snapshot.key);
        _detached.add(snapshot);
        try {
          await _repository.saveDetached(snapshot);
        } catch (_) {
          // 快照落盘失败不拦截断；内存里仍保留本次会话可见。
        }
      }
    }
    try {
      await _repository.deleteByIds(removed.map((m) => m.id));
    } catch (_) {
      // 存储删除失败不拦界面：内存已移除；下次覆盖写仍生效。
    }
  }

  /// 找回提问对应的参考资料：优先按发送时记录的 [referenceDocumentId]；
  /// 旧数据没有记录（或引用的文档已不在）时回退到提问之前最近的文档消息，
  /// 避免重生成 / 编辑重答静默丢附件上下文。
  ConversationMessage? _referenceDocumentFor(
    ConversationMessage question,
    int questionIndex,
  ) {
    final refId = question.referenceDocumentId;
    if (refId != null) {
      for (final m in _messages) {
        if (m.id == refId && m.role == MessageRole.document) return m;
      }
      // 上一次发送失败时附件还处于待发送态（未落成消息卡片）：重新生成 /
      // 编辑重答仍要带上它，成功后由本次成功一并落成文件卡片。
      final pending = _pendingDocument;
      if (pending != null && pending.id == refId) return pending;
    }
    for (var i = questionIndex - 1; i >= 0; i--) {
      final m = _messages[i];
      if (m.role == MessageRole.document) return m;
    }
    return null;
  }

  /// 编辑的是首个用户提问且当前题目是默认派生 / 占位名时，同步更新对话题目。
  void _retitleIfFirstQuestionEdited(
    int index,
    ConversationMessage old,
  ) {
    final firstUser = _messages.indexWhere((m) => m.role == MessageRole.user);
    final metaIndex = _conversations.indexWhere(
      (c) => c.id == _currentConversationId,
    );
    if (metaIndex >= 0 && index == firstUser) {
      final current = _conversations[metaIndex].title;
      final oldDefault = _titleFor([old]);
      if (current == oldDefault ||
          current == _strings.newConversationTitle ||
          current == _strings.legacyConversationTitle) {
        _touchConversation(
          _currentConversationId,
          title: _titleFor([_messages[index]]),
        );
        return;
      }
    }
    _touchConversation(_currentConversationId);
  }
}
