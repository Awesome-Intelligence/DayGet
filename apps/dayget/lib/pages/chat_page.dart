import 'dart:async';

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:kit/kit.dart'
    show
        TtsLanguage,
        TtsPlayer,
        TtsService,
        TtsUnavailableException;
import 'package:kit/kit_ui.dart'
    show
        AppNotice,
        ComposerField,
        ConfirmDialog,
        FilledIconButton,
        Header,
        KitStringsExtra,
        KitStringsScope,
        KitTheme,
        MethodChannelTtsService,
        NoticeSeverity,
        SimpleMenuButton,
        SimpleMenuItem,
        TextActionButton,
        showAppNotice,
        themedIcon,
        themedInsets,
        themedSpace;
import 'package:kit_agent/kit_agent.dart'
    show AiAvailabilityController, AiAvailabilityReason, AiConsentController;
import 'package:material_ui/material_ui.dart';

import '../ai/ai_config.dart';
import '../ai/ai_config_controller.dart';
import '../chat/conversation_controller.dart';
import '../chat/conversation_message.dart';
import '../chat/document_import.dart';
import '../chat/document_picker.dart';
import '../i18n/dayget_strings.dart';
import '../shell/dayget_shell_scope.dart';
import '../widgets/annotation_composer.dart';
import '../widgets/chat_bubbles.dart';
import '../widgets/chat_empty_state.dart';
import '../widgets/shell_controls.dart';

/// 对话页：输入发送 → kit-agent 流式回复（带多轮历史）→ 历史落盘恢复。
///
/// 降级走底座口径：入口始终展示；AI 未配置 / 用户关闭 / 未同意时明确提示，
/// 不崩溃、不假装回复。第一屏空状态给出可动手划线的示例回答；
/// 标注与批问由 [ChatBubble] → `AnnotatedAnswer` 承载。
class ChatPage extends StatefulWidget {
  const ChatPage({
    super.key,
    required this.controller,
    required this.consent,
    required this.availability,
    this.documentPicker,
    this.aiProviderName = 'AI',
    this.aiConfig,
    this.ttsService,
  });

  final ConversationController controller;
  final AiConsentController consent;
  final AiAvailabilityController availability;

  /// 文件选择器；null 用平台通道实现。
  final DocumentPicker? documentPicker;

  /// 当前服务商显示名（同意弹窗点明数据接收方用）。
  final String aiProviderName;

  /// AI 配置控制器（顶栏模型名 + 快速切换已配置模型；为 null 时不显示切换钮）。
  final AiConfigController? aiConfig;

  /// 系统朗读服务；null 用底座 `MethodChannelTtsService`（`kit/tts` 通道）。
  final TtsService? ttsService;

  @override
  State<ChatPage> createState() => ChatPageState();
}

class ChatPageState extends State<ChatPage> {
  final TextEditingController _input = TextEditingController();
  final ScrollController _scroll = ScrollController();
  final Map<String, GlobalKey> _messageKeys = <String, GlobalKey>{};
  StreamSubscription<bool>? _consentSub;
  bool _consentDialogOpen = false;
  String? _focusMessageId;
  String? _focusAnnotationId;
  bool _questioning = false;
  late final TtsPlayer _tts;
  Timer? _copyTimer;
  String? _copiedMessageId;
  String? _editingMessageId;

  @override
  void initState() {
    super.initState();
    _tts = TtsPlayer(widget.ttsService ?? const MethodChannelTtsService());
    _tts.addListener(_handleTtsChanged);
    unawaited(widget.controller.load());
    unawaited(widget.consent.load());
    widget.availability.addListener(_handleAvailabilityChanged);
    _consentSub = widget.consent.gate.presentationStream.listen((presented) {
      if (presented && mounted) unawaited(_presentConsentDialog());
    });
  }

  @override
  void didUpdateWidget(ChatPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.availability != widget.availability) {
      oldWidget.availability.removeListener(_handleAvailabilityChanged);
      widget.availability.addListener(_handleAvailabilityChanged);
    }
    if (oldWidget.consent != widget.consent) {
      // 换服务商后同意门被替换：重新订阅新门的弹窗流。
      unawaited(_consentSub?.cancel());
      unawaited(widget.consent.load());
      _consentSub = widget.consent.gate.presentationStream.listen((presented) {
        if (presented && mounted) unawaited(_presentConsentDialog());
      });
    }
  }

  @override
  void dispose() {
    widget.availability.removeListener(_handleAvailabilityChanged);
    _consentSub?.cancel();
    _copyTimer?.cancel();
    _tts.removeListener(_handleTtsChanged);
    _tts.dispose();
    _scroll.dispose();
    _input.dispose();
    super.dispose();
  }

  void _handleAvailabilityChanged() {
    if (mounted) setState(() {});
  }

  void _handleTtsChanged() {
    if (mounted) setState(() {});
  }

  /// 停止朗读（离开对话页 / 切换对话 / 新建对话 / 页面销毁时调用）。
  void stopSpeaking() {
    unawaited(_tts.stop());
  }

  /// 外壳切走对话页 / 切换对话 / 新建对话时调用：停朗读并退出提问编辑态。
  void leaveChatTransientState() {
    unawaited(_tts.stop());
    if (_editingMessageId != null && mounted) {
      setState(() => _editingMessageId = null);
    }
  }

  /// 复制整答：复制 Markdown 原文（保留格式），给短暂对勾 + 「已复制」反馈，
  /// 不弹窗打断。
  Future<void> _copyAnswer(ConversationMessage message) async {
    try {
      await Clipboard.setData(ClipboardData(text: message.text));
    } catch (_) {
      return;
    }
    if (!mounted) return;
    _copyTimer?.cancel();
    setState(() => _copiedMessageId = message.id);
    _copyTimer = Timer(const Duration(milliseconds: 1600), () {
      if (!mounted) return;
      if (_copiedMessageId == message.id) {
        setState(() => _copiedMessageId = null);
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
    if (widget.controller.busy) return;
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
    if (widget.controller.busy) return;
    unawaited(_tts.stop());
    setState(() => _editingMessageId = message.id);
  }

  void _cancelEdit() {
    if (_editingMessageId == null) return;
    setState(() => _editingMessageId = null);
  }

  /// 保存编辑后的提问：之后有消息时先弹确认明示删除条数，再截断并重答。
  Future<void> _saveEdit(ConversationMessage message, String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || widget.controller.busy) return;
    final s = DayGetStrings.of(context);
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
    setState(() => _editingMessageId = null);
    await widget.controller.editQuestion(message.id, trimmed);
  }

  /// 首次使用 AI 前的同意弹窗：说明内容会发给 AI 服务。
  Future<void> _presentConsentDialog() async {
    if (_consentDialogOpen || !mounted) return;
    _consentDialogOpen = true;
    final s = DayGetStrings.of(context);
    final agreed = await ConfirmDialog.show(
      context,
      title: s.consentTitle,
      message: s.consentMessageFor(widget.aiProviderName),
      confirmText: s.consentAgree,
      dismissText: s.consentDeny,
    );
    _consentDialogOpen = false;
    if (!mounted) return;
    widget.consent.resolve(agreed);
  }

  /// 从对话页一键跳到设置页 AI 分组（外壳内切分区；独立渲染走命名路由）。
  void _openAiSettings() {
    final shell = DayGetShellScope.maybeOf(context);
    if (shell != null) {
      shell.onSelect(DayGetSection.settings);
      return;
    }
    Navigator.of(context).pushNamed('/settings');
  }

  void _showUnavailable(AiAvailabilityReason reason) {
    final message = KitStringsScope.of(context).aiUnavailableMessage(reason);
    widget.controller.addSystemMessage(message);
  }

  /// 统一 AI 可用性闸门（未配置 / 关闭 / 未同意时明确提示并返回 false）。
  Future<bool> _ensureAiAvailable() async {
    var availability = widget.availability.current;
    if (availability.reason == AiAvailabilityReason.consentRequired) {
      final agreed = await widget.consent.ensureConsent();
      if (!mounted) return false;
      if (!agreed) {
        _showUnavailable(AiAvailabilityReason.consentRequired);
        return false;
      }
      availability = widget.availability.current;
    }
    if (!availability.isAvailable) {
      _showUnavailable(availability.reason);
      return false;
    }
    return true;
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || widget.controller.busy) return;
    if (!await _ensureAiAvailable()) return;
    if (!mounted) return;
    unawaited(_tts.stop());
    _input.clear();
    await widget.controller.send(text);
  }

  /// 在示例回答上划句提问：把引用句和问题作为一条真实提问发给 AI。
  Future<void> _sendExampleQuestion(String quote, String question) async {
    if (widget.controller.busy) return;
    final s = DayGetStrings.of(context);
    final q = question.trim();
    final prompt = q.isEmpty
        ? s.explainQuotePrompt(quote)
        : s.askAboutQuote(quote, q);
    if (!await _ensureAiAvailable()) return;
    if (!mounted) return;
    await widget.controller.send(prompt);
  }

  /// 第一屏现成问题 chip：点一下直接把该问题发给 AI。
  Future<void> _sendPreset(String question) async {
    if (widget.controller.busy) return;
    if (!await _ensureAiAvailable()) return;
    if (!mounted) return;
    await widget.controller.send(question);
  }

  /// 就近展开卡片底部「继续问这句」：弹出追问浮层，带引用句作为上下文发送。
  Future<void> _continueAsk(String quote) async {
    if (widget.controller.busy) return;
    final question = await showFollowUpComposer(context, quote: quote);
    if (!mounted || question == null || question.trim().isEmpty) return;
    await _sendExampleQuestion(quote, question);
  }

  void _setQuestioning(bool value) {
    if (!mounted || _questioning == value) return;
    setState(() => _questioning = value);
  }

  /// 导入 txt / md 文件为对话上下文（PDF 等不支持的格式明确提示，不假装成功）。
  /// 供输入框附件按钮与侧边栏「导入文件」行共用。
  Future<void> importDocument() => _importDocument();

  /// 供外壳调用：在当前新对话里把预设问题直接发给 AI（首页空态示例问题）。
  Future<void> askPreset(String question) => _sendPreset(question);

  /// 新建对话（顶栏新建图标）：外壳内走外壳回调（切到对话页并新建；
  /// 侧栏在旁自动刷新）；独立渲染时直接建新对话。
  void _newConversation() {
    leaveChatTransientState();
    final shell = DayGetShellScope.maybeOf(context);
    if (shell != null) {
      shell.onNewConversation(null);
      return;
    }
    widget.controller.newConversation();
  }

  /// 顶栏当前模型名 + 点开快速切换已配置模型（当前服务商目录内模型 +
  /// 自定义模型；点选即切，不离开对话页、不进设置）。
  Widget? _buildModelSwitcher(BuildContext context, DayGetStrings s) {
    final ai = widget.aiConfig;
    if (ai == null) return null;
    return ListenableBuilder(
      listenable: ai,
      builder: (context, _) {
        final preset = ai.config.preset;
        final current = ai.config.model.trim();
        final models = <String>[
          for (final m in preset.models)
            if (m.trim().isNotEmpty) m,
        ];
        if (current.isNotEmpty && !models.contains(current)) {
          models.insert(0, current);
        }
        if (models.isEmpty) return const SizedBox.shrink();
        return SimpleMenuButton(
          key: const ValueKey('chat-model-switcher'),
          // 紧凑小字 + 短名：把顶栏空间让给对话题目；点开仍是完整模型目录。
          label: current.isEmpty ? s.aiModelUnselected : shortModelLabel(current),
          compact: true,
          maxLabelWidth: 72,
          icon: Icons.expand_more,
          contentDescription: current.isEmpty
              ? s.aiModelTitle
              : '${s.aiModelTitle} $current',
          items: [
            for (final m in models)
              SimpleMenuItem(title: m, selected: m == current),
          ],
          onItemSelected: (index, _) {
            final picked = models[index];
            if (picked != current) ai.setModel(picked);
          },
        );
      },
    );
  }

  Future<void> _importDocument() async {
    if (widget.controller.busy) return;
    final s = DayGetStrings.of(context);
    final picker = widget.documentPicker ?? const MethodChannelDocumentPicker();
    PickedDocument? picked;
    try {
      picked = await picker.pick();
    } on DocumentPickerUnavailable {
      if (mounted) widget.controller.addSystemMessage(s.pickerUnavailable);
      return;
    } catch (_) {
      if (mounted) widget.controller.addSystemMessage(s.pickerOpenFailed);
      return;
    }
    if (picked == null || !mounted) return; // 用户取消
    final outcome = DocumentImporter.importBytes(
      name: picked.name,
      bytes: picked.bytes,
      strings: s,
    );
    if (!mounted) return;
    if (!outcome.ok) {
      widget.controller.addSystemMessage(outcome.error!);
      return;
    }
    widget.controller.addDocument(outcome.document!);
  }


  /// 从标注清单跳回原文并展开对应标注（供导航外壳调用）。
  void jumpToAnnotation(String messageId, String annotationId) {
    if (!mounted) return;
    setState(() {
      _focusMessageId = messageId;
      _focusAnnotationId = annotationId;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollToMessage(messageId);
    });
  }

  Future<void> _scrollToMessage(String messageId) async {
    final targetContext = _messageKeys[messageId]?.currentContext;
    if (targetContext == null) return;
    await Scrollable.ensureVisible(
      targetContext,
      alignment: 0.04,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = KitStringsScope.of(context);
    final s = DayGetStrings.of(context);
    return Scaffold(
      body: ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) {
          final messages = widget.controller.messages;
          // 正在朗读的回答已不在当前对话里（切了对话 / 被截断）：自动停。
          final speakingId = _tts.state.itemId;
          if (speakingId != null &&
              !messages.any((m) => m.id == speakingId)) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && _tts.isSpeakingItem(speakingId)) {
                unawaited(_tts.stop());
              }
            });
          }
          final availability = widget.availability.current;
          final showBanner = !availability.isAvailable;
          final busy = widget.controller.busy;
          // 顶栏：侧栏入口（对话历史）+ 对话题目 + 新建对话图标 + 紧凑模型
          // 选择（短名小字，点开快速切换已配置模型）。题目取首问或已存标题，
          // 空对话显示「新对话」占位；超长由页头单行省略号截断，不挤两侧按钮。
          return Column(
            children: [
              Header(
                title: widget.controller.currentConversationTitle,
                leading1: dayGetSidebarButton(context),
                action1: IconButton(
                  key: const ValueKey('chat-new-conversation-button'),
                  onPressed: busy ? null : _newConversation,
                  icon: Icon(themedIcon(context, Icons.add_comment_outlined)),
                  tooltip: s.newChatAction,
                ),
                action2: _buildModelSwitcher(context, s),
              ),
              if (widget.controller.loadFailed)
                Padding(
                  padding: themedInsets(
                    context,
                    const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  ),
                  child: AppNotice(
                    message: s.storageLoadFailed,
                    severity: NoticeSeverity.warning,
                  ),
                ),
              if (showBanner)
                Padding(
                  padding: themedInsets(
                    context,
                    const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AppNotice(
                        message:
                            availability.reason ==
                                AiAvailabilityReason.notConfigured
                            ? s.aiSetupSteps
                            : strings.aiUnavailableMessage(
                                availability.reason,
                              ),
                        severity:
                            availability.reason ==
                                AiAvailabilityReason.notConfigured
                            ? NoticeSeverity.warning
                            : NoticeSeverity.info,
                      ),
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: TextActionButton(
                          key: const ValueKey('chat-open-ai-settings'),
                          text: s.aiGoToSettings,
                          onPressed: _openAiSettings,
                        ),
                      ),
                    ],
                  ),
                ),
              Expanded(
                child: messages.isEmpty
                    ? ChatEmptyState(
                        busy: busy,
                        questioning: _questioning,
                        onAsk: _sendExampleQuestion,
                        onAskPreset: _sendPreset,
                        onQuestioningChanged: _setQuestioning,
                      )
                    : NotificationListener<ScrollStartNotification>(
                        // 用户拖动滚动时取消文本选区与选区菜单（失焦收起选区）；
                        // 程序性滚动（键盘弹起把光标滚入视野）不算，别把刚选的字清掉。
                        onNotification: (notification) {
                          if (notification.dragDetails != null) {
                            FocusManager.instance.primaryFocus?.unfocus();
                          }
                          return false;
                        },
                        child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        // 点消息区空白取消文本选区（失焦会触发已选回答折叠选区）。
                        onTap: () =>
                            FocusManager.instance.primaryFocus?.unfocus(),
                        child: SingleChildScrollView(
                          controller: _scroll,
                          // 提问中额外留底部滚动余量：保证任意划选句都能滚到
                          // 提问框上方可见区居中，不被键盘/浮层切掉下半截。
                          padding: themedInsets(
                            context,
                            EdgeInsets.fromLTRB(
                              16,
                              8,
                              16,
                              _questioning ? 320 : 12,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (final message in messages)
                                Padding(
                                  key: _messageKeys.putIfAbsent(
                                    message.id,
                                    GlobalKey.new,
                                  ),
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: ChatBubble(
                                    key: ValueKey('msg-${message.id}'),
                                    message: message,
                                    controller: widget.controller,
                                    focusAnnotationId:
                                        message.id == _focusMessageId
                                        ? _focusAnnotationId
                                        : null,
                                    onContinueAsk: _continueAsk,
                                    onQuestioningChanged: _setQuestioning,
                                    editing:
                                        _editingMessageId == message.id,
                                    copied: _copiedMessageId == message.id,
                                    speaking: _tts.isSpeakingItem(message.id),
                                    onStartEdit: () => _startEdit(message),
                                    onCancelEdit: _cancelEdit,
                                    onSaveEdit: (text) => unawaited(
                                      _saveEdit(message, text),
                                    ),
                                    onCopy: () =>
                                        unawaited(_copyAnswer(message)),
                                    onRegenerate: () =>
                                        unawaited(_regenerate(message)),
                                    onToggleSpeak: () =>
                                        unawaited(_toggleSpeak(message)),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      ),
              ),
              if (widget.controller.activeDocument() != null)
                Padding(
                  padding: themedInsets(
                    context,
                    const EdgeInsets.fromLTRB(16, 0, 16, 4),
                  ),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: InputChip(
                      key: const ValueKey('active-reference-chip'),
                      avatar: const Icon(Icons.description_outlined, size: 16),
                      label: Text(
                        s.referenceMaterialDetail(
                          widget.controller.activeDocument()!.attachmentName ??
                              s.referenceMaterialLabel,
                          // 与已发送卡片同一口径（DocumentImporter.charCount）：
                          // 不含换行符的码点数，同一文件任何位置数字一致。
                          DocumentImporter.charCount(
                            widget.controller.activeDocument()!.text,
                          ),
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      deleteIcon: const Icon(Icons.close, size: 16),
                      deleteButtonTooltipMessage: s.removeReferenceMaterial,
                      onDeleted: busy
                          ? null
                          : widget.controller.removeActiveDocument,
                    ),
                  ),
                ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: ComposerField(
                          value: _input.text,
                          controller: _input,
                          onValueChange: (_) {},
                          placeholder: s.composerPlaceholder,
                          showMic: false,
                          onMicTap: () {},
                          micContentDescription: s.composerPlaceholder,
                          onSubmit: busy ? null : _send,
                          leading: IconButton(
                            key: const ValueKey('composer-attach-button'),
                            onPressed: busy ? null : _importDocument,
                            tooltip: s.importFileTooltip,
                            icon: Icon(
                              Icons.attach_file,
                              size: 20,
                              color: KitTheme.of(
                                context,
                              ).colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                      SizedBox(width: themedSpace(context, 8)),
                      if (busy)
                        FilledIconButton(
                          key: const ValueKey('stop-generating-button'),
                          icon: Icons.stop,
                          tooltip: s.stopGenerating,
                          onPressed: widget.controller.stopGenerating,
                        )
                      else
                        FilledIconButton(
                          icon: Icons.arrow_upward,
                          tooltip: strings.send,
                          onPressed: _send,
                        ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
