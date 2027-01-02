import 'dart:async';

import 'package:kit/kit_ui.dart'
    show
        BatchQuestionBar,
        KitTheme,
        themedInsets,
        themedSpace,
        showAppNotice;
import 'package:material_ui/material_ui.dart';

import '../chat/annotation.dart';
import '../chat/batch_question.dart';
import '../chat/conversation_controller.dart';
import '../chat/conversation_message.dart';
import '../i18n/dayget_strings.dart';
import 'annotatable_text.dart';
import 'annotation_cards.dart';
import 'annotation_common.dart';
import 'annotation_composer.dart';

/// 已完成的助手回答：整段连续文本（段落/列表/Markdown 排版保留），
/// 不再预拆块、不给每块单独标注入口。
///
/// 交互（Juno 第二轮 + 第三轮）：
/// - 长按/拖选任意文本范围，停稳后先吸附到完整句子/词语边界再**直接弹出提问框**；
/// - 高亮三态分层：选区态（强底无下划线）/ 已标注（浅底细下划线）/ 当前展开（加深+闪烁，
///   其余变淡），对应关系一眼可见；
/// - 批问答案展开只留大卡片，**按原文顺序原地展开**（不跑到最上面），
///   卡片底部有「继续问这句」追问入口与「收起」；
/// - 回答展示分层：先一句人话结论，再依据，底部带仅供参考；
/// - 折叠入口是纵向单行清单，批问挂「问」小标记、纯高亮挂「高亮」并带前后文；
/// - 删除藏进卡片右上角小菜单或单行入口长按，不与引用挤一行。
class AnnotatedAnswer extends StatefulWidget {
  const AnnotatedAnswer({
    super.key,
    required this.message,
    required this.controller,
    this.focusAnnotationId,
    this.onContinueAsk,
    this.onQuestioningChanged,
    this.plain = false,
    this.textKey,
    this.spokenRange,
    this.sentenceRanges,
    this.onSentenceTap,
    this.textStyle,
  });

  final ConversationMessage message;
  final ConversationController controller;

  /// 从标注清单跳回原文时要展开的标注 id。
  final String? focusAnnotationId;

  /// 卡片底部「继续问这句」：把引用句交给对话页发起追问。
  final Future<void> Function(String quote)? onContinueAsk;

  /// 提问框开关状态（对话页据此收敛顶部导航）。
  final ValueChanged<bool>? onQuestioningChanged;

  /// 无气泡底/内边距的正文形态（播客播放页文稿直接铺在页面上复用同一管线）。
  final bool plain;

  /// 外部持有的文本 key（播客播放页用它驱动播放自动滚动）。
  final GlobalKey<AnnotatableTextState>? textKey;

  /// 播客播放页：当前在播句高亮范围（见 [AnnotatableText.spokenRange]）。
  final AnnotationRange? spokenRange;

  /// 播客播放页：逐句范围（见 [AnnotatableText.sentenceRanges]）。
  final List<AnnotationRange>? sentenceRanges;

  /// 播客播放页：点句回调。
  final ValueChanged<int>? onSentenceTap;

  /// 播客播放页：文稿行高微调。
  final TextStyle? textStyle;

  @override
  State<AnnotatedAnswer> createState() => _AnnotatedAnswerState();
}

class _AnnotatedAnswerState extends State<AnnotatedAnswer>
    with WidgetsBindingObserver {
  final GlobalKey<AnnotatableTextState> _textKey =
      GlobalKey<AnnotatableTextState>();
  GlobalKey<AnnotatableTextState> get _effectiveTextKey =>
      widget.textKey ?? _textKey;
  String? _expandedId;
  String? _focusedId;
  AnnotationRange? _pendingRange;
  bool _composerOpen = false;
  double _sheetHeight = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _expandedId = widget.focusAnnotationId;
    _focusedId = widget.focusAnnotationId;
    if (widget.focusAnnotationId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _markReadIfAnswered(widget.focusAnnotationId!);
      });
    }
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
      _markReadIfAnswered(widget.focusAnnotationId!);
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

  void _markReadIfAnswered(String annotationId) {
    final annotation = widget.message.annotations
        .where((a) => a.id == annotationId)
        .firstOrNull;
    if (annotation == null) return;
    if (widget.message.answerFor(annotation) == null) return;
    widget.controller.markAnswerRead(
      messageId: widget.message.id,
      annotationId: annotationId,
    );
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
    if (_expandedId == annotation.id) _markReadIfAnswered(annotation.id);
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

  Future<void> _continueAsk(Annotation annotation) async {
    await widget.onContinueAsk?.call(annotation.quote);
  }

  AnnotationStatusKind _statusFor(Annotation annotation) {
    if (!annotation.hasQuestion) return AnnotationStatusKind.highlightOnly;
    if (widget.message.answerFor(annotation) == null) {
      return AnnotationStatusKind.unanswered;
    }
    final read = widget.controller.isAnswerRead(
      widget.message.id,
      annotation.id,
    );
    return read ? AnnotationStatusKind.read : AnnotationStatusKind.unread;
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
    _effectiveTextKey.currentState?.clearSelection();
  }

  /// 划选句居中：把待确认范围滚到「原文可见区」垂直中心，键盘/浮层不切掉下半截。
  void _scheduleReveal() {
    if (_pendingRange == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _pendingRange == null) return;
      unawaited(
        _effectiveTextKey.currentState?.revealRange(
              _pendingRange!,
              bottomObstruction: _sheetHeight,
            ) ??
            Future<void>.value(),
      );
    });
  }

  /// 弹出提问框（选区停稳自动调用 / 菜单「标注提问」也会走这里）。
  Future<void> _openComposer(AnnotationRange range) async {
    if (_composerOpen || !mounted) return;
    final text = widget.message.document.plainText;
    if (!range.isValid || range.start < 0 || range.end > text.length) return;
    _composerOpen = true;
    widget.onQuestioningChanged?.call(true);
    setState(() => _pendingRange = range);
    // 折叠系统选区：待确认范围改由选区态 span 渲染，避免系统选区高亮残留/互相打架。
    _effectiveTextKey.currentState?.clearSelection();
    _scheduleReveal();
    if (!mounted) {
      _composerOpen = false;
      return;
    }
    final quote = text.substring(range.start, range.end);
    final result = await showAnnotationComposer(
      context,
      quote: quote,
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
    _effectiveTextKey.currentState?.clearSelection();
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

    final Widget content = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AnnotatableText(
                key: _effectiveTextKey,
                document: document,
                annotations: ordered,
                pendingRange: _pendingRange,
                focusedAnnotationId: _focusedId,
                enabled: !controller.busy,
                onAskRequested: (range) => unawaited(_openComposer(range)),
                onHighlightRequested: _addHighlight,
                onAnnotationTap: _toggleAnnotation,
                spokenRange: widget.spokenRange,
                sentenceRanges: widget.sentenceRanges,
                onSentenceTap: widget.onSentenceTap,
                textStyle: widget.textStyle,
              ),
              // 标注入口按原文顺序原地排列：展开项在自己原位变成大卡片。
              if (ordered.isNotEmpty) ...[
                SizedBox(height: themedSpace(context, 10)),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < ordered.length; i++) ...[
                      if (i > 0) const SizedBox(height: 6),
                      if (ordered[i].id == _expandedId)
                        AnnotationExpansionCard(
                          key: ValueKey(
                            'annotation-expansion-${ordered[i].id}',
                          ),
                          annotation: ordered[i],
                          answer: message.answerFor(ordered[i]),
                          status: _statusFor(ordered[i]),
                          onFocusOriginal: () => _focusOriginal(ordered[i]),
                          onDelete: () => unawaited(_confirmDelete(ordered[i])),
                          onCollapse: () => _toggleAnnotation(ordered[i]),
                          onContinueAsk: widget.onContinueAsk == null
                              ? null
                              : () => unawaited(_continueAsk(ordered[i])),
                        )
                      else
                        AnnotationRow(
                          key: ValueKey('annotation-badge-${ordered[i].id}'),
                          annotation: ordered[i],
                          status: _statusFor(ordered[i]),
                          onTap: () => _toggleAnnotation(ordered[i]),
                          onLongPress: () =>
                              unawaited(_confirmDelete(ordered[i])),
                        ),
                    ],
                  ],
                ),
              ],
              if (candidates.isNotEmpty) ...[
                SizedBox(height: themedSpace(context, 10)),
                // 底座 BatchQuestionBar：入口文案「一起问这N个」（N = 当前待问
                // 问题数，随增删实时变化），不再用生词「批问」或计数 chip；
                // 进行中/禁用/回填摘要/失败提示沿用原状态机。
                BatchQuestionBar(
                  buttonKey: ValueKey('batch-ask-${message.id}'),
                  count: candidates.length,
                  busy: batchBusy,
                  enabled: !batchBusy && controller.batchBusyMessageId == null,
                  label: batchBusy
                      ? s.batchAsking
                      : s.batchAskTogether(candidates.length),
                  info: batchInfo,
                  error: batchError,
                  onAsk: () => unawaited(controller.askBatch(message.id)),
                ),
              ],
              if (orphans.isNotEmpty) ...[
                SizedBox(height: themedSpace(context, 10)),
                OrphanSection(message: message, orphans: orphans),
              ],
            ],
    );
    if (widget.plain) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _effectiveTextKey.currentState?.clearSelection(),
        child: content,
      );
    }
    return Align(
      alignment: Alignment.centerLeft,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _effectiveTextKey.currentState?.clearSelection(),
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
          child: content,
        ),
      ),
    );
  }
}
