import 'package:kit/kit.dart' show TtsRate;
import 'package:kit/kit_ui.dart'
    show KitBottomSheet, KitFilterChip, KitTheme, themedSpace;
import 'package:material_ui/material_ui.dart';

import '../i18n/dayget_strings.dart';

/// 倍速选择半屏浮层（底座 `KitBottomSheet` + 底座 `KitFilterChip`）：
/// 五档 [TtsRate]（0.75× / 1× / 1.25× / 1.5× / 2×），选中返回新档位；
/// 点遮罩/下滑取消返回 null（不改当前倍速）。五档用 Wrap 换行，窄屏不被
/// 横向裁掉、每档热区 ≥44pt。
Future<TtsRate?> showPodcastRateSheet(
  BuildContext context, {
  required TtsRate current,
}) {
  final s = DayGetStrings.of(context);
  final tokens = KitTheme.of(context);
  return KitBottomSheet.show<TtsRate>(
    context,
    builder: (sheetContext) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 10),
            child: Text(
              s.podcastRateLabel,
              key: const ValueKey('podcast-rate-sheet-title'),
              style: tokens.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: tokens.colorScheme.onSurface,
              ),
            ),
          ),
          Wrap(
            key: const ValueKey('podcast-rate-sheet-options'),
            spacing: themedSpace(sheetContext, 8),
            runSpacing: themedSpace(sheetContext, 8),
            children: [
              for (final rate in TtsRate.values)
                KitFilterChip(
                  key: ValueKey('podcast-rate-chip-${rate.name}'),
                  title: rate.label,
                  isSelected: rate == current,
                  onTap: () => Navigator.of(sheetContext).pop(rate),
                ),
            ],
          ),
          SizedBox(height: themedSpace(sheetContext, 12)),
        ],
      );
    },
  );
}
