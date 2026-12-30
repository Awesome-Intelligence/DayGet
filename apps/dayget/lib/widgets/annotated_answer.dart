import 'dart:async';

import 'package:kit/kit_ui.dart'
    show
        AppNotice,
        KitStringsScope,
        KitTheme,
        NoticeSeverity,
        SimpleMenuItem,
        SimpleMenuButton,
        SmallSecondaryButton,
        showAppNotice,
        themedInsets,
        themedSpace;
import 'package:material_ui/material_ui.dart';

import '../chat/annotation.dart';
import '../chat/batch_question.dart';
import '../chat/conversation_controller.dart';
import '../chat/conversation_message.dart';
import '../i18n/dayget_strings.dart';
import 'annotatable_text.dart';
import 'annotation_common.dart';
import 'annotation_composer.dart';

/// 已完成的助手回答：整段连续文本（段落/列表/Markdown 排版保留），
/// 不再预拆块、不给每块单独标注入口。
///
/// 交互（Juno 第二轮）：
/// - 长按/拖选任意文本范围，停稳后先吸附到完整句子/词语边界再**直接弹出提问框**；
/// - 高亮是明确的标注样式（品牌色浅底 + 下划线），不是系统灰底选区；
/// - 批问答案展开只留大卡片（收起的标注是纵向单行入口，同一时刻不并存），
///   不再给高亮与批问混用同一套编号：按原文位置排列，批问挂「问」小标记；
/// - 点高亮展开对应回答卡片；点回答/入口把原文对应高亮加粗定位；
/// - 删除藏进卡片右上角小菜单或单行入口长按，不与引用挤一行。
class AnnotatedAnswer extends StatefulWidget {
  const AnnotatedAnswer({
    super.key,
    required this.message,
    required this.controller,
    this.focusAnnotationId,
  });

  final ConversationMessage message;
  final ConversationController controller;

  /// 从标注清单跳回原文时要展开的标注 id。
  final String? focusAnnotationId;

  @override
  State<AnnotatedAnswer> createState() => _AnnotatedAnswerState();
}

class _AnnotatedAnswerState extends State<AnnotatedAnswer> {
  final GlobalKey<AnnotatableTextState> _textKey =
      GlobalKey<AnnotatableTextState>();
  String? _expandedId;
  String? _focusedId;
  AnnotationRange? _pendingRange;
  bool _composerOpen = false;

  @override
  void initState() {
    super.initState();
    _expandedId = widget.focusAnnotationId;
    _focusedId = widget.focusAnnotationId;
  }

  @override
  void didUpdateWidget(AnnotatedAnswer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.focusAnnotationId != null &&
        widget.focusAnnotationId != oldWidget.focusAnnotationId) {
      setState(() {
        _expandedId = widget.focusAnnotationId;
        _focusedId = widget.focusAnnotationId;
      });
    }
  }

  void _toggleAnnotation(Annotation annotation) {
    setState(() {
      if (_expandedId == annotation.id) {
        _expandedId = null;
        _focusedId = null;
      } else {
        _expandedId = annotation.id;
        _focusedId = annotation.id;
      }
    });
  }

  /// 点回答/入口：把原文对应高亮加粗定位（已展开时保持展开）。
  void _focusOriginal(Annotation annotation) {
    if (_focusedId == annotation.id) return;
    setState(() => _focusedId = annotation.id);
  }

  Future<void> _confirmDelete(Annotation annotation) async {
    final ok = await confirmDeleteAnnotation(context);
    if (!ok || !mounted) return;
    widget.controller.removeAnnotation(
      messageId: widget.message.id,
      annotationId: annotation.id,
    );
    setState(() {
      if (_expandedId == annotation.id) {
        _expandedId = null;
        _focusedId = null;
      }
    });
  }

  void _addHighlight(AnnotationRange range) {
    final added = widget.controller.addAnnotation(
      messageId: widget.message.id,
      start: range.start,
      end: range.end,
    );
    if (added != null && mounted) {
      setState(() {
        _expandedId = added.id;
        _focusedId = added.id;
      });
    }
    _textKey.currentState?.clearSelection();
  }

  /// 弹出提问框（选区停稳自动调用 / 菜单「标注提问」也会走这里）。
  Future<void> _openComposer(AnnotationRange range) async {
    if (_composerOpen || !mounted) return;
    final text = widget.message.document.plainText;
    if (!range.isValid || range.start < 0 || range.end > text.length) return;
    _composerOpen = true;
    setState(() => _pendingRange = range);
    // 尽量把划线所在的回答滚到上方，提问框从底部呼出时不遮原文。
    final textContext = _textKey.currentContext;
    if (textContext != null) {
      await Scrollable.ensureVisible(
        textContext,
        alignment: 0.04,
        duration: const Duration(milliseconds: 180),
      );
    }
    if (!mounted) {
      _composerOpen = false;
      return;
    }
    final quote = text.substring(range.start, range.end);
    final result = await showAnnotationComposer(context, quote: quote);
    if (!mounted) {
      _composerOpen = false;
      return;
    }
    _composerOpen = false;
    setState(() => _pendingRange = null);
    _textKey.currentState?.clearSelection();
    if (result == null) return;
    switch (result.action) {
      case AnnotationComposerAction.cancel:
        return;
      case AnnotationComposerAction.reselect:
        showAppNotice(
          context,
          message: DayGetStrings.of(context).reselectOnDocumentNotice,
        );
        return;
      case AnnotationComposerAction.highlightOnly:
        _addHighlight(range);
        return;
      case AnnotationComposerAction.ask:
        final added = widget.controller.addAnnotation(
          messageId: widget.message.id,
          start: range.start,
          end: range.end,
          question: result.question,
        );
        if (added != null && mounted) {
          setState(() {
            _expandedId = added.id;
            _focusedId = added.id;
          });
        }
        return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    final s = DayGetStrings.of(context);
    final message = widget.message;
    final controller = widget.controller;
    final document = message.document;
    final ordered = controller.orderedActive(message);
    final orphans = controller.orphanAnnotations(message);
    final candidates = BatchQuestion.candidates(ordered);
    final batchBusy = controller.batchBusyMessageId == message.id;
    final batchError = controller.batchErrorFor(message.id);
    final batchInfo = controller.batchInfoFor(message.id);
    final expanded = _expandedId == null
        ? null
        : ordered.where((a) => a.id == _expandedId).firstOrNull;
    final collapsedRows = [
      for (final annotation in ordered)
        if (annotation.id != _expandedId) annotation,
    ];

    return Align(
      alignment: Alignment.centerLeft,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _textKey.currentState?.clearSelection(),
        child: Container(
          width: double.infinity,
          padding: themedInsets(
            context,
            const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          ),
          decoration: BoxDecoration(
            color: tokens.extras.surfaceVariant,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(22),
              topRight: Radius.circular(22),
              bottomLeft: Radius.circular(6),
              bottomRight: Radius.circular(22),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AnnotatableText(
                key: _textKey,
                document: document,
                annotations: ordered,
                pendingRange: _pendingRange,
                focusedAnnotationId: _focusedId,
                enabled: !controller.busy,
                onSelectionSettled: (range) => unawaited(_openComposer(range)),
                onAskRequested: (range) => unawaited(_openComposer(range)),
                onHighlightRequested: _addHighlight,
                onAnnotationTap: _toggleAnnotation,
              ),
              // 展开只留大卡片（对应单行入口收起），不并存。
              if (expanded != null) ...[
                SizedBox(height: themedSpace(context, 10)),
                _AnnotationExpansionCard(
                  key: ValueKey('annotation-expansion-${expanded.id}'),
                  annotation: expanded,
                  answer: message.answerFor(expanded),
                  onFocusOriginal: () => _focusOriginal(expanded),
                  onDelete: () => unawaited(_confirmDelete(expanded)),
                ),
              ],
              if (collapsedRows.isNotEmpty) ...[
                SizedBox(height: themedSpace(context, 10)),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < collapsedRows.length; i++) ...[
                      if (i > 0) const SizedBox(height: 6),
                      _AnnotationRow(
                        key: ValueKey(
                          'annotation-badge-${collapsedRows[i].id}',
                        ),
                        annotation: collapsedRows[i],
                        answered: message.answerFor(collapsedRows[i]) != null,
                        onTap: () => _toggleAnnotation(collapsedRows[i]),
                        onLongPress: () =>
                            unawaited(_confirmDelete(collapsedRows[i])),
                      ),
                    ],
                  ],
                ),
              ],
              if (candidates.isNotEmpty) ...[
                SizedBox(height: themedSpace(context, 10)),
                Row(
                  children: [
                    SmallSecondaryButton(
                      key: ValueKey('batch-ask-${message.id}'),
                      text: batchBusy
                          ? s.batchAsking
                          : s.batchAskButton(candidates.length),
                      enabled:
                          !batchBusy && controller.batchBusyMessageId == null,
                      onPressed: () {
                        unawaited(controller.askBatch(message.id));
                      },
                    ),
                  ],
                ),
              ],
              if (batchInfo != null) ...[
                SizedBox(height: themedSpace(context, 6)),
                Text(
                  batchInfo,
                  style: tokens.textTheme.bodySmall?.copyWith(
                    color: tokens.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              if (batchError != null) ...[
                SizedBox(height: themedSpace(context, 8)),
                AppNotice(message: batchError, severity: NoticeSeverity.error),
              ],
              if (orphans.isNotEmpty) ...[
                SizedBox(height: themedSpace(context, 10)),
                _OrphanSection(message: message, orphans: orphans),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// 收起的标注入口：纵向单行清单（问/高亮小标记 + 摘要 + 展开箭头），
/// 点开展开大卡片，长按删除；不再用 Wrap 堆芯片。
class _AnnotationRow extends StatelessWidget {
  const _AnnotationRow({
    super.key,
    required this.annotation,
    required this.answered,
    required this.onTap,
    required this.onLongPress,
  });

  final Annotation annotation;
  final bool answered;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    final scheme = tokens.colorScheme;
    final summary = annotation.hasQuestion
        ? annotation.question!
        : '「${annotation.quote}」';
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
                AnnotationTagBadge(hasQuestion: annotation.hasQuestion),
                SizedBox(width: themedSpace(context, 8)),
                Expanded(
                  child: Text(
                    summary,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tokens.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurface,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                if (answered) ...[
                  const SizedBox(width: 6),
                  Icon(Icons.check_circle, size: 15, color: scheme.primary),
                ],
                const SizedBox(width: 2),
                Icon(
                  Icons.chevron_right,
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

/// 就近展开的标注大卡片：引用 + 问题 + 回答；整卡点按定位原文高亮，
/// 删除收进右上角小菜单。
class _AnnotationExpansionCard extends StatelessWidget {
  const _AnnotationExpansionCard({
    super.key,
    required this.annotation,
    required this.answer,
    required this.onFocusOriginal,
    required this.onDelete,
  });

  final Annotation annotation;
  final AnnotationAnswer? answer;
  final VoidCallback onFocusOriginal;
  final VoidCallback onDelete;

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
          padding: const EdgeInsets.fromLTRB(12, 8, 6, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  AnnotationTagBadge(hasQuestion: annotation.hasQuestion),
                  SizedBox(width: themedSpace(context, 8)),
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
                  child: Text(
                    s.pureHighlightNoQuestion,
                    style: tokens.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
              if (answer != null) ...[
                SizedBox(height: themedSpace(context, 8)),
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: _LabeledLine(label: s.answerLabel, text: answer!.text),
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
            ],
          ),
        ),
      ),
    );
  }
}

class _LabeledLine extends StatelessWidget {
  const _LabeledLine({required this.label, required this.text});

  final String label;
  final String text;

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: tokens.textTheme.labelSmall?.copyWith(
            color: tokens.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 2),
        Text(text, style: tokens.textTheme.bodyMedium),
      ],
    );
  }
}

/// 失配标注区：不静默丢、不错锚（详情直接就地展示）。
class _OrphanSection extends StatelessWidget {
  const _OrphanSection({required this.message, required this.orphans});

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
