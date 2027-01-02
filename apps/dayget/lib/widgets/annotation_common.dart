import 'package:kit/kit.dart' as kit_rich
    show AnnotationAnswer, AnnotationState, TextAnnotation;
import 'package:kit/kit_ui.dart'
    show AppBadge, DeleteConfirmDialog, KitTheme;
import 'package:material_ui/material_ui.dart';

import '../chat/annotation.dart';
import '../chat/answer_digest.dart';
import '../i18n/dayget_strings.dart';

/// DayGet 内部标注模型 → 底座富文本标注模型：底座公共组件
/// （[AnnotationExpansionPanel] / [AnnotationBadgeChip] 等）消费底座
/// `TextAnnotation` / `AnnotationAnswer`；DayGet 只做这一层字段映射。
kit_rich.TextAnnotation toKitAnnotation(Annotation annotation) =>
    kit_rich.TextAnnotation(
      id: annotation.id,
      // DayGet 的一条回答即一篇文档（消息 id 作 documentId 占位）。
      documentId: annotation.messageId,
      start: annotation.start,
      end: annotation.end,
      quote: annotation.quote,
      prefix: annotation.prefix,
      suffix: annotation.suffix,
      question: annotation.question,
      answerId: annotation.answerId,
      state: annotation.isActive
          ? kit_rich.AnnotationState.active
          : kit_rich.AnnotationState.orphan,
    );

/// DayGet 批问答案 → 底座答案解析类型（null 原样返回）。
kit_rich.AnnotationAnswer? toKitAnswer(AnnotationAnswer? answer) =>
    answer == null
    ? null
    : kit_rich.AnnotationAnswer(id: answer.id, text: answer.text);

/// 纯高亮标记：只有没有提问的纯高亮挂「高亮」小徽章。
///
/// 批问条目不再挂「问」小 chip —— 问题行本身就写着完整问题（信息更全），
/// 同一问题只出现一次；纯高亮没有问题行，保留「高亮」徽章区分（Juno build 6）。
class AnnotationTagBadge extends StatelessWidget {
  const AnnotationTagBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final s = DayGetStrings.of(context);
    return AppBadge(text: s.highlightLabel);
  }
}

/// 标注状态（Juno 第四轮统一体系）：折叠行与清单共用同一套小字标签，
/// 不再用对勾/圆点；展开、清单与卡片均按此显示，语义由 [Semantics] 表达。
enum AnnotationStatusKind { unanswered, unread, read, highlightOnly }

/// 状态小字标签（Juno build 6：还没答/未读/已读/还没问过）：全部弱化为浅灰小字，不再用醒目徽章抢注意力；
/// 未读（有答案还没看）在文字前加一颗 6pt 小圆点 + 字色略深，已读是纯浅灰字，
/// 未读/已读仍一眼可区分（不只靠颜色，圆点 + 文案双保险）。
class AnnotationStatusLabel extends StatelessWidget {
  const AnnotationStatusLabel({super.key, required this.kind});

  final AnnotationStatusKind kind;

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    final scheme = tokens.colorScheme;
    final s = DayGetStrings.of(context);
    final label = switch (kind) {
      AnnotationStatusKind.unanswered => s.unansweredLabel,
      AnnotationStatusKind.unread => s.unreadLabel,
      AnnotationStatusKind.read => s.readLabel,
      AnnotationStatusKind.highlightOnly => s.noQuestionYetLabel,
    };
    final unread = kind == AnnotationStatusKind.unread;
    final foreground = unread
        ? scheme.onSurface.withValues(alpha: 0.82)
        : scheme.onSurfaceVariant.withValues(alpha: 0.72);
    final text = Text(
      label,
      maxLines: 1,
      style: tokens.textTheme.labelSmall?.copyWith(
        fontSize: 11,
        height: 14 / 11,
        fontWeight: unread ? FontWeight.w600 : FontWeight.w400,
        color: foreground,
      ),
    );
    return Semantics(
      label: label,
      child: ExcludeSemantics(
        child: unread
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    key: const ValueKey('status-unread-dot'),
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: scheme.onSurface.withValues(alpha: 0.72),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 4),
                  text,
                ],
              )
            : text,
      ),
    );
  }
}

/// 删除标注前的二次确认（HIG Menus：破坏性动作要确认）。
/// 统一走底座 [DeleteConfirmDialog]（垃圾桶图标 + 危险色 + 删除/取消），
/// 与侧栏删对话、清除 API Key 等全仓删除确认同一口径。
Future<bool> confirmDeleteAnnotation(BuildContext context) {
  final s = DayGetStrings.of(context);
  return DeleteConfirmDialog.show(
    context,
    title: s.deleteAnnotationTitle,
    message: s.deleteAnnotationMessage,
  );
}

/// 批问回答展示分层（Juno 第三轮）：先一句人话结论（醒目），再依据（弱一档），
/// 底部带「仅供参考」轻提示，降低长文密度。
class AnswerDigestView extends StatelessWidget {
  const AnswerDigestView({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    final scheme = tokens.colorScheme;
    final s = DayGetStrings.of(context);
    final digest = AnswerDigester.split(text);
    return Column(
      key: const ValueKey('answer-digest'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          digest.conclusion,
          key: const ValueKey('answer-conclusion'),
          style: tokens.textTheme.bodyMedium?.copyWith(
            color: scheme.onSurface,
            fontWeight: FontWeight.w600,
          ),
        ),
        if (digest.hasBasis) ...[
          const SizedBox(height: 6),
          Text(
            s.basisLabel,
            style: tokens.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            digest.basis!,
            key: const ValueKey('answer-basis'),
            style: tokens.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
        const SizedBox(height: 6),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(
                Icons.info_outline,
                size: 12,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                s.answerDisclaimer,
                key: const ValueKey('answer-disclaimer'),
                style: tokens.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// 纯高亮的上下文：前文 …【高亮句】… 后文（弱一档，引用句加粗带细下划线）。
/// [contextChars] 非空时前后各只取半句（截到该字符数），折叠行也能看到上下文。
class AnnotationContextText extends StatelessWidget {
  const AnnotationContextText({
    super.key,
    required this.annotation,
    this.maxLines = 3,
    this.contextChars,
  });

  final Annotation annotation;
  final int maxLines;
  final int? contextChars;

  static String _tail(String value, int limit) {
    if (value.length <= limit) return value;
    var start = value.length - limit;
    final unit = value.codeUnitAt(start);
    if (unit >= 0xDC00 &&
        unit <= 0xDFFF &&
        start > 0 &&
        value.codeUnitAt(start - 1) >= 0xD800 &&
        value.codeUnitAt(start - 1) <= 0xDBFF) {
      start++;
    }
    return value.substring(start);
  }

  static String _head(String value, int limit) {
    if (value.length <= limit) return value;
    var end = limit;
    final unit = value.codeUnitAt(end - 1);
    if (unit >= 0xD800 && unit <= 0xDBFF) end--;
    return value.substring(0, end);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    final scheme = tokens.colorScheme;
    final rawPrefix = annotation.prefix.trimRight();
    final rawSuffix = annotation.suffix.trimLeft();
    final limit = contextChars;
    final prefix = limit == null ? rawPrefix : _tail(rawPrefix, limit);
    final suffix = limit == null ? rawSuffix : _head(rawSuffix, limit);
    final dim = tokens.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    return Text.rich(
      key: ValueKey('annotation-context-${annotation.id}'),
      TextSpan(
        style: dim,
        children: [
          if (prefix.isNotEmpty) TextSpan(text: '…$prefix'),
          TextSpan(
            text: annotation.quote,
            style: dim?.copyWith(
              color: scheme.onSurface,
              fontWeight: FontWeight.w600,
              decoration: TextDecoration.underline,
              decorationColor: scheme.primary.withValues(alpha: 0.55),
              decorationThickness: 0.9,
            ),
          ),
          if (suffix.isNotEmpty) TextSpan(text: '$suffix…'),
        ],
      ),
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
    );
  }
}
