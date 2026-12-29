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
        showAppNotice,
        themedIcon,
        themedInsets,
        themedSpace;
import 'package:kit_agent/kit_agent.dart'
    show
        AiAvailabilityController,
        AiAvailabilityReason,
        AiConsentController;
import 'package:material_ui/material_ui.dart';

import '../chat/annotation.dart';
import '../chat/answer_document.dart';
import '../chat/conversation_controller.dart';
import '../chat/conversation_message.dart';
import '../chat/document_import.dart';
import '../chat/document_picker.dart';
import '../widgets/annotation_composer.dart';
import '../widgets/annotatable_text.dart';
import '../widgets/chat_bubbles.dart';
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
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final TextEditingController _input = TextEditingController();
  final ScrollController _scroll = ScrollController();
  final Map<String, GlobalKey> _messageKeys = <String, GlobalKey>{};
  StreamSubscription<bool>? _consentSub;
  bool _consentDialogOpen = false;
  String? _focusMessageId;
  String? _focusAnnotationId;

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
    final agreed = await ConfirmDialog.show(
      context,
      title: '使用 AI 前请确认',
      message: '你在对话里输入的内容会发送给 AI 服务，用于生成回复。'
          '拒绝后仅 AI 对话不可用，本地记录照常保留。',
      confirmText: '同意',
      dismissText: '拒绝',
    );
    _consentDialogOpen = false;
    if (!mounted) return;
    widget.consent.resolve(agreed);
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
    final q = question.trim();
    final prompt = q.isEmpty ? '请解释这句话：「$quote」' : '关于「$quote」：$q';
    if (!await _ensureAiAvailable()) return;
    if (!mounted) return;
    await widget.controller.send(prompt);
  }

  /// 导入 txt / md 文件为对话上下文（PDF 等不支持的格式明确提示，不假装成功）。
  Future<void> _importDocument() async {
    if (widget.controller.busy) return;
    final picker = widget.documentPicker ?? const MethodChannelDocumentPicker();
    PickedDocument? picked;
    try {
      picked = await picker.pick();
    } on DocumentPickerUnavailable {
      if (mounted) widget.controller.addSystemMessage('当前环境不支持选择文件');
      return;
    } catch (_) {
      if (mounted) widget.controller.addSystemMessage('无法打开文件选择器，请稍后重试');
      return;
    }
    if (picked == null || !mounted) return; // 用户取消
    final outcome = DocumentImporter.importBytes(
      name: picked.name,
      bytes: picked.bytes,
    );
    if (!mounted) return;
    if (!outcome.ok) {
      widget.controller.addSystemMessage(outcome.error!);
      return;
    }
    widget.controller.addDocument(outcome.document!);
  }

  void _micNotReady() {
    showAppNotice(context, message: '语音输入暂未接入');
  }

  Future<void> _openAnnotationList() async {
    final target = await Navigator.of(context).push<AnnotationJumpTarget>(
      MaterialPageRoute<AnnotationJumpTarget>(
        builder: (_) => AnnotationListPage(controller: widget.controller),
      ),
    );
    if (!mounted || target == null) return;
    setState(() {
      _focusMessageId = target.messageId;
      _focusAnnotationId = target.annotationId;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollToMessage(target.messageId);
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
    final tokens = KitTheme.of(context);
    final strings = KitStringsScope.of(context);
    return Scaffold(
      body: ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) {
          final messages = widget.controller.messages;
          final availability = widget.availability.current;
          final showBanner = !availability.isAvailable &&
              availability.reason != AiAvailabilityReason.consentRequired;
          final busy = widget.controller.busy;
          return Column(
            children: [
              Header(
                title: 'AI 对话',
                leading1: IconButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: Icon(themedIcon(context, Icons.arrow_back)),
                  tooltip: strings.back,
                ),
                action1: IconButton(
                  onPressed: busy ? null : _importDocument,
                  icon: Icon(themedIcon(context, Icons.attach_file)),
                  tooltip: '导入文件',
                ),
                action2: IconButton(
                  key: const ValueKey('open-annotation-list'),
                  onPressed: busy ? null : _openAnnotationList,
                  icon: Icon(themedIcon(context, Icons.bookmarks_outlined)),
                  tooltip: '标注清单',
                ),
              ),
              if (showBanner)
                Padding(
                  padding: themedInsets(
                    context,
                    const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  ),
                  child: AppNotice(
                    message: strings.aiUnavailableMessage(availability.reason),
                    severity: availability.reason ==
                            AiAvailabilityReason.notConfigured
                        ? NoticeSeverity.warning
                        : NoticeSeverity.info,
                  ),
                ),
              Expanded(
                child: messages.isEmpty
                    ? _EmptyChat(busy: busy, onAsk: _sendExampleQuestion)
                    : GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        // 点消息区空白取消文本选区（失焦会触发已选回答折叠选区）。
                        onTap: () =>
                            FocusManager.instance.primaryFocus?.unfocus(),
                        child: SingleChildScrollView(
                          controller: _scroll,
                          padding: themedInsets(
                            context,
                            const EdgeInsets.fromLTRB(16, 8, 16, 12),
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
                          placeholder: '说点什么…',
                          onMicTap: _micNotReady,
                          micContentDescription: '语音输入',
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

/// 示例回答（第一屏空状态的可动手示例）：一段学习类回答，其中一句话
/// 已划线高亮并挂了一条批问与简短回答；用户可在示例上真划一句弹提问框。
const String exampleAnswerMarkdown =
    '光合作用是绿色植物利用光能，把二氧化碳和水合成有机物并释放氧气的过程。\n\n'
    '**叶绿体**是完成这一过程的场所，它含有的叶绿素能吸收光能。\n\n'
    '这一过程把光能转变成化学能储存在有机物中，是大多数生物能量和氧气的来源。';
const String exampleHighlightSentence = '叶绿体是完成这一过程的场所，它含有的叶绿素能吸收光能。';
const String exampleQuestion = '叶绿体在光合作用里起什么作用？';
const String exampleAnswerShort = '叶绿体是光合作用的场所，里面的叶绿素能吸收光能。';

class _EmptyChat extends StatelessWidget {
  const _EmptyChat({required this.busy, required this.onAsk});

  final bool busy;
  final Future<void> Function(String quote, String question) onAsk;

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    return SingleChildScrollView(
      padding: themedInsets(
        context,
        const EdgeInsets.fromLTRB(16, 12, 16, 16),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            busy ? 'AI 正在思考…' : '开始和 AI 对话吧',
            textAlign: TextAlign.center,
            style: tokens.textTheme.titleMedium,
          ),
          SizedBox(height: themedSpace(context, 6)),
          Text(
            '划线提问，把 AI 回答学懂',
            textAlign: TextAlign.center,
            style: tokens.textTheme.bodyMedium?.copyWith(
              color: tokens.colorScheme.onSurfaceVariant,
            ),
          ),
          SizedBox(height: themedSpace(context, 16)),
          _ExampleAnswer(onAsk: onAsk),
        ],
      ),
    );
  }
}

class _ExampleAnswer extends StatefulWidget {
  const _ExampleAnswer({required this.onAsk});

  final Future<void> Function(String quote, String question) onAsk;

  @override
  State<_ExampleAnswer> createState() => _ExampleAnswerState();
}

class _ExampleAnswerState extends State<_ExampleAnswer> {
  final GlobalKey<AnnotatableTextState> _textKey =
      GlobalKey<AnnotatableTextState>();
  late final AnswerDocument _document;
  late final Annotation _annotation;
  late final ConversationMessage _message;
  AnnotationRange? _pendingRange;
  bool _composerOpen = false;
  bool _demoExpanded = true;

  @override
  void initState() {
    super.initState();
    _document = AnswerDocument.parse(
      exampleAnswerMarkdown,
      messageId: 'example',
    );
    final start = _document.plainText.indexOf(exampleHighlightSentence);
    final end = start + exampleHighlightSentence.length;
    _annotation = Annotation.create(
      id: 'example-a1',
      messageId: 'example',
      documentText: _document.plainText,
      start: start,
      end: end,
      question: exampleQuestion,
    ).withAnswer('example-ans');
    _message = ConversationMessage(
      id: 'example',
      seq: 0,
      role: MessageRole.assistant,
      text: exampleAnswerMarkdown,
      document: _document,
      annotations: [_annotation],
      answers: const [
        AnnotationAnswer(id: 'example-ans', text: exampleAnswerShort),
      ],
    );
  }

  Future<void> _openComposer(AnnotationRange range) async {
    if (_composerOpen || !mounted) return;
    final text = _document.plainText;
    if (!range.isValid || range.start < 0 || range.end > text.length) return;
    _composerOpen = true;
    setState(() => _pendingRange = range);
    final textContext = _textKey.currentContext;
    if (textContext != null) {
      await Scrollable.ensureVisible(
        textContext,
        alignment: 0.04,
        duration: const Duration(milliseconds: 180),
      );
    }
    if (!mounted) {
      _composerOpen = false;
      return;
    }
    final quote = text.substring(range.start, range.end);
    final result = await showAnnotationComposer(
      context,
      quote: quote,
      allowHighlightOnly: false,
    );
    if (!mounted) {
      _composerOpen = false;
      return;
    }
    _composerOpen = false;
    setState(() => _pendingRange = null);
    _textKey.currentState?.clearSelection();
    if (result == null) return;
    switch (result.action) {
      case AnnotationComposerAction.cancel:
        return;
      case AnnotationComposerAction.reselect:
        showAppNotice(context, message: '请在示例上重新划选要引用的句子');
        return;
      case AnnotationComposerAction.highlightOnly:
        return;
      case AnnotationComposerAction.ask:
        await widget.onAsk(quote, result.question ?? '');
        return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    final scheme = tokens.colorScheme;
    return Container(
      key: const ValueKey('example-answer'),
      padding: themedInsets(
        context,
        const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      ),
      decoration: BoxDecoration(
        color: tokens.extras.surfaceVariant,
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(22),
          topRight: Radius.circular(22),
          bottomLeft: Radius.circular(6),
          bottomRight: Radius.circular(22),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.lightbulb_outline,
                size: 16,
                color: scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Text(
                '示例回答',
                style: tokens.textTheme.labelMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          SizedBox(height: themedSpace(context, 8)),
          AnnotatableText(
            key: _textKey,
            document: _document,
            annotations: [_annotation],
            annotationNumbers: const {'example-a1': 1},
            pendingRange: _pendingRange,
            onSelectionSettled: (range) => unawaited(_openComposer(range)),
            onAskRequested: (range) => unawaited(_openComposer(range)),
            onAnnotationTap: (_) =>
                setState(() => _demoExpanded = !_demoExpanded),
          ),
          SizedBox(height: themedSpace(context, 10)),
          Row(
            children: [
              Icon(Icons.touch_app_outlined, size: 16, color: scheme.primary),
              const SizedBox(width: 6),
              Text(
                '试试划一下这句话',
                style: tokens.textTheme.labelMedium?.copyWith(
                  color: scheme.primary,
                ),
              ),
            ],
          ),
          if (_demoExpanded) ...[
            SizedBox(height: themedSpace(context, 8)),
            Container(
              key: const ValueKey('example-badge'),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: scheme.primary.withValues(
                  alpha: tokens.isDark ? 0.18 : 0.08,
                ),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        circledNumber(1),
                        style: tokens.textTheme.bodyMedium?.copyWith(
                          color: scheme.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          exampleQuestion,
                          style: tokens.textTheme.labelMedium?.copyWith(
                            color: scheme.onSurface,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.check_circle,
                        size: 14,
                        color: scheme.primary,
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _message.answerFor(_annotation)?.text ?? exampleAnswerShort,
                    style: tokens.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
