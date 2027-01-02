import 'dart:async';

import 'package:kit/kit_ui.dart'
    show
        AppNotice,
        Header,
        KitFilterChip,
        KitStringsScope,
        KitTheme,
        NoticeSeverity,
        TextActionButton,
        themedIcon,
        themedInsets,
        themedSpace;
import 'package:material_ui/material_ui.dart';

import '../chat/annotation.dart';
import '../chat/conversation_controller.dart';
import '../chat/conversation_message.dart';
import '../chat/conversation_topic.dart';
import '../chat/detached_annotation.dart';
import '../i18n/dayget_strings.dart';
import '../shell/dayget_shell_scope.dart';
import '../widgets/annotation_common.dart';
import '../widgets/shell_controls.dart';

part '../widgets/annotation_list_parts.dart';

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
/// 点开展开问题 + 回答（结论/依据分层）；分组标题用对话主题；按「日期 · 主题」
/// 分组；折叠行用统一状态小字标签（还没答/未读/已读/还没问过），纯高亮折叠态
/// 即带半句前后文；左滑或长按菜单删除（首次轻提示）；底部复习小结与可点筛选样式的
/// 「只看还没答」（全部基于真实数据）。
class AnnotationListPage extends StatefulWidget {
  const AnnotationListPage({super.key, required this.controller});

  final ConversationController controller;

  @override
  State<AnnotationListPage> createState() => _AnnotationListPageState();
}

class _AnnotationListPageState extends State<AnnotationListPage> {
  final Set<String> _expandedIds = <String>{};
  final Set<String> _expandedDetachedIds = <String>{};
  bool _onlyUnanswered = false;
  bool _deleteHintVisible = true;

  void _toggle(String messageId, String annotationId) {
    setState(() {
      if (!_expandedIds.remove(annotationId)) {
        _expandedIds.add(annotationId);
        widget.controller.markAnswerRead(
          messageId: messageId,
          annotationId: annotationId,
        );
      }
    });
  }

  void _delete(String messageId, String annotationId) {
    widget.controller.removeAnnotation(
      messageId: messageId,
      annotationId: annotationId,
    );
    setState(() {
      _expandedIds.remove(annotationId);
      _deleteHintVisible = false;
    });
  }

  Future<void> _confirmDelete(_AnnotationEntry entry) async {
    final ok = await confirmDeleteAnnotation(context);
    if (!ok || !mounted) return;
    _delete(entry.message.id, entry.annotation.id);
  }

  void _toggleDetached(DetachedAnnotation detached) {
    final id = detached.annotation.id;
    setState(() {
      if (!_expandedDetachedIds.remove(id)) _expandedDetachedIds.add(id);
    });
  }

  void _deleteDetached(DetachedAnnotation detached) {
    unawaited(widget.controller.removeDetachedAnnotation(detached.key));
    setState(() {
      _expandedDetachedIds.remove(detached.annotation.id);
      _deleteHintVisible = false;
    });
  }

  Future<void> _confirmDeleteDetached(DetachedAnnotation detached) async {
    final ok = await confirmDeleteAnnotation(context);
    if (!ok || !mounted) return;
    _deleteDetached(detached);
  }

  AnnotationStatusKind _detachedStatus(DetachedAnnotation detached) {
    if (!detached.hasQuestion) return AnnotationStatusKind.highlightOnly;
    if (detached.answerText == null) return AnnotationStatusKind.unanswered;
    return AnnotationStatusKind.read;
  }

  /// 长按菜单：删除标注（二次确认）/ 取消。
  Future<void> _showCardActions(_AnnotationEntry entry) async {
    final tokens = KitTheme.of(context);
    final s = DayGetStrings.of(context);
    final strings = KitStringsScope.of(context);
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      // ui:allow-raw: 标注长按动作菜单（kit 无底部动作菜单封装）
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Material(
                color: tokens.extras.surfaceVariant,
                borderRadius: tokens.shapes.medium,
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: ValueKey('list-longpress-delete-${entry.annotation.id}'),
                  onTap: () => Navigator.of(sheetContext).pop(true),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.delete_outline,
                          size: 20,
                          color: tokens.colorScheme.error,
                        ),
                        const SizedBox(width: 10),
                        Text(
                          s.deleteAction,
                          style: tokens.textTheme.bodyLarge?.copyWith(
                            color: tokens.colorScheme.error,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Material(
                color: tokens.extras.surfaceVariant,
                borderRadius: tokens.shapes.medium,
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: ValueKey('list-longpress-cancel-${entry.annotation.id}'),
                  onTap: () => Navigator.of(sheetContext).pop(false),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    child: Center(
                      child: Text(
                        strings.cancel,
                        style: tokens.textTheme.bodyLarge?.copyWith(
                          color: tokens.colorScheme.onSurface,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (confirmed == true && mounted) {
      await _confirmDelete(entry);
    }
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
    // 顶栏导航控件只留返回（HIG：用标准 Back 符号、热区不小于 44pt）；
    // 侧栏 / 新建 / 搜索等其他图标入口不在本页出现。返回走外壳上一分区，
    // 独立渲染时退回流式 maybePop。
    final back =
        dayGetBackButton(
          context,
          onPopFallback: () => Navigator.of(context).maybePop(),
        ) ??
        IconButton(
          onPressed: () => Navigator.of(context).maybePop(),
          icon: Icon(themedIcon(context, Icons.arrow_back)),
          tooltip: KitStringsScope.of(context).back,
        );
    return Scaffold(
      body: Column(
        children: [
          Header(title: s.annotationListTitle, leading1: back),
          Expanded(
            child: ListenableBuilder(
              listenable: widget.controller,
              builder: (context, _) {
                final data = _collectData();
                if (data.total == 0) {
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
                final groups = _onlyUnanswered
                    ? _filterUnanswered(data.groups)
                    : data.groups;
                final detachedGroups = _onlyUnanswered
                    ? _filterDetachedUnanswered(data.detachedGroups)
                    : data.detachedGroups;
                return CustomScrollView(
                  slivers: [
                    SliverPadding(
                      padding: themedInsets(
                        context,
                        const EdgeInsets.fromLTRB(16, 4, 16, 0),
                      ),
                      sliver: SliverList(
                        delegate: SliverChildListDelegate([
                          if (_deleteHintVisible) _buildDeleteHint(),
                          for (final group in groups) ...[
                            Padding(
                              padding: const EdgeInsets.fromLTRB(4, 8, 4, 6),
                              child: Text(
                                _groupLabel(group.message),
                                key: ValueKey(
                                  'annotation-group-${group.message.id}',
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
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
                          for (final group in detachedGroups) ...[
                            Padding(
                              padding: const EdgeInsets.fromLTRB(4, 8, 4, 6),
                              child: Text(
                                _detachedGroupLabel(group),
                                key: ValueKey(
                                  'detached-group-${group.messageId}',
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: tokens.textTheme.labelMedium?.copyWith(
                                  color: tokens.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                            for (final detached in group.entries) ...[
                              _buildDetachedCard(detached),
                              SizedBox(height: themedSpace(context, 8)),
                            ],
                          ],
                          if (groups.isEmpty && detachedGroups.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 24),
                              child: Text(
                                s.reviewNoUnanswered,
                                key: const ValueKey('list-no-unanswered'),
                                textAlign: TextAlign.center,
                                style: tokens.textTheme.bodyMedium?.copyWith(
                                  color: tokens.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                        ]),
                      ),
                    ),
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Padding(
                        // 复习小结停在悬浮胶囊上方（底边距含外壳注入的胶囊高度）。
                        padding: EdgeInsets.fromLTRB(
                          16,
                          8,
                          16,
                          16 + MediaQuery.paddingOf(context).bottom,
                        ),
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: ReviewSummaryCard(
                            total: data.total,
                            answered: data.answered,
                            unanswered: data.unanswered,
                            highlights: data.highlights,
                            onlyUnanswered: _onlyUnanswered,
                            onToggleFilter: () => setState(
                              () => _onlyUnanswered = !_onlyUnanswered,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDeleteHint() {
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 4),
      child: Row(
        key: const ValueKey('list-delete-hint'),
        children: [
          Expanded(
            child: AppNotice(
              message: DayGetStrings.of(context).swipeDeleteHint,
              severity: NoticeSeverity.info,
            ),
          ),
          TextActionButton(
            key: const ValueKey('list-delete-hint-dismiss'),
            text: DayGetStrings.of(context).deleteHintDismiss,
            onPressed: () => setState(() => _deleteHintVisible = false),
          ),
        ],
      ),
    );
  }

  Widget _buildCard(_AnnotationEntry entry) {
    final controller = widget.controller;
    final annotation = entry.annotation;
    final messageId = entry.message.id;
    final hasQuestion = annotation.hasQuestion;
    final hasAnswer = entry.answer != null;
    final unread =
        hasQuestion &&
        hasAnswer &&
        !controller.isAnswerRead(messageId, annotation.id);
    final status = !hasQuestion
        ? AnnotationStatusKind.highlightOnly
        : !hasAnswer
        ? AnnotationStatusKind.unanswered
        : unread
        ? AnnotationStatusKind.unread
        : AnnotationStatusKind.read;
    return Dismissible(
      key: ValueKey('list-dismiss-${annotation.id}'),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => _delete(messageId, annotation.id),
      background: SwipeDeleteBackground(
        key: ValueKey('list-swipe-delete-${annotation.id}'),
      ),
      child: _AnnotationListCard(
        entry: entry,
        expanded: _expandedIds.contains(annotation.id),
        status: status,
        generating: controller.batchBusyMessageId == messageId,
        busy: controller.batchBusyMessageId != null,
        batchError: controller.batchErrorFor(messageId),
        onToggle: () => _toggle(messageId, annotation.id),
        onJump: () {
          _jump(
            AnnotationJumpTarget(
              messageId: messageId,
              annotationId: annotation.id,
            ),
          );
        },
        onRetry: () => unawaited(controller.askBatch(messageId)),
        onLongPress: () => unawaited(_showCardActions(entry)),
      ),
    );
  }

  String _sourceDateLabel(DateTime? created) {
    if (created == null) return '';
    final s = DayGetStrings.of(context);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(created.year, created.month, created.day);
    final diff = today.difference(day).inDays;
    return diff == 0
        ? s.todayLabel
        : diff == 1
        ? s.yesterdayLabel
        : '${created.year.toString().padLeft(4, '0')}-'
              '${created.month.toString().padLeft(2, '0')}-'
              '${created.day.toString().padLeft(2, '0')}';
  }

  String _groupLabel(ConversationMessage message) {
    final s = DayGetStrings.of(context);
    final topic = conversationTopicFor(widget.controller.allMessages, message);
    final source = topic ?? s.conversationSource(message.seq);
    final date = _sourceDateLabel(message.createdAt);
    return date.isEmpty ? source : '$date · $source';
  }

  String _detachedGroupLabel(_DetachedGroup group) {
    final s = DayGetStrings.of(context);
    final first = group.entries.first;
    final topic = first.topic?.trim() ?? '';
    final source = topic.isNotEmpty
        ? topic
        : s.conversationSource(first.messageSeq);
    final date = _sourceDateLabel(first.createdAt);
    return date.isEmpty ? source : '$date · $source';
  }

  Widget _buildDetachedCard(DetachedAnnotation detached) {
    final id = detached.annotation.id;
    return Dismissible(
      key: ValueKey('detached-dismiss-${detached.key}'),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => _deleteDetached(detached),
      background: SwipeDeleteBackground(
        key: ValueKey('detached-swipe-delete-${detached.key}'),
      ),
      child: DetachedAnnotationCard(
        key: ValueKey('detached-item-${detached.key}'),
        annotation: detached,
        expanded: _expandedDetachedIds.contains(id),
        status: _detachedStatus(detached),
        onToggle: () => _toggleDetached(detached),
        onLongPress: () => unawaited(_confirmDeleteDetached(detached)),
      ),
    );
  }

  bool _hasEntries(ConversationMessage message) =>
      message.annotatable &&
      (widget.controller.orderedActive(message).isNotEmpty ||
          widget.controller.orphanAnnotations(message).isNotEmpty);

  _ListData _collectData() {
    final groups = <_AnnotationGroup>[];
    var total = 0;
    var answered = 0;
    var unanswered = 0;
    var highlights = 0;
    for (final message in widget.controller.allMessages) {
      if (!_hasEntries(message)) continue;
      final entries = <_AnnotationEntry>[];
      final active = widget.controller.orderedActive(message);
      final orphans = widget.controller.orphanAnnotations(message);
      for (final annotation in [...active, ...orphans]) {
        final answer = message.answerFor(annotation);
        entries.add(
          _AnnotationEntry(
            message: message,
            annotation: annotation,
            answer: answer,
          ),
        );
        total++;
        if (!annotation.hasQuestion) {
          highlights++;
        } else if (answer != null) {
          answered++;
        } else {
          unanswered++;
        }
      }
      groups.add(_AnnotationGroup(message: message, entries: entries));
    }
    // 被截断回答上的标注快照：按原回答消息分组，展示快照并标「来源回答已删除」。
    final detachedGroups = <_DetachedGroup>[];
    final byMessage = <String, _DetachedGroup>{};
    for (final detached in widget.controller.detachedAnnotations) {
      final group = byMessage.putIfAbsent(detached.messageId, () {
        final created = _DetachedGroup(messageId: detached.messageId);
        detachedGroups.add(created);
        return created;
      });
      group.entries.add(detached);
      total++;
      if (!detached.hasQuestion) {
        highlights++;
      } else if (detached.answerText != null) {
        answered++;
      } else {
        unanswered++;
      }
    }
    return _ListData(
      groups: groups,
      detachedGroups: detachedGroups,
      total: total,
      answered: answered,
      unanswered: unanswered,
      highlights: highlights,
    );
  }

  List<_AnnotationGroup> _filterUnanswered(List<_AnnotationGroup> groups) {
    final out = <_AnnotationGroup>[];
    for (final group in groups) {
      final entries = [
        for (final entry in group.entries)
          if (entry.annotation.hasQuestion && entry.answer == null) entry,
      ];
      if (entries.isNotEmpty) {
        out.add(_AnnotationGroup(message: group.message, entries: entries));
      }
    }
    return out;
  }

  List<_DetachedGroup> _filterDetachedUnanswered(List<_DetachedGroup> groups) {
    final out = <_DetachedGroup>[];
    for (final group in groups) {
      final entries = [
        for (final entry in group.entries)
          if (entry.hasQuestion && entry.answerText == null) entry,
      ];
      if (entries.isNotEmpty) {
        out.add(_DetachedGroup(messageId: group.messageId)..entries.addAll(entries));
      }
    }
    return out;
  }
}

class _ListData {
  const _ListData({
    required this.groups,
    required this.detachedGroups,
    required this.total,
    required this.answered,
    required this.unanswered,
    required this.highlights,
  });

  final List<_AnnotationGroup> groups;
  final List<_DetachedGroup> detachedGroups;
  final int total;
  final int answered;
  final int unanswered;
  final int highlights;
}

class _AnnotationGroup {
  const _AnnotationGroup({required this.message, required this.entries});

  final ConversationMessage message;
  final List<_AnnotationEntry> entries;
}

/// 同一原回答（已删除）上的一组标注快照。
class _DetachedGroup {
  _DetachedGroup({required this.messageId});

  final String messageId;
  final List<DetachedAnnotation> entries = <DetachedAnnotation>[];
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

class _AnnotationListCard extends StatelessWidget {
  const _AnnotationListCard({
    required this.entry,
    required this.expanded,
    required this.status,
    required this.generating,
    required this.busy,
    required this.batchError,
    required this.onToggle,
    required this.onJump,
    required this.onRetry,
    required this.onLongPress,
  });

  final _AnnotationEntry entry;
  final bool expanded;
  final AnnotationStatusKind status;
  final bool generating;
  final bool busy;
  final String? batchError;
  final VoidCallback onToggle;
  final VoidCallback onJump;
  final VoidCallback onRetry;
  final VoidCallback onLongPress;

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
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (!annotation.hasQuestion) ...[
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
                    key: ValueKey(
                      'list-status-${status.name}-${annotation.id}',
                    ),
                    kind: status,
                  ),
                  const SizedBox(width: 4),
                  // 展开/收起用上下箭头；跳回原文是独立动作（见展开区按钮）。
                  Icon(
                    expanded ? Icons.expand_less : Icons.expand_more,
                    size: 20,
                    color: scheme.onSurfaceVariant,
                  ),
                ],
              ),
              // 纯高亮折叠态就给半句前后文，不必展开。
              if (!annotation.hasQuestion && !expanded) ...[
                const SizedBox(height: 4),
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: AnnotationContextText(
                    annotation: annotation,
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
                          AnswerDigestView(text: answer.text)
                        else
                          AnswerStatus(
                            annotationId: annotation.id,
                            generating: generating,
                            busy: busy,
                            batchError: batchError,
                            onRetry: onRetry,
                          ),
                      ] else ...[
                        AnnotationContextText(annotation: annotation),
                      ],
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          if (canJump) ...[
                            TextActionButton(
                              key: ValueKey('list-jump-${annotation.id}'),
                              text: s.locateOriginal,
                              icon: Icons.my_location,
                              onPressed: onJump,
                            ),
                            const SizedBox(width: 4),
                          ],
                          TextActionButton(
                            key: ValueKey('list-collapse-${annotation.id}'),
                            text: s.collapseAction,
                            icon: Icons.expand_less,
                            onPressed: onToggle,
                          ),
                          if (!canJump)
                            Flexible(
                              child: Text(
                                s.orphanCannotLocate,
                                style: tokens.textTheme.bodySmall?.copyWith(
                                  color: scheme.error,
                                ),
                              ),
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
