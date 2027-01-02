import 'package:kit/kit_ui.dart'
    show
        HairlineSeparator,
        KitIconButton,
        KitSlider,
        KitTheme,
        PrimaryButton,
        TextActionButton,
        themedInsets,
        themedSpace;
import 'package:material_ui/material_ui.dart';

import '../i18n/dayget_strings.dart';
import '../podcast/podcast_format.dart';
import '../podcast/podcast_playback_controller.dart';

/// 播客播放页底部固定控制条：进度条（按句定位、拖动落点句高亮由页面同步）、
/// 第 n / N 句与预计已播 / 总时长、上一句 / 播放暂停 / 下一句、倍速入口。
///
/// 选底部固定控制条而不是元信息下方主按钮：控制条不随文稿滚走，单手可达，
/// 也不打断文稿的阅读与划线选词。
class PodcastPlayerBar extends StatelessWidget {
  const PodcastPlayerBar({
    super.key,
    required this.playback,
    required this.dragIndex,
    required this.onDragChanged,
    required this.onDragEnd,
    required this.onTogglePlay,
    required this.onPrevious,
    required this.onNext,
    required this.onOpenRateSheet,
  });

  final PodcastPlaybackController playback;

  /// 正在拖动进度条时的落点句下标；没在拖动为 null。
  final int? dragIndex;

  final ValueChanged<double> onDragChanged;
  final ValueChanged<double> onDragEnd;
  final VoidCallback onTogglePlay;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onOpenRateSheet;

  @override
  Widget build(BuildContext context) {
    final s = DayGetStrings.of(context);
    final tokens = KitTheme.of(context);
    final count = playback.sentenceCount;
    final shownIndex = (dragIndex ?? playback.positionedIndex).clamp(
      0,
      count > 0 ? count - 1 : 0,
    );
    final offsets = playback.document.sentenceStartOffsetsMs;
    final elapsedMs = offsets.isEmpty
        ? 0
        : offsets[shownIndex.clamp(0, offsets.length - 1)];
    final counterText = s.podcastSentenceCounter(shownIndex + 1, count);
    final timeText = s.podcastPlaybackTime(
      formatExpectedDuration(elapsedMs),
      formatExpectedDuration(playback.estimatedTotalMs),
    );
    final playing = playback.isPlaying;
    final playLabel = playing
        ? s.podcastPauseAction
        : (playback.resumeInPlace
              ? s.podcastResumeAction
              : s.podcastPlayAction);
    final sliderEnabled = count > 1;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const HairlineSeparator(inset: 0),
        ColoredBox(
          color: tokens.colorScheme.surface,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: themedInsets(
                context,
                const EdgeInsets.fromLTRB(16, 6, 16, 8),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          counterText,
                          key: const ValueKey('podcast-sentence-counter'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tokens.textTheme.labelLarge?.copyWith(
                            color: tokens.colorScheme.onSurface,
                          ),
                        ),
                      ),
                      SizedBox(width: themedSpace(context, 12)),
                      Expanded(
                        child: Text(
                          timeText,
                          key: const ValueKey('podcast-playback-time'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.end,
                          style: tokens.textTheme.labelMedium?.copyWith(
                            color: tokens.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(
                    height: 36,
                    child: KitSlider(
                      key: const ValueKey('podcast-progress-slider'),
                      value: sliderValueForSentence(shownIndex, count),
                      min: 0,
                      max: sliderMaxForSentenceCount(count),
                      divisions: sliderEnabled ? count - 1 : null,
                      onChanged: onDragChanged,
                      onChangeEnd: onDragEnd,
                      enabled: sliderEnabled,
                      semanticLabel: s.podcastProgressLabel,
                    ),
                  ),
                  Row(
                    children: [
                      KitIconButton(
                        key: const ValueKey('podcast-prev-sentence'),
                        icon: Icons.skip_previous,
                        tooltip: s.podcastPreviousSentence,
                        onPressed: count > 0 ? onPrevious : null,
                      ),
                      SizedBox(width: themedSpace(context, 8)),
                      PrimaryButton(
                        key: const ValueKey('podcast-play-toggle'),
                        text: playLabel,
                        compact: true,
                        onPressed: onTogglePlay,
                      ),
                      SizedBox(width: themedSpace(context, 8)),
                      KitIconButton(
                        key: const ValueKey('podcast-next-sentence'),
                        icon: Icons.skip_next,
                        tooltip: s.podcastNextSentence,
                        onPressed: count > 0 ? onNext : null,
                      ),
                      const Spacer(),
                      TextActionButton(
                        key: const ValueKey('podcast-rate-button'),
                        text: playback.rate.label,
                        icon: Icons.speed,
                        onPressed: onOpenRateSheet,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// 播放状态提示行（续播来源 / 播完 / 错误 / 平台暂停语义说明）。
class PodcastStatusLine extends StatelessWidget {
  const PodcastStatusLine({
    super.key,
    required this.icon,
    required this.text,
    required this.color,
  });

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: 16, color: color),
        ),
        SizedBox(width: themedSpace(context, 6)),
        Expanded(
          child: Text(
            text,
            style: KitTheme.of(context).textTheme.bodySmall?.copyWith(
              color: color,
            ),
          ),
        ),
      ],
    );
  }
}
