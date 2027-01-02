part of 'chat_page.dart';

/// 对话页整答动作 / 提问编辑 / 长按菜单（同库 part，仅为本文件行数上限拆分；
/// 直接读写 `ChatPageState` 的私有状态，行为与写在主文件完全一致）。
extension _ChatPageActions on ChatPageState {
  bool get _editingActive => _editingMessageId != null;

  /// 旧回答长按唤出操作菜单（复制 / 重新生成 / 朗读）：锚点贴在长按落点。
  /// 只读动作（复制 / 朗读）保留可用；截断类（重新生成）流式中禁用置灰。
  void _openMessageMenu(ConversationMessage message, Offset anchor) {
    if (_editingActive) return;
    final s = DayGetStrings.of(context);
    final busy = widget.controller.busy;
    final speaking = _tts.isSpeakingItem(message.id);
    _actionMenu.open(
      anchor: anchor,
      items: [
        KitSelectionMenuItem(
          key: ValueKey('menu-copy-${message.id}'),
          label: s.copyAnswerAction,
          onPressed: () => unawaited(_copyAnswer(message, announce: true)),
        ),
        KitSelectionMenuItem(
          key: ValueKey('menu-regenerate-${message.id}'),
          label: s.regenerateAction,
          enabled: !busy,
          onPressed: () => unawaited(_regenerate(message)),
        ),
        KitSelectionMenuItem(
          key: ValueKey('menu-speak-${message.id}'),
          label: speaking ? s.stopAloudAction : s.readAloudAction,
          onPressed: () => unawaited(_toggleSpeak(message)),
        ),
      ],
    );
  }

  /// 最新一条已完成回答的 id（整答操作行只在这一条下常驻）。
  String? _latestCompletedAnswerId(List<ConversationMessage> messages) {
    for (var i = messages.length - 1; i >= 0; i--) {
      final message = messages[i];
      if (message.role == MessageRole.assistant && message.complete) {
        return message.id;
      }
    }
    return null;
  }

  /// 复制整答：复制 Markdown 原文（保留格式），给短暂对勾 + 「已复制」反馈，
  /// 不弹窗打断。
  Future<void> _copyAnswer(
    ConversationMessage message, {
    bool announce = false,
  }) async {
    try {
      await Clipboard.setData(ClipboardData(text: message.text));
    } catch (_) {
      return;
    }
    if (!mounted) return;
    if (announce) {
      // 旧回答没有常驻操作行，长按菜单复制后用轻提示给反馈。
      showAppNotice(context, message: DayGetStrings.of(context).copiedFeedback);
    }
    _copyTimer?.cancel();
    _updateState(() => _copiedMessageId = message.id);
    _copyTimer = Timer(const Duration(milliseconds: 1600), () {
      if (!mounted) return;
      if (_copiedMessageId == message.id) {
        _updateState(() => _copiedMessageId = null);
      }
    });
  }

  /// 朗读整答：点同一条开始 / 停止；开始读另一条时由 TtsPlayer 自动停上一条。
  /// 文本去 Markdown 记号与跳过代码块、长文分段由底座 TtsPlayer 统一处理。
  Future<void> _toggleSpeak(ConversationMessage message) async {
    if (_tts.isSpeakingItem(message.id)) {
      await _tts.stop();
      return;
    }
    final s = DayGetStrings.of(context);
    final appTag = Localizations.localeOf(context).toLanguageTag();
    final languageTag = TtsLanguage.resolve(
      message.text,
      appLanguageTag: appTag,
    );
    try {
      final started = await _tts.speak(
        itemId: message.id,
        text: message.text,
        languageTag: languageTag,
      );
      if (!started && mounted) {
        showAppNotice(context, message: s.ttsNothingToRead);
      }
    } on TtsUnavailableException {
      if (mounted) showAppNotice(context, message: s.ttsUnavailable);
    } catch (_) {
      if (mounted) showAppNotice(context, message: s.ttsUnavailable);
    }
  }

  /// 确认弹窗关闭后等退场动画走完再触发重绘/流式：避免在弹窗路由还在退场时
  /// 重建页头（此时 `Navigator.canPop()` 仍为 true，侧栏钮会误判成二级页返回钮）。
  Future<void> _afterDialogClosed() =>
      Future<void>.delayed(const Duration(milliseconds: 320));

  /// 重新生成某条回答（或出错消息）：之后还有消息时先弹确认明示删除条数。
  Future<void> _regenerate(ConversationMessage message) async {
    if (widget.controller.busy || _editingActive) return;
    _actionMenu.close();
    final s = DayGetStrings.of(context);
    unawaited(_tts.stop());
    final after = widget.controller.messagesAfterCount(message.id);
    if (after > 0) {
      final confirmed = await ConfirmDialog.show(
        context,
        title: s.regenerateConfirmTitle,
        message: s.regenerateConfirmMessage(after),
        confirmText: s.regenerateAction,
        dismissText: s.editCancelAction,
        destructive: true,
      );
      if (!confirmed || !mounted) return;
      await _afterDialogClosed();
      if (!mounted) return;
    }
    if (message.role == MessageRole.error) {
      await widget.controller.regenerateFailed(message.id);
    } else {
      await widget.controller.regenerateAnswer(message.id);
    }
  }

  void _startEdit(ConversationMessage message) {
    if (widget.controller.busy || _editingActive) return;
    unawaited(_tts.stop());
    _actionMenu.close();
    _setEditingMessage(message.id);
  }

  void _cancelEdit() => _setEditingMessage(null);

  /// 保存编辑后的提问：之后有消息时先弹确认明示删除条数，再截断并重答。
  Future<void> _saveEdit(ConversationMessage message, String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || widget.controller.busy) return;
    final s = DayGetStrings.of(context);
    _actionMenu.close();
    unawaited(_tts.stop());
    final after = widget.controller.messagesAfterCount(message.id);
    if (after > 0) {
      final confirmed = await ConfirmDialog.show(
        context,
        title: s.editConfirmTitle,
        message: s.editConfirmMessage(after),
        confirmText: s.confirmEditAction,
        dismissText: s.editCancelAction,
        destructive: true,
      );
      if (!confirmed || !mounted) return;
      await _afterDialogClosed();
      if (!mounted) return;
    }
    if (!mounted) return;
    _setEditingMessage(null);
    await widget.controller.editQuestion(message.id, trimmed);
  }

}
