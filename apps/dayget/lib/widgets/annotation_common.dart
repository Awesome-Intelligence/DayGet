import 'package:kit/kit_ui.dart'
    show AppBadge, ConfirmDialog, KitStringsScope, KitTheme;
import 'package:material_ui/material_ui.dart';

import '../chat/annotation.dart';
import '../chat/answer_digest.dart';
import '../i18n/dayget_strings.dart';

/// 批问标记：有问题的标注挂「问」小徽章，纯高亮挂「高亮」——不共用编号，
/// 按原文出现顺序排列对应位置（Juno 第二轮：批问加小标记、纯高亮不编号）。
class AnnotationTagBadge extends StatelessWidget {
  const AnnotationTagBadge({super.key, required this.hasQuestion});

  final bool hasQuestion;

  @override
  Widget build(BuildContext context) {
    final s = DayGetStrings.of(context);
    return AppBadge(text: hasQuestion ? s.batchQuestionTag : s.highlightLabel);
  }
}

/// 标注状态（Juno 第四轮统一体系）：折叠行与清单共用同一套小字标签，
/// 不再用对勾/圆点；展开、清单与卡片均按此显示，语义由 [Semantics] 表达。
enum AnnotationStatusKind { unanswered, unread, read, highlightOnly }

/// 状态小字标签：未答 / 未读 / 已读 / 还没有提问（四语言，不只靠颜色/形状）。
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
    final emphasized = kind == AnnotationStatusKind.unread;
    final background = emphasized
        ? scheme.primary
        : scheme.onSurface.withValues(alpha: tokens.isDark ? 0.10 : 0.06);
    final foreground = emphasized ? scheme.surface : scheme.onSurfaceVariant;
    return Semantics(
      label: label,
      child: ExcludeSemantics(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            label,
            maxLines: 1,
            style: tokens.textTheme.labelSmall?.copyWith(
              fontSize: 11,
              height: 14 / 11,
              fontWeight: FontWeight.w600,
              color: foreground,
            ),
          ),
        ),
      ),
    );
  }
}

/// 删除标注前的二次确认（HIG Menus：破坏性动作要确认）。
Future<bool> confirmDeleteAnnotation(BuildContext context) {
  final s = DayGetStrings.of(context);
  final strings = KitStringsScope.of(context);
  return ConfirmDialog.show(
    context,
    title: s.deleteAnnotationTitle,
    message: s.deleteAnnotationMessage,
    confirmText: s.deleteAction,
    dismissText: strings.cancel,
    icon: Icons.delete_outline,
    destructive: true,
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
