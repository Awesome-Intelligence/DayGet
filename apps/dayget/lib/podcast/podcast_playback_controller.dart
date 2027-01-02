import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:kit/kit.dart'
    show
        PodcastEpisode,
        TtsCapabilities,
        TtsDocument,
        TtsError,
        TtsErrorEvent,
        TtsPlaybackOptions,
        TtsPlaybackPhase,
        TtsPlaybackPhaseX,
        TtsProgress,
        TtsProgressResolver,
        TtsProgressStore,
        TtsQueueController,
        TtsQueueEngine,
        TtsQueueEvent,
        TtsQueueFinishedEvent,
        TtsRate,
        TtsResumeTarget,
        TtsSentenceFinishEvent,
        TtsSentenceStartEvent,
        TtsStateChangedEvent;

/// 进度条按句定位换算：把滑块值（0..[sliderMaxForSentenceCount]）落到句号。
int sentenceIndexForSliderValue(double value, int sentenceCount) {
  if (sentenceCount <= 1) return 0;
  return value.round().clamp(0, sentenceCount - 1);
}

/// 句号 → 滑块值（每句一格）。
double sliderValueForSentence(int index, int sentenceCount) {
  if (sentenceCount <= 1) return 0;
  return index.clamp(0, sentenceCount - 1).toDouble();
}

/// 滑块最大值：N 句 → N-1（单句固定 1，避免 min==max 断言）。
double sliderMaxForSentenceCount(int sentenceCount) =>
    sentenceCount <= 1 ? 1.0 : (sentenceCount - 1).toDouble();

/// 播客播放控制器（app 层）：包一层底座 [TtsQueueController]，负责：
/// - 续播：进页用底座 `TtsProgressResolver` 解析上次进度（fresh / exactMatch /
///   hashMismatchParagraph / indexClamped），只定位不自动开播；
/// - 句定位：播放中点句/上一句/下一句/进度条 → `jumpTo` 从句首起播；暂停或
///   未播时只更新定位句（不自动开播、界面不画在播高亮，不误报在播）；
/// - 倍速：[TtsRate] 五档，切换即时生效且不丢当前句（底座 `setRate` 语义：
///   从当前句句首重入队）；
/// - 进度落盘：播放中按 [progressThrottle] 节流写 `TtsProgress.capture`；
///   暂停（含系统打断自动暂停）/ 定位 / 离开页面各写一次；自然播完清进度
///   并把定位回到第 1 句（下次从头开始）；
/// - 错误：只暴露底座 `TtsError`（UI 按 `messageKey` 取四语言文案），原始
///   报错只进 `[DAYGET-TTS]` 调试日志，不直达用户。
class PodcastPlaybackController extends ChangeNotifier {
  PodcastPlaybackController({
    required this.episode,
    required TtsQueueEngine engine,
    TtsProgressStore? progressStore,
    String languageTag = 'zh-CN',
    DateTime Function()? now,
    this.progressThrottle = const Duration(seconds: 2),
    TtsPlaybackOptions options = const TtsPlaybackOptions(),
    this.onSentenceStarted,
  }) : _engine = engine,
       // ignore: prefer_initializing_formals
       _progressStore = progressStore,
       _now = now ?? DateTime.now,
       _controller = TtsQueueController(engine, options: options) {
    document = episode.toTtsDocument(languageTag: languageTag);
    _sub = _controller.events.listen(_onEvent);
    _controller.addListener(_onControllerChanged);
  }

  final PodcastEpisode episode;
  final TtsQueueEngine _engine;
  final TtsProgressStore? _progressStore;
  final DateTime Function() _now;
  final Duration progressThrottle;
  final TtsQueueController _controller;

  /// 逐句开始回调（页面用来自动滚动；在句号更新后触发）。
  final void Function(int sentenceIndex)? onSentenceStarted;

  late final TtsDocument document;
  StreamSubscription<TtsQueueEvent>? _sub;

  int _index = 0;
  TtsResumeTarget? _resumeTarget;
  bool _initialized = false;
  bool _finished = false;
  bool _dirty = false;
  bool _shutDown = false;
  bool _disposed = false;
  DateTime? _lastSaveAt;
  int _logSeq = 0;

  // ── 只读状态 ──────────────────────────────────────────────────────

  TtsPlaybackPhase get phase => _controller.phase;
  TtsRate get rate => _controller.rate;
  TtsCapabilities get capabilities => _controller.capabilities;
  bool get supportsPauseResume => capabilities.supportsPauseResume;
  TtsError? get error => _controller.error;
  bool get initialized => _initialized;
  TtsResumeTarget? get resumeTarget => _resumeTarget;
  bool get isFinished => _finished;
  int get sentenceCount => document.length;

  /// 当前定位句（进度条/计数显示用；暂停态点句只改它，不改在播高亮）。
  int get positionedIndex => _index;

  /// 正在播（loading / playing / restarting）的句子下标；暂停/定位/未播返回
  /// null —— 界面只在非 null 时画「在播」高亮。
  int? get speakingSentenceIndex {
    if (phase == TtsPlaybackPhase.playing ||
        phase == TtsPlaybackPhase.loading ||
        phase == TtsPlaybackPhase.restarting) {
      return _index;
    }
    return null;
  }

  /// 是否处于「在播」状态（播放/装载/重入队过渡）。
  bool get isPlaying =>
      phase == TtsPlaybackPhase.playing ||
      phase == TtsPlaybackPhase.loading ||
      phase == TtsPlaybackPhase.restarting;

  /// 暂停（或定位态，未在播）。
  bool get isPaused => phase == TtsPlaybackPhase.paused;

  /// 暂停中且定位句没被改过：按播放会从原句原地续播（主按钮显示「继续」）；
  /// 暂停态点过其它句后为 false（主按钮回到「播放」，从定位句起播）。
  bool get resumeInPlace =>
      phase == TtsPlaybackPhase.paused &&
      _index == _controller.currentSentenceIndex;

  /// 预计已播毫秒数：当前定位句的预估起点偏移（1× 名义语速口径）。
  int get estimatedElapsedMs {
    if (document.isEmpty) return 0;
    final offsets = document.sentenceStartOffsetsMs;
    if (offsets.isEmpty) return 0;
    return offsets[_index.clamp(0, offsets.length - 1)];
  }

  /// 全篇预计总时长（毫秒）。
  int get estimatedTotalMs => document.estimatedDurationMs;

  // ── 生命周期 ──────────────────────────────────────────────────────

  /// 装载文档并解析续播位置（只定位，不自动开播）；返回解析结果供界面提示。
  Future<TtsResumeTarget> init() async {
    await _controller.load(document, rate: _controller.rate);
    TtsProgress? saved;
    final store = _progressStore;
    if (store != null) {
      try {
        saved = await store.load(document.id);
      } catch (e) {
        debugPrint('[DAYGET-TTS] progress load failed: $e');
      }
    }
    final target = TtsProgressResolver.resolve(
      progress: saved,
      document: document,
    );
    _index = target.sentenceIndex;
    _resumeTarget = target;
    _initialized = true;
    _log('ready', {
      'resume': target.reason.name,
      'index': target.sentenceIndex,
      'sentences': document.length,
      'contentHash': document.contentHash,
      'estimatedMs': document.estimatedDurationMs,
    });
    notifyListeners();
    return target;
  }

  /// 播放 / 暂停切换（按钮单一主操作）。
  Future<void> toggle() async {
    if (isPlaying) {
      await pause();
    } else {
      await play();
    }
  }

  /// 播放（暂停中且未改定位句 → 真续播；定位改了或未播/播完/出错 → 从定位句起播）。
  Future<void> play() async {
    if (_shutDown) return;
    final current = _controller.phase;
    // 只有暂停态可以「换定位句后重播」；其余在播态（loading/playing/restarting）
    // 忽略重复点击。
    if (current != TtsPlaybackPhase.paused && current.isActive) return;
    _finished = false;
    _dirty = true;
    if (current == TtsPlaybackPhase.paused &&
        _index == _controller.currentSentenceIndex) {
      _log('action', {'action': 'resume', 'index': _index});
      await _controller.resume();
      await _saveProgress();
      return;
    }
    _log('action', {'action': 'play', 'index': _index});
    await _controller.play(startIndex: _index);
  }

  /// 暂停（仅播放中有效）；立即落盘一次进度。
  Future<void> pause() async {
    if (_shutDown) return;
    if (_controller.phase != TtsPlaybackPhase.playing) return;
    _log('action', {'action': 'pause', 'index': _index});
    _dirty = true;
    // 落盘统一由 playing→paused 的状态事件触发（用户暂停与系统打断同一条路，
    // 只写一次）。
    await _controller.pause();
  }

  /// 上一句（第一句时重播该句）；播放中起播，暂停/未播只定位。
  Future<void> previous() async {
    if (document.isEmpty) return;
    await jumpToSentence(_index > 0 ? _index - 1 : 0);
  }

  /// 下一句（末句不动）；播放中起播，暂停/未播只定位。
  Future<void> next() async {
    if (document.isEmpty) return;
    if (_index + 1 >= document.length) return;
    await jumpToSentence(_index + 1);
  }

  /// 跳到第 [sentenceIndex] 句：
  /// - 在播（含 restarting）：走底座 `jumpTo`，从该句句首起播；
  /// - 暂停 / 未播 / 播完 / 出错：只更新定位句，不自动开播（不误报在播）。
  Future<void> jumpToSentence(int sentenceIndex) async {
    if (_shutDown || document.isEmpty) return;
    final target = sentenceIndex.clamp(0, document.length - 1);
    _finished = false;
    _index = target;
    _dirty = true;
    final playing = isPlaying;
    _log('action', {'action': 'jump', 'index': target, 'playing': playing});
    if (playing) {
      await _controller.jumpTo(target);
    } else {
      notifyListeners();
    }
    await _saveProgress();
  }

  /// 切倍速（TtsRate 五档）：即时生效且不丢当前句（底座从当前句句首重入队）。
  Future<void> setRate(TtsRate newRate) async {
    if (_shutDown || newRate == _controller.rate) return;
    _log('action', {'action': 'rate', 'rate': newRate.label});
    await _controller.setRate(newRate);
    if (!_shutDown) notifyListeners();
  }

  /// 离开页面 / 删除节目 / 切节目：停干净控制器，并按需写最后一次进度。
  Future<void> shutdown() async {
    if (_shutDown) return;
    final shouldSave = _dirty && !_finished && _initialized;
    final index = _index;
    final store = _progressStore;
    _shutDown = true;
    _log('shutdown', {'save': shouldSave, 'index': index});
    try {
      await _controller.stop();
    } catch (_) {
      // 停失败也要把进度与资源收干净。
    }
    if (shouldSave && store != null) {
      try {
        await store.save(
          TtsProgress.capture(
            document,
            sentenceIndex: index,
            now: _now().toUtc(),
          ),
        );
        _log('progressFinalSave', {'index': index});
      } catch (e) {
        debugPrint('[DAYGET-TTS] final progress save failed: $e');
      }
    }
    _disposeInternal();
  }

  /// 收尾：旧引擎 dispose 不阻塞页面操作——底座引擎已做「同通道新引擎接管
  /// 后旧引擎 dispose 不再清处理器/不再发 stop」守卫，晚到释放不会串停新队列。
  void _disposeInternal() {
    if (_disposed) return;
    _disposed = true;
    unawaited(_sub?.cancel());
    _sub = null;
    _controller.removeListener(_onControllerChanged);
    _controller.dispose();
    unawaited(_engine.dispose().catchError((Object _) {}));
    super.dispose();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _shutDown = true;
    _disposed = true;
    unawaited(_sub?.cancel());
    _sub = null;
    _controller.removeListener(_onControllerChanged);
    _controller.dispose();
    unawaited(_engine.dispose().catchError((Object _) {}));
    super.dispose();
  }

  // ── 内部 ──────────────────────────────────────────────────────────

  void _onControllerChanged() {
    if (_disposed) return;
    notifyListeners();
  }

  void _onEvent(TtsQueueEvent event) {
    if (_disposed) return;
    switch (event) {
      case TtsStateChangedEvent(:final previous, :final current):
        _log('state', {
          'from': previous.name,
          'to': current.name,
          'index': _index,
        });
        if (current == TtsPlaybackPhase.paused &&
            previous == TtsPlaybackPhase.playing) {
          // 暂停（用户主动或系统打断/来电抢占）：立刻落盘一次。
          _dirty = true;
          unawaited(_saveProgress());
        }
      case TtsSentenceStartEvent(:final sentenceIndex):
        _index = sentenceIndex;
        _finished = false;
        _log('sentenceStart', {'index': sentenceIndex});
        onSentenceStarted?.call(sentenceIndex);
        _scheduleProgressSave();
      case TtsSentenceFinishEvent(:final sentenceIndex, :final reason):
        _log('sentenceFinish', {'index': sentenceIndex, 'reason': reason.name});
        _scheduleProgressSave();
      case TtsQueueFinishedEvent():
        _finished = true;
        _dirty = false;
        _index = 0;
        _log('queueFinished', {});
        unawaited(_clearProgress());
        notifyListeners();
      case TtsErrorEvent(:final error):
        _log('error', {
          'category': error.category.name,
          'messageKey': error.messageKey,
          'code': error.code,
          'detail': error.debugDetail,
        });
        if (_dirty && !_finished) unawaited(_saveProgress());
        notifyListeners();
      default:
        break;
    }
  }

  void _scheduleProgressSave() {
    _dirty = true;
    final last = _lastSaveAt;
    final now = _now();
    if (last != null && now.difference(last) < progressThrottle) return;
    unawaited(_saveProgress());
  }

  Future<void> _saveProgress() async {
    if (_finished || _disposed) return;
    final store = _progressStore;
    if (store == null) return;
    final now = _now();
    _lastSaveAt = now;
    final progress = TtsProgress.capture(
      document,
      sentenceIndex: _index,
      now: now.toUtc(),
    );
    _log('progressSave', {'index': _index});
    try {
      await store.save(progress);
    } catch (e) {
      debugPrint('[DAYGET-TTS] progress save failed: $e');
    }
  }

  Future<void> _clearProgress() async {
    final store = _progressStore;
    if (store == null) return;
    _log('progressClear', {});
    try {
      await store.clear(document.id);
    } catch (e) {
      debugPrint('[DAYGET-TTS] progress clear failed: $e');
    }
  }

  /// 结构化调试日志（模拟器实证按 `[DAYGET-TTS]` 前缀采集；原始报错只在这里）。
  void _log(String event, Map<String, Object?> extra) {
    final line = jsonEncode(<String, Object?>{
      'seq': ++_logSeq,
      't': DateTime.now().toIso8601String(),
      'event': event,
      'phase': _controller.phase.name,
      'rate': _controller.rate.label,
      'index': _index,
      'total': document.length,
      'engine': _controller.capabilities.engine,
      ...extra,
    });
    debugPrint('[DAYGET-TTS] $line');
  }
}
