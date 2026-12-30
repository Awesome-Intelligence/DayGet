import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show TapGestureRecognizer;
import 'package:kit/kit_ui.dart' show KitTheme;
import 'package:material_ui/material_ui.dart';

import '../chat/annotation.dart';
import '../chat/answer_document.dart';
import '../chat/content_block.dart';
import '../chat/selection_snap.dart';
import '../i18n/dayget_strings.dart';

/// 一段可划线选词的连续回答文本（整段一个 SelectableText）：
///
/// - 长按 / 拖选结束后（停顿 [selectionSettleDelay]）回调
///   [onSelectionSettled]，由外层直接弹出提问框 —— 不再多一层菜单点击；
/// - 系统选区菜单仍保留「标注提问」「高亮」作为备用入口（纯高亮不挡主路径）；
/// - 已有标注高亮与正在提问的待确认范围（[pendingRange]）都直接渲染在
///   文本 span 的背景色上：即使键盘 / 提问框抢走焦点，高亮依旧可见；
/// - 点高亮文本回调 [onAnnotationTap]（就近展开问题与回答）。
///
/// 拼接后的纯文本与 `document.plainText` 完全一致，选区偏移即文档偏移。
class AnnotatableText extends StatefulWidget {
  const AnnotatableText({
    super.key,
    required this.document,
    required this.annotations,
    required this.onSelectionSettled,
    required this.onAnnotationTap,
    this.annotationNumbers = const {},
    this.pendingRange,
    this.focusedAnnotationId,
    this.onAskRequested,
    this.onHighlightRequested,
    this.enabled = true,
  });

  /// 整段回答文档（连续文本 + 块/行内样式区间）。
  final AnswerDocument document;

  /// 已锚定（active）标注：用于高亮与点击展开。
  final List<Annotation> annotations;

  /// 选区停稳后的回调（参数为校准到文档长度的范围）。
  final ValueChanged<AnnotationRange> onSelectionSettled;

  /// 点高亮文本的回调。
  final ValueChanged<Annotation> onAnnotationTap;

  /// 标注 id → 显示序号（①②③）。
  final Map<String, int> annotationNumbers;

  /// 正在提问 / 等待确认的引用范围（单独高亮，关闭提问框后清空）。
  final AnnotationRange? pendingRange;

  /// 点批问回答后要强调的原文标注 id（加粗下划线，和普通标注区分）。
  final String? focusedAnnotationId;

  /// 系统选区菜单「标注提问」入口；null 时菜单不出现该项。
  final ValueChanged<AnnotationRange>? onAskRequested;

  /// 系统选区菜单「高亮」入口；null 时不出现（示例区不允许落库）。
  final ValueChanged<AnnotationRange>? onHighlightRequested;

  /// false 时不触发自动弹提问框（如忙碌中）。
  final bool enabled;

  /// 选区停稳判定时长：拖动过程中每次变化都会重置，松手后约半秒触发。
  static const Duration selectionSettleDelay = Duration(milliseconds: 450);

  @override
  State<AnnotatableText> createState() => AnnotatableTextState();
}

class AnnotatableTextState extends State<AnnotatableText> {
  final FocusNode _focusNode = FocusNode();
  final Map<String, TapGestureRecognizer> _recognizers = {};
  Timer? _selectionDebounce;
  int _selectionEpoch = 0;
  bool _hadFocus = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_handleFocusChange);
  }

  @override
  void dispose() {
    _selectionDebounce?.cancel();
    _focusNode.removeListener(_handleFocusChange);
    _focusNode.dispose();
    for (final recognizer in _recognizers.values) {
      recognizer.dispose();
    }
    _recognizers.clear();
    super.dispose();
  }

  /// 清空当前选区（重建 SelectableText 折叠选区并收起系统菜单）。
  void clearSelection() {
    _selectionDebounce?.cancel();
    _focusNode.unfocus();
    if (mounted) setState(() => _selectionEpoch++);
  }

  /// 焦点离开文本时重建 SelectableText，折叠残留选区与选区高亮。
  void _handleFocusChange() {
    final hasFocus = _focusNode.hasFocus;
    if (_hadFocus && !hasFocus && mounted) {
      _selectionDebounce?.cancel();
      setState(() => _selectionEpoch++);
    }
    _hadFocus = hasFocus;
  }

  AnnotationRange? _normalize(TextSelection selection) {
    if (!selection.isValid || selection.isCollapsed) return null;
    final length = widget.document.plainText.length;
    final start = math.min(selection.start, selection.end).clamp(0, length);
    final end = math.max(selection.start, selection.end).clamp(0, length);
    if (end <= start) return null;
    return AnnotationRange(start, end);
  }

  void _handleSelectionChanged(
    TextSelection selection,
    SelectionChangedCause? cause,
  ) {
    _selectionDebounce?.cancel();
    if (!widget.enabled) return;
    final range = _normalize(selection);
    if (range == null) return;
    _selectionDebounce = Timer(AnnotatableText.selectionSettleDelay, () {
      if (!mounted || !widget.enabled) return;
      widget.onSelectionSettled(
        SelectionSnapper.snap(widget.document.plainText, range),
      );
    });
  }

  void _resetSelection() {
    _focusNode.unfocus();
    if (mounted) setState(() => _selectionEpoch++);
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

  Widget _contextMenu(BuildContext context, EditableTextState state) {
    final s = DayGetStrings.of(context);
    final items = List<ContextMenuButtonItem>.from(
      state.contextMenuButtonItems,
    );
    final rawRange = _normalize(state.textEditingValue.selection);
    final range = rawRange == null
        ? null
        : SelectionSnapper.snap(widget.document.plainText, rawRange);
    if (range != null) {
      if (widget.onAskRequested != null) {
        items.add(
          ContextMenuButtonItem(
            label: s.menuAskAnnotation,
            onPressed: () {
              _selectionDebounce?.cancel();
              state.hideToolbar();
              widget.onAskRequested!(range);
            },
          ),
        );
      }
      if (widget.onHighlightRequested != null) {
        items.add(
          ContextMenuButtonItem(
            label: s.highlightLabel,
            onPressed: () {
              _selectionDebounce?.cancel();
              state.hideToolbar();
              widget.onHighlightRequested!(range);
              _resetSelection();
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

  /// 把整段文本按「块边界 ∪ 行内样式 ∪ 高亮区间 ∪ 待确认范围」切段。
  List<InlineSpan> _buildSpans(BuildContext context) {
    final tokens = KitTheme.of(context);
    final document = widget.document;
    final text = document.plainText;
    final length = text.length;
    if (length == 0) return const <InlineSpan>[];
    final active = widget.annotations;
    final pending = widget.pendingRange;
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
    if (pending != null &&
        pending.isValid &&
        pending.start >= 0 &&
        pending.end <= length) {
      boundaries
        ..add(pending.start)
        ..add(pending.end);
    }
    final sorted = boundaries.toList()..sort();
    // 明确标注样式：品牌色浅底 + 品牌色下划线（不是系统灰底选区观感），
    // 与正文加粗重点区分；待确认范围更重一档；被定位的标注再加粗下划线。
    final accent = tokens.colorScheme.primary;
    final highlight = accent.withValues(alpha: tokens.isDark ? 0.24 : 0.10);
    final pendingHighlight = accent.withValues(
      alpha: tokens.isDark ? 0.38 : 0.20,
    );
    final focusedHighlight = accent.withValues(
      alpha: tokens.isDark ? 0.32 : 0.16,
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
      Color? background =
          (block?.type == BlockType.code || block?.type == BlockType.table)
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
      var underlineWidth = 0.0;
      if (covering.isNotEmpty) {
        final first = covering.first;
        final isFocused = first.id == widget.focusedAnnotationId;
        background = isFocused ? focusedHighlight : highlight;
        underlineWidth = isFocused ? 2.4 : 1.5;
        recognizer = _recognizerFor(first, () => widget.onAnnotationTap(first));
      }
      if (pending != null &&
          pending.isValid &&
          pending.start <= start &&
          pending.end >= end) {
        background = pendingHighlight;
        underlineWidth = 2.0;
      }
      if (background != null) {
        style = style.copyWith(backgroundColor: background);
      }
      if (underlineWidth > 0) {
        style = style.copyWith(
          decoration: TextDecoration.underline,
          decorationColor: accent,
          decorationThickness: underlineWidth,
          decorationStyle: TextDecorationStyle.solid,
        );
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
    return SelectableText.rich(
      TextSpan(
        style: _baseStyle(context, BlockType.paragraph),
        children: _buildSpans(context),
      ),
      key: ValueKey('selectable-$_selectionEpoch-${widget.document.hashCode}'),
      focusNode: _focusNode,
      onSelectionChanged: _handleSelectionChanged,
      contextMenuBuilder: (ctx, state) => _contextMenu(ctx, state),
    );
  }
}
