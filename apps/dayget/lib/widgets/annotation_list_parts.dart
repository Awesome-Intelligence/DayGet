part of '../pages/annotation_list_page.dart';

/// 底部复习小结：接底座 [StatsCard]（四条真实统计）+ 「只看还没答」筛选入口
/// （底座 [KitFilterChip]）。
class ReviewSummaryCard extends StatelessWidget {
  const ReviewSummaryCard({
    super.key,
    required this.total,
    required this.answered,
    required this.unanswered,
    required this.highlights,
    required this.onlyUnanswered,
    required this.onToggleFilter,
  });

  final int total;
  final int answered;
  final int unanswered;
  final int highlights;
  final bool onlyUnanswered;
  final VoidCallback onToggleFilter;

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    final scheme = tokens.colorScheme;
    final s = DayGetStrings.of(context);
    return Column(
      key: const ValueKey('list-review-summary'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(
              Icons.insights_outlined,
              size: 16,
              color: scheme.onSurfaceVariant,
            ),
            const SizedBox(width: 6),
            Text(
              s.reviewSummaryTitle,
              style: tokens.textTheme.labelLarge?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Semantics(
          container: true,
          label: s.reviewSummary(total, answered, unanswered, highlights),
          child: ExcludeSemantics(
            child: StatsCard(
              key: const ValueKey('list-review-stats'),
              stats: [
                StatItemData(
                  title: s.reviewTotalLabel,
                  value: '$total',
                  icon: Icons.bookmarks_outlined,
                  color: scheme.primary,
                ),
                StatItemData(
                  title: s.reviewAnsweredLabel,
                  value: '$answered',
                  icon: Icons.check_circle_outline,
                  color: scheme.primary,
                ),
                StatItemData(
                  title: s.unansweredLabel,
                  value: '$unanswered',
                  icon: Icons.schedule_outlined,
                  color: scheme.onSurfaceVariant,
                ),
                StatItemData(
                  title: s.noQuestionYetLabel,
                  value: '$highlights',
                  icon: Icons.highlight_outlined,
                  color: scheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        // 可点筛选样式：未选中灰胶囊、选中墨色反白胶囊（底座 KitFilterChip）。
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: Opacity(
            opacity: (unanswered > 0 || onlyUnanswered) ? 1 : 0.45,
            child: KitFilterChip(
              key: const ValueKey('list-review-filter'),
              title: s.reviewOnlyUnanswered,
              isSelected: onlyUnanswered,
              onTap: () {
                if (unanswered > 0 || onlyUnanswered) onToggleFilter();
              },
            ),
          ),
        ),
      ],
    );
  }
}

/// 还没回答时的状态：生成中 / 失败原因 + 手动重试（接在底座
/// [AnnotationExpansionPanel.noAnswerBuilder] 槽位里，不另造状态组件）。
class AnswerStatus extends StatelessWidget {
  const AnswerStatus({
    super.key,
    required this.annotationId,
    required this.generating,
    required this.busy,
    required this.batchError,
    required this.onRetry,
  });

  final String annotationId;
  final bool generating;
  final bool busy;
  final String? batchError;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    final scheme = tokens.colorScheme;
    final s = DayGetStrings.of(context);
    if (generating) {
      return Text(
        s.answerGenerating,
        key: ValueKey('list-generating-$annotationId'),
        style: tokens.textTheme.bodyMedium?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (batchError != null) ...[
          Text(
            batchError!,
            style: tokens.textTheme.bodySmall?.copyWith(color: scheme.error),
          ),
          const SizedBox(height: 2),
        ],
        Row(
          children: [
            Flexible(
              child: Text(
                s.noAnswerYet,
                style: tokens.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
            SizedBox(width: themedSpace(context, 4)),
            TextActionButton(
              key: ValueKey('list-retry-$annotationId'),
              text: s.retryAction,
              enabled: !busy,
              onPressed: onRetry,
            ),
          ],
        ),
      ],
    );
  }
}

/// 被截断回答上的标注快照卡片：保留引用句 / 问题 / 答案文字快照，
/// 明确标注「来源回答已删除」，不再提供定位原文（不留死链）。
///
/// 折叠行接底座 [AnnotationBadgeChip]（长按删除已移除，只留左滑 + 二次确认），
/// 展开卡接底座 [AnnotationExpansionPanel]（槽位接线：状态 / 箭头 / 回答分层 /
/// 底部来源说明与收起）。
class DetachedAnnotationCard extends StatelessWidget {
  const DetachedAnnotationCard({
    super.key,
    required this.annotation,
    required this.expanded,
    required this.status,
    required this.onToggle,
  });

  final DetachedAnnotation annotation;
  final bool expanded;
  final AnnotationStatusKind status;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    final scheme = tokens.colorScheme;
    final s = DayGetStrings.of(context);
    final ann = annotation.annotation;
    final summary = ann.hasQuestion ? ann.question! : '「${ann.quote}」';
    final statusLabel = AnnotationStatusLabel(
      key: ValueKey('detached-status-${status.name}-${annotation.key}'),
      kind: status,
    );
    if (!expanded) {
      return AnnotationBadgeChip(
        label: summary,
        highlightOnly: !ann.hasQuestion,
        expand: true,
        maxWidth: double.infinity,
        supporting: ann.hasQuestion
            ? null
            : Row(
                children: [
                  const AnnotationTagBadge(),
                  const SizedBox(width: 8),
                  Expanded(
                    child: AnnotationContextText(
                      annotation: ann,
                      maxLines: 1,
                      contextChars: 12,
                    ),
                  ),
                ],
              ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            statusLabel,
            const SizedBox(width: 4),
            Icon(
              Icons.expand_more,
              size: 20,
              color: scheme.onSurfaceVariant,
            ),
          ],
        ),
        onTap: onToggle,
      );
    }
    final answerText = annotation.answerText;
    return Material(
      color: tokens.extras.surfaceVariant,
      borderRadius: tokens.shapes.medium,
      clipBehavior: Clip.antiAlias,
      child: AnnotationExpansionPanel(
        annotation: toKitAnnotation(ann),
        showTopSeparator: false,
        leading: ann.hasQuestion ? null : const AnnotationTagBadge(),
        status: statusLabel,
        trailing: Icon(
          Icons.expand_less,
          size: 20,
          color: scheme.onSurfaceVariant,
        ),
        showQuestionLabel: false,
        answer: toKitAnswer(
          answerText == null
              ? null
              : AnnotationAnswer(id: 'detached-${ann.id}', text: answerText),
        ),
        answerBuilder: (context, text) => AnswerDigestView(text: text),
        noAnswerBuilder: (context) => Text(
          s.noAnswerYet,
          style: tokens.textTheme.bodyMedium?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        highlightBody: AnnotationContextText(annotation: ann),
        footerActions: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Icon(
                        Icons.info_outline,
                        size: 14,
                        color: scheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          s.detachedSourceMissing,
                          key: ValueKey(
                            'detached-source-missing-${annotation.key}',
                          ),
                          style: tokens.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Row(
                  children: [
                    TextActionButton(
                      key: ValueKey('detached-collapse-${annotation.key}'),
                      text: s.collapseAction,
                      icon: Icons.expand_less,
                      onPressed: onToggle,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
        onTap: onToggle,
        padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
        quoteStyle: tokens.textTheme.bodySmall?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
