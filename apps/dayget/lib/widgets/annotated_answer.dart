import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show TapGestureRecognizer;
import 'package:kit/kit_ui.dart'
    show
        AppNotice,
        InputDialog,
        KitTheme,
        NoticeSeverity,
        SmallSecondaryButton,
        themedInsets,
        themedSpace;
import 'package:material_ui/material_ui.dart';

import '../chat/annotation.dart';
import '../chat/answer_document.dart';
import '../chat/batch_question.dart';
import '../chat/content_block.dart';
import '../chat/conversation_controller.dart';
import '../chat/conversation_message.dart';
import 'annotation_dialog.dart';

/// 已完成的助手回答：整段连续文本（段落/列表/Markdown 排版保留），
/// 不再预拆块、不给每块单独标注入口。
///
/// 交互：
/// - 长按/拖选任意文本范围 → 系统选区菜单追加「标注提问」「高亮」；
/// - 选区高亮显示，对应 ①②③ 徽章列在回答下方（点徽章或高亮文本看问题/答案、可删除）；
/// - 点空白取消选区；底部提供批问与未定位标注区。
class AnnotatedAnswer extends StatefulWidget {
  const AnnotatedAnswer({
    super.key,
    required this.message,
    required this.controller,
  });

  final ConversationMessage message;
  final ConversationController controller;

  @override
  State<AnnotatedAnswer> createState() => _AnnotatedAnswerState();
}

class _AnnotatedAnswerState extends State<AnnotatedAnswer> {
  final FocusNode _focusNode = FocusNode();
  final Map<String, TapGestureRecognizer> _recognizers = {};
  int _selectionEpoch = 0;
  bool _hadFocus = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_handleFocusChange);
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocusChange);
    _focusNode.dispose();
    for (final recognizer in _recognizers.values) {
      recognizer.dispose();
    }
    _recognizers.clear();
    super.dispose();
  }

  /// 焦点离开文本时重建 SelectableText，折叠残留选区与高亮。
  void _handleFocusChange() {
    final hasFocus = _focusNode.hasFocus;
    if (_hadFocus && !hasFocus && mounted) {
      setState(() => _selectionEpoch++);
    }
    _hadFocus = hasFocus;
  }

  /// 点气泡空白：取消选区（重建 SelectableText 清空内部选区并收起菜单）。
  void _clearSelection() {
    if (!_focusNode.hasFocus) return;
    _focusNode.unfocus();
    if (mounted) setState(() => _selectionEpoch++);
  }

  void _resetSelection() {
    _focusNode.unfocus();
    if (mounted) setState(() => _selectionEpoch++);
  }

  Future<void> _promptQuestion(int start, int end) async {
    final question = await InputDialog.show(
      context,
      title: '标注提问',
      hint: '输入你的问题（留空则仅高亮）',
      singleLine: false,
      confirmText: '标注',
    );
    if (!mounted || question == null) return;
    widget.controller.addAnnotation(
      messageId: widget.message.id,
      start: start,
      end: end,
      question: question,
    );
    _resetSelection();
  }

  void _addHighlight(int start, int end) {
    widget.controller.addAnnotation(
      messageId: widget.message.id,
      start: start,
      end: end,
    );
    _resetSelection();
  }

  Future<void> _openDetail(
    Annotation annotation,
    int? number,
    AnnotationAnswer? answer,
  ) {
    return showAnnotationDetail(
      context,
      annotation: annotation,
      number: number,
      answer: answer,
      onDelete: () {
        widget.controller.removeAnnotation(
          messageId: widget.message.id,
          annotationId: annotation.id,
        );
      },
    );
  }

  TapGestureRecognizer _recognizerFor(
    Annotation annotation,
    VoidCallback onTap,
  ) {
    final existing = _recognizers[annotation.id];
    if (existing != null) {
      existing.onTap = onTap;
      return existing;
    }
    final recognizer = TapGestureRecognizer()..onTap = onTap;
    _recognizers[annotation.id] = recognizer;
    return recognizer;
  }

  Widget _contextMenu(EditableTextState state) {
    final items = List<ContextMenuButtonItem>.from(
      state.contextMenuButtonItems,
    );
    final selection = state.textEditingValue.selection;
    final length = widget.message.document.plainText.length;
    if (selection.isValid && !selection.isCollapsed) {
      final start = math.min(selection.start, selection.end).clamp(0, length);
      final end = math.max(selection.start, selection.end).clamp(0, length);
      if (end > start) {
        items.add(
          ContextMenuButtonItem(
            label: '标注提问',
            onPressed: () {
              state.hideToolbar();
              unawaited(_promptQuestion(start, end));
            },
          ),
        );
        items.add(
          ContextMenuButtonItem(
            label: '高亮',
            onPressed: () {
              state.hideToolbar();
              _addHighlight(start, end);
            },
          ),
        );
      }
    }
    return AdaptiveTextSelectionToolbar.buttonItems(
      anchors: state.contextMenuAnchors,
      buttonItems: items,
    );
  }

  TextStyle _baseStyle(BuildContext context, BlockType? type) {
    final tokens = KitTheme.of(context);
    final body = tokens.textTheme.bodyLarge?.copyWith(
      color: tokens.colorScheme.onSurface,
    );
    switch (type) {
      case BlockType.heading:
        return (tokens.textTheme.titleMedium ?? body)?.copyWith(
              fontWeight: FontWeight.w700,
              color: tokens.colorScheme.onSurface,
            ) ??
            const TextStyle();
      case BlockType.code:
      case BlockType.table:
        return (tokens.textTheme.bodyMedium ?? body)?.copyWith(
              fontFamily: 'monospace',
              height: 1.4,
              color: tokens.colorScheme.onSurface,
            ) ??
            const TextStyle();
      case BlockType.listItem:
      case BlockType.paragraph:
      case null:
        return body ?? const TextStyle();
    }
  }

  /// 把整段文本按「块边界 ∪ 行内样式 ∪ 高亮区间」切段，生成带样式的 TextSpan。
  /// 拼接后的纯文本与 `document.plainText` 完全一致，偏移即选区偏移。
  List<InlineSpan> _buildSpans(
    BuildContext context,
    AnswerDocument document,
    List<Annotation> active,
    Map<String, int> numberById,
  ) {
    final tokens = KitTheme.of(context);
    final text = document.plainText;
    final length = text.length;
    if (length == 0) return const <InlineSpan>[];
    final boundaries = <int>{0, length};
    for (final block in document.blocks) {
      if (block.start >= 0 && block.end <= length) {
        boundaries
          ..add(block.start)
          ..add(block.end);
      }
    }
    for (final style in document.inlineStyles) {
      if (style.start >= 0 && style.end <= length) {
        boundaries
          ..add(style.start)
          ..add(style.end);
      }
    }
    for (final annotation in active) {
      if (annotation.start >= 0 &&
          annotation.end <= length &&
          annotation.end > annotation.start) {
        boundaries
          ..add(annotation.start)
          ..add(annotation.end);
      }
    }
    final sorted = boundaries.toList()..sort();
    final highlight = tokens.colorScheme.primary.withValues(
      alpha: tokens.isDark ? 0.30 : 0.14,
    );
    final codeBackground = tokens.colorScheme.surface.withValues(alpha: 0.7);
    final spans = <InlineSpan>[];
    for (var i = 0; i < sorted.length - 1; i++) {
      final start = sorted[i];
      final end = sorted[i + 1];
      if (end <= start) continue;
      final block = document.blocks
          .where((b) => b.start <= start && b.end >= end)
          .firstOrNull;
      final styles = document.inlineStyles
          .where((s) => s.start <= start && s.end >= end)
          .map((s) => s.style)
          .toSet();
      final covering = active
          .where((a) => a.start <= start && a.end >= end)
          .toList(growable: false);
      var style = _baseStyle(context, block?.type);
      Color? background = (block?.type == BlockType.code ||
              block?.type == BlockType.table)
          ? codeBackground
          : null;
      if (styles.contains(InlineStyle.bold)) {
        style = style.copyWith(fontWeight: FontWeight.w700);
      }
      if (styles.contains(InlineStyle.italic)) {
        style = style.copyWith(fontStyle: FontStyle.italic);
      }
      if (styles.contains(InlineStyle.code)) {
        style = style.copyWith(fontFamily: 'monospace');
        background = codeBackground;
      }
      if (styles.contains(InlineStyle.strikethrough)) {
        style = style.copyWith(decoration: TextDecoration.lineThrough);
      }
      if (styles.contains(InlineStyle.link)) {
        style = style.copyWith(
          color: tokens.colorScheme.primary,
          decoration: TextDecoration.underline,
        );
      }
      TapGestureRecognizer? recognizer;
      if (covering.isNotEmpty) {
        background = highlight;
        final first = covering.first;
        recognizer = _recognizerFor(
          first,
          () => unawaited(
            _openDetail(
              first,
              numberById[first.id],
              widget.message.answerFor(first),
            ),
          ),
        );
      }
      if (background != null) {
        style = style.copyWith(backgroundColor: background);
      }
      spans.add(
        TextSpan(
          text: text.substring(start, end),
          style: style,
          recognizer: recognizer,
        ),
      );
    }
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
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

    final selectable = SelectableText.rich(
      TextSpan(
        style: _baseStyle(context, BlockType.paragraph),
        children: _buildSpans(context, document, ordered, numberById),
      ),
      key: ValueKey('answer-text-${message.id}-$_selectionEpoch'),
      focusNode: _focusNode,
      contextMenuBuilder: (ctx, state) => _contextMenu(state),
    );

    return Align(
      alignment: Alignment.centerLeft,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _clearSelection,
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
              selectable,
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
                        onTap: () => unawaited(
                          _openDetail(
                            annotation,
                            numberById[annotation.id],
                            message.answerFor(annotation),
                          ),
                        ),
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
                      text: batchBusy ? '批问中…' : '批问 ${candidates.length} 条',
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
                _OrphanSection(
                  message: message,
                  orphans: orphans,
                  onOpen: (annotation) => unawaited(
                    _openDetail(
                      annotation,
                      null,
                      message.answerFor(annotation),
                    ),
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

/// 序号徽章胶囊：① + 问题摘要（或「高亮」）+ 回填答案预览，点开看问题/答案/删除。
class _AnnotationBadge extends StatelessWidget {
  const _AnnotationBadge({
    super.key,
    required this.annotation,
    required this.number,
    required this.onTap,
    this.answer,
  });

  final Annotation annotation;
  final int number;
  final VoidCallback onTap;
  final AnnotationAnswer? answer;

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    final scheme = tokens.colorScheme;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44, maxWidth: 240),
      child: Material(
        color: scheme.primary.withValues(alpha: tokens.isDark ? 0.18 : 0.08),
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
                        annotation.hasQuestion ? annotation.question! : '高亮',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tokens.textTheme.labelMedium?.copyWith(
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                    if (answer != null) ...[
                      const SizedBox(width: 4),
                      Icon(
                        Icons.check_circle,
                        size: 14,
                        color: scheme.primary,
                      ),
                    ],
                  ],
                ),
                // 批问答案直接呈在原文旁的标注徽章里（不必点开也能看）。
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

/// 失配标注区：不静默丢、不错锚。
class _OrphanSection extends StatelessWidget {
  const _OrphanSection({
    required this.message,
    required this.orphans,
    required this.onOpen,
  });

  final ConversationMessage message;
  final List<Annotation> orphans;
  final ValueChanged<Annotation> onOpen;

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    final scheme = tokens.colorScheme;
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
                '未定位标注（${orphans.length}）',
                style: tokens.textTheme.labelLarge?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          for (final annotation in orphans)
            InkWell(
              key: ValueKey('orphan-annotation-${annotation.id}'),
              onTap: () => onOpen(annotation),
              child: Padding(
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
                        '问题：${annotation.question}',
                        style: tokens.textTheme.bodySmall,
                      ),
                    if (message.answerFor(annotation) != null)
                      Text(
                        '回答：${message.answerFor(annotation)!.text}',
                        style: tokens.textTheme.bodySmall,
                      ),
                    Text(
                      '原文已变化，无法定位',
                      style: tokens.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
