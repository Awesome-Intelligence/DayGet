import 'package:kit/kit_ui.dart'
    show AppNotice, KitTheme, NoticeSeverity, themedInsets;
import 'package:material_ui/material_ui.dart';

import '../chat/conversation_controller.dart';
import '../chat/conversation_message.dart';
import 'annotated_answer.dart';

/// 一条对话消息的气泡。
///
/// 用户靠右（强调色实心气泡）、助手靠左（浅灰气泡）、系统与错误整行铺开。
/// 助手消息完成后的块渲染 / 标注在 checkpoint 2 接入（流式阶段只显示正文，不标注）。
class ChatBubble extends StatelessWidget {
  const ChatBubble({
    super.key,
    required this.message,
    this.controller,
  });

  final ConversationMessage message;

  /// 完整助手回答需要它做标注/批问（流式阶段与用户消息可空）。
  final ConversationController? controller;

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    switch (message.role) {
      case MessageRole.user:
        return _Bubble(
          container: tokens.colorScheme.primary,
          alignEnd: true,
          child: Text(
            message.text,
            style: tokens.textTheme.bodyLarge?.copyWith(
              color: tokens.colorScheme.onPrimary,
            ),
          ),
        );
      case MessageRole.assistant:
        if (message.annotatable && controller != null) {
          return AnnotatedAnswer(message: message, controller: controller!);
        }
        if (!message.complete) {
          return _Bubble(
            container: tokens.extras.surfaceVariant,
            alignEnd: false,
            child: Text(
              message.text,
              style: tokens.textTheme.bodyLarge?.copyWith(
                color: tokens.colorScheme.onSurface,
              ),
            ),
          );
        }
        return _Bubble(
          container: tokens.extras.surfaceVariant,
          alignEnd: false,
          child: Text(
            message.text,
            style: tokens.textTheme.bodyLarge?.copyWith(
              color: tokens.colorScheme.onSurface,
            ),
          ),
        );
      case MessageRole.system:
        return Text(
          message.text,
          style: tokens.textTheme.bodySmall?.copyWith(
            color: tokens.colorScheme.onSurfaceVariant,
          ),
        );
      case MessageRole.error:
        return AppNotice(
          message: message.text,
          severity: NoticeSeverity.error,
        );
    }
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
