import 'dart:async';

import 'package:kit/kit_ui.dart'
    show Header, KitTheme, TextActionButton, themedInsets, themedSpace;
import 'package:material_ui/material_ui.dart';

import '../chat/annotation.dart';
import '../chat/conversation_controller.dart';
import '../chat/conversation_message.dart';
import '../i18n/dayget_strings.dart';
import '../shell/dayget_shell_scope.dart';
import '../widgets/annotation_common.dart';
import '../widgets/shell_controls.dart';

/// 从标注清单点回原文时带回的定位目标。
class AnnotationJumpTarget {
  const AnnotationJumpTarget({
    required this.messageId,
    required this.annotationId,
  });

  final String messageId;
  final String annotationId;
}

/// 标注清单页：只看标注复习 —— 默认折叠成一行摘要（先看问了什么），
/// 点开展开问题 + 回答；按「日期 · 对话来源」分组；左滑删除；
/// 没回答的条目给生成中/失败状态与手动重试；批问挂「问」小标记、纯高亮不编号。
class AnnotationListPage extends StatefulWidget {
  const AnnotationListPage({super.key, required this.controller});

  final ConversationController controller;

  @override
  State<AnnotationListPage> createState() => _AnnotationListPageState();
}

class _AnnotationListPageState extends State<AnnotationListPage> {
  final Set<String> _expandedIds = <String>{};

  void _toggle(String id) {
    setState(() {
      if (!_expandedIds.remove(id)) _expandedIds.add(id);
    });
  }

  void _delete(String messageId, String annotationId) {
    widget.controller.removeAnnotation(
      messageId: messageId,
      annotationId: annotationId,
    );
    setState(() => _expandedIds.remove(annotationId));
  }

  void _jump(AnnotationJumpTarget target) {
    final shell = DayGetShellScope.maybeOf(context);
    if (shell != null) {
      shell.onJumpToAnnotation(target.messageId, target.annotationId);
    } else {
      Navigator.of(context).pop(target);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    final s = DayGetStrings.of(context);
    final sidebar = dayGetSidebarButton(context);
    final back = dayGetBackButton(
      context,
      onPopFallback: () => Navigator.of(context).maybePop(),
    );
    return Scaffold(
      body: Column(
        children: [
          Header(
            title: s.annotationListTitle,
            leading1: sidebar ?? back,
            leading2: sidebar == null ? null : back,
          ),
          Expanded(
            child: ListenableBuilder(
              listenable: widget.controller,
              builder: (context, _) {
                final groups = _collectGroups();
                if (groups.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: themedInsets(
                        context,
                        const EdgeInsets.symmetric(horizontal: 32),
                      ),
                      child: Text(
                        s.annotationListEmptyHint,
                        textAlign: TextAlign.center,
                        style: tokens.textTheme.bodyMedium?.copyWith(
                          color: tokens.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  );
                }
                return ListView(
                  padding: themedInsets(
                    context,
                    const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  ),
                  children: [
                    for (final group in groups) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 8, 4, 6),
                        child: Text(
                          _groupLabel(group.message),
                          key: ValueKey('annotation-group-${group.message.id}'),
                          style: tokens.textTheme.labelMedium?.copyWith(
                            color: tokens.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      for (final entry in group.entries) ...[
                        _buildCard(entry),
                        SizedBox(height: themedSpace(context, 8)),
                      ],
                    ],
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCard(_AnnotationEntry entry) {
    final controller = widget.controller;
    final annotation = entry.annotation;
    final messageId = entry.message.id;
    return Dismissible(
      key: ValueKey('list-dismiss-${annotation.id}'),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => _delete(messageId, annotation.id),
      background: _SwipeDeleteBackground(
        key: ValueKey('list-swipe-delete-${annotation.id}'),
      ),
      child: _AnnotationListCard(
        entry: entry,
        expanded: _expandedIds.contains(annotation.id),
        generating: controller.batchBusyMessageId == messageId,
        busy: controller.batchBusyMessageId != null,
        batchError: controller.batchErrorFor(messageId),
        onToggle: () => _toggle(annotation.id),
        onJump: () {
          _jump(
            AnnotationJumpTarget(
              messageId: messageId,
              annotationId: annotation.id,
            ),
          );
        },
        onRetry: () => unawaited(controller.askBatch(messageId)),
      ),
    );
  }

  String _groupLabel(ConversationMessage message) {
    final s = DayGetStrings.of(context);
    final source = s.conversationSource(message.seq);
    final created = message.createdAt;
    if (created == null) return source;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(created.year, created.month, created.day);
    final diff = today.difference(day).inDays;
    final date = diff == 0
        ? s.todayLabel
        : diff == 1
        ? s.yesterdayLabel
        : '${created.year.toString().padLeft(4, '0')}-'
              '${created.month.toString().padLeft(2, '0')}-'
              '${created.day.toString().padLeft(2, '0')}';
    return '$date · $source';
  }

  bool _hasEntries(ConversationMessage message) =>
      message.annotatable &&
      (widget.controller.orderedActive(message).isNotEmpty ||
          widget.controller.orphanAnnotations(message).isNotEmpty);

  List<_AnnotationGroup> _collectGroups() {
    final groups = <_AnnotationGroup>[];
    for (final message in widget.controller.messages) {
      if (!_hasEntries(message)) continue;
      final entries = <_AnnotationEntry>[];
      for (final annotation in widget.controller.orderedActive(message)) {
        entries.add(
          _AnnotationEntry(
            message: message,
            annotation: annotation,
            answer: message.answerFor(annotation),
          ),
        );
      }
      for (final annotation in widget.controller.orphanAnnotations(message)) {
        entries.add(
          _AnnotationEntry(
            message: message,
            annotation: annotation,
            answer: message.answerFor(annotation),
          ),
        );
      }
      groups.add(_AnnotationGroup(message: message, entries: entries));
    }
    return groups;
  }
}

class _AnnotationGroup {
  const _AnnotationGroup({required this.message, required this.entries});

  final ConversationMessage message;
  final List<_AnnotationEntry> entries;
}

class _AnnotationEntry {
  const _AnnotationEntry({
    required this.message,
    required this.annotation,
    required this.answer,
  });

  final ConversationMessage message;
  final Annotation annotation;
  final AnnotationAnswer? answer;
}

/// 左滑露出的删除背景（红底白字）。
class _SwipeDeleteBackground extends StatelessWidget {
  const _SwipeDeleteBackground({super.key});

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

class _AnnotationListCard extends StatelessWidget {
  const _AnnotationListCard({
    required this.entry,
    required this.expanded,
    required this.generating,
    required this.busy,
    required this.batchError,
    required this.onToggle,
    required this.onJump,
    required this.onRetry,
  });

  final _AnnotationEntry entry;
  final bool expanded;
  final bool generating;
  final bool busy;
  final String? batchError;
  final VoidCallback onToggle;
  final VoidCallback onJump;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    final scheme = tokens.colorScheme;
    final s = DayGetStrings.of(context);
    final annotation = entry.annotation;
    final answer = entry.answer;
    final canJump = annotation.isActive;
    final summary = annotation.hasQuestion
        ? annotation.question!
        : '「${annotation.quote}」';
    return Material(
      color: tokens.extras.surfaceVariant,
      borderRadius: tokens.shapes.medium,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('annotation-list-item-${annotation.id}'),
        onTap: onToggle,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  AnnotationTagBadge(hasQuestion: annotation.hasQuestion),
                  SizedBox(width: themedSpace(context, 8)),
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
                  Icon(
                    expanded ? Icons.expand_more : Icons.chevron_right,
                    size: 20,
                    color: scheme.onSurfaceVariant,
                  ),
                ],
              ),
              if (expanded) ...[
                SizedBox(height: themedSpace(context, 8)),
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (annotation.hasQuestion) ...[
                        // 摘要行已经是醒目的问题，展开先给引用原文（弱一档），再给回答。
                        Text(
                          '「${annotation.quote}」',
                          style: tokens.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 6),
                        if (answer != null)
                          Text(
                            answer.text,
                            style: tokens.textTheme.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          )
                        else
                          _AnswerStatus(
                            annotationId: annotation.id,
                            generating: generating,
                            busy: busy,
                            batchError: batchError,
                            onRetry: onRetry,
                          ),
                      ] else ...[
                        Text(
                          s.pureHighlightListLabel,
                          style: tokens.textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                      const SizedBox(height: 6),
                      if (canJump)
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: TextActionButton(
                            key: ValueKey('list-jump-${annotation.id}'),
                            text: s.locateOriginal,
                            onPressed: onJump,
                          ),
                        )
                      else
                        Text(
                          s.orphanCannotLocate,
                          style: tokens.textTheme.bodySmall?.copyWith(
                            color: scheme.error,
                          ),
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

/// 还没有回答时的状态：生成中 / 失败原因 + 手动重试。
class _AnswerStatus extends StatelessWidget {
  const _AnswerStatus({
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
