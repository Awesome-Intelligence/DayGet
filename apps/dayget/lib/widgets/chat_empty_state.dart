import 'dart:async';

import 'package:kit/kit_ui.dart'
    show
        AnswerChip,
        Ios26TextMarks,
        KitTheme,
        themedInsets,
        themedSpace;
import 'package:material_ui/material_ui.dart';

import '../i18n/dayget_strings.dart';

/// 新对话空状态：恰好一个划线提问小示例（高亮短语 + 提问小气泡，不可点），
/// 示例下方是三个可点的预设问题 chip（底座 AnswerChip，沿用删除前文案与
/// 「点一下直接把该问题发给 AI」的点击行为）。标题由顶栏承载（「新对话」占位），
/// 这里只留副标题 + 示例 + 问题 chip；示例不是按钮、chip 不是第二个示例。
class ChatEmptyState extends StatelessWidget {
  const ChatEmptyState({
    super.key,
    required this.busy,
    required this.onAskPreset,
  });

  final bool busy;

  /// 点预设问题 chip：把该问题直接发给 AI（沿用删除前的点击行为）。
  final Future<void> Function(String question) onAskPreset;

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    final s = DayGetStrings.of(context);
    return SingleChildScrollView(
      padding: themedInsets(context, const EdgeInsets.fromLTRB(16, 8, 16, 8)),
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
                  // 生成中不响应（沿用删除前 busy 分支的口径）。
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

/// 唯一保留的「划线就能问」小示例条：一句示例段落里高亮划线 + 冒出的提问小气泡。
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
