import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:kit/kit.dart'
    show
        PodcastDepth,
        PodcastDurationTier,
        PodcastPromptBuilder,
        PodcastScriptCodec;
import 'package:kit_agent/kit_agent.dart'
    show
        AgentEvent,
        AgentEventError,
        AgentEventResult,
        AgentEventText,
        AgentEventToolDone,
        AgentEventToolFailed,
        AgentEventToolUse,
        AgentRuntime,
        AgentSession,
        AgentTurn,
        SkillDefinition,
        SkillTool;

import 'podcast_library_controller.dart';

/// 生成失败的四大类（原始报错只进日志，不拼进给用户看的文案）。
enum PodcastFailureKind {
  /// 无 AI 配置 / 未同意 / 当前不可用 → 去设置。
  notConfigured,

  /// 网络连接失败 / 超时 → 重试。
  network,

  /// 模型报错（鉴权失败时建议去设置，其余重试）。
  model,

  /// 模型输出解析被拒绝 → 用底座文案键 + 重试。
  parseRejected,
}

/// 一次生成失败的结构化描述。
class PodcastGenerationFailure {
  const PodcastGenerationFailure({
    required this.kind,
    this.parseMessageKey,
    this.goToSettings = false,
  });

  final PodcastFailureKind kind;

  /// 仅 [PodcastFailureKind.parseRejected]：底座
  /// `PodcastScriptCodec` 给的文案键（经 `podcastParseErrorFor` 取文案）。
  final String? parseMessageKey;

  /// 下一步建议：true = 去设置，false = 重试。
  final bool goToSettings;

  @override
  String toString() =>
      'PodcastGenerationFailure(${kind.name}, goToSettings: $goToSettings)';
}

/// 播客生成控制器（app 级持有）：表单状态（主题 / 时长 / 深度）+ 生成中 /
/// 失败 / 取消，复用 DayGet 现有 AI 运行时（`AgentRuntime.session` 流式事件）
/// 与底座播客 prompt / 解析契约。
///
/// 设计要点：
/// - 表单与生成状态放在控制器而不是页面里：生成中离开页面再回来状态不丢、
///   不重复发起；生成完自动进库（[PodcastLibraryController] 刷新 → 列表可见）。
/// - 每次生成分配 runId；取消或新一轮开始时旧 runId 的迟到事件 / 结果一律丢弃，
///   结果不会乱序落库。
/// - 原始网络 / 模型报错只写日志（`debugPrint`），界面只拿结构化
///   [PodcastGenerationFailure] 映射为文案。
class PodcastGenerationController extends ChangeNotifier {
  PodcastGenerationController({
    required this.runtime,
    required this.library,
    this.model,
    this.isAvailable,
    DateTime Function()? clock,
    String Function()? idGenerator,
    void Function(String message)? log,
  }) : clock = clock ?? DateTime.now,
       idGenerator = idGenerator ?? _defaultIdGenerator,
       log = log ?? debugPrint;

  AgentRuntime runtime;
  String? model;
  final PodcastLibraryController library;
  final bool Function()? isAvailable;
  final DateTime Function() clock;
  final String Function() idGenerator;
  final void Function(String message) log;

  // ── 表单状态（跨页面保留） ────────────────────────────────────────────
  String _topic = '';
  PodcastDurationTier _duration = PodcastDurationTier.five;
  PodcastDepth _depth = PodcastDepth.intro;

  String get topic => _topic;
  PodcastDurationTier get duration => _duration;
  PodcastDepth get depth => _depth;

  bool _generating = false;
  PodcastGenerationFailure? _failure;
  String? _lastCreatedEpisodeId;
  int _runId = 0;
  StreamSubscription<AgentEvent>? _activeSub;
  AgentSession? _activeSession;
  Completer<void>? _activeDone;
  bool _disposed = false;

  bool get generating => _generating;
  PodcastGenerationFailure? get failure => _failure;

  /// 最近一次生成成功落库的节目 id（页面据此跳转 / 提示）。
  String? get lastCreatedEpisodeId => _lastCreatedEpisodeId;

  void setTopic(String value) {
    if (_topic == value) return;
    _topic = value;
    _notify();
  }

  void setDuration(PodcastDurationTier value) {
    if (_duration == value) return;
    _duration = value;
    _notify();
  }

  void setDepth(PodcastDepth value) {
    if (_depth == value) return;
    _depth = value;
    _notify();
  }

  /// 配置 / 模型变化后换用新的运行时（与对话页 `rebind` 同口径）。
  void rebind({required AgentRuntime runtime, String? model}) {
    if (_disposed) return;
    this.runtime = runtime;
    this.model = model;
  }

  /// 开始生成。空主题 / 已在生成中直接返回 false；失败时保留主题与档位。
  Future<bool> generate({String languageTag = 'zh-Hans'}) async {
    if (_disposed || _generating) return false;
    final activeTopic = _topic.trim();
    if (activeTopic.isEmpty) return false;
    final activeDuration = _duration;
    final activeDepth = _depth;

    if (!(isAvailable?.call() ?? true)) {
      _failure = const PodcastGenerationFailure(
        kind: PodcastFailureKind.notConfigured,
        goToSettings: true,
      );
      _lastCreatedEpisodeId = null;
      _notify();
      return false;
    }

    final runId = ++_runId;
    _generating = true;
    _failure = null;
    _lastCreatedEpisodeId = null;
    _notify();

    final spec = PodcastPromptBuilder.build(
      topic: activeTopic,
      duration: activeDuration,
      depth: activeDepth,
      languageTag: languageTag,
    );
    final skill = SkillDefinition(
      id: 'dayget_podcast',
      name: 'DayGet Podcast',
      description: 'Generate a spoken podcast script from a topic',
      systemPrompt: spec.systemPrompt,
      tools: const <SkillTool>[],
      model: model,
      maxTurns: 1,
    );
    final session = runtime.session(skill);
    _activeSession = session;

    final buffer = StringBuffer();
    var resultText = '';
    String? rawError;
    final done = Completer<void>();
    _activeDone = done;
    void finish() {
      if (!done.isCompleted) done.complete();
    }

    late final StreamSubscription<AgentEvent> sub;
    sub = session.send(spec.userPrompt, history: const <AgentTurn>[])
        .listen(
          (event) {
            if (runId != _runId) return;
            switch (event) {
              case AgentEventText(:final text):
                buffer.write(text);
              case AgentEventResult(:final text):
                resultText = text;
              case AgentEventError(:final message):
                rawError = message;
                unawaited(sub.cancel());
                finish();
              case AgentEventToolUse() ||
                  AgentEventToolDone() ||
                  AgentEventToolFailed():
                break;
            }
          },
          onError: (Object error) {
            if (runId != _runId) return;
            rawError = error.toString();
            finish();
          },
          onDone: finish,
          cancelOnError: true,
        );
    _activeSub = sub;

    await done.future;
    if (runId != _runId || _disposed) {
      // 已取消 / 被新一轮取代：结果丢弃，不落库。
      return false;
    }
    _activeSub = null;
    _activeSession = null;
    _activeDone = null;
    session.dispose();

    if (rawError != null) {
      final failure = _classifyRuntimeError(rawError!);
      log('[dayget-podcast] generation failed (${failure.kind.name}): $rawError');
      _generating = false;
      _failure = failure;
      _notify();
      return false;
    }

    final accumulated = buffer.toString().trim();
    final raw = accumulated.isEmpty ? resultText.trim() : accumulated;
    final result = PodcastScriptCodec.parseModelOutput(
      raw,
      topic: activeTopic,
      durationTier: activeDuration,
      depth: activeDepth,
      languageTag: languageTag,
      id: idGenerator(),
      now: clock(),
    );
    if (!result.ok) {
      log(
        '[dayget-podcast] parse rejected: ${result.userMessageKey} / '
        '${result.debugReason}',
      );
      _generating = false;
      _failure = PodcastGenerationFailure(
        kind: PodcastFailureKind.parseRejected,
        parseMessageKey: result.userMessageKey,
      );
      _notify();
      return false;
    }

    final episode = result.episode!;
    if (result.warnings.isNotEmpty) {
      log(
        '[dayget-podcast] parse warnings: '
        '${result.warnings.map((w) => w.code.name).join(', ')}',
      );
    }
    final saved = await library.addEpisode(episode);
    if (runId != _runId || _disposed) return false;
    log(
      '[dayget-podcast] generated ${episode.id} '
      '(${episode.sentences.length} sentences, saved: $saved)',
    );
    _generating = false;
    _failure = null;
    _lastCreatedEpisodeId = episode.id;
    // 生成成功后清空主题，避免下一次误发同题；档位选择保留。
    _topic = '';
    _notify();
    return true;
  }

  /// 取消本次生成：真正取消事件订阅并作废当前 runId（迟到结果不落库）。
  void cancel() {
    if (!_generating) return;
    _runId++;
    final sub = _activeSub;
    _activeSub = null;
    _activeSession?.dispose();
    _activeSession = null;
    if (sub != null) unawaited(sub.cancel());
    _completeActive();
    _generating = false;
    _notify();
  }

  PodcastGenerationFailure _classifyRuntimeError(String raw) {
    // i18n:allow: 错误分类关键词（匹配服务商原始错误文本，非界面文案）
    final lower = raw.toLowerCase();
    bool has(List<String> keys) => keys.any(lower.contains);
    // i18n:allow: 错误分类关键词（匹配服务商原始错误文本，非界面文案）
    if (has([
      '401',
      '403',
      'unauthorized',
      'invalid api key',
      'api key',
      'authentication',
      'permission',
      '鉴权', // i18n:allow: 错误分类关键词（匹配服务商原始错误文本，非界面文案）
      '无权限', // i18n:allow: 错误分类关键词（匹配服务商原始错误文本，非界面文案）
    ])) {
      return const PodcastGenerationFailure(
        kind: PodcastFailureKind.model,
        goToSettings: true,
      );
    }
    // i18n:allow: 错误分类关键词（匹配服务商原始错误文本，非界面文案）
    if (has([
      'socket',
      'timeout',
      'timed out',
      'connection',
      'network',
      'dns',
      'handshake',
      '网络', // i18n:allow: 错误分类关键词（匹配服务商原始错误文本，非界面文案）
      '超时', // i18n:allow: 错误分类关键词（匹配服务商原始错误文本，非界面文案）
      '断开', // i18n:allow: 错误分类关键词（匹配服务商原始错误文本，非界面文案）
    ])) {
      return const PodcastGenerationFailure(kind: PodcastFailureKind.network);
    }
    return const PodcastGenerationFailure(kind: PodcastFailureKind.model);
  }

  void _completeActive() {
    final done = _activeDone;
    _activeDone = null;
    if (done != null && !done.isCompleted) done.complete();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _runId++;
    final sub = _activeSub;
    _activeSub = null;
    if (sub != null) unawaited(sub.cancel());
    _activeSession?.dispose();
    _activeSession = null;
    _completeActive();
    super.dispose();
  }

  static String _defaultIdGenerator() {
    final now = DateTime.now().toUtc().microsecondsSinceEpoch;
    return 'podcast-$now';
  }
}
