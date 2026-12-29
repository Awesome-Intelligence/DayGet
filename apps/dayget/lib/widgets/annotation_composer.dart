import 'package:kit/kit_ui.dart'
    show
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

/// 弹出「标注提问」半屏浮层：引用句可见、可就地重新划选、底部不遮原文。
///
/// 设计取舍（HIG Modality / Gestures）：
/// - 半屏从底部呼出、高度随内容收缩，原文留在上方可见；遮罩用极轻的
///   半透明底，不把原文压暗；待确认引用在文本 span 上单独高亮（失焦仍在）。
/// - 引用句默认带上划的那句；「重新划选」关闭浮层回到原文重新拖选
///   （不引入手动改字的模糊锚定：引用必须与原文一字不差，锚定才可靠）。
/// - 主操作「标注」需要填问题；「仅高亮」保留纯高亮入口但不挡主路径。
Future<AnnotationComposerResult?> showAnnotationComposer(
  BuildContext context, {
  required String quote,
  bool allowHighlightOnly = true,
}) {
  // ui:allow-raw: 标注提问底部半屏浮层：半屏呼出不遮原文，kit 无半屏 sheet 封装
  return showModalBottomSheet<AnnotationComposerResult>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.12),
    builder: (sheetContext) => _AnnotationComposerSheet(
      quote: quote,
      allowHighlightOnly: allowHighlightOnly,
    ),
  );
}

class _AnnotationComposerSheet extends StatefulWidget {
  const _AnnotationComposerSheet({
    required this.quote,
    required this.allowHighlightOnly,
  });

  final String quote;
  final bool allowHighlightOnly;

  @override
  State<_AnnotationComposerSheet> createState() =>
      _AnnotationComposerSheetState();
}

class _AnnotationComposerSheetState extends State<_AnnotationComposerSheet> {
  String _question = '';

  void _finish(AnnotationComposerAction action) {
    Navigator.of(context).pop(
      AnnotationComposerResult(
        action,
        question: action == AnnotationComposerAction.ask
            ? _question.trim()
            : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    final s = DayGetStrings.of(context);
    final media = MediaQuery.of(context);
    final canAsk = _question.trim().isNotEmpty;
    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 560,
            maxHeight: media.size.height * 0.45,
          ),
          child: Material(
            key: const ValueKey('annotation-composer'),
            // 浮层必须是实底（surfaceVariant 是半透明填充色，会透出下方输入栏）。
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
                    SizedBox(height: themedSpace(context, 6)),
                    Container(
                      key: const ValueKey('composer-quote'),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: tokens.colorScheme.primary.withValues(
                          alpha: tokens.isDark ? 0.24 : 0.08,
                        ),
                        borderRadius: tokens.shapes.small,
                      ),
                      child: Text(
                        '「${widget.quote}」',
                        maxLines: 6,
                        overflow: TextOverflow.ellipsis,
                        style: tokens.textTheme.bodyMedium,
                      ),
                    ),
                    SizedBox(height: themedSpace(context, 10)),
                    SimpleTextField(
                      key: const ValueKey('composer-question'),
                      value: _question,
                      onValueChange: (value) =>
                          setState(() => _question = value),
                      hint: s.composerHint,
                      singleLine: false,
                      contentDescription: s.composerContentDescription,
                    ),
                    SizedBox(height: themedSpace(context, 10)),
                    Wrap(
                      alignment: WrapAlignment.end,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        SmallSecondaryButton(
                          key: const ValueKey('composer-cancel'),
                          text: s.composerCancel,
                          onPressed: () =>
                              _finish(AnnotationComposerAction.cancel),
                        ),
                        if (widget.allowHighlightOnly)
                          SmallSecondaryButton(
                            key: const ValueKey('composer-highlight'),
                            text: s.composerHighlightOnly,
                            onPressed: () =>
                                _finish(AnnotationComposerAction.highlightOnly),
                          ),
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
