import 'dart:math' as math;

import 'package:flutter/gestures.dart' show TapGestureRecognizer;
import 'package:kit/kit_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../chat/annotation.dart';
import '../chat/answer_document.dart';
import '../chat/content_block.dart';
import '../i18n/dayget_strings.dart';

/// 一段可划线选词的连续回答文本（整段一个 SelectableText）：
///
/// - 长按 / 拖动选区把手自由调整范围期间**不**触发任何标注/提问框；
/// - 松手（选区稳定）后选区上方（空间不足则下方）出现底座
///   [KitSelectionMenu] 小横排菜单：标注提问 / 高亮 / 复制，点菜单项才执行；
/// - 点空白 / 滚动 / 切换对话由外层配合 [clearSelection] 取消选区与菜单；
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
    required this.onAnnotationTap,
    this.annotationNumbers = const {},
    this.pendingRange,
    this.focusedAnnotationId,
    this.onAskRequested,
    this.onHighlightRequested,
    this.enabled = true,
    this.spokenRange,
    this.sentenceRanges,
    this.onSentenceTap,
    this.textStyle,
  });

  /// 整段回答文档（连续文本 + 块/行内样式区间）。
  final AnswerDocument document;

  /// 已锚定（active）标注：用于高亮与点击展开。
  final List<Annotation> annotations;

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

  /// 播客播放页用：当前正在朗读的句子范围（底色高亮、无下划线；暂停/定位
  /// 态不传，避免误报在播）。
  final AnnotationRange? spokenRange;

  /// 播客播放页用：逐句范围（点句跳播/定位的命中区域，与 [onSentenceTap] 配套）。
  /// 必须按句子顺序与句号下标一一对应。
  final List<AnnotationRange>? sentenceRanges;

  /// 点句回调（下标为 [sentenceRanges] 的下标）；落在高亮标注上时优先走
  /// [onAnnotationTap]，不会误触发跳播。
  final ValueChanged<int>? onSentenceTap;

  /// 正文字体样式微调（如播客文稿行高）；null 用主题默认。
  final TextStyle? textStyle;

  /// 已标注态下划线粗细（细、轻，不像超链接）。
  static const double annotationUnderlineThickness =
      Ios26TextMarks.annotatedUnderlineWidth;

  /// 当前展开/聚焦态下划线粗细（加深强调）。
  static const double focusedUnderlineThickness =
      Ios26TextMarks.focusedUnderlineWidth;

  /// 聚焦闪烁一次的总时长。
  static const Duration focusFlashDuration = Duration(milliseconds: 700);

  @override
  State<AnnotatableText> createState() => AnnotatableTextState();
}

class AnnotatableTextState extends State<AnnotatableText>
    with SingleTickerProviderStateMixin {
  final FocusNode _focusNode = FocusNode();
  final Map<String, TapGestureRecognizer> _recognizers = {};
  final Map<int, TapGestureRecognizer> _sentenceRecognizers = {};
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
    _flash.dispose();
    _focusNode.removeListener(_handleFocusChange);
    _focusNode.dispose();
    for (final recognizer in _recognizers.values) {
      recognizer.dispose();
    }
    _recognizers.clear();
    for (final recognizer in _sentenceRecognizers.values) {
      recognizer.dispose();
    }
    _sentenceRecognizers.clear();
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
    _focusNode.unfocus();
    if (mounted) setState(() => _selectionEpoch++);
  }

  /// 焦点离开文本时重建 SelectableText，折叠残留选区与选区高亮。
  void _handleFocusChange() {
    final hasFocus = _focusNode.hasFocus;
    if (_hadFocus && !hasFocus && mounted) {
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
    final m = _rangeScrollMetrics(range, bottomObstruction: bottomObstruction);
    if (m == null) return;
    final targetCenter = (m.viewportTop + m.viewportBottom) / 2;
    final target = (m.position.pixels + (m.centerY - targetCenter))
        .clamp(m.position.minScrollExtent, m.position.maxScrollExtent)
        .toDouble();
    if ((target - m.position.pixels).abs() < 0.5) return;
    await m.position.animateTo(
      target,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  /// 播放自动滚动（不打扰阅读）：当前句的中心仍在视口中部舒适带
  /// （自上而下 22%–72%）内时不动；越出带外才把它滚回上中部（42%）。
  /// 是否允许滚动（用户刚手动滚动过就先不抢）由调用方决定。
  Future<void> revealRangeIfNeeded(AnnotationRange range) async {
    if (!mounted) return;
    final m = _rangeScrollMetrics(range);
    if (m == null) return;
    final height = m.viewportBottom - m.viewportTop;
    final bandTop = m.viewportTop + height * 0.22;
    final bandBottom = m.viewportTop + height * 0.72;
    if (m.centerY >= bandTop && m.centerY <= bandBottom) return;
    final targetCenter = m.viewportTop + height * 0.42;
    final target = (m.position.pixels + (m.centerY - targetCenter))
        .clamp(m.position.minScrollExtent, m.position.maxScrollExtent)
        .toDouble();
    if ((target - m.position.pixels).abs() < 1.0) return;
    await m.position.animateTo(
      target,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  /// 范围中心线（全局 Y）与可见滚动视口；算不出来返回 null。
  ({
    ScrollPosition position,
    double centerY,
    double viewportTop,
    double viewportBottom,
  })?
  _rangeScrollMetrics(AnnotationRange range, {double bottomObstruction = 0}) {
    final scrollable = Scrollable.maybeOf(context);
    final renderObject = context.findRenderObject();
    if (scrollable == null ||
        renderObject is! RenderBox ||
        !renderObject.hasSize) {
      return null;
    }
    final text = widget.document.plainText;
    final start = range.start.clamp(0, text.length);
    final end = range.end.clamp(0, text.length);
    if (end <= start) return null;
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
    if (viewportObject is! RenderBox || !viewportObject.hasSize) return null;
    final viewportTop = viewportObject.localToGlobal(Offset.zero).dy;
    final viewportBottom = viewportObject
        .localToGlobal(Offset(0, viewportObject.size.height))
        .dy;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final visibleBottom = math.min(
      viewportBottom,
      screenHeight - math.max(0, bottomObstruction),
    );
    if (visibleBottom <= viewportTop) return null;
    return (
      position: scrollable.position,
      centerY: centerGlobalY,
      viewportTop: viewportTop,
      viewportBottom: visibleBottom,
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

  TapGestureRecognizer _sentenceRecognizerFor(int index, VoidCallback onTap) {
    final existing = _sentenceRecognizers[index];
    if (existing != null) {
      existing.onTap = onTap;
      return existing;
    }
    final recognizer = TapGestureRecognizer()..onTap = onTap;
    _sentenceRecognizers[index] = recognizer;
    return recognizer;
  }

  Widget _contextMenu(BuildContext context, EditableTextState state) {
    final s = DayGetStrings.of(context);
    final baseStrings = KitStringsScope.of(context);
    // 严格使用用户实际选区：菜单动作不得吸附/扩大范围（引用、高亮、清单一致）。
    final range = _normalize(state.textEditingValue.selection);
    final items = <KitSelectionMenuItem>[
      if (range != null && widget.onAskRequested != null)
        KitSelectionMenuItem(
          key: const ValueKey('selection-menu-ask'),
          label: s.menuAskAnnotation,
          enabled: widget.enabled,
          onPressed: () {
            state.hideToolbar();
            widget.onAskRequested!(range);
          },
        ),
      if (range != null && widget.onHighlightRequested != null)
        KitSelectionMenuItem(
          key: const ValueKey('selection-menu-highlight'),
          label: s.highlightLabel,
          onPressed: () {
            state.hideToolbar();
            widget.onHighlightRequested!(range);
            _resetSelection();
          },
        ),
      if (range != null)
        KitSelectionMenuItem(
          key: const ValueKey('selection-menu-copy'),
          label: baseStrings.selectionMenuCopyAction,
          onPressed: () {
            state.copySelection(SelectionChangedCause.toolbar);
            state.hideToolbar();
            _resetSelection();
          },
        ),
    ];
    if (items.isEmpty) return const SizedBox.shrink();
    return KitSelectionMenu(anchors: state.contextMenuAnchors, items: items);
  }

  TextStyle _baseStyle(BuildContext context, BlockType? type) {
    final tokens = KitTheme.of(context);
    final body = tokens.textTheme.bodyLarge?.copyWith(
      color: tokens.colorScheme.onSurface,
    );
    final TextStyle base;
    switch (type) {
      case BlockType.heading:
        base =
            (tokens.textTheme.titleMedium ?? body)?.copyWith(
              fontWeight: FontWeight.w700,
              color: tokens.colorScheme.onSurface,
            ) ??
            const TextStyle();
      case BlockType.code:
      case BlockType.table:
        base =
            (tokens.textTheme.bodyMedium ?? body)?.copyWith(
              fontFamily: 'monospace',
              height: 1.4,
              color: tokens.colorScheme.onSurface,
            ) ??
            const TextStyle();
      case BlockType.listItem:
      case BlockType.paragraph:
      case null:
        base = body ?? const TextStyle();
    }
    final override = widget.textStyle;
    return override == null ? base : base.merge(override);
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
    final spoken = widget.spokenRange;
    if (spoken != null &&
        spoken.isValid &&
        spoken.start >= 0 &&
        spoken.end <= length) {
      boundaries
        ..add(spoken.start)
        ..add(spoken.end);
    }
    final sentenceRanges = widget.sentenceRanges;
    if (sentenceRanges != null) {
      for (final range in sentenceRanges) {
        if (range.isValid && range.start >= 0 && range.end <= length) {
          boundaries
            ..add(range.start)
            ..add(range.end);
        }
      }
    }
    final sorted = boundaries.toList()..sort();
    final marks = tokens.ios26TextMarks;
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
      int? sentenceIndex;
      if (sentenceRanges != null && widget.onSentenceTap != null) {
        for (var s = 0; s < sentenceRanges.length; s++) {
          final range = sentenceRanges[s];
          if (range.start <= start && range.end >= end) {
            sentenceIndex = s;
            break;
          }
        }
      }
      TapGestureRecognizer? recognizer;
      var underlineWidth = 0.0;
      Color? underlineColor;
      if (covering.isNotEmpty) {
        final first = covering.first;
        final isFocused = first.id == widget.focusedAnnotationId;
        recognizer = _recognizerFor(first, () => widget.onAnnotationTap(first));
        if (isFocused) {
          // 当前展开/定位：底色加深一档 + 较粗下划线 + 闪一下（样式取底座 token）。
          background = Color.lerp(
            marks.focusedFill,
            marks.focusedFlashFill,
            pulse,
          );
          underlineWidth = AnnotatableText.focusedUnderlineThickness;
          underlineColor = marks.focusedUnderline;
        } else if (hasFocus) {
          // 有其他高亮在展开：其余高亮变淡，让对应关系一眼可见。
          background = marks.dimmedFill;
          underlineWidth = AnnotatableText.annotationUnderlineThickness;
          underlineColor = marks.dimmedUnderline;
        } else {
          // 已标注：极浅底色 + 细下划线（不像超链接）。
          background = marks.annotatedFill;
          underlineWidth = AnnotatableText.annotationUnderlineThickness;
          underlineColor = marks.annotatedUnderline;
        }
      } else if (sentenceRanges != null &&
          widget.onSentenceTap != null &&
          sentenceIndex != null) {
        // 点句跳播/定位：没被标注覆盖的句子片段绑定点击（标注优先）。
        final tapIndex = sentenceIndex;
        recognizer = _sentenceRecognizerFor(
          tapIndex,
          () => widget.onSentenceTap!(tapIndex),
        );
      }
      if (spoken != null &&
          spoken.isValid &&
          spoken.start <= start &&
          spoken.end >= end) {
        // 在播句高亮：与待确认选区同档填充（底座 token），不额外加下划线。
        background = marks.pendingFill;
      }
      if (pending != null &&
          pending.isValid &&
          pending.start <= start &&
          pending.end >= end) {
        // 待确认选区：与系统选区同一档填充、无下划线（底座 token）。
        background = marks.pendingFill;
        underlineWidth = 0;
        underlineColor = null;
      }
      if (background != null) {
        style = style.copyWith(backgroundColor: background);
      }
      if (underlineWidth > 0) {
        style = style.copyWith(
          decoration: TextDecoration.underline,
          decorationColor: underlineColor ?? tokens.colorScheme.primary,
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
        contextMenuBuilder: (ctx, state) => _contextMenu(ctx, state),
      ),
    );
  }
}
