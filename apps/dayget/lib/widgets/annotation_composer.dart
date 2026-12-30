import 'dart:math' as math;

import 'package:kit/kit_ui.dart'
    show
        AnswerChip,
        KitStringsExtra,
        KitStringsScope,
        KitTheme,
        PrimaryButton,
        SimpleTextField,
        SmallSecondaryButton,
        TextActionButton,
        themedInsets,
        themedSpace;
import 'package:material_ui/material_ui.dart';

import '../i18n/dayget_strings.dart';

/// 提问框的返回动作。
enum AnnotationComposerAction {
  /// 取消（不创建任何东西）。
  cancel,

  /// 仅高亮：建一条没有问题的标注（不参与批问）。
  highlightOnly,

  /// 重新划选：关掉提问框让用户在原文上重新拖选引用范围。
  reselect,

  /// 提问并标注：带上问题创建标注。
  ask,
}

/// 提问框结果。
class AnnotationComposerResult {
  const AnnotationComposerResult(this.action, {this.question});

  final AnnotationComposerAction action;
  final String? question;
}

/// 引用截断到完整分句边界（标点处）：返回截断后带「…」的文本；
/// 没有可安全截断的分句标点时返回 null（宁可显示全文，也不截在词中间）。
/// 中文常用分句标点 + 英文标点；截点需落在窗口靠后位置（≥ 1/3），避免只剩碎片。
String? truncateQuoteAtClause(String text, {int maxChars = 44}) {
  if (text.length <= maxChars) return null;
  // 按 Unicode 码点（runes）处理，避免从代理对中间截断。
  final runes = text.runes.toList();
  if (runes.length <= maxChars) return null;
  final window = runes.sublist(0, maxChars);
  const clauseEnds = '。！？；，、：.!?;,:';
  var cut = -1;
  for (var i = window.length - 1; i >= 0; i--) {
    final ch = String.fromCharCode(window[i]);
    if (clauseEnds.contains(ch)) {
      cut = i;
      break;
    }
  }
  if (cut >= maxChars ~/ 3) {
    return '${String.fromCharCodes(runes.sublist(0, cut + 1))}…';
  }
  return null;
}

/// 弹出「标注提问」半屏浮层：引用句可见、可就地重新划选、键盘升起也不遮关键控件。
///
/// 设计取舍（HIG Modality / Gestures）：
/// - 半屏从底部呼出、高度随内容收缩，原文留在上方可见；遮罩用极轻的
///   半透明底，不把原文压暗；待确认引用在文本 span 上按选区态单独高亮（失焦仍在）。
/// - 键盘弹起时浮层贴着键盘上沿，最大高度按「屏高 − 键盘 − 顶部安全区」计算，
///   引用句、快捷芯片与「标注」按钮始终在可视区域内（极窄屏幕才内部滚动）。
/// - 快捷问法芯片恢复并固定在输入框上方一行小按钮（键盘态也保留），
///   输入框缩回一行半高度；宁可芯片+一行输入也要保留芯片。
/// - 引用框截断在完整分句边界（标点处）并带展开图标，点一下可看完整引用。
/// - 回车键只换行，「标注」黑底白字主按钮是唯一确认；未写问题时主按钮禁用并给出
///   「写下问题后点标注」提示，不像坏了。
/// - 按钮主次：取消（文字动作，最弱）/ 仅高亮（次级胶囊）/ 标注（黑底白字主按钮）。
/// - 快捷问法芯片点一下直接带该问法提交。
/// - [onSheetHeightChanged] 把浮层实际高度报给页面，用来把划选句滚到可见区居中。
Future<AnnotationComposerResult?> showAnnotationComposer(
  BuildContext context, {
  required String quote,
  bool allowHighlightOnly = true,
  ValueChanged<double>? onSheetHeightChanged,
}) {
  // ui:allow-raw: 标注提问底部半屏浮层：半屏呼出不遮原文，kit 无半屏 sheet 封装
  return showModalBottomSheet<AnnotationComposerResult>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.12),
    builder: (sheetContext) => _AnnotationComposerSheet(
      key: const ValueKey('annotation-composer'),
      quote: quote,
      allowHighlightOnly: allowHighlightOnly,
      onSheetHeightChanged: onSheetHeightChanged,
    ),
  );
}

/// 浮层高度上报：布局完成后量一次，变化超过 1pt 才回调。
mixin _SheetHeightReporter<T extends StatefulWidget> on State<T> {
  final GlobalKey _sheetKey = GlobalKey();
  double? _lastHeight;

  ValueChanged<double>? get onSheetHeightChanged;

  void _reportSheetHeight() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final box = _sheetKey.currentContext?.findRenderObject();
      if (box is! RenderBox || !box.hasSize) return;
      // 浮层本身高度 + 键盘高度 = 屏幕底部被遮住的总高度（页面侧拿不到键盘高度时也能居中）。
      final keyboard = MediaQuery.maybeOf(context)?.viewInsets.bottom ?? 0;
      final total = box.size.height + keyboard;
      if (_lastHeight != null && (_lastHeight! - total).abs() < 1) return;
      _lastHeight = total;
      onSheetHeightChanged?.call(total);
    });
  }
}

class _AnnotationComposerSheet extends StatefulWidget {
  const _AnnotationComposerSheet({
    super.key,
    required this.quote,
    required this.allowHighlightOnly,
    this.onSheetHeightChanged,
  });

  final String quote;
  final bool allowHighlightOnly;
  final ValueChanged<double>? onSheetHeightChanged;

  @override
  State<_AnnotationComposerSheet> createState() =>
      _AnnotationComposerSheetState();
}

class _AnnotationComposerSheetState extends State<_AnnotationComposerSheet>
    with _SheetHeightReporter<_AnnotationComposerSheet> {
  String _question = '';

  @override
  ValueChanged<double>? get onSheetHeightChanged => widget.onSheetHeightChanged;

  void _finish(AnnotationComposerAction action, {String? question}) {
    Navigator.of(context).pop(
      AnnotationComposerResult(
        action,
        question: action == AnnotationComposerAction.ask
            ? (question ?? _question).trim()
            : null,
      ),
    );
  }

  double _sheetMaxHeight(BuildContext context) {
    final media = MediaQuery.of(context);
    final keyboard = media.viewInsets.bottom;
    final available = media.size.height - keyboard - media.padding.top;
    // 键盘升起后可用高度骤减：上限跟着可用高度走，保证引用与主按钮可见。
    return math.max(180.0, math.min(media.size.height * 0.62, available - 8));
  }

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    final s = DayGetStrings.of(context);
    final keyboard = MediaQuery.of(context).viewInsets.bottom;
    final keyboardVisible = keyboard > 0;
    final maxHeight = _sheetMaxHeight(context);
    final canAsk = _question.trim().isNotEmpty;
    _reportSheetHeight();
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 560, maxHeight: maxHeight),
          child: Material(
            key: _sheetKey,
            // 浮层必须是实底（surfaceVariant 是半透明填充色，会透出下方输入栏）。
            color: tokens.colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            clipBehavior: Clip.antiAlias,
            child: SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: themedInsets(
                  context,
                  const EdgeInsets.fromLTRB(16, 10, 16, 10),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            s.composerTitle,
                            style: tokens.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        TextActionButton(
                          key: const ValueKey('composer-reselect'),
                          text: s.composerReselect,
                          onPressed: () =>
                              _finish(AnnotationComposerAction.reselect),
                        ),
                      ],
                    ),
                    SizedBox(height: themedSpace(context, 2)),
                    _QuoteBlock(
                      key: const ValueKey('composer-quote'),
                      quote: widget.quote,
                      // 键盘态压紧浮层高度，给上方原文留出可见区。
                      maxLines: keyboardVisible ? 2 : 4,
                    ),
                    SizedBox(height: themedSpace(context, 6)),
                    // 快捷问法芯片：输入框上方一行小按钮，键盘态也保留。
                    SingleChildScrollView(
                      key: const ValueKey('composer-quick-row'),
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (
                            var i = 0;
                            i < s.composerQuickQuestions.length;
                            i++
                          ) ...[
                            if (i > 0) const SizedBox(width: 8),
                            AnswerChip(
                              key: ValueKey('composer-quick-$i'),
                              text: s.composerQuickQuestions[i],
                              onTap: () => _finish(
                                AnnotationComposerAction.ask,
                                question: s.composerQuickQuestions[i],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    SizedBox(height: themedSpace(context, 4)),
                    SizedBox(
                      height: annotationComposerQuestionHeight,
                      child: SimpleTextField(
                        key: const ValueKey('composer-question'),
                        value: _question,
                        onValueChange: (value) =>
                            setState(() => _question = value),
                        hint: s.composerHint,
                        singleLine: false,
                        // 多行输入用换行键（不再是蓝色对勾），「标注」是唯一确认。
                        textInputAction: TextInputAction.newline,
                        onSubmitted: (_) => FocusScope.of(context).unfocus(),
                        contentDescription: s.composerContentDescription,
                      ),
                    ),
                    if (!canAsk) ...[
                      SizedBox(height: themedSpace(context, 6)),
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: Text(
                          s.composerNeedQuestionHint,
                          key: const ValueKey('composer-ask-hint'),
                          style: tokens.textTheme.bodySmall?.copyWith(
                            color: tokens.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                    SizedBox(height: themedSpace(context, 6)),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextActionButton(
                          key: const ValueKey('composer-cancel'),
                          text: s.composerCancel,
                          onPressed: () =>
                              _finish(AnnotationComposerAction.cancel),
                        ),
                        if (widget.allowHighlightOnly) ...[
                          SizedBox(width: themedSpace(context, 4)),
                          SmallSecondaryButton(
                            key: const ValueKey('composer-highlight'),
                            text: s.composerHighlightOnly,
                            onPressed: () =>
                                _finish(AnnotationComposerAction.highlightOnly),
                          ),
                        ],
                        SizedBox(width: themedSpace(context, 8)),
                        PrimaryButton(
                          key: const ValueKey('composer-ask'),
                          text: s.composerSubmit,
                          enabled: canAsk,
                          onPressed: () =>
                              _finish(AnnotationComposerAction.ask),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 一行半高度的问题输入框：kit SimpleTextField 多行起手 3 行，这里限高到
/// 一行半可视高度（内部自动滚动），把高度留给快捷芯片与上方原文。
const double annotationComposerQuestionHeight = 56;

class _QuoteBlock extends StatefulWidget {
  const _QuoteBlock({
    super.key,
    required this.quote,
    required this.maxLines,
  });

  final String quote;
  final int maxLines;

  @override
  State<_QuoteBlock> createState() => _QuoteBlockState();
}

class _QuoteBlockState extends State<_QuoteBlock> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    final s = DayGetStrings.of(context);
    final truncated = truncateQuoteAtClause(widget.quote);
    final canExpand = truncated != null;
    final display = canExpand && !_expanded ? truncated : widget.quote;
    return Semantics(
      button: canExpand,
      label: canExpand
          ? (_expanded ? s.collapseAction : s.quoteExpandLabel)
          : null,
      child: InkWell(
        borderRadius: tokens.shapes.small,
        onTap: canExpand ? () => setState(() => _expanded = !_expanded) : null,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: tokens.colorScheme.primary.withValues(
              alpha: tokens.isDark ? 0.24 : 0.08,
            ),
            borderRadius: tokens.shapes.small,
            border: Border(
              left: BorderSide(color: tokens.colorScheme.primary, width: 3),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  '「$display」',
                  maxLines: _expanded ? null : widget.maxLines,
                  overflow: _expanded
                      ? TextOverflow.visible
                      : TextOverflow.ellipsis,
                  style: tokens.textTheme.bodyMedium,
                ),
              ),
              if (canExpand) ...[
                const SizedBox(width: 6),
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(
                    _expanded ? Icons.expand_less : Icons.expand_more,
                    size: 16,
                    color: tokens.colorScheme.onSurfaceVariant,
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

/// 「继续问这句」追问浮层：基于就近展开卡片底部的入口，弹出后对这句原文追问。
/// 返回用户输入的问题；取消/关闭返回 null。
Future<String?> showFollowUpComposer(
  BuildContext context, {
  required String quote,
}) {
  // ui:allow-raw: 追问底部半屏浮层：复用标注提问半屏样式，kit 无半屏 sheet 封装
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.12),
    builder: (sheetContext) => _FollowUpComposerSheet(
      key: const ValueKey('follow-up-composer'),
      quote: quote,
    ),
  );
}

class _FollowUpComposerSheet extends StatefulWidget {
  const _FollowUpComposerSheet({super.key, required this.quote});

  final String quote;

  @override
  State<_FollowUpComposerSheet> createState() => _FollowUpComposerSheetState();
}

class _FollowUpComposerSheetState extends State<_FollowUpComposerSheet>
    with _SheetHeightReporter<_FollowUpComposerSheet> {
  String _question = '';

  @override
  ValueChanged<double>? get onSheetHeightChanged => null;

  bool get _canSend => _question.trim().isNotEmpty;

  void _finish([String? question]) {
    Navigator.of(context).pop((question ?? _question).trim());
  }

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    final s = DayGetStrings.of(context);
    final strings = KitStringsScope.of(context);
    final media = MediaQuery.of(context);
    final keyboard = media.viewInsets.bottom;
    final available = media.size.height - keyboard - media.padding.top;
    final maxHeight = math.max(
      180.0,
      math.min(media.size.height * 0.62, available - 8),
    );
    _reportSheetHeight();
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 560, maxHeight: maxHeight),
          child: Material(
            key: _sheetKey,
            color: tokens.colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            clipBehavior: Clip.antiAlias,
            child: SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: themedInsets(
                  context,
                  const EdgeInsets.fromLTRB(16, 12, 16, 12),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      s.continueAsk,
                      style: tokens.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    SizedBox(height: themedSpace(context, 8)),
                    _QuoteBlock(
                      key: const ValueKey('follow-up-quote'),
                      quote: widget.quote,
                      maxLines: 3,
                    ),
                    SizedBox(height: themedSpace(context, 6)),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (
                            var i = 0;
                            i < s.composerQuickQuestions.length;
                            i++
                          ) ...[
                            if (i > 0) const SizedBox(width: 8),
                            AnswerChip(
                              key: ValueKey('follow-up-quick-$i'),
                              text: s.composerQuickQuestions[i],
                              onTap: () => _finish(s.composerQuickQuestions[i]),
                            ),
                          ],
                        ],
                      ),
                    ),
                    SizedBox(height: themedSpace(context, 4)),
                    SizedBox(
                      height: annotationComposerQuestionHeight,
                      child: SimpleTextField(
                        key: const ValueKey('follow-up-question'),
                        value: _question,
                        onValueChange: (value) =>
                            setState(() => _question = value),
                        hint: s.followUpHint,
                        singleLine: false,
                        textInputAction: TextInputAction.newline,
                        onSubmitted: (_) => FocusScope.of(context).unfocus(),
                        contentDescription: s.composerContentDescription,
                      ),
                    ),
                    SizedBox(height: themedSpace(context, 8)),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextActionButton(
                          key: const ValueKey('follow-up-cancel'),
                          text: strings.cancel,
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                        SizedBox(width: themedSpace(context, 8)),
                        PrimaryButton(
                          key: const ValueKey('follow-up-send'),
                          text: strings.send,
                          enabled: _canSend,
                          onPressed: _finish,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
