import 'dart:async';

import 'package:kit/kit_ui.dart'
    show
        AppNotice,
        KitTheme,
        NoticeSeverity,
        SmallSecondaryButton,
        TextActionButton,
        showAppNotice,
        themedInsets,
        themedSpace;
import 'package:material_ui/material_ui.dart';

import '../chat/annotation.dart';
import '../chat/batch_question.dart';
import '../chat/conversation_controller.dart';
import '../chat/conversation_message.dart';
import '../i18n/dayget_strings.dart';
import 'annotation_composer.dart';
import 'annotatable_text.dart';

/// 已完成的助手回答：整段连续文本（段落/列表/Markdown 排版保留），
/// 不再预拆块、不给每块单独标注入口。
///
/// 交互：
/// - 长按/拖选任意文本范围，停顿后**直接弹出提问框**（默认带上划的那句，
///   底部半屏不遮原文，引用范围可在浮层里点「重新划选」纠正）；
/// - 系统选区菜单保留「标注提问」「高亮」备用入口（纯高亮不挡主路径）；
/// - 提问框打开期间待确认范围高亮保持可见；提交后高亮显示，
///   对应 ①②③ 徽章列在回答下方；
/// - 批问回答就近展开在划线（回答文本）下方：点高亮文本或徽章展开详情卡片，
///   不跳对话底部；底部提供批问与未定位标注区。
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
  AnnotationRange? _pendingRange;
  bool _composerOpen = false;

  @override
  void initState() {
    super.initState();
    _expandedId = widget.focusAnnotationId;
  }

  @override
  void didUpdateWidget(AnnotatedAnswer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.focusAnnotationId != null &&
        widget.focusAnnotationId != oldWidget.focusAnnotationId) {
      setState(() => _expandedId = widget.focusAnnotationId);
    }
  }

  void _toggleExpanded(Annotation annotation) {
    setState(() {
      _expandedId = _expandedId == annotation.id ? null : annotation.id;
    });
  }

  void _addHighlight(AnnotationRange range) {
    final added = widget.controller.addAnnotation(
      messageId: widget.message.id,
      start: range.start,
      end: range.end,
    );
    if (added != null && mounted) {
      setState(() => _expandedId = added.id);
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
          setState(() => _expandedId = added.id);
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
    final numberById = <String, int>{
      for (var i = 0; i < ordered.length; i++) ordered[i].id: i + 1,
    };
    final orphans = controller.orphanAnnotations(message);
    final candidates = BatchQuestion.candidates(ordered);
    final batchBusy = controller.batchBusyMessageId == message.id;
    final batchError = controller.batchErrorFor(message.id);
    final batchInfo = controller.batchInfoFor(message.id);
    final expanded = _expandedId == null
        ? null
        : ordered.where((a) => a.id == _expandedId).firstOrNull;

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
                annotationNumbers: numberById,
                pendingRange: _pendingRange,
                enabled: !controller.busy,
                onSelectionSettled: (range) => unawaited(_openComposer(range)),
                onAskRequested: (range) => unawaited(_openComposer(range)),
                onHighlightRequested: _addHighlight,
                onAnnotationTap: _toggleExpanded,
              ),
              // 批问回答就近展开在划线（回答文本）下方，不跳对话底部。
              if (expanded != null) ...[
                SizedBox(height: themedSpace(context, 10)),
                _AnnotationExpansionCard(
                  key: ValueKey('annotation-expansion-${expanded.id}'),
                  annotation: expanded,
                  number: numberById[expanded.id],
                  answer: message.answerFor(expanded),
                  onDelete: () {
                    controller.removeAnnotation(
                      messageId: message.id,
                      annotationId: expanded.id,
                    );
                    setState(() {
                      if (_expandedId == expanded.id) _expandedId = null;
                    });
                  },
                ),
              ],
              if (ordered.isNotEmpty) ...[
                SizedBox(height: themedSpace(context, 10)),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final annotation in ordered)
                      _AnnotationBadge(
                        key: ValueKey('annotation-badge-${annotation.id}'),
                        annotation: annotation,
                        number: numberById[annotation.id] ?? 1,
                        answer: message.answerFor(annotation),
                        expanded: annotation.id == _expandedId,
                        onTap: () => _toggleExpanded(annotation),
                      ),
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

/// 就近展开的标注详情卡：引用句 + 问题 + 回答 + 删除。
/// 点高亮文本或徽章即展开在回答文本正下方。
class _AnnotationExpansionCard extends StatelessWidget {
  const _AnnotationExpansionCard({
    super.key,
    required this.annotation,
    required this.number,
    required this.answer,
    required this.onDelete,
  });

  final Annotation annotation;
  final int? number;
  final AnnotationAnswer? answer;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    final scheme = tokens.colorScheme;
    final s = DayGetStrings.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: tokens.isDark ? 0.55 : 0.85),
        borderRadius: tokens.shapes.small,
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (number != null) ...[
                Text(
                  circledNumber(number!),
                  style: tokens.textTheme.bodyMedium?.copyWith(
                    color: scheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SizedBox(width: themedSpace(context, 6)),
              ],
              Expanded(
                child: Text(
                  '「${annotation.quote}」',
                  style: tokens.textTheme.bodyMedium,
                ),
              ),
              TextActionButton(
                key: ValueKey('delete-annotation-${annotation.id}'),
                text: s.deleteAction,
                onPressed: onDelete,
              ),
            ],
          ),
          if (annotation.hasQuestion) ...[
            const SizedBox(height: 4),
            _LabeledLine(label: s.questionLabel, text: annotation.question!),
          ] else ...[
            const SizedBox(height: 4),
            Text(
              s.pureHighlightNoQuestion,
              style: tokens.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
          if (answer != null) ...[
            SizedBox(height: themedSpace(context, 8)),
            _LabeledLine(label: s.answerLabel, text: answer!.text),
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

/// 序号徽章胶囊：① + 问题摘要（或「高亮」）+ 回填答案预览，点开在原文下展开详情。
class _AnnotationBadge extends StatelessWidget {
  const _AnnotationBadge({
    super.key,
    required this.annotation,
    required this.number,
    required this.onTap,
    required this.expanded,
    this.answer,
  });

  final Annotation annotation;
  final int number;
  final VoidCallback onTap;
  final bool expanded;
  final AnnotationAnswer? answer;

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    final scheme = tokens.colorScheme;
    final s = DayGetStrings.of(context);
    final alpha = expanded
        ? (tokens.isDark ? 0.30 : 0.14)
        : (tokens.isDark ? 0.18 : 0.08);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44, maxWidth: 240),
      child: Material(
        color: scheme.primary.withValues(alpha: alpha),
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      circledNumber(number),
                      style: tokens.textTheme.bodyMedium?.copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        annotation.hasQuestion
                            ? annotation.question!
                            : s.highlightLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tokens.textTheme.labelMedium?.copyWith(
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                    if (answer != null) ...[
                      const SizedBox(width: 4),
                      Icon(Icons.check_circle, size: 14, color: scheme.primary),
                    ],
                  ],
                ),
                // 批问答案直接在原文旁的标注徽章里预览（点开看全文）。
                if (answer != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    answer!.text,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: tokens.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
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
