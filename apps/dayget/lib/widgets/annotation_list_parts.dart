part of '../pages/annotation_list_page.dart';

/// 底部复习小结：条数统计 + 「只看还没答」筛选入口（全部基于现有数据）。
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
    return Container(
      key: const ValueKey('list-review-summary'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
      decoration: BoxDecoration(
        color: tokens.extras.surfaceVariant,
        borderRadius: tokens.shapes.medium,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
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
          const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text(
                  s.reviewSummary(total, answered, unanswered, highlights),
                  key: const ValueKey('list-review-summary-text'),
                  style: tokens.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              // 可点筛选样式：未选中灰胶囊、选中墨色反白胶囊（底座 KitFilterChip）。
              Opacity(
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
            ],
          ),
        ],
      ),
    );
  }
}

/// 左滑露出的删除背景（红底白字）。
class SwipeDeleteBackground extends StatelessWidget {
  const SwipeDeleteBackground({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    final scheme = tokens.colorScheme;
    final s = DayGetStrings.of(context);
    return Container(
      alignment: AlignmentDirectional.centerEnd,
      padding: const EdgeInsetsDirectional.only(end: 20),
      decoration: BoxDecoration(
        color: scheme.error,
        borderRadius: tokens.shapes.medium,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.delete_outline, size: 20, color: scheme.onError),
          const SizedBox(width: 6),
          Text(
            s.deleteAction,
            style: tokens.textTheme.labelLarge?.copyWith(color: scheme.onError),
          ),
        ],
      ),
    );
  }
}

/// 还没回答时的状态：生成中 / 失败原因 + 手动重试。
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
/// 明确标注「来源回答已删除」，不再提供定位原文（不留死链）；可展开阅读与删除。
class DetachedAnnotationCard extends StatelessWidget {
  const DetachedAnnotationCard({
    super.key,
    required this.annotation,
    required this.expanded,
    required this.status,
    required this.onToggle,
    required this.onLongPress,
  });

  final DetachedAnnotation annotation;
  final bool expanded;
  final AnnotationStatusKind status;
  final VoidCallback onToggle;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    final scheme = tokens.colorScheme;
    final s = DayGetStrings.of(context);
    final ann = annotation.annotation;
    final summary = ann.hasQuestion ? ann.question! : '「${ann.quote}」';
    return Material(
      color: tokens.extras.surfaceVariant,
      borderRadius: tokens.shapes.medium,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onToggle,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (!ann.hasQuestion) ...[
                    const AnnotationTagBadge(),
                    SizedBox(width: themedSpace(context, 8)),
                  ],
                  Expanded(
                    child: Text(
                      summary,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tokens.textTheme.titleSmall?.copyWith(
                        color: scheme.onSurface,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  AnnotationStatusLabel(
                    key: ValueKey('detached-status-${status.name}-${annotation.key}'),
                    kind: status,
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    expanded ? Icons.expand_less : Icons.expand_more,
                    size: 20,
                    color: scheme.onSurfaceVariant,
                  ),
                ],
              ),
              if (!ann.hasQuestion && !expanded) ...[
                const SizedBox(height: 4),
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: AnnotationContextText(
                    annotation: ann,
                    maxLines: 1,
                    contextChars: 12,
                  ),
                ),
              ],
              if (expanded) ...[
                SizedBox(height: themedSpace(context, 8)),
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (ann.hasQuestion) ...[
                        Text(
                          '「${ann.quote}」',
                          style: tokens.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 6),
                        if (annotation.answerText != null)
                          AnswerDigestView(text: annotation.answerText!)
                        else
                          Text(
                            s.noAnswerYet,
                            style: tokens.textTheme.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                      ] else
                        AnnotationContextText(annotation: ann),
                      const SizedBox(height: 6),
                      Row(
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
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          TextActionButton(
                            key: ValueKey(
                              'detached-collapse-${annotation.key}',
                            ),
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
            ],
          ),
        ),
      ),
    );
  }
}
