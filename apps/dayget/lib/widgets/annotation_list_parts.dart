part of '../pages/annotation_list_page.dart';

/// 底部复习小结：条数统计 + 「只看未答」筛选入口（全部基于现有数据）。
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
              TextActionButton(
                key: const ValueKey('list-review-filter'),
                text: onlyUnanswered ? s.reviewShowAll : s.reviewOnlyUnanswered,
                enabled: unanswered > 0 || onlyUnanswered,
                onPressed: onToggleFilter,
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

/// 折叠后可见的状态小圆点：未回答（空心）/ 未读（实心）；不只靠颜色，带语义标签。
class StatusDot extends StatelessWidget {
  const StatusDot({super.key, required this.label, required this.outlined});

  final String label;
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    final color = tokens.colorScheme.primary;
    return Semantics(
      label: label,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: outlined ? null : color,
            border: outlined ? Border.all(color: color, width: 1.5) : null,
          ),
        ),
      ),
    );
  }
}

/// 还没有回答时的状态：生成中 / 失败原因 + 手动重试。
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
