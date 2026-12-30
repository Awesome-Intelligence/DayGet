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
/// - 高亮三态分层（Juno 第三轮）：
///   1. 刚划选/待确认（[pendingRange]）：强底色、**无下划线**，像实时选区；
///   2. 已标注：很浅底色 + **细下划线**（[annotationUnderlineThickness]，不像超链接）；
///   3. 当前展开/聚焦（[focusedAnnotationId]）：底色加深 + 较粗下划线
///      （[focusedUnderlineThickness]）并闪一下，其余高亮同时变淡；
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

  /// 刚划选 / 正在提问的引用范围（选区态：强底色无下划线，关闭提问框后清空）。
  final AnnotationRange? pendingRange;

  /// 当前展开/从清单跳回要强调的原文标注 id（加深 + 闪烁，其余变淡）。
  final String? focusedAnnotationId;

  /// 系统选区菜单「标注提问」入口；null 时菜单不出现该项。
  final ValueChanged<AnnotationRange>? onAskRequested;

  /// 系统选区菜单「高亮」入口；null 时不出现（示例区不允许落库）。
  final ValueChanged<AnnotationRange>? onHighlightRequested;

  /// false 时不触发自动弹提问框（如忙碌中）。
  final bool enabled;

  /// 选区停稳判定时长：拖动过程中每次变化都会重置，松手后约半秒触发。
  static const Duration selectionSettleDelay = Duration(milliseconds: 450);

  /// 已标注态下划线粗细（细、轻，不像超链接）。
  static const double annotationUnderlineThickness = 0.9;

  /// 当前展开/聚焦态下划线粗细（加深强调）。
  static const double focusedUnderlineThickness = 1.6;

  /// 聚焦闪烁一次的总时长。
  static const Duration focusFlashDuration = Duration(milliseconds: 700);

  @override
  State<AnnotatableText> createState() => AnnotatableTextState();
}

class AnnotatableTextState extends State<AnnotatableText>
    with SingleTickerProviderStateMixin {
  final FocusNode _focusNode = FocusNode();
  final Map<String, TapGestureRecognizer> _recognizers = {};
  Timer? _selectionDebounce;
  int _selectionEpoch = 0;
  bool _hadFocus = false;
  late final AnimationController _flash;

  @override
  void initState() {
    super.initState();
    _flash = AnimationController(
      vsync: this,
      duration: AnnotatableText.focusFlashDuration,
    );
    if (widget.focusedAnnotationId != null) {
      _flash.forward(from: 0);
    }
    _focusNode.addListener(_handleFocusChange);
  }

  @override
  void didUpdateWidget(AnnotatableText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.focusedAnnotationId != null &&
        widget.focusedAnnotationId != oldWidget.focusedAnnotationId) {
      _flash.forward(from: 0);
    } else if (widget.focusedAnnotationId == null &&
        oldWidget.focusedAnnotationId != null) {
      _flash.stop();
      _flash.value = 0;
    }
  }

  @override
  void dispose() {
    _selectionDebounce?.cancel();
    _flash.dispose();
    _focusNode.removeListener(_handleFocusChange);
    _focusNode.dispose();
    for (final recognizer in _recognizers.values) {
      recognizer.dispose();
    }
    _recognizers.clear();
    super.dispose();
  }

  /// 当前闪烁强度 0..1（三角波：从 0 升到 1 再回到 0）。
  double get _flashPulse {
    final t = _flash.value;
    if (t <= 0 || t >= 1) return 0;
    return 1 - (2 * t - 1).abs();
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

  /// 把指定字符范围滚到可见区域中部（提问框升起 / 键盘弹起时避免划选句被切掉）。
  ///
  /// [bottomObstruction] 是屏幕底部被键盘 + 提问框占掉的高度（逻辑像素）；
  /// 可见区 = 滚动视口顶部 ~ min(视口底部, 屏高 − bottomObstruction)，
  /// 目标是把范围的中心线对齐到可见区垂直中心。
  Future<void> revealRange(
    AnnotationRange range, {
    double bottomObstruction = 0,
  }) async {
    if (!mounted) return;
    final scrollable = Scrollable.maybeOf(context);
    final renderObject = context.findRenderObject();
    if (scrollable == null ||
        renderObject is! RenderBox ||
        !renderObject.hasSize) {
      return;
    }
    final text = widget.document.plainText;
    final start = range.start.clamp(0, text.length);
    final end = range.end.clamp(0, text.length);
    if (end <= start) return;
    final painter = TextPainter(
      text: TextSpan(
        style: _baseStyle(context, BlockType.paragraph),
        children: _buildSpans(context),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout(maxWidth: renderObject.size.width);
    final startOffset = painter.getOffsetForCaret(
      TextPosition(offset: start),
      Rect.zero,
    );
    final endOffset = painter.getOffsetForCaret(
      TextPosition(offset: end),
      Rect.zero,
    );
    final lineHeight = painter.preferredLineHeight;
    painter.dispose();
    final centerLocalY = (startOffset.dy + endOffset.dy + lineHeight) / 2;
    final centerGlobalY = renderObject
        .localToGlobal(Offset(0, centerLocalY))
        .dy;
    final viewportObject = scrollable.context.findRenderObject();
    if (viewportObject is! RenderBox || !viewportObject.hasSize) return;
    final viewportTop = viewportObject.localToGlobal(Offset.zero).dy;
    final viewportBottom = viewportObject
        .localToGlobal(Offset(0, viewportObject.size.height))
        .dy;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final visibleBottom = math.min(
      viewportBottom,
      screenHeight - math.max(0, bottomObstruction),
    );
    if (visibleBottom <= viewportTop) return;
    final targetCenter = (viewportTop + visibleBottom) / 2;
    final position = scrollable.position;
    final target = (position.pixels + (centerGlobalY - targetCenter))
        .clamp(position.minScrollExtent, position.maxScrollExtent)
        .toDouble();
    if ((target - position.pixels).abs() < 0.5) return;
    await position.animateTo(
      target,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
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
    final accent = tokens.colorScheme.primary;
    final dark = tokens.isDark;
    final hasFocus = widget.focusedAnnotationId != null;
    final pulse = _flashPulse;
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
      Color? underlineColor;
      if (covering.isNotEmpty) {
        final first = covering.first;
        final isFocused = first.id == widget.focusedAnnotationId;
        recognizer = _recognizerFor(first, () => widget.onAnnotationTap(first));
        if (isFocused) {
          // 当前展开/定位：底色加深 + 较粗下划线 + 闪一下。
          final base = dark ? 0.30 : 0.14;
          final extra = pulse * (dark ? 0.22 : 0.16);
          background = accent.withValues(alpha: (base + extra).clamp(0.0, 0.9));
          underlineWidth = AnnotatableText.focusedUnderlineThickness;
          underlineColor = accent;
        } else if (hasFocus) {
          // 有其他高亮在展开：其余高亮变淡，让对应关系一眼可见。
          background = accent.withValues(alpha: dark ? 0.05 : 0.02);
          underlineWidth = AnnotatableText.annotationUnderlineThickness;
          underlineColor = accent.withValues(alpha: 0.30);
        } else {
          // 已标注：很浅底色 + 细下划线（不像超链接）。
          background = accent.withValues(alpha: dark ? 0.14 : 0.05);
          underlineWidth = AnnotatableText.annotationUnderlineThickness;
          underlineColor = accent.withValues(alpha: 0.55);
        }
      }
      if (pending != null &&
          pending.isValid &&
          pending.start <= start &&
          pending.end >= end) {
        // 刚划选/待确认（选区态）：强底色、无下划线，与已标注明确区分。
        background = accent.withValues(alpha: dark ? 0.42 : 0.24);
        underlineWidth = 0;
        underlineColor = null;
      }
      if (background != null) {
        style = style.copyWith(backgroundColor: background);
      }
      if (underlineWidth > 0) {
        style = style.copyWith(
          decoration: TextDecoration.underline,
          decorationColor: underlineColor ?? accent,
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
    return AnimatedBuilder(
      animation: _flash,
      builder: (context, _) => SelectableText.rich(
        TextSpan(
          style: _baseStyle(context, BlockType.paragraph),
          children: _buildSpans(context),
        ),
        key: ValueKey(
          'selectable-$_selectionEpoch-${widget.document.hashCode}',
        ),
        focusNode: _focusNode,
        onSelectionChanged: _handleSelectionChanged,
        contextMenuBuilder: (ctx, state) => _contextMenu(ctx, state),
      ),
    );
  }
}
