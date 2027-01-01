part of 'conversation_controller.dart';

/// 标注与批问：按整段文本范围增删、已读状态、一次请求批量作答。
extension ConversationControllerAnnotations on ConversationController {
    /// 已锚定的标注按显示序号排序（整段文本起点 → 终点 → id）。
    List<Annotation> orderedActive(ConversationMessage message) {
      final active = message.annotations.where((a) => a.isActive).toList();
      active.sort((a, b) {
        final byStart = a.start.compareTo(b.start);
        if (byStart != 0) return byStart;
        final byEnd = a.end.compareTo(b.end);
        return byEnd != 0 ? byEnd : a.id.compareTo(b.id);
      });
      return active;
    }

    /// 失配（orphan）的标注，收进「未定位标注」。
    List<Annotation> orphanAnnotations(ConversationMessage message) =>
        message.annotations.where((a) => !a.isActive).toList();

    /// 这条标注的答案是否已读（标注清单「未读」小圆点用）。
    bool isAnswerRead(String messageId, String annotationId) {
      final message = _messages.where((m) => m.id == messageId).firstOrNull;
      return message != null && message.readAnnotationIds.contains(annotationId);
    }

    /// 标记某条标注的答案已读（展开/聚焦看到答案时调用）；无答案/不存在忽略。
    void markAnswerRead({
      required String messageId,
      required String annotationId,
    }) {
      final index = _messages.indexWhere((m) => m.id == messageId);
      if (index < 0) return;
      final message = _messages[index];
      final annotation = message.annotations
          .where((a) => a.id == annotationId)
          .firstOrNull;
      if (annotation == null || message.answerFor(annotation) == null) return;
      if (message.readAnnotationIds.contains(annotationId)) return;
      final updated = message.copyWith(
        readAnnotationIds: Set<String>.unmodifiable({
          ...message.readAnnotationIds,
          annotationId,
        }),
      );
      _messages[index] = updated;
      unawaited(_safeSave(updated));
      _notify();
    }

    /// 在一段已完成的助手回答的整段文本上创建标注（任意字符范围，可跨段/重叠）。
    /// 返回新标注；消息/选区无效返回 null。
    Annotation? addAnnotation({
      required String messageId,
      required int start,
      required int end,
      String? question,
    }) {
      final index = _messages.indexWhere((m) => m.id == messageId);
      if (index < 0) return null;
      final message = _messages[index];
      if (message.role != MessageRole.assistant || !message.complete) {
        return null;
      }
      final text = message.document.plainText;
      if (text.isEmpty || start < 0 || end > text.length || end <= start) {
        return null;
      }

      final annotation = Annotation.create(
        id: _nextId(),
        messageId: messageId,
        documentText: text,
        start: start,
        end: end,
        question: question,
      );
      final updated = message.copyWith(
        annotations: List<Annotation>.unmodifiable([
          ...message.annotations,
          annotation,
        ]),
      );
      _messages[index] = updated;
      unawaited(_safeSave(updated));
      _notify();
      return annotation;
    }

    /// 删除一条标注（已有高亮可点开看问题与回答、可删除）。
    /// 连带清掉它已回填的答案记录；找不到标注返回 false。
    bool removeAnnotation({
      required String messageId,
      required String annotationId,
    }) {
      final index = _messages.indexWhere((m) => m.id == messageId);
      if (index < 0) return false;
      final message = _messages[index];
      final target = message.annotations
          .where((a) => a.id == annotationId)
          .firstOrNull;
      if (target == null) return false;
      final remaining = message.annotations
          .where((a) => a.id != annotationId)
          .toList(growable: false);
      final answerId = target.answerId;
      final answers = answerId == null
          ? message.answers
          : message.answers
                .where((a) => a.id != answerId)
                .toList(growable: false);
      final updated = message.copyWith(
        annotations: List<Annotation>.unmodifiable(remaining),
        answers: List<AnnotationAnswer>.unmodifiable(answers),
      );
      _messages[index] = updated;
      unawaited(_safeSave(updated));
      _notify();
      return true;
    }

    /// 对同一条回答内全部「active 且有非空问题」的标注一键批问：
    /// 一次请求、按序号作答；答案回填对应标注并随消息落盘。
    /// 失败/解析失败保留标注与问题、明确提示、不自动重试。
    Future<BatchAskOutcome> askBatch(String messageId) async {
      if (busy || _disposed) {
        return BatchAskOutcome(ok: false, error: _strings.busyRetry);
      }
      final index = _messages.indexWhere((m) => m.id == messageId);
      if (index < 0) {
        return BatchAskOutcome(ok: false, error: _strings.messageNotFound);
      }
      final message = _messages[index];
      if (!message.annotatable) {
        return BatchAskOutcome(ok: false, error: _strings.messageNotAnnotatable);
      }
      final ordered = BatchQuestion.candidates(orderedActive(message));
      if (ordered.isEmpty) {
        return BatchAskOutcome(ok: false, error: _strings.noAnnotationsToAsk);
      }

      _batchBusyMessageId = messageId;
      _batchError.remove(messageId);
      _batchInfo.remove(messageId);
      _notify();

      final prompt = BatchQuestion.buildPrompt(
        answerText: message.document.plainText,
        annotations: ordered,
      );
      // 批问是同一会话里的追问，带上此前的多轮上下文；失败不静默重试。
      final history = _modelHistory();
      var accumulated = '';
      var resultText = '';
      String? errorMessage;
      try {
        await for (final event in _session.send(prompt, history: history)) {
          if (_disposed) break;
          switch (event) {
            case AgentEventText(:final text):
              accumulated += text;
            case AgentEventResult(:final text):
              resultText = text;
            case AgentEventError(:final message):
              errorMessage = message;
            case AgentEventToolUse() ||
                AgentEventToolDone() ||
                AgentEventToolFailed():
              break;
          }
          if (errorMessage != null) break;
        }
      } catch (e) {
        errorMessage = e.toString();
      }

      if (_disposed) {
        _batchBusyMessageId = null;
        _releaseRetiredSessions();
        return BatchAskOutcome(ok: false, error: _strings.cancelled);
      }

      if (errorMessage != null) {
        final failure = _strings.batchFailed(_userErrorMessage(errorMessage));
        _batchError[messageId] = failure;
        _batchBusyMessageId = null;
        _releaseRetiredSessions();
        _notify();
        return BatchAskOutcome(ok: false, error: failure);
      }

      final response = accumulated.trim().isEmpty ? resultText : accumulated;
      final parsed = BatchQuestion.parse(response, ordered);
      if (parsed.answersByAnnotationId.isEmpty) {
        final failure = _strings.batchParseFailed;
        _batchError[messageId] = failure;
        _batchBusyMessageId = null;
        _releaseRetiredSessions();
        _notify();
        return BatchAskOutcome(ok: false, error: failure);
      }

      // 回填：答案记录 + 标注 answerId，一起写回消息并落盘。
      final answers = List<AnnotationAnswer>.from(message.answers);
      final updatedAnnotations = List<Annotation>.from(message.annotations);
      for (final annotation in ordered) {
        final answer = parsed.answersByAnnotationId[annotation.id];
        if (answer == null) continue;
        final answerId = _nextId();
        answers.add(AnnotationAnswer(id: answerId, text: answer));
        final at = updatedAnnotations.indexWhere((a) => a.id == annotation.id);
        if (at >= 0) {
          updatedAnnotations[at] = updatedAnnotations[at].withAnswer(answerId);
        }
      }
      final updated = message.copyWith(
        annotations: List<Annotation>.unmodifiable(updatedAnnotations),
        answers: List<AnnotationAnswer>.unmodifiable(answers),
      );
      _messages[index] = updated;
      unawaited(_safeSave(updated));

      final missing = parsed.missingIds.length;
      final extra = parsed.ignoredExtra;
      _batchInfo[messageId] = _strings.batchInfo(
        parsed.answersByAnnotationId.length,
        missing,
        extra,
      );
      _batchBusyMessageId = null;
      _touchConversation(_currentConversationId);
      _releaseRetiredSessions();
      _notify();
      return BatchAskOutcome(
        ok: true,
        answered: parsed.answersByAnnotationId.length,
        missing: missing,
        ignoredExtra: extra,
      );
    }
}
