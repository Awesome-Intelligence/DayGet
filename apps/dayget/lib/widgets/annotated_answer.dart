import 'dart:async';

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
import '../chat/batch_question.dart';
import '../chat/content_block.dart';
import '../chat/conversation_controller.dart';
import '../chat/conversation_message.dart';
import 'annotation_dialog.dart';

/// 已完成的助手回答：按块渲染（高亮 + 序号徽章），底部提供批问与未定位标注区。
///
/// 选区标注在单块 `SelectableText` 内完成（跨块天然不支持：每块独立选择）；
/// 选中文字后系统上下文菜单多一项「标注提问」，留空问题 = 纯高亮。
class AnnotatedAnswer extends StatelessWidget {
  const AnnotatedAnswer({
    super.key,
    required this.message,
    required this.controller,
  });

  final ConversationMessage message;
  final ConversationController controller;

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    final ordered = controller.orderedActive(message);
    final numberById = <String, int>{
      for (var i = 0; i < ordered.length; i++) ordered[i].id: i + 1,
    };
    final orphans = controller.orphanAnnotations(message);
    final candidates = BatchQuestion.candidates(ordered);
    final batchBusy = controller.batchBusyMessageId == message.id;
    final batchError = controller.batchErrorFor(message.id);
    final batchInfo = controller.batchInfoFor(message.id);

    return Align(
      alignment: Alignment.centerLeft,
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
            for (var i = 0; i < message.blocks.length; i++) ...[
              if (i > 0) SizedBox(height: themedSpace(context, 8)),
              _BlockView(
                message: message,
                block: message.blocks[i],
                annotations: ordered
                    .where((a) => a.blockId == message.blocks[i].id)
                    .toList(),
                numberById: numberById,
                controller: controller,
              ),
            ],
            if (candidates.isNotEmpty) ...[
              SizedBox(height: themedSpace(context, 10)),
              Row(
                children: [
                  SmallSecondaryButton(
                    key: ValueKey('batch-ask-${message.id}'),
                    text: batchBusy ? '批问中…' : '批问 ${candidates.length} 条',
                    enabled: !batchBusy && controller.batchBusyMessageId == null,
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
    );
  }
}

/// 单块渲染：`SelectableText.rich`（高亮/行内样式）+ 序号徽章。
class _BlockView extends StatelessWidget {
  const _BlockView({
    required this.message,
    required this.block,
    required this.annotations,
    required this.numberById,
    required this.controller,
  });

  final ConversationMessage message;
  final ContentBlock block;
  final List<Annotation> annotations;
  final Map<String, int> numberById;
  final ConversationController controller;

  Future<void> _promptAnnotation(
    BuildContext context,
    int start,
    int end,
  ) async {
    final question = await InputDialog.show(
      context,
      title: '标注提问',
      hint: '输入你的问题（留空则仅高亮）',
      singleLine: false,
      confirmText: '标注',
    );
    if (question == null) return;
    controller.addAnnotation(
      messageId: message.id,
      blockId: block.id,
      start: start,
      end: end,
      question: question,
    );
  }

  Widget _contextMenu(EditableTextState state, BuildContext context) {
    final items = List<ContextMenuButtonItem>.from(
      state.contextMenuButtonItems,
    );
    final selection = state.textEditingValue.selection;
    if (selection.isValid && !selection.isCollapsed) {
      final start = selection.start < selection.end
          ? selection.start
          : selection.end;
      final end = selection.start < selection.end
          ? selection.end
          : selection.start;
      final clampedStart = start.clamp(0, block.plainText.length);
      final clampedEnd = end.clamp(0, block.plainText.length);
      if (clampedEnd > clampedStart) {
        items.add(
          ContextMenuButtonItem(
            label: '标注提问',
            onPressed: () {
              state.hideToolbar();
              unawaited(_promptAnnotation(context, clampedStart, clampedEnd));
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

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    final baseStyle = switch (block.type) {
      BlockType.heading => tokens.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w700,
          color: tokens.colorScheme.onSurface,
        ),
      BlockType.code || BlockType.table =>
        tokens.textTheme.bodyMedium?.copyWith(
          fontFamily: 'monospace',
          height: 1.4,
          color: tokens.colorScheme.onSurface,
        ),
      BlockType.listItem || BlockType.paragraph =>
        tokens.textTheme.bodyLarge?.copyWith(
          color: tokens.colorScheme.onSurface,
        ),
    };
    final span = TextSpan(
      style: baseStyle,
      children: _buildSpans(context),
    );
    final selectable = SelectableText.rich(
      span,
      contextMenuBuilder: (ctx, state) => _contextMenu(state, ctx),
    );

    Widget blockWidget;
    switch (block.type) {
      case BlockType.code:
      case BlockType.table:
        blockWidget = Container(
          width: double.infinity,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: tokens.colorScheme.surface.withValues(alpha: 0.7),
            borderRadius: tokens.shapes.small,
          ),
          child: selectable,
        );
      case BlockType.listItem:
        blockWidget = Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('•  ', style: baseStyle),
            Expanded(child: selectable),
          ],
        );
      case BlockType.heading:
      case BlockType.paragraph:
        blockWidget = selectable;
    }

    final chips = annotations.isEmpty
        ? null
        : Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final annotation in annotations)
                  _AnnotationBadge(
                    key: ValueKey('annotation-badge-${annotation.id}'),
                    annotation: annotation,
                    number: numberById[annotation.id] ?? 1,
                    answer: message.answerFor(annotation),
                  ),
              ],
            ),
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        blockWidget,
        ?chips,
      ],
    );
  }

  /// 把块文本按「行内样式区间 ∪ 高亮区间」切段，生成带样式的 TextSpan。
  List<InlineSpan> _buildSpans(BuildContext context) {
    final tokens = KitTheme.of(context);
    final text = block.plainText;
    final length = text.length;
    final boundaries = <int>{0, length};
    for (final style in block.inlineStyles) {
      if (style.start >= 0 && style.end <= length) {
        boundaries
          ..add(style.start)
          ..add(style.end);
      }
    }
    for (final annotation in annotations) {
      if (annotation.start >= 0 && annotation.end <= length) {
        boundaries
          ..add(annotation.start)
          ..add(annotation.end);
      }
    }
    final sorted = boundaries.toList()..sort();
    final highlight = tokens.colorScheme.primary.withValues(
      alpha: tokens.isDark ? 0.30 : 0.14,
    );
    final spans = <InlineSpan>[];
    for (var i = 0; i < sorted.length - 1; i++) {
      final start = sorted[i];
      final end = sorted[i + 1];
      if (end <= start) continue;
      final styles = block.inlineStyles
          .where((s) => s.start <= start && s.end >= end)
          .map((s) => s.style)
          .toSet();
      final covered = annotations.any(
        (a) => a.start <= start && a.end >= end,
      );
      TextStyle? style;
      if (styles.contains(InlineStyle.bold)) {
        style = (style ?? const TextStyle()).copyWith(
          fontWeight: FontWeight.w700,
        );
      }
      if (styles.contains(InlineStyle.italic)) {
        style = (style ?? const TextStyle()).copyWith(
          fontStyle: FontStyle.italic,
        );
      }
      if (styles.contains(InlineStyle.code)) {
        style = (style ?? const TextStyle()).copyWith(
          fontFamily: 'monospace',
          backgroundColor: tokens.colorScheme.surface.withValues(alpha: 0.7),
        );
      }
      if (styles.contains(InlineStyle.strikethrough)) {
        style = (style ?? const TextStyle()).copyWith(
          decoration: TextDecoration.lineThrough,
        );
      }
      if (styles.contains(InlineStyle.link)) {
        style = (style ?? const TextStyle()).copyWith(
          color: tokens.colorScheme.primary,
          decoration: TextDecoration.underline,
        );
      }
      if (covered) {
        style = (style ?? const TextStyle()).copyWith(
          backgroundColor: highlight,
        );
      }
      spans.add(
        TextSpan(
          text: text.substring(start, end),
          style: style,
        ),
      );
    }
    return spans;
  }
}

/// 序号徽章胶囊：① + 问题摘要（或「高亮」），点开看问题/答案。
class _AnnotationBadge extends StatelessWidget {
  const _AnnotationBadge({
    super.key,
    required this.annotation,
    required this.number,
    this.answer,
  });

  final Annotation annotation;
  final int number;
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
          onTap: () => showAnnotationDetail(
            context,
            annotation: annotation,
            number: number,
            answer: answer,
          ),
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
  const _OrphanSection({required this.message, required this.orphans});

  final ConversationMessage message;
  final List<Annotation> orphans;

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
              onTap: () => showAnnotationDetail(
                context,
                annotation: annotation,
                number: null,
                answer: message.answerFor(annotation),
              ),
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
