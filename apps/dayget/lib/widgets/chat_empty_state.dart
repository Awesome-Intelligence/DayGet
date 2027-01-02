import 'dart:async';

import 'package:kit/kit_ui.dart'
    show
        AnswerChip,
        Ios26TextMarks,
        KitTheme,
        showAppNotice,
        themedInsets,
        themedSpace;
import 'package:material_ui/material_ui.dart';

import '../chat/annotation.dart';
import '../chat/answer_document.dart';
import '../chat/conversation_message.dart';
import '../i18n/dayget_strings.dart';
import 'annotation_composer.dart';
import 'annotatable_text.dart';

/// 第一屏空状态：标题由顶栏承载（「划线提问」，去掉与主标题抢层级的「AI 对话」），
/// 这里只留副标题 + 可动手示例回答（点回答任意处展开/收起，不再放展开按钮）
/// + 现成问题 chip 点一下开始（含一个轻 chip 平衡情绪）。
class ChatEmptyState extends StatelessWidget {
  const ChatEmptyState({
    super.key,
    required this.busy,
    required this.onAsk,
    required this.onAskPreset,
    this.questioning = false,
    this.onQuestioningChanged,
  });

  final bool busy;
  final Future<void> Function(String quote, String question) onAsk;
  final Future<void> Function(String question) onAskPreset;

  /// 提问中：滚动区底部多留余量，让划选句能滚到提问框上方居中。
  final bool questioning;
  final ValueChanged<bool>? onQuestioningChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    final s = DayGetStrings.of(context);
    return SingleChildScrollView(
      padding: themedInsets(
        context,
        EdgeInsets.fromLTRB(16, 8, 16, questioning ? 320 : 8),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (busy)
            Text(
              s.emptyChatBusy,
              textAlign: TextAlign.center,
              style: tokens.textTheme.titleMedium,
            )
          else
            Text(
              s.emptyChatSubtitle,
              textAlign: TextAlign.center,
              style: tokens.textTheme.bodyMedium?.copyWith(
                color: tokens.colorScheme.onSurfaceVariant,
              ),
            ),
          SizedBox(height: themedSpace(context, 8)),
          _AskDemoStrip(strings: s),
          SizedBox(height: themedSpace(context, 8)),
          _ExampleAnswer(
            strings: s,
            onAsk: onAsk,
            onQuestioningChanged: onQuestioningChanged,
          ),
          SizedBox(height: themedSpace(context, 10)),
          Text(
            s.examplePresetsLabel,
            style: tokens.textTheme.labelMedium?.copyWith(
              color: tokens.colorScheme.onSurfaceVariant,
            ),
          ),
          SizedBox(height: themedSpace(context, 6)),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var i = 0; i < s.emptyChatPresets.length; i++)
                AnswerChip(
                  key: ValueKey('preset-chip-$i'),
                  text: s.emptyChatPresets[i],
                  onTap: busy
                      ? () {}
                      : () => unawaited(onAskPreset(s.emptyChatPresets[i])),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 小尺寸「划线就能问」示例条：一句示例段落里高亮划线 + 冒出的提问小气泡。
///
/// 纯展示插画（不可点）：没有 InkWell / 涟漪 / 边框 / 箭头，浅色卡片 + 浅色
/// 气泡，左上角明示「示例」，不长得像按钮误导；不占大块、不编造真实数据。
class _AskDemoStrip extends StatelessWidget {
  const _AskDemoStrip({required this.strings});

  final DayGetStrings strings;

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    final scheme = tokens.colorScheme;
    final s = strings;
    final text = s.demoStripText;
    final highlight = s.demoStripHighlight;
    final start = highlight.isEmpty ? -1 : text.indexOf(highlight);
    final baseStyle = tokens.textTheme.bodySmall?.copyWith(
      fontSize: 13,
      height: 1.4,
      color: scheme.onSurface,
    );
    // 被问短语与真实标注同一套样式（底座 Ios26TextMarks token：高亮底色 +
    // 细下划线），不自造颜色/粗细，示例里看到的划线就是正文里标注的样子。
    final marks = tokens.ios26TextMarks;
    final markStyle = baseStyle?.copyWith(
      backgroundColor: marks.annotatedFill,
      decoration: TextDecoration.underline,
      decorationColor: marks.annotatedUnderline,
      decorationThickness: Ios26TextMarks.annotatedUnderlineWidth,
      decorationStyle: TextDecorationStyle.solid,
    );
    final spans = start < 0
        ? [TextSpan(text: text)]
        : [
            if (start > 0) TextSpan(text: text.substring(0, start)),
            TextSpan(text: highlight, style: markStyle),
            if (start + highlight.length < text.length)
              TextSpan(text: text.substring(start + highlight.length)),
          ];
    return Container(
      key: const ValueKey('ask-demo-strip'),
      padding: const EdgeInsets.fromLTRB(12, 7, 12, 8),
      decoration: BoxDecoration(
        color: tokens.extras.surfaceVariant,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.gesture, size: 14, color: scheme.onSurfaceVariant),
              const SizedBox(width: 4),
              Text(
                s.demoStripLabel,
                style: tokens.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text.rich(
            TextSpan(style: baseStyle, children: spans),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          // 冒出的提问小气泡：浅色底、无边框、不可点（纯示意）。
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Container(
              key: const ValueKey('ask-demo-bubble'),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: scheme.primary.withValues(
                  alpha: tokens.isDark ? 0.20 : 0.10,
                ),
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(12),
                  topRight: Radius.circular(12),
                  bottomLeft: Radius.circular(12),
                  bottomRight: Radius.circular(4),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.chat_bubble_outline,
                    size: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      s.demoStripQuestion,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tokens.textTheme.labelMedium?.copyWith(
                        fontSize: 12,
                        height: 16 / 12,
                        color: scheme.onSurface,
                      ),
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

class _ExampleAnswer extends StatefulWidget {
  const _ExampleAnswer({
    required this.strings,
    required this.onAsk,
    this.onQuestioningChanged,
  });

  final DayGetStrings strings;
  final Future<void> Function(String quote, String question) onAsk;
  final ValueChanged<bool>? onQuestioningChanged;

  @override
  State<_ExampleAnswer> createState() => _ExampleAnswerState();
}

class _ExampleAnswerState extends State<_ExampleAnswer>
    with WidgetsBindingObserver {
  final GlobalKey<AnnotatableTextState> _textKey =
      GlobalKey<AnnotatableTextState>();
  late AnswerDocument _document;
  late Annotation _annotation;
  late ConversationMessage _message;
  AnnotationRange? _pendingRange;
  bool _composerOpen = false;
  bool _demoExpanded = true;
  bool _answerExpanded = false;
  final List<Annotation> _ephemeralHighlights = [];
  double _sheetHeight = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _buildExample();
  }

  @override
  void didUpdateWidget(_ExampleAnswer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.strings != widget.strings) {
      _buildExample();
    }
  }

  @override
  void didChangeMetrics() {
    if (_pendingRange != null) _scheduleReveal();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _buildExample() {
    final s = widget.strings;
    _document = AnswerDocument.parse(
      s.exampleAnswerMarkdown,
      messageId: 'example',
    );
    final start = _document.plainText.indexOf(s.exampleHighlightSentence);
    final end = start + s.exampleHighlightSentence.length;
    _annotation = Annotation.create(
      id: 'example-a1',
      messageId: 'example',
      documentText: _document.plainText,
      start: start,
      end: end,
      question: s.exampleQuestion,
    ).withAnswer('example-ans');
    _message = ConversationMessage(
      id: 'example',
      seq: 0,
      role: MessageRole.assistant,
      text: s.exampleAnswerMarkdown,
      document: _document,
      annotations: [_annotation],
      answers: [
        AnnotationAnswer(id: 'example-ans', text: s.exampleAnswerShort),
      ],
    );
  }

  void _scheduleReveal() {
    if (_pendingRange == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _pendingRange == null) return;
      unawaited(
        _textKey.currentState?.revealRange(
              _pendingRange!,
              bottomObstruction: _sheetHeight,
            ) ??
            Future<void>.value(),
      );
    });
  }

  void _addHighlight(AnnotationRange range) {
    final added = Annotation.create(
      id: 'example-hl-${_ephemeralHighlights.length + 1}',
      messageId: 'example',
      documentText: _document.plainText,
      start: range.start,
      end: range.end,
    );
    setState(() => _ephemeralHighlights.add(added));
  }

  Future<void> _openComposer(AnnotationRange range) async {
    if (_composerOpen || !mounted) return;
    final text = _document.plainText;
    if (!range.isValid || range.start < 0 || range.end > text.length) return;
    _composerOpen = true;
    widget.onQuestioningChanged?.call(true);
    setState(() => _pendingRange = range);
    // 折叠系统选区：待确认范围改由选区态 span 渲染，避免系统选区高亮残留/互相打架。
    _textKey.currentState?.clearSelection();
    _scheduleReveal();
    if (!mounted) {
      _composerOpen = false;
      return;
    }
    final quote = text.substring(range.start, range.end);
    final result = await showAnnotationComposer(
      context,
      quote: quote,
      allowHighlightOnly: false,
      onSheetHeightChanged: (height) {
        _sheetHeight = height;
        _scheduleReveal();
      },
    );
    if (!mounted) {
      _composerOpen = false;
      return;
    }
    _composerOpen = false;
    _sheetHeight = 0;
    widget.onQuestioningChanged?.call(false);
    setState(() => _pendingRange = null);
    _textKey.currentState?.clearSelection();
    if (result == null) return;
    switch (result.action) {
      case AnnotationComposerAction.cancel:
        return;
      case AnnotationComposerAction.reselect:
        showAppNotice(
          context,
          message: DayGetStrings.of(context).exampleReselectNotice,
        );
        return;
      case AnnotationComposerAction.highlightOnly:
        return;
      case AnnotationComposerAction.ask:
        await widget.onAsk(quote, result.question ?? '');
        return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    final scheme = tokens.colorScheme;
    final s = widget.strings;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _textKey.currentState?.clearSelection(),
      child: Container(
      key: const ValueKey('example-answer'),
      padding: themedInsets(
        context,
        const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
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
          Row(
            children: [
              Icon(
                Icons.lightbulb_outline,
                size: 16,
                color: scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Text(
                s.exampleAnswerLabel,
                style: tokens.textTheme.labelMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          SizedBox(height: themedSpace(context, 6)),
          AnnotatableText(
            key: _textKey,
            document: _document,
            annotations: [_annotation, ..._ephemeralHighlights],
            pendingRange: _pendingRange,
            onAskRequested: (range) => unawaited(_openComposer(range)),
            onHighlightRequested: _addHighlight,
            onAnnotationTap: (_) =>
                setState(() => _demoExpanded = !_demoExpanded),
          ),
          // 提示紧贴高亮句下方、箭头向上指向高亮句，消除「划哪一句」歧义。
          SizedBox(height: themedSpace(context, 4)),
          Row(
            children: [
              Icon(Icons.arrow_upward, size: 14, color: scheme.primary),
              const SizedBox(width: 4),
              Text(
                s.exampleTapHint,
                style: tokens.textTheme.labelMedium?.copyWith(
                  color: scheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          if (_demoExpanded) ...[
            SizedBox(height: themedSpace(context, 10)),
            Container(
              key: const ValueKey('example-badge'),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: scheme.primary.withValues(
                  alpha: tokens.isDark ? 0.18 : 0.08,
                ),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.exampleQuestion,
                    style: tokens.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Semantics(
                    button: true,
                    label: _answerExpanded ? s.collapseAction : s.expandAction,
                    child: GestureDetector(
                      key: const ValueKey('example-answer-toggle'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () =>
                          setState(() => _answerExpanded = !_answerExpanded),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _message.answerFor(_annotation)?.text ??
                                s.exampleAnswerShort,
                            key: const ValueKey('example-answer-text'),
                            maxLines: _answerExpanded ? null : 2,
                            overflow: _answerExpanded
                                ? TextOverflow.visible
                                : TextOverflow.ellipsis,
                            style: tokens.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 2),
                          // 轻量可点暗示（不是按钮）：折叠向下展开、展开向上收起。
                          Row(
                            key: const ValueKey('example-answer-toggle-cue'),
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _answerExpanded
                                    ? Icons.expand_less
                                    : Icons.expand_more,
                                size: 16,
                                color: scheme.onSurfaceVariant,
                              ),
                              const SizedBox(width: 2),
                              Text(
                                _answerExpanded
                                    ? s.collapseAction
                                    : s.expandAction,
                                style: tokens.textTheme.labelSmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  Row(
                    key: const ValueKey('example-disclaimer'),
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: Icon(
                          Icons.info_outline,
                          size: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          s.answerDisclaimer,
                          style: tokens.textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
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
    );
  }
}