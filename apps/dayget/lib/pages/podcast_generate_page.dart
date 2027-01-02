import 'dart:async';

import 'package:kit/kit.dart' show PodcastDepth, PodcastDurationTier;
import 'package:kit/kit_ui.dart'
    show
        AppNotice,
        ConfirmDialog,
        Header,
        KitFilterChipRow,
        KitIconButton,
        KitStringsScope,
        KitStringsTts,
        KitTheme,
        ThemeTokens,
        LoadingIndicator,
        NoticeSeverity,
        PrimaryButton,
        SecondaryButton,
        SimpleTextField,
        showAppNotice,
        themedInsets,
        themedSpace;
import 'package:kit_agent/kit_agent.dart'
    show
        AiAvailabilityController,
        AiAvailabilityReason,
        AiConsentController;
import 'package:material_ui/material_ui.dart';

import '../i18n/dayget_strings.dart';
import '../podcast/podcast_generation_controller.dart';

/// 生成表单 + 生成中 / 失败重试态：
/// - 主题输入（空主题不可提交并明确提示）、时长档 5/10/15 分钟、深度档入门/进阶；
/// - 默认 5 分钟 / 入门；用户改过的选择在失败重试时保留（状态在控制器里）；
/// - 生成中禁用表单、显示「正在生成脚本…」与取消按钮（取消真断订阅、迟到结果
///   不落库）；可离开本页，控制器在 app 层继续，回来后状态仍在；
/// - 成功自动进库并回到播客库（列表刷新，新节目在最上面）。
class PodcastGeneratePage extends StatefulWidget {
  const PodcastGeneratePage({
    super.key,
    required this.generation,
    required this.availability,
    required this.consent,
    required this.aiProviderName,
    required this.languageTag,
    this.onOpenSettings,
  });

  final PodcastGenerationController generation;
  final AiAvailabilityController availability;
  final AiConsentController consent;
  final String aiProviderName;
  final String languageTag;
  final VoidCallback? onOpenSettings;

  @override
  State<PodcastGeneratePage> createState() => _PodcastGeneratePageState();
}

class _PodcastGeneratePageState extends State<PodcastGeneratePage> {
  StreamSubscription<bool>? _consentSub;
  bool _consentDialogOpen = false;
  bool _topicError = false;

  @override
  void initState() {
    super.initState();
    unawaited(widget.consent.load());
    _consentSub = widget.consent.gate.presentationStream.listen((presented) {
      if (presented && mounted) unawaited(_presentConsentDialog());
    });
  }

  @override
  void didUpdateWidget(PodcastGeneratePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.consent != widget.consent) {
      unawaited(_consentSub?.cancel());
      unawaited(widget.consent.load());
      _consentSub = widget.consent.gate.presentationStream.listen((presented) {
        if (presented && mounted) unawaited(_presentConsentDialog());
      });
    }
  }

  @override
  void dispose() {
    unawaited(_consentSub?.cancel());
    super.dispose();
  }

  Future<void> _presentConsentDialog() async {
    if (_consentDialogOpen || !mounted) return;
    _consentDialogOpen = true;
    final s = DayGetStrings.of(context);
    final agreed = await ConfirmDialog.show(
      context,
      title: s.consentTitle,
      message: s.consentMessageFor(widget.aiProviderName),
      confirmText: s.consentAgree,
      dismissText: s.consentDeny,
    );
    _consentDialogOpen = false;
    if (!mounted) return;
    widget.consent.resolve(agreed);
  }

  Future<void> _onGenerate() async {
    if (widget.generation.generating) return;
    if (widget.generation.topic.trim().isEmpty) {
      setState(() => _topicError = true);
      return;
    }
    if (_topicError) setState(() => _topicError = false);

    var availability = widget.availability.current;
    if (availability.reason == AiAvailabilityReason.consentRequired) {
      final agreed = await widget.consent.ensureConsent();
      if (!mounted) return;
      if (!agreed) return;
      availability = widget.availability.current;
    }
    if (!mounted) return;
    final ok = await widget.generation.generate(
      languageTag: widget.languageTag,
    );
    if (!mounted) return;
    final createdId = widget.generation.lastCreatedEpisodeId;
    if (ok && createdId != null) {
      Navigator.of(context).pop(createdId);
    }
  }

  void _cancel() {
    widget.generation.cancel();
    showAppNotice(context, message: DayGetStrings.of(context).cancelled);
  }

  void _openSettings() {
    final onOpenSettings = widget.onOpenSettings;
    Navigator.of(context).popUntil((route) => route.isFirst);
    onOpenSettings?.call();
  }

  String _failureMessage(
    BuildContext context,
    DayGetStrings s,
    PodcastGenerationFailure failure,
  ) {
    switch (failure.kind) {
      case PodcastFailureKind.notConfigured:
        return s.podcastErrorNotConfigured;
      case PodcastFailureKind.network:
        return s.podcastErrorNetwork;
      case PodcastFailureKind.model:
        return failure.goToSettings
            ? s.podcastErrorModelAuth
            : s.podcastErrorModel;
      case PodcastFailureKind.parseRejected:
        return KitStringsScope.of(
          context,
        ).podcastParseErrorFor(failure.parseMessageKey ?? '');
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = KitStringsScope.of(context);
    final tokens = KitTheme.of(context);
    return AnimatedBuilder(
      animation: widget.generation,
      builder: (context, _) {
        final s = DayGetStrings.of(context);
        final g = widget.generation;
        final busy = g.generating;
        final failure = g.failure;
        final showTopicError = _topicError && g.topic.trim().isEmpty;
        return Scaffold(
          body: Column(
            children: [
              Header(
                title: s.podcastGenerateTitle,
                leading1: KitIconButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: Icons.arrow_back,
                  tooltip: strings.back,
                ),
              ),
              Expanded(
                child: ListView(
                  padding: themedInsets(
                    context,
                    const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  ),
                  children: [
                    SimpleTextField(
                      key: const ValueKey('podcast-topic-field'),
                      value: g.topic,
                      onValueChange: busy ? (_) {} : g.setTopic,
                      label: s.podcastTopicLabel,
                      hint: s.podcastTopicHint,
                      enabled: !busy,
                      isError: showTopicError,
                      helperText: showTopicError
                          ? s.podcastTopicRequired
                          : null,
                    ),
                    SizedBox(height: themedSpace(context, 16)),
                    _sectionLabel(context, tokens, s.podcastDurationTitle),
                    SizedBox(height: themedSpace(context, 6)),
                    IgnorePointer(
                      ignoring: busy,
                      child: Opacity(
                        opacity: busy ? 0.5 : 1,
                        child: KitFilterChipRow<PodcastDurationTier>(
                          options: PodcastDurationTier.values,
                          selectedOption: g.duration,
                          onOptionSelected: g.setDuration,
                          optionLabel: (tier) =>
                              s.podcastDurationMinutes(tier.minutes),
                          padding: EdgeInsets.zero,
                        ),
                      ),
                    ),
                    SizedBox(height: themedSpace(context, 16)),
                    _sectionLabel(context, tokens, s.podcastDepthTitle),
                    SizedBox(height: themedSpace(context, 6)),
                    IgnorePointer(
                      ignoring: busy,
                      child: Opacity(
                        opacity: busy ? 0.5 : 1,
                        child: KitFilterChipRow<PodcastDepth>(
                          options: PodcastDepth.values,
                          selectedOption: g.depth,
                          onOptionSelected: g.setDepth,
                          optionLabel: (depth) =>
                              depth == PodcastDepth.intro
                              ? s.podcastDepthIntro
                              : s.podcastDepthAdvanced,
                          padding: EdgeInsets.zero,
                        ),
                      ),
                    ),
                    SizedBox(height: themedSpace(context, 24)),
                    if (busy)
                      _BusyPanel(onCancel: _cancel)
                    else if (failure != null)
                      _FailurePanel(
                        message: _failureMessage(context, s, failure),
                        goToSettings: failure.goToSettings,
                        onRetry: _onGenerate,
                        onOpenSettings: widget.onOpenSettings == null
                            ? null
                            : _openSettings,
                      )
                    else
                      PrimaryButton(
                        key: const ValueKey('podcast-submit'),
                        text: s.podcastGenerateAction,
                        expand: true,
                        onPressed: _onGenerate,
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _sectionLabel(BuildContext context, ThemeTokens tokens, String label) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        label,
        style: tokens.textTheme.labelMedium?.copyWith(
          color: tokens.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _BusyPanel extends StatelessWidget {
  const _BusyPanel({required this.onCancel});

  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    final s = DayGetStrings.of(context);
    return Column(
      key: const ValueKey('podcast-generating'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Center(child: LoadingIndicator()),
        SizedBox(height: themedSpace(context, 12)),
        Text(
          s.podcastGeneratingTitle,
          key: const ValueKey('podcast-generating-title'),
          textAlign: TextAlign.center,
          style: tokens.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
            color: tokens.colorScheme.onSurface,
          ),
        ),
        SizedBox(height: themedSpace(context, 6)),
        Text(
          s.podcastGeneratingHint,
          textAlign: TextAlign.center,
          style: tokens.textTheme.bodySmall?.copyWith(
            color: tokens.colorScheme.onSurfaceVariant,
          ),
        ),
        SizedBox(height: themedSpace(context, 16)),
        SecondaryButton(
          key: const ValueKey('podcast-cancel'),
          text: s.stopGenerating,
          expand: true,
          onPressed: onCancel,
        ),
      ],
    );
  }
}

class _FailurePanel extends StatelessWidget {
  const _FailurePanel({
    required this.message,
    required this.goToSettings,
    required this.onRetry,
    required this.onOpenSettings,
  });

  final String message;
  final bool goToSettings;
  final VoidCallback onRetry;
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final s = DayGetStrings.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppNotice(
          key: const ValueKey('podcast-generation-error'),
          message: message,
          severity: NoticeSeverity.error,
        ),
        SizedBox(height: themedSpace(context, 12)),
        PrimaryButton(
          key: const ValueKey('podcast-retry'),
          text: s.retryAction,
          expand: true,
          onPressed: onRetry,
        ),
        if (goToSettings && onOpenSettings != null) ...[
          SizedBox(height: themedSpace(context, 8)),
          SecondaryButton(
            key: const ValueKey('podcast-go-settings'),
            text: s.aiGoToSettings,
            expand: true,
            onPressed: onOpenSettings,
          ),
        ],
      ],
    );
  }
}
