import 'package:kit/kit_ui.dart'
    show
        AnnotationBadgeChip,
        AnnotationExpansionPanel,
        KitStringsScope,
        KitTheme,
        SimpleMenuItem,
        SimpleMenuButton,
        TextActionButton;
import 'package:material_ui/material_ui.dart';

import '../chat/annotation.dart';
import '../chat/conversation_message.dart';
import '../i18n/dayget_strings.dart';
import 'annotation_common.dart';

/// 收起的标注入口：接底座 [AnnotationBadgeChip]（无编号单行入口、撑满宽度、
/// 长按删除）：问题行/「高亮」行 + 统一状态小字标签 + 展开箭头；纯高亮折叠态
/// 以辅助行带半句前后文。状态与清单页共用 [AnnotationStatusLabel]。
class AnnotationRow extends StatelessWidget {
  const AnnotationRow({
    super.key,
    required this.annotation,
    required this.status,
    required this.onTap,
    required this.onLongPress,
  });

  final Annotation annotation;
  final AnnotationStatusKind status;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    final s = DayGetStrings.of(context);
    final hasQuestion = annotation.hasQuestion;
    return AnnotationBadgeChip(
      label: hasQuestion ? annotation.question! : s.highlightLabel,
      highlightOnly: !hasQuestion,
      expand: true,
      maxWidth: double.infinity,
      supporting: hasQuestion
          ? null
          : AnnotationContextText(
              annotation: annotation,
              maxLines: 1,
              contextChars: 12,
            ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnnotationStatusLabel(
            key: ValueKey('annotation-status-${annotation.id}'),
            kind: status,
          ),
          const SizedBox(width: 2),
          // 折叠 → 点开为展开：与清单页统一用向下箭头（展开/收起语义）。
          Icon(
            Icons.expand_more,
            size: 18,
            color: tokens.colorScheme.onSurfaceVariant,
          ),
        ],
      ),
      onTap: onTap,
      onLongPress: onLongPress,
    );
  }
}

/// 就近展开的标注大卡片：接底座 [AnnotationExpansionPanel]（槽位接线）：
/// 引用 + 问题（加粗主标题）+ 回答（结论/依据分层 + 仅供参考），整卡点按定位
/// 原文高亮；右上角小菜单删除；底部「继续问这句」追问 + 「收起」。
class AnnotationExpansionCard extends StatelessWidget {
  const AnnotationExpansionCard({
    super.key,
    required this.annotation,
    required this.answer,
    required this.status,
    required this.onFocusOriginal,
    required this.onDelete,
    required this.onCollapse,
    required this.onContinueAsk,
  });

  final Annotation annotation;
  final AnnotationAnswer? answer;
  final AnnotationStatusKind status;
  final VoidCallback onFocusOriginal;
  final VoidCallback onDelete;
  final VoidCallback onCollapse;

  /// 「继续问这句」追问入口；null 时不显示（如播客文稿上只批问不回填对话）。
  final VoidCallback? onContinueAsk;

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    final scheme = tokens.colorScheme;
    final s = DayGetStrings.of(context);
    final strings = KitStringsScope.of(context);
    final hasQuestion = annotation.hasQuestion;
    return Material(
      color: scheme.surface.withValues(alpha: tokens.isDark ? 0.55 : 0.88),
      borderRadius: tokens.shapes.small,
      clipBehavior: Clip.antiAlias,
      child: AnnotationExpansionPanel(
        annotation: toKitAnnotation(annotation),
        showTopSeparator: false,
        leading: hasQuestion ? null : const AnnotationTagBadge(),
        status: AnnotationStatusLabel(
          key: ValueKey('annotation-expansion-status-${annotation.id}'),
          kind: status,
        ),
        trailing: SimpleMenuButton(
          key: ValueKey('annotation-menu-${annotation.id}'),
          contentDescription: strings.moreOptions,
          items: [
            SimpleMenuItem(
              title: s.deleteAction,
              icon: Icons.delete_outline,
              destructive: true,
            ),
          ],
          onItemSelected: (_, _) => onDelete(),
        ),
        showQuestionLabel: false,
        answer: toKitAnswer(answer),
        answerBuilder: (context, text) => AnswerDigestView(text: text),
        noAnswerText: s.noAnswerYetPrompt,
        highlightBody: AnnotationContextText(annotation: annotation),
        footerActions: [
          if (onContinueAsk != null)
            Flexible(
              child: TextActionButton(
                key: ValueKey('annotation-continue-ask-${annotation.id}'),
                text: s.continueAsk,
                icon: Icons.chat_bubble_outline,
                onPressed: onContinueAsk!,
              ),
            ),
          const Spacer(),
          TextActionButton(
            key: ValueKey('annotation-collapse-${annotation.id}'),
            text: s.collapseAction,
            icon: Icons.expand_less,
            onPressed: onCollapse,
          ),
        ],
        onTap: onFocusOriginal,
        padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
        quoteStyle: tokens.textTheme.bodySmall?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// 失配标注区：不静默丢、不错锚（详情直接就地展示）。
class OrphanSection extends StatelessWidget {
  const OrphanSection({
    super.key,
    required this.message,
    required this.orphans,
  });

  final ConversationMessage message;
  final List<Annotation> orphans;

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    final scheme = tokens.colorScheme;
    final s = DayGetStrings.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: scheme.outlineVariant),
        borderRadius: tokens.shapes.small,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.info_outline,
                size: 16,
                color: scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Text(
                s.orphanSectionTitle(orphans.length),
                style: tokens.textTheme.labelLarge?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          for (final annotation in orphans)
            Padding(
              key: ValueKey('orphan-annotation-${annotation.id}'),
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '「${annotation.quote}」',
                    style: tokens.textTheme.bodyMedium,
                  ),
                  if (annotation.question != null)
                    Text(
                      s.questionLine(annotation.question!),
                      style: tokens.textTheme.bodySmall,
                    ),
                  if (message.answerFor(annotation) != null)
                    Text(
                      s.answerLine(message.answerFor(annotation)!.text),
                      style: tokens.textTheme.bodySmall,
                    ),
                  Text(
                    s.orphanCannotLocate,
                    style: tokens.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
