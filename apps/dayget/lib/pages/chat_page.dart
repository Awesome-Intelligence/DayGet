import 'dart:async';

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
        NoticeSeverity,
        TextActionButton,
        showAppNotice,
        themedIcon,
        themedInsets,
        themedSpace;
import 'package:kit_agent/kit_agent.dart'
    show AiAvailabilityController, AiAvailabilityReason, AiConsentController;
import 'package:material_ui/material_ui.dart';

import '../chat/conversation_controller.dart';
import '../chat/document_import.dart';
import '../chat/document_picker.dart';
import '../i18n/dayget_strings.dart';
import '../shell/dayget_shell_scope.dart';
import '../widgets/annotation_composer.dart';
import '../widgets/chat_bubbles.dart';
import '../widgets/chat_empty_state.dart';
import '../widgets/shell_controls.dart';
import 'annotation_list_page.dart';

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
  });

  final ConversationController controller;
  final AiConsentController consent;
  final AiAvailabilityController availability;

  /// 文件选择器；null 用平台通道实现。
  final DocumentPicker? documentPicker;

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

  @override
  void initState() {
    super.initState();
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
  }

  @override
  void dispose() {
    widget.availability.removeListener(_handleAvailabilityChanged);
    _consentSub?.cancel();
    _scroll.dispose();
    _input.dispose();
    super.dispose();
  }

  void _handleAvailabilityChanged() {
    if (mounted) setState(() {});
  }

  /// 首次使用 AI 前的同意弹窗：说明内容会发给 AI 服务。
  Future<void> _presentConsentDialog() async {
    if (_consentDialogOpen || !mounted) return;
    _consentDialogOpen = true;
    final s = DayGetStrings.of(context);
    final agreed = await ConfirmDialog.show(
      context,
      title: s.consentTitle,
      message: s.consentMessage,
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
  /// 供顶栏导入按钮与侧边栏「导入」入口共用。
  Future<void> importDocument() => _importDocument();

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

  void _micNotReady() {
    showAppNotice(context, message: DayGetStrings.of(context).micNotReady);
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

  Future<void> _openAnnotationList() async {
    final shell = DayGetShellScope.maybeOf(context);
    if (shell != null) {
      shell.onSelect(DayGetSection.annotations);
      return;
    }
    final target = await Navigator.of(context).push<AnnotationJumpTarget>(
      MaterialPageRoute<AnnotationJumpTarget>(
        builder: (_) => AnnotationListPage(controller: widget.controller),
      ),
    );
    if (!mounted || target == null) return;
    jumpToAnnotation(target.messageId, target.annotationId);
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
    final tokens = KitTheme.of(context);
    final strings = KitStringsScope.of(context);
    final s = DayGetStrings.of(context);
    final sidebar = dayGetSidebarButton(context);
    final back = dayGetBackButton(
      context,
      onPopFallback: () => Navigator.of(context).maybePop(),
    );
    return Scaffold(
      body: ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) {
          final messages = widget.controller.messages;
          final availability = widget.availability.current;
          final showBanner = !availability.isAvailable;
          final busy = widget.controller.busy;
          final hasAnnotations = widget.controller.hasAnyAnnotation;
          // 第一屏顶部只留「导入（带文字）」：底部导航已有全套入口，
          // 不再重复摆侧边栏/返回图标；提问状态下顶部收敛，避免抢注意力。
          final firstScreen = messages.isEmpty;
          final showLeading = !firstScreen && !_questioning;
          final showActions = !_questioning;
          return Column(
            children: [
              Header(
                title: s.chatTitle,
                leading1: showLeading ? (sidebar ?? back) : null,
                leading2: showLeading && sidebar != null ? back : null,
                action1: showActions
                    ? TextActionButton(
                        key: const ValueKey('import-file-button'),
                        text: s.importFileShort,
                        icon: Icons.attach_file,
                        enabled: !busy,
                        onPressed: _importDocument,
                      )
                    : null,
                action2: showActions && hasAnnotations
                    ? IconButton(
                        key: const ValueKey('open-annotation-list'),
                        onPressed: busy ? null : _openAnnotationList,
                        icon: Icon(
                          themedIcon(context, Icons.bookmarks_outlined),
                        ),
                        tooltip: s.annotationListTitle,
                      )
                    : null,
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
                        message: strings.aiUnavailableMessage(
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
                    : GestureDetector(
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
                                  ),
                                ),
                            ],
                          ),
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
                          onMicTap: _micNotReady,
                          micContentDescription: s.micDescription,
                          onSubmit: busy ? null : _send,
                        ),
                      ),
                      SizedBox(width: themedSpace(context, 8)),
                      FilledIconButton(
                        icon: Icons.arrow_upward,
                        tooltip: strings.send,
                        enabled: !busy,
                        onPressed: _send,
                      ),
                      if (busy) ...[
                        SizedBox(width: themedSpace(context, 8)),
                        SizedBox(
                          width: 16,
                          height: 16,
                          // ui:allow-raw: 输入栏内联 16pt 小转圈，kit LoadingIndicator 为 48
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: tokens.colorScheme.primary,
                          ),
                        ),
                      ],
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
