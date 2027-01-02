import 'package:kit/kit_ui.dart'
    show
        AppNotice,
        Header,
        KitMessageAction,
        KitMessageActionBar,
        KitMessageEditField,
        KitStringsScope,
        KitTheme,
        NoticeSeverity,
        SmallSecondaryButton,
        themedIcon,
        themedInsets,
        themedSpace;
import 'package:material_ui/material_ui.dart';

import '../chat/conversation_controller.dart';
import '../chat/conversation_message.dart';
import '../chat/document_import.dart';
import '../i18n/dayget_strings.dart';
import 'annotated_answer.dart';

/// 一条对话消息的气泡。
///
/// 用户靠右（强调色实心气泡）、助手靠左（浅灰气泡）、系统与错误整行铺开。
/// 助手消息完成后的连续文本 / 标注 / 批问由 [AnnotatedAnswer] 承载。
class ChatBubble extends StatelessWidget {
  const ChatBubble({
    super.key,
    required this.message,
    this.controller,
    this.focusAnnotationId,
    this.onContinueAsk,
    this.onQuestioningChanged,
    this.editing = false,
    this.copied = false,
    this.speaking = false,
    this.onStartEdit,
    this.onCancelEdit,
    this.onSaveEdit,
    this.onCopy,
    this.onRegenerate,
    this.onToggleSpeak,
  });

  final ConversationMessage message;

  /// 完整助手回答需要它做标注/批问（流式阶段与用户消息可空）。
  final ConversationController? controller;

  /// 从标注清单跳回时要展开的标注 id。
  final String? focusAnnotationId;

  /// 就近展开卡片底部「继续问这句」追问入口。
  final Future<void> Function(String quote)? onContinueAsk;

  /// 提问框开关状态（对话页据此收敛顶部导航）。
  final ValueChanged<bool>? onQuestioningChanged;

  /// 用户提问是否正处于编辑态。
  final bool editing;

  /// 本条回答刚复制成功（短暂对勾反馈态）。
  final bool copied;

  /// 本条回答正在朗读（停止图标 + 状态文案）。
  final bool speaking;

  final VoidCallback? onStartEdit;
  final VoidCallback? onCancelEdit;
  final ValueChanged<String>? onSaveEdit;
  final VoidCallback? onCopy;
  final VoidCallback? onRegenerate;
  final VoidCallback? onToggleSpeak;

  /// 已完成回答下方的整答操作行：复制整答 / 重新生成 / 朗读。
  /// 流式生成中（未完成）不渲染；生成出错的消息只给重新生成。
  Widget _answerActions(BuildContext context, DayGetStrings s, bool busy) {
    final caption = copied
        ? s.copiedFeedback
        : speaking
        ? s.speakingIndicator
        : null;
    return _ActionRowWithStatus(
      statusKey: ValueKey('message-action-status-${message.id}'),
      actions: [
        KitMessageAction(
          id: 'copy',
          key: ValueKey('msg-copy-${message.id}'),
          label: copied ? s.copiedFeedback : s.copyAnswerAction,
          icon: copied ? Icons.check : Icons.content_copy_outlined,
          active: copied,
          onPressed: onCopy,
        ),
        KitMessageAction(
          id: 'regenerate',
          key: ValueKey('msg-regenerate-${message.id}'),
          label: s.regenerateAction,
          icon: Icons.refresh,
          enabled: !busy,
          onPressed: onRegenerate,
        ),
        KitMessageAction(
          id: 'speak',
          key: ValueKey('msg-speak-${message.id}'),
          label: speaking ? s.stopAloudAction : s.readAloudAction,
          icon: speaking
              ? Icons.stop_circle_outlined
              : Icons.volume_up_outlined,
          active: speaking,
          onPressed: onToggleSpeak,
        ),
      ],
      caption: caption,
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    final s = DayGetStrings.of(context);
    switch (message.role) {
      case MessageRole.user:
        final busy = controller?.busy ?? false;
        if (editing) {
          return Align(
            alignment: AlignmentDirectional.centerEnd,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: KitMessageEditField(
                key: ValueKey('edit-field-${message.id}'),
                initialText: message.text,
                cancelLabel: s.editCancelAction,
                saveLabel: s.editSaveAction,
                hint: s.editQuestionHint,
                enabled: !busy,
                busy: busy,
                onCancel: onCancelEdit ?? () {},
                onSave: (text) => onSaveEdit?.call(text),
              ),
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            _Bubble(
              container: tokens.colorScheme.primary,
              alignEnd: true,
              child: Text(
                message.text,
                style: tokens.textTheme.bodyLarge?.copyWith(
                  color: tokens.colorScheme.onPrimary,
                ),
              ),
            ),
            if (controller != null)
              KitMessageActionBar(
                actions: [
                  KitMessageAction(
                    id: 'edit',
                    key: ValueKey('msg-edit-${message.id}'),
                    label: s.editQuestionAction,
                    icon: Icons.edit_outlined,
                    enabled: !busy,
                    onPressed: onStartEdit,
                  ),
                ],
              ),
          ],
        );
      case MessageRole.assistant:
        final busy = controller?.busy ?? false;
        if (message.annotatable && controller != null) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnnotatedAnswer(
                message: message,
                controller: controller!,
                focusAnnotationId: focusAnnotationId,
                onContinueAsk: onContinueAsk,
                onQuestioningChanged: onQuestioningChanged,
              ),
              _answerActions(context, s, busy),
            ],
          );
        }
        final bubble = _Bubble(
          container: tokens.extras.surfaceVariant,
          alignEnd: false,
          child: Text(
            message.text,
            style: tokens.textTheme.bodyLarge?.copyWith(
              color: tokens.colorScheme.onSurface,
            ),
          ),
        );
        if (!message.complete || controller == null) return bubble;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [bubble, _answerActions(context, s, busy)],
        );
      case MessageRole.system:
        return Text(
          message.text,
          style: tokens.textTheme.bodySmall?.copyWith(
            color: tokens.colorScheme.onSurfaceVariant,
          ),
        );
      case MessageRole.error:
        final busy = controller?.busy ?? false;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppNotice(message: message.text, severity: NoticeSeverity.error),
            if (controller != null)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: KitMessageActionBar(
                  actions: [
                    KitMessageAction(
                      id: 'regenerate',
                      key: ValueKey('msg-regenerate-${message.id}'),
                      label: s.regenerateAction,
                      icon: Icons.refresh,
                      enabled: !busy,
                      onPressed: onRegenerate,
                    ),
                  ],
                ),
              ),
          ],
        );
      case MessageRole.document:
        return DocumentMessageCard(message: message);
    }
  }
}

/// 操作行 + 短暂状态文案（已复制 / 正在朗读…）：图标 + 文字双保险，
/// 不弹窗打断。
class _ActionRowWithStatus extends StatelessWidget {
  const _ActionRowWithStatus({
    required this.actions,
    required this.statusKey,
    this.caption,
  });

  final List<KitMessageAction> actions;
  final Key statusKey;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        KitMessageActionBar(actions: actions),
        if (caption != null)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 2, end: 6),
            child: Text(
              caption!,
              key: statusKey,
              style: tokens.textTheme.labelSmall?.copyWith(
                color: tokens.colorScheme.primary,
              ),
            ),
          ),
      ],
    );
  }
}

/// 导入文档的上下文卡片：文件名 + 格式/字数（或截断提示）+ 预览，点开看全文。
class DocumentMessageCard extends StatelessWidget {
  const DocumentMessageCard({super.key, required this.message});

  final ConversationMessage message;

  void _open(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _DocumentViewPage(message: message),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    final scheme = tokens.colorScheme;
    final s = DayGetStrings.of(context);
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Material(
          color: tokens.extras.surfaceVariant,
          borderRadius: tokens.shapes.medium,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: ValueKey('document-card-${message.id}'),
            onTap: () => _open(context),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.description_outlined,
                    size: 24,
                    color: scheme.primary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          message.attachmentName ?? s.importDocumentLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tokens.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          message.attachmentNote ??
                              DocumentImporter.metaLine(
                                s,
                                message.attachmentFormat,
                                message.text,
                              ),
                          style: tokens.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          message.text,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: tokens.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 导入文档全文页（替代旧弹窗：整页可滚动看全文，返回/关闭回对话）。
class _DocumentViewPage extends StatelessWidget {
  const _DocumentViewPage({required this.message});

  final ConversationMessage message;

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    final strings = KitStringsScope.of(context);
    final s = DayGetStrings.of(context);
    return Scaffold(
      body: Column(
        children: [
          Header(
            title: message.attachmentName ?? s.importDocumentLabel,
            leading1: IconButton(
              onPressed: () => Navigator.of(context).maybePop(),
              icon: Icon(themedIcon(context, Icons.arrow_back)),
              tooltip: strings.back,
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: themedInsets(
                context,
                const EdgeInsets.fromLTRB(16, 8, 16, 16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (message.attachmentNote != null) ...[
                    Text(
                      message.attachmentNote!,
                      style: tokens.textTheme.bodySmall?.copyWith(
                        color: tokens.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    SizedBox(height: themedSpace(context, 10)),
                  ] else ...[
                    Text(
                      DocumentImporter.metaLine(
                        s,
                        message.attachmentFormat,
                        message.text,
                      ),
                      key: const ValueKey('document-view-meta'),
                      style: tokens.textTheme.bodySmall?.copyWith(
                        color: tokens.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    SizedBox(height: themedSpace(context, 10)),
                  ],
                  Text(message.text, style: tokens.textTheme.bodyMedium),
                  SizedBox(height: themedSpace(context, 16)),
                  Align(
                    alignment: Alignment.centerRight,
                    child: SmallSecondaryButton(
                      text: strings.close,
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.container,
    required this.alignEnd,
    required this.child,
  });

  final Color container;
  final bool alignEnd;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: alignEnd ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        padding: themedInsets(
          context,
          const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        ),
        decoration: BoxDecoration(
          color: container,
          borderRadius: alignEnd
              ? const BorderRadius.only(
                  topLeft: Radius.circular(22),
                  topRight: Radius.circular(22),
                  bottomLeft: Radius.circular(22),
                  bottomRight: Radius.circular(6),
                )
              : const BorderRadius.only(
                  topLeft: Radius.circular(22),
                  topRight: Radius.circular(22),
                  bottomLeft: Radius.circular(6),
                  bottomRight: Radius.circular(22),
                ),
        ),
        child: child,
      ),
    );
  }
}
