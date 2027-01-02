import 'dart:async';

import 'package:kit/kit.dart'
    show
        PodcastEpisode,
        PodcastStatus,
        TtsPlaybackPhase,
        TtsProgressStore,
        TtsQueueEngine,
        TtsResumeReason,
        TtsResumeTarget;
import 'package:kit/kit_ui.dart'
    show
        CenteredLoading,
        EmptyStateView,
        HairlineSeparator,
        Header,
        KitIconButton,
        KitStringsScope,
        KitStringsTts,
        KitTheme,
        MethodChannelTtsQueueEngine,
        ThemeTokens,
        showAppNotice,
        themedInsets,
        themedSpace;
import 'package:material_ui/material_ui.dart';

import '../chat/annotation.dart';
import '../chat/answer_document.dart';
import '../chat/conversation_controller.dart';
import '../i18n/dayget_strings.dart';
import '../podcast/podcast_format.dart';
import '../podcast/podcast_library_controller.dart';
import '../podcast/podcast_playback_controller.dart';
import '../podcast/playback_notification_permission.dart';
import '../widgets/annotatable_text.dart';
import '../widgets/annotated_answer.dart';
import '../widgets/conversation_time.dart';
import '../widgets/podcast_helpers.dart';
import '../widgets/podcast_player_bar.dart';
import '../widgets/podcast_player_controls.dart';

/// 播客播放页（批 3）：在批 2 详情页（元信息 + 文稿）上加播放能力。
///
/// 结构：页头（返回 / 标题 / 删除）→ 元信息 → 续播提示 / 状态提示 → 分隔线
/// → 文稿（连续文本，逐句高亮 + 自动滚动 + 点句跳播；复用 [AnnotatedAnswer]
/// 的划线标注 / 批问管线，`plain` 形态不带聊天气泡底）→ 底部固定控制条
/// （进度条按句定位、第 n / N 句与预计已播 / 总时长、上一句 / 播放暂停 /
/// 下一句、倍速）。选底部固定控制条而不是元信息下方主按钮：播放控制不随
/// 文稿滚走，单手可达，且不打断文稿阅读/划选。
class PodcastDetailPage extends StatefulWidget {
  const PodcastDetailPage({
    super.key,
    required this.library,
    required this.episodeId,
    this.chat,
    this.progressStore,
    this.languageTag = 'zh-Hans',
    this.engineBuilder,
    this.playback,
  });

  final PodcastLibraryController library;
  final String episodeId;

  /// 标注 / 批问复用的对话控制器（外部文档管线）；null 时不提供划线入口。
  final ConversationController? chat;

  /// 朗读进度存储；null 时取 [PodcastLibraryController.progressStore] 单实例。
  final TtsProgressStore? progressStore;

  /// 朗读文档语言标签（与生成 / 界面语言同口径）。
  final String languageTag;

  /// 测试 / 截图注入：自定义 TTS 队列引擎；null 用 `MethodChannelTtsQueueEngine`。
  final TtsQueueEngine Function()? engineBuilder;

  /// 测试 / 截图注入：现成的播放控制器（页面仍负责 init / shutdown）。
  final PodcastPlaybackController? playback;

  @override
  State<PodcastDetailPage> createState() => _PodcastDetailPageState();
}

class _PodcastDetailPageState extends State<PodcastDetailPage> {
  PodcastPlaybackController? _playback;
  final GlobalKey<AnnotatableTextState> _manuscriptKey =
      GlobalKey<AnnotatableTextState>();
  String? _messageId;
  bool _preparing = false;
  bool _prepared = false;
  bool _shutdownRequested = false;
  bool _resumeNoticeVisible = false;
  TtsResumeTarget? _resumeTarget;
  int? _dragIndex;
  int? _lastAutoScrolledIndex;
  DateTime? _lastUserScrollAt;
  final PlaybackNotificationPermission _notificationPermission =
      PlaybackNotificationPermission();
  bool _notificationNoticeShown = false;

  static const Duration _userScrollLock = Duration(seconds: 4);

  bool _isPlayable(PodcastEpisode episode) =>
      episode.status == PodcastStatus.ready && episode.sentences.isNotEmpty;

  @override
  void initState() {
    super.initState();
    unawaited(_prepare());
  }

  Future<void> _prepare() async {
    if (_preparing || _prepared) return;
    _preparing = true;
    final episode = widget.library.episodeById(widget.episodeId);
    if (episode == null || !_isPlayable(episode)) {
      _preparing = false;
      _prepared = true;
      return;
    }
    final playback =
        widget.playback ??
        PodcastPlaybackController(
          episode: episode,
          engine: widget.engineBuilder?.call() ?? MethodChannelTtsQueueEngine(),
          progressStore: widget.progressStore ?? widget.library.progressStore,
          languageTag: widget.languageTag,
        );
    _playback = playback;
    playback.addListener(_onPlaybackChanged);
    final target = await playback.init();
    if (!mounted) return;
    _resumeTarget = target;
    _resumeNoticeVisible = target.reason != TtsResumeReason.fresh;
    final messageId = 'ext-podcast-${episode.id}';
    _messageId = messageId;
    final chat = widget.chat;
    if (chat != null) {
      try {
        await chat.ensureExternalDocument(
          messageId: messageId,
          conversationId: 'ext:podcast:${episode.id}',
          text: playback.document.sourceText,
          createdAt: episode.createdAt,
        );
      } catch (e) {
        debugPrint('[dayget-podcast] register manuscript failed: $e');
      }
    }
    _preparing = false;
    _prepared = true;
    if (mounted) setState(() {});
  }

  void _onPlaybackChanged() {
    if (!mounted) return;
    final playback = _playback;
    if (playback == null) return;
    final index = playback.speakingSentenceIndex;
    if (index != null && index != _lastAutoScrolledIndex) {
      _lastAutoScrolledIndex = index;
      _maybeAutoScroll(index);
    } else if (index == null) {
      _lastAutoScrolledIndex = null;
    }
  }

  /// 自动滚动口径：当前句在视口中部舒适带内就不动（不打扰阅读）；用户刚
  /// 手动滚动过（[PodcastDetailPage] 4 秒内）不抢滚动；点句/上一句/下一句/
  /// 拖进度条等显式跳转 [force] 立即把它滚回可见区。
  void _maybeAutoScroll(int index, {bool force = false}) {
    final playback = _playback;
    if (playback == null || index < 0 || index >= playback.document.length) {
      return;
    }
    if (!force) {
      final last = _lastUserScrollAt;
      if (last != null && DateTime.now().difference(last) < _userScrollLock) {
        return;
      }
    }
    final sentence = playback.document.sentences[index];
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
        _manuscriptKey.currentState?.revealRangeIfNeeded(
              AnnotationRange(sentence.start, sentence.end),
            ) ??
            Future<void>.value(),
      );
    });
  }

  Future<void> _stopPlayback() async {
    if (_shutdownRequested) return;
    _shutdownRequested = true;
    final playback = _playback;
    _playback = null;
    playback?.removeListener(_onPlaybackChanged);
    await playback?.shutdown();
  }

  Future<void> _togglePlay() async {
    final playback = _playback;
    if (playback == null) return;
    if (_resumeNoticeVisible) {
      setState(() => _resumeNoticeVisible = false);
    }
    if (!playback.isPlaying) {
      // 首次开播：Android 13+ 未授权时弹一次通知权限（不阻塞播放，拒绝只
      // 降级为无通知栏/锁屏媒体控件并提示一次）。
      unawaited(_ensureNotificationPermission());
    }
    await playback.toggle();
  }

  Future<void> _ensureNotificationPermission() async {
    final result = await _notificationPermission.ensureOnFirstPlay();
    if (!mounted || _notificationNoticeShown) return;
    if (result == PlaybackNotificationPermissionResult.denied) {
      _notificationNoticeShown = true;
      showAppNotice(
        context,
        message: DayGetStrings.of(context).podcastNotificationDeniedNotice,
      );
    }
  }

  Future<void> _previous() async {
    final playback = _playback;
    if (playback == null) return;
    await playback.previous();
    _maybeAutoScroll(playback.positionedIndex, force: true);
  }

  Future<void> _next() async {
    final playback = _playback;
    if (playback == null) return;
    await playback.next();
    _maybeAutoScroll(playback.positionedIndex, force: true);
  }

  Future<void> _onSentenceTap(int index) async {
    final playback = _playback;
    if (playback == null) return;
    await playback.jumpToSentence(index);
    _maybeAutoScroll(playback.positionedIndex, force: true);
  }

  void _onSliderChanged(double value) {
    final playback = _playback;
    if (playback == null) return;
    final index = sentenceIndexForSliderValue(value, playback.sentenceCount);
    if (index == _dragIndex) return;
    setState(() => _dragIndex = index);
    _maybeAutoScroll(index);
  }

  Future<void> _onSliderEnd(double value) async {
    final playback = _playback;
    if (playback == null) return;
    final index = sentenceIndexForSliderValue(value, playback.sentenceCount);
    if (mounted) setState(() => _dragIndex = null);
    await playback.jumpToSentence(index);
    _maybeAutoScroll(playback.positionedIndex, force: true);
  }

  Future<void> _openRateSheet() async {
    final playback = _playback;
    if (playback == null) return;
    final picked = await showPodcastRateSheet(context, current: playback.rate);
    if (picked == null || !mounted) return;
    await playback.setRate(picked);
  }

  Future<void> _delete(BuildContext context, PodcastEpisode episode) async {
    final ok = await confirmDeletePodcast(
      context,
      podcastEpisodeHeadline(episode),
    );
    if (!ok || !context.mounted) return;
    await _stopPlayback();
    await widget.library.deleteEpisode(episode.id);
    if (!context.mounted) return;
    showAppNotice(
      context,
      message: DayGetStrings.of(context).podcastDeletedNotice,
    );
    Navigator.of(context).maybePop();
  }

  @override
  void dispose() {
    final playback = _playback;
    _playback = null;
    playback?.removeListener(_onPlaybackChanged);
    if (!_shutdownRequested && playback != null) {
      _shutdownRequested = true;
      unawaited(playback.shutdown());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = KitStringsScope.of(context);
    final chat = widget.chat;
    final listenables = <Listenable>[widget.library, ?_playback, ?chat];
    return AnimatedBuilder(
      animation: Listenable.merge(listenables),
      builder: (context, _) {
        final s = DayGetStrings.of(context);
        final episode = widget.library.episodeById(widget.episodeId);
        if (episode == null && !_shutdownRequested) {
          // 节目被删（本页删除或外部删除）：先停干净播放，再显示缺省态。
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) unawaited(_stopPlayback());
          });
        }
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
    final dateLabel = conversationTimeLabel(episode.createdAt.toLocal(), s);
    final expected = formatExpectedDuration(episode.totalEstimatedDurationMs);
    final chars = episodeCharCount(episode.sentences.map((e) => e.text));
    final playable = _isPlayable(episode);
    final playback = _playback;
    final doc = playback?.document;
    final chat = widget.chat;
    final message = (chat != null && _messageId != null)
        ? chat.externalMessage(_messageId!)
        : null;
    final ranges = doc == null
        ? null
        : [
            for (final sentence in doc.sentences)
              AnnotationRange(sentence.start, sentence.end),
          ];
    int? highlightIndex = _dragIndex ?? playback?.speakingSentenceIndex;
    AnnotationRange? spokenRange;
    if (ranges != null &&
        highlightIndex != null &&
        highlightIndex >= 0 &&
        highlightIndex < ranges.length) {
      spokenRange = ranges[highlightIndex];
    }
    final manuscriptStyle = tokens.textTheme.bodyLarge?.copyWith(height: 1.6);

    return Column(
      children: [
        Expanded(
          child: NotificationListener<UserScrollNotification>(
            onNotification: (_) {
              _lastUserScrollAt = DateTime.now();
              return false;
            },
            child: ListView(
              padding: themedInsets(
                context,
                const EdgeInsets.fromLTRB(16, 8, 16, 24),
              ),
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
                if (!playable) ...[
                  SizedBox(height: themedSpace(context, 12)),
                  PodcastStatusLine(
                    key: const ValueKey('podcast-not-ready'),
                    icon: Icons.hourglass_empty,
                    text: s.podcastNotReady,
                    color: tokens.colorScheme.onSurfaceVariant,
                  ),
                ],
                if (playable && playback != null) ...[
                  ..._statusLines(context, s, tokens, playback),
                ],
                SizedBox(height: themedSpace(context, 16)),
                const HairlineSeparator(inset: 0),
                SizedBox(height: themedSpace(context, 10)),
                if (playable) ...[
                  if (playback == null || doc == null)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: CenteredLoading(),
                    )
                  else ...[
                    if (chat != null) ...[
                      Text(
                        s.podcastAnnotateHint,
                        key: const ValueKey('podcast-annotate-hint'),
                        style: tokens.textTheme.bodySmall?.copyWith(
                          color: tokens.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      SizedBox(height: themedSpace(context, 8)),
                    ],
                    if (chat != null && message != null && ranges != null)
                      AnnotatedAnswer(
                        key: const ValueKey('podcast-manuscript'),
                        message: message,
                        controller: chat,
                        plain: true,
                        textKey: _manuscriptKey,
                        spokenRange: spokenRange,
                        sentenceRanges: ranges,
                        onSentenceTap: (index) =>
                            unawaited(_onSentenceTap(index)),
                        textStyle: manuscriptStyle,
                      )
                    else if (chat == null || _prepared)
                      AnnotatableText(
                        key: _manuscriptKey,
                        document: AnswerDocument(plainText: doc.sourceText),
                        annotations: const [],
                        onAnnotationTap: (_) {},
                        spokenRange: spokenRange,
                        sentenceRanges: ranges,
                        onSentenceTap: (index) =>
                            unawaited(_onSentenceTap(index)),
                        textStyle: manuscriptStyle,
                      )
                    else
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: CenteredLoading(),
                      ),
                  ],
                ] else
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
            ),
          ),
        ),
        if (playable && playback != null)
          PodcastPlayerBar(
            playback: playback,
            dragIndex: _dragIndex,
            onDragChanged: _onSliderChanged,
            onDragEnd: (value) => unawaited(_onSliderEnd(value)),
            onTogglePlay: () => unawaited(_togglePlay()),
            onPrevious: () => unawaited(_previous()),
            onNext: () => unawaited(_next()),
            onOpenRateSheet: () => unawaited(_openRateSheet()),
          ),
      ],
    );
  }

  List<Widget> _statusLines(
    BuildContext context,
    DayGetStrings s,
    ThemeTokens tokens,
    PodcastPlaybackController playback,
  ) {
    final out = <Widget>[];
    void add(Widget child) {
      if (out.isNotEmpty) {
        out.add(SizedBox(height: themedSpace(context, 8)));
      }
      out.add(child);
    }

    final target = _resumeTarget;
    if (_resumeNoticeVisible && target != null) {
      final text = switch (target.reason) {
        TtsResumeReason.fresh => null,
        TtsResumeReason.exactMatch => s.podcastResumeFromSentence(
          target.sentenceIndex + 1,
        ),
        TtsResumeReason.hashMismatchParagraph => s.podcastResumeHashMismatch(
          target.sentenceIndex + 1,
        ),
        TtsResumeReason.indexClamped => s.podcastResumeClamped(
          target.sentenceIndex + 1,
        ),
      };
      if (text != null) {
        add(
          PodcastStatusLine(
            key: const ValueKey('podcast-resume-notice'),
            icon: Icons.play_circle_outline,
            text: text,
            color: tokens.colorScheme.onSurface,
          ),
        );
      }
    }
    final error = playback.error;
    if (playback.phase == TtsPlaybackPhase.error && error != null) {
      final text = KitStringsScope.of(context).ttsErrorFor(error.messageKey);
      add(
        PodcastStatusLine(
          key: const ValueKey('podcast-playback-error'),
          icon: Icons.error_outline,
          text: text,
          color: tokens.colorScheme.error,
        ),
      );
    }
    if (playback.phase == TtsPlaybackPhase.finished) {
      add(
        PodcastStatusLine(
          key: const ValueKey('podcast-finished-notice'),
          icon: Icons.check_circle_outline,
          text: s.podcastFinishedNotice,
          color: tokens.colorScheme.onSurfaceVariant,
        ),
      );
    }
    if (!playback.supportsPauseResume) {
      add(
        PodcastStatusLine(
          key: const ValueKey('podcast-android-pause-note'),
          icon: Icons.info_outline,
          text: s.podcastAndroidPauseNote,
          color: tokens.colorScheme.onSurfaceVariant,
        ),
      );
    }
    return out;
  }
}
