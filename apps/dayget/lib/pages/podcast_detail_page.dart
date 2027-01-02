import 'dart:async';

import 'package:kit/kit.dart' show PodcastEpisode;
import 'package:kit/kit_ui.dart'
    show
        EmptyStateView,
        HairlineSeparator,
        Header,
        KitIconButton,
        KitStringsScope,
        KitTheme,
        showAppNotice,
        themedInsets,
        themedSpace;
import 'package:material_ui/material_ui.dart';

import '../i18n/dayget_strings.dart';
import '../podcast/podcast_format.dart';
import '../podcast/podcast_library_controller.dart';
import '../widgets/conversation_time.dart';
import '../widgets/podcast_helpers.dart';

/// 播客最小详情：节目元信息（主题/标题、时长档与预计时长、深度、创建时间、
/// 句数/字数）+ 逐句文稿只读展示。批 3 在这里加播放入口，本批不放任何假播放按钮。
class PodcastDetailPage extends StatelessWidget {
  const PodcastDetailPage({
    super.key,
    required this.library,
    required this.episodeId,
  });

  final PodcastLibraryController library;
  final String episodeId;

  Future<void> _delete(BuildContext context, PodcastEpisode episode) async {
    final ok = await confirmDeletePodcast(
      context,
      podcastEpisodeHeadline(episode),
    );
    if (!ok || !context.mounted) return;
    await library.deleteEpisode(episode.id);
    if (!context.mounted) return;
    showAppNotice(context, message: DayGetStrings.of(context).podcastDeletedNotice);
    Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final strings = KitStringsScope.of(context);
    return AnimatedBuilder(
      animation: library,
      builder: (context, _) {
        final s = DayGetStrings.of(context);
        final episode = library.episodeById(episodeId);
        final back = KitIconButton(
          onPressed: () => Navigator.of(context).maybePop(),
          icon: Icons.arrow_back,
          tooltip: strings.back,
        );
        return Scaffold(
          body: Column(
            children: [
              Header(
                title: episode == null
                    ? s.podcastLibraryTitle
                    : podcastEpisodeHeadline(episode),
                leading1: back,
                action1: episode == null
                    ? null
                    : KitIconButton(
                        key: const ValueKey('podcast-detail-delete'),
                        onPressed: () => unawaited(_delete(context, episode)),
                        icon: Icons.delete_outline,
                        tooltip: strings.delete,
                      ),
              ),
              Expanded(
                child: episode == null
                    ? SingleChildScrollView(
                        child: EmptyStateView(
                          key: const ValueKey('podcast-detail-missing'),
                          icon: Icons.podcasts,
                          title: s.podcastEpisodeMissing,
                        ),
                      )
                    : _buildDetail(context, s, episode),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDetail(
    BuildContext context,
    DayGetStrings s,
    PodcastEpisode episode,
  ) {
    final tokens = KitTheme.of(context);
    final title = episode.title?.trim() ?? '';
    final hasTitle = title.isNotEmpty;
    final dateLabel = conversationTimeLabel(
      episode.createdAt.toLocal(),
      s,
    );
    final expected = formatExpectedDuration(episode.totalEstimatedDurationMs);
    final chars = episodeCharCount(episode.sentences.map((e) => e.text));
    return ListView(
      padding: themedInsets(context, const EdgeInsets.fromLTRB(16, 8, 16, 24)),
      children: [
        if (hasTitle) ...[
          Text(
            s.podcastTopicLine(episode.topic),
            key: const ValueKey('podcast-detail-topic'),
            style: tokens.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
              color: tokens.colorScheme.onSurface,
            ),
          ),
          SizedBox(height: themedSpace(context, 8)),
        ],
        Text(
          '${s.podcastDurationTag(episode.durationTier.minutes, expected)} · '
          '${podcastDepthLabel(s, episode.depth)}',
          key: const ValueKey('podcast-detail-meta'),
          style: tokens.textTheme.bodyMedium?.copyWith(
            color: tokens.colorScheme.onSurface,
          ),
        ),
        SizedBox(height: themedSpace(context, 4)),
        Text(
          s.podcastDetailStats(
            dateLabel,
            episode.sentences.length,
            chars,
          ),
          key: const ValueKey('podcast-detail-stats'),
          style: tokens.textTheme.bodySmall?.copyWith(
            color: tokens.colorScheme.onSurfaceVariant,
          ),
        ),
        SizedBox(height: themedSpace(context, 16)),
        const HairlineSeparator(inset: 0),
        SizedBox(height: themedSpace(context, 8)),
        for (var i = 0; i < episode.sentences.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 28,
                  child: Text(
                    '${i + 1}',
                    style: tokens.textTheme.labelMedium?.copyWith(
                      color: tokens.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    episode.sentences[i].text,
                    key: ValueKey('podcast-sentence-$i'),
                    style: tokens.textTheme.bodyLarge?.copyWith(
                      height: 1.5,
                      color: tokens.colorScheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
