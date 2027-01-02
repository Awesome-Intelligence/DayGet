import 'dart:async';

import 'package:kit/kit.dart'
    show PodcastEpisode, TtsProgressStore, TtsQueueEngine;
import 'package:kit/kit_ui.dart'
    show
        AppCard,
        AppListItem,
        CenteredLoading,
        EmptyStateView,
        Header,
        KitIconButton,
        KitStringsScope,
        KitSwipeDelete,
        KitTheme,
        ThemeTokens,
        showAppNotice,
        themedIcon,
        themedInsets,
        themedSpace;
import 'package:kit_agent/kit_agent.dart'
    show AiAvailabilityController, AiConsentController;
import 'package:material_ui/material_ui.dart';

import '../chat/conversation_controller.dart';
import '../i18n/dayget_strings.dart';
import '../podcast/podcast_format.dart';
import '../podcast/podcast_generation_controller.dart';
import '../podcast/podcast_library_controller.dart';
import '../widgets/conversation_time.dart';
import '../widgets/podcast_helpers.dart';
import 'podcast_detail_page.dart';
import 'podcast_generate_page.dart';

/// 播客库：按创建时间倒序的节目列表（主题/标题 + 时长档与预计时长 + 深度 +
/// 创建时间 + 句数），顶部显示总占用空间；左滑删除走底座确认框；空库给空态
/// 与去生成入口；点条目进最小详情（元信息 + 逐句文稿只读，无播放按钮）。
class PodcastLibraryPage extends StatefulWidget {
  const PodcastLibraryPage({
    super.key,
    required this.library,
    required this.generation,
    required this.availability,
    required this.consent,
    required this.aiProviderName,
    required this.languageTag,
    this.onOpenSettings,
    this.chat,
    this.progressStore,
    this.engineBuilder,
  });

  final PodcastLibraryController library;
  final PodcastGenerationController generation;
  final AiAvailabilityController availability;
  final AiConsentController consent;
  final String aiProviderName;
  final String languageTag;
  final VoidCallback? onOpenSettings;

  /// 播客播放页复用标注 / 批问管线的对话控制器（可空：仅外壳测试省略）。
  final ConversationController? chat;

  /// 朗读进度存储（单实例；null 时详情页取 library.progressStore）。
  final TtsProgressStore? progressStore;

  /// 测试 / 截图注入的 TTS 队列引擎工厂；null 用平台通道引擎。
  final TtsQueueEngine Function()? engineBuilder;

  @override
  State<PodcastLibraryPage> createState() => _PodcastLibraryPageState();
}

class _PodcastLibraryPageState extends State<PodcastLibraryPage> {
  @override
  void initState() {
    super.initState();
    unawaited(widget.library.load());
  }

  Future<void> _openGenerate() async {
    final createdId = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (_) => PodcastGeneratePage(
          generation: widget.generation,
          availability: widget.availability,
          consent: widget.consent,
          aiProviderName: widget.aiProviderName,
          languageTag: widget.languageTag,
          onOpenSettings: widget.onOpenSettings,
        ),
      ),
    );
    if (!mounted || createdId == null) return;
    showAppNotice(context, message: DayGetStrings.of(context).podcastGeneratedNotice);
  }

  void _openDetail(PodcastEpisode episode) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PodcastDetailPage(
          library: widget.library,
          episodeId: episode.id,
          chat: widget.chat,
          progressStore: widget.progressStore,
          languageTag: widget.languageTag,
          engineBuilder: widget.engineBuilder,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = KitStringsScope.of(context);
    final tokens = KitTheme.of(context);
    return AnimatedBuilder(
      animation: widget.library,
      builder: (context, _) {
        final s = DayGetStrings.of(context);
        final episodes = widget.library.episodes;
        final back = KitIconButton(
          onPressed: () => Navigator.of(context).maybePop(),
          icon: Icons.arrow_back,
          tooltip: strings.back,
        );
        return Scaffold(
          body: Column(
            children: [
              Header(
                title: s.podcastLibraryTitle,
                leading1: back,
                prominentLabel: episodes.isEmpty ? null : s.podcastCreateAction,
                onProminentTap: episodes.isEmpty ? null : _openGenerate,
              ),
              Expanded(
                child: _buildBody(context, s, tokens, episodes),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBody(
    BuildContext context,
    DayGetStrings s,
    ThemeTokens tokens,
    List<PodcastEpisode> episodes,
  ) {
    if (!widget.library.loaded && widget.library.loading) {
      return const CenteredLoading();
    }
    if (episodes.isEmpty) {
      return SingleChildScrollView(
        child: EmptyStateView(
          key: const ValueKey('podcast-empty-state'),
          icon: Icons.podcasts,
          title: s.podcastEmptyTitle,
          subtitle: s.podcastEmptySubtitle,
          actionLabel: s.podcastCreateAction,
          onAction: _openGenerate,
        ),
      );
    }
    return ListView(
      padding: themedInsets(context, const EdgeInsets.fromLTRB(16, 4, 16, 24)),
      children: [
        Text(
          s.podcastStorageUsage(
            episodes.length,
            formatByteSize(widget.library.totalBytes),
          ),
          key: const ValueKey('podcast-storage-usage'),
          style: tokens.textTheme.bodySmall?.copyWith(
            color: tokens.colorScheme.onSurfaceVariant,
          ),
        ),
        SizedBox(height: themedSpace(context, 8)),
        for (final episode in episodes) ...[
          KitSwipeDelete(
            dismissKey: ValueKey('podcast-dismiss-${episode.id}'),
            backgroundKey: ValueKey('podcast-swipe-delete-${episode.id}'),
            label: s.deleteAction,
            confirmDismiss: () =>
                confirmDeletePodcast(context, podcastEpisodeHeadline(episode)),
            onDelete: () => unawaited(widget.library.deleteEpisode(episode.id)),
            child: AppCard(
              padding: EdgeInsets.zero,
              child: _EpisodeRow(
                key: ValueKey('podcast-item-${episode.id}'),
                episode: episode,
                onTap: () => _openDetail(episode),
              ),
            ),
          ),
          SizedBox(height: themedSpace(context, 8)),
        ],
      ],
    );
  }
}

class _EpisodeRow extends StatelessWidget {
  const _EpisodeRow({super.key, required this.episode, required this.onTap});

  final PodcastEpisode episode;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    final s = DayGetStrings.of(context);
    final title = episode.title?.trim() ?? '';
    final hasTitle = title.isNotEmpty;
    final dateLabel = conversationTimeLabel(episode.createdAt.toLocal(), s);
    final expected = formatExpectedDuration(episode.totalEstimatedDurationMs);
    return AppListItem(
      headlineText: hasTitle ? title : episode.topic,
      supportingText: s.podcastItemMeta(
        hasTitle ? episode.topic : null,
        dateLabel,
        episode.sentences.length,
      ),
      tags: [
        s.podcastDurationTag(episode.durationTier.minutes, expected),
        podcastDepthLabel(s, episode.depth),
      ],
      trailingContent: Icon(
        themedIcon(context, Icons.chevron_right),
        size: 18,
        color: tokens.colorScheme.onSurfaceVariant,
      ),
      onTap: onTap,
    );
  }
}
