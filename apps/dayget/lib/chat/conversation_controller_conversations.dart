part of 'conversation_controller.dart';

/// 对话历史管理：真实历史列表、搜索、置顶、重命名、删除、标注提问计数。
extension ConversationControllerConversations on ConversationController {
  /// 对话页顶栏标题：优先已存题目（用户重命名 / 首个提问自动生成的前 20 字）；
  /// 没有存盘题目（老对话只有占位名）时取首条用户提问；空对话显示「新对话」占位。
  /// 超长标题由页头 Text 单行省略号截断，不挤压两侧按钮。
  String get currentConversationTitle {
    final meta = _conversations
        .where((c) => c.id == _currentConversationId)
        .firstOrNull;
    final stored = meta?.title.trim() ?? '';
    if (stored.isNotEmpty && !_isPlaceholderTitle(stored)) return stored;
    return _firstQuestionTitle(_messages) ?? _strings.newConversationTitle;
  }

  /// 各语言「新对话 / 历史对话」占位名（含旧语言写入的占位名），都不算真实题目。
  static final Set<String> _placeholderTitles = {
    for (final s in [
      DayGetStrings.chinese,
      DayGetStrings.traditionalChinese,
      DayGetStrings.english,
      DayGetStrings.japanese,
    ]) ...[s.newConversationTitle, s.legacyConversationTitle],
  };

  static bool _isPlaceholderTitle(String title) =>
      _placeholderTitles.contains(title);

  static String? _firstQuestionTitle(List<ConversationMessage> messages) {
    for (final m in messages) {
      if (m.role == MessageRole.user && m.text.trim().isNotEmpty) {
        final text = m.text.trim().replaceAll(RegExp(r'\s+'), ' ');
        final runes = text.runes.toList();
        return runes.length <= 24 ? text : String.fromCharCodes(runes.take(24));
      }
    }
    return null;
  }

  /// 某条对话的消息（当前对话或其它对话）。
  List<ConversationMessage> _messagesFor(String id) =>
      id == _currentConversationId
      ? _messages
      : (_otherConversations[id] ?? const <ConversationMessage>[]);

  /// 真实对话历史（有消息的对话；空占位「新对话」不算），置顶优先、
  /// 其余按更新时间新 → 旧。侧栏历史列表与首页「继续学习」共用。
  List<ConversationMeta> get historyConversations {
    final out = [
      for (final c in _conversations)
        if (_messagesFor(c.id).isNotEmpty) c,
    ];
    out.sort((a, b) {
      if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
      return b.updatedAt.compareTo(a.updatedAt);
    });
    return out;
  }

  /// 搜索对话历史：匹配标题或任意消息正文（忽略大小写，空查询返回全部历史）。
  List<ConversationMeta> searchConversations(String query) {
    final q = query.trim().toLowerCase();
    final all = historyConversations;
    if (q.isEmpty) return all;
    return [
      for (final c in all)
        if (c.title.toLowerCase().contains(q) ||
            _messagesFor(c.id).any((m) => m.text.toLowerCase().contains(q)))
          c,
    ];
  }

  /// 标注提问的真实计数：还没答（有提问未回填答案）/ 已回答（有提问且已回填）。
  /// 纯高亮不计；只统计可标注（已完成助手）消息上的标注与被截断回答上的快照。
  ({int pending, int answered}) get annotationQuestionCounts {
    var pending = 0;
    var answered = 0;
    for (final message in allMessages) {
      if (!message.annotatable) continue;
      for (final annotation in message.annotations) {
        if (!annotation.hasQuestion) continue;
        if (message.answerFor(annotation) != null) {
          answered++;
        } else {
          pending++;
        }
      }
    }
    for (final detached in _detached) {
      if (!detached.hasQuestion) continue;
      if (detached.answerText != null) {
        answered++;
      } else {
        pending++;
      }
    }
    return (pending: pending, answered: answered);
  }

  /// 更新时间 / 标题变更后同步元数据并落盘。
  void _touchConversation(String id, {String? title}) {
    final index = _conversations.indexWhere((c) => c.id == id);
    if (index < 0) return;
    final current = _conversations[index];
    final next = current.copyWith(updatedAt: DateTime.now(), title: title);
    _conversations[index] = next;
    unawaited(_saveConversationMeta());
  }

  /// 置顶 / 取消置顶某条对话并落盘。
  void setPinned(String id, bool pinned) {
    final index = _conversations.indexWhere((c) => c.id == id);
    if (index < 0 || _conversations[index].pinned == pinned) return;
    _conversations[index] = _conversations[index].copyWith(pinned: pinned);
    unawaited(_saveConversationMeta());
    _notify();
  }

  /// 重命名对话（空标题忽略）并落盘。
  void renameConversation(String id, String title) {
    final trimmed = title.trim();
    if (trimmed.isEmpty) return;
    final index = _conversations.indexWhere((c) => c.id == id);
    if (index < 0 || _conversations[index].title == trimmed) return;
    _conversations[index] = _conversations[index].copyWith(title: trimmed);
    unawaited(_saveConversationMeta());
    _notify();
  }

  /// 删除一条对话（连同其全部消息 / 标注 / 参考资料）并落盘；删除当前对话
  /// 时切到剩余最近对话，没有剩余则新建空对话。忙碌时拒绝（返回 false）。
  Future<bool> deleteConversation(String id) async {
    if (busy || _disposed) return false;
    final index = _conversations.indexWhere((c) => c.id == id);
    if (index < 0) return false;
    final messages = List<ConversationMessage>.of(_messagesFor(id));
    try {
      await _repository.deleteByIds(messages.map((m) => m.id));
    } catch (_) {
      // 存储删除失败不拦界面：至少从内存移除，避免删了还在列表里。
    }
    await _deleteDetachedForConversation(id);
    _conversations.removeAt(index);
    if (id == _currentConversationId) {
      _messages.clear();
      _otherConversations.remove(id);
      final remaining = historyConversations;
      if (remaining.isNotEmpty) {
        final next = remaining.first;
        _currentConversationId = next.id;
        _messages.addAll(_otherConversations.remove(next.id) ?? const []);
      } else {
        _currentConversationId = 'c-${DateTime.now().microsecondsSinceEpoch}';
        _conversations.insert(
          0,
          ConversationMeta(
            id: _currentConversationId,
            title: _strings.newConversationTitle,
            updatedAt: DateTime.now(),
          ),
        );
      }
    } else {
      _otherConversations.remove(id);
    }
    await _saveConversationMeta();
    _notify();
    return true;
  }
}
