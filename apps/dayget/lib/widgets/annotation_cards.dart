import 'package:kit/kit_ui.dart'
    show
        KitStringsScope,
        KitTheme,
        SimpleMenuItem,
        SimpleMenuButton,
        TextActionButton,
        themedSpace;
import 'package:material_ui/material_ui.dart';

import '../chat/annotation.dart';
import '../chat/conversation_message.dart';
import '../i18n/dayget_strings.dart';
import 'annotation_common.dart';

/// 收起的标注入口：纵向单行清单（问/高亮小标记 + 摘要/纯高亮前后文 +
/// 统一状态小字标签 + 展开箭头），点开展开大卡片，长按删除；不再用 Wrap 堆芯片。
/// 纯高亮折叠态即带半句前后文，不必展开；状态与清单页共用 [AnnotationStatusLabel]。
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
    final scheme = tokens.colorScheme;
    return Material(
      color: scheme.surface.withValues(alpha: tokens.isDark ? 0.45 : 0.72),
      borderRadius: tokens.shapes.small,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                if (!annotation.hasQuestion) ...[
                  const AnnotationTagBadge(),
                  SizedBox(width: themedSpace(context, 8)),
                ],
                Expanded(
                  child: annotation.hasQuestion
                      ? Text(
                          annotation.question!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tokens.textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurface,
                            fontWeight: FontWeight.w500,
                          ),
                        )
                      : AnnotationContextText(
                          annotation: annotation,
                          maxLines: 1,
                          contextChars: 12,
                        ),
                ),
                const SizedBox(width: 6),
                AnnotationStatusLabel(
                  key: ValueKey('annotation-status-${annotation.id}'),
                  kind: status,
                ),
                const SizedBox(width: 2),
                // 折叠 → 点开为展开：与清单页统一用向下箭头（展开/收起语义）。
                Icon(
                  Icons.expand_more,
                  size: 18,
                  color: scheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 就近展开的标注大卡片：引用 + 问题 + 回答（结论/依据分层 + 仅供参考），
/// 整卡点按定位原文高亮；右上角小菜单删除；底部「继续问这句」追问 + 「收起」。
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
  final VoidCallback onContinueAsk;

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    final scheme = tokens.colorScheme;
    final s = DayGetStrings.of(context);
    final strings = KitStringsScope.of(context);
    return Material(
      color: scheme.surface.withValues(alpha: tokens.isDark ? 0.55 : 0.88),
      borderRadius: tokens.shapes.small,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onFocusOriginal,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (!annotation.hasQuestion) ...[
                    const AnnotationTagBadge(),
                    SizedBox(width: themedSpace(context, 8)),
                  ],
                  Expanded(
                    child: Text(
                      '「${annotation.quote}」',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: tokens.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  AnnotationStatusLabel(
                    key: ValueKey('annotation-expansion-status-${annotation.id}'),
                    kind: status,
                  ),
                  const SizedBox(width: 2),
                  SimpleMenuButton(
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
                ],
              ),
              if (annotation.hasQuestion) ...[
                const SizedBox(height: 4),
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: Text(
                    annotation.question!,
                    style: tokens.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
              ] else ...[
                const SizedBox(height: 4),
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: AnnotationContextText(annotation: annotation),
                ),
              ],
              if (answer != null) ...[
                SizedBox(height: themedSpace(context, 8)),
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: AnswerDigestView(text: answer!.text),
                ),
              ] else if (annotation.hasQuestion) ...[
                SizedBox(height: themedSpace(context, 6)),
                Text(
                  s.noAnswerYetPrompt,
                  style: tokens.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 2),
              Row(
                children: [
                  Flexible(
                    child: TextActionButton(
                      key: ValueKey('annotation-continue-ask-${annotation.id}'),
                      text: s.continueAsk,
                      icon: Icons.chat_bubble_outline,
                      onPressed: onContinueAsk,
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
              ),
            ],
          ),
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
