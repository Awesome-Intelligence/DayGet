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
        themedIcon,
        themedInsets,
        themedSpace;
import 'package:kit_agent/kit_agent.dart' show AiAvailabilityReason;
import 'package:material_ui/material_ui.dart';

import '../chat/ai_gate.dart';
import '../chat/conversation_controller.dart';
import '../chat/document_import.dart';
import '../chat/document_picker.dart';
import '../widgets/chat_bubbles.dart';

/// 对话页：输入发送 → kit-agent 流式回复 → 历史落盘恢复。
///
/// 降级走底座口径：入口始终展示；AI 未配置 / 用户关闭 / 未同意时明确提示，
/// 不崩溃、不假装回复。标注与批问在 checkpoint 2 接入 [ChatBubble]。
class ChatPage extends StatefulWidget {
  const ChatPage({
    super.key,
    required this.controller,
    required this.consent,
    required this.availability,
    this.documentPicker,
  });

  final ConversationController controller;
  final DayGetAiConsentController consent;
  final DayGetAiAvailability availability;

  /// 文件选择器；null 用平台通道实现。
  final DocumentPicker? documentPicker;

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final TextEditingController _input = TextEditingController();
  StreamSubscription<bool>? _consentSub;
  bool _consentDialogOpen = false;

  @override
  void initState() {
    super.initState();
    unawaited(widget.controller.load());
    unawaited(widget.consent.load());
    _consentSub = widget.consent.gate.presentationStream.listen((presented) {
      if (presented && mounted) unawaited(_presentConsentDialog());
    });
  }

  @override
  void dispose() {
    _consentSub?.cancel();
    _input.dispose();
    super.dispose();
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

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || widget.controller.busy) return;

    var availability = widget.availability.current;
    if (availability.reason == AiAvailabilityReason.consentRequired) {
      final agreed = await widget.consent.ensureConsent();
      if (!mounted) return;
      if (!agreed) {
        _showUnavailable(AiAvailabilityReason.consentRequired);
        return;
      }
      availability = widget.availability.current;
    }
    if (!availability.isAvailable) {
      _showUnavailable(availability.reason);
      return;
    }
    _input.clear();
    await widget.controller.send(text);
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
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('语音输入暂未接入')));
  }

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    final strings = KitStringsScope.of(context);
    return Scaffold(
      body: ListenableBuilder(
        listenable: Listenable.merge([
          widget.controller,
          widget.availability,
        ]),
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
                    ? _EmptyChat(busy: busy)
                    : GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        // 点消息区空白取消文本选区（失焦会触发已选回答折叠选区）。
                        onTap: () =>
                            FocusManager.instance.primaryFocus?.unfocus(),
                        child: ListView.builder(
                          padding: themedInsets(
                            context,
                            const EdgeInsets.fromLTRB(16, 8, 16, 12),
                          ),
                          itemCount: messages.length,
                          itemBuilder: (context, index) => Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: ChatBubble(
                              key: ValueKey('msg-${messages[index].id}'),
                              message: messages[index],
                              controller: widget.controller,
                            ),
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

class _EmptyChat extends StatelessWidget {
  const _EmptyChat({required this.busy});

  final bool busy;

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    return Center(
      child: Padding(
        padding: themedInsets(context, const EdgeInsets.symmetric(horizontal: 32)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              themedIcon(context, Icons.chat_bubble_outline),
              size: 40,
              color: tokens.colorScheme.onSurfaceVariant,
            ),
            SizedBox(height: themedSpace(context, 12)),
            Text(
              busy ? 'AI 正在思考…' : '开始和 AI 对话吧',
              textAlign: TextAlign.center,
              style: tokens.textTheme.titleMedium,
            ),
            SizedBox(height: themedSpace(context, 6)),
            Text(
              '问一个学习问题，或导入 txt / md 资料一起提问',
              textAlign: TextAlign.center,
              style: tokens.textTheme.bodyMedium?.copyWith(
                color: tokens.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
