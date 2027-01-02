import 'package:dayget/podcast/podcast_playback_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart'
    show
        FakeTtsQueueEngine,
        MemoryTtsProgressStore,
        PodcastDepth,
        PodcastDurationTier,
        PodcastEpisode,
        PodcastSentence,
        PodcastStatus,
        TtsCapabilities,
        TtsError,
        TtsErrorCategory,
        TtsPlaybackPhase,
        TtsProgress,
        TtsProgressStore,
        TtsRate,
        TtsResumeReason;

/// 记次数的进度存储（验证节流 / 暂停 / 离开 / 播完口径）。
class _CountingStore implements TtsProgressStore {
  final MemoryTtsProgressStore _inner = MemoryTtsProgressStore();
  int saves = 0;
  int clears = 0;

  @override
  Future<TtsProgress?> load(String docId) => _inner.load(docId);

  @override
  Future<void> save(TtsProgress progress) {
    saves++;
    return _inner.save(progress);
  }

  @override
  Future<void> clear(String docId) {
    clears++;
    return _inner.clear(docId);
  }
}

/// 5 句、两句一段：0-1 段 0，2-4 段 1（验证 hashMismatch 回退段落起点）。
PodcastEpisode _episode() => PodcastEpisode(
  id: 'ep-ctrl',
  topic: '测试主题',
  title: '测试播客',
  durationTier: PodcastDurationTier.five,
  depth: PodcastDepth.intro,
  createdAt: DateTime(2027, 1, 2, 10),
  status: PodcastStatus.ready,
  sentences: const [
    PodcastSentence(text: '第一句讲一件小事。', paragraphIndex: 0),
    PodcastSentence(text: '第二句把话接上。', paragraphIndex: 0),
    PodcastSentence(text: '第三句换一段讲。', paragraphIndex: 1),
    PodcastSentence(text: '第四句继续展开。', paragraphIndex: 1),
    PodcastSentence(text: '第五句收个尾。', paragraphIndex: 1),
  ],
);

Future<void> _flush() => Future<void>.delayed(Duration.zero);

void main() {
  group('进度条句定位换算', () {
    test('句号 ↔ 滑块值：每句一格，边界钳制，单句安全', () {
      expect(sliderMaxForSentenceCount(0), 1.0);
      expect(sliderMaxForSentenceCount(1), 1.0);
      expect(sliderMaxForSentenceCount(5), 4.0);
      expect(sliderValueForSentence(0, 5), 0.0);
      expect(sliderValueForSentence(4, 5), 4.0);
      expect(sliderValueForSentence(9, 5), 4.0);
      expect(sliderValueForSentence(-1, 5), 0.0);
      expect(sliderValueForSentence(3, 1), 0.0);
      expect(sentenceIndexForSliderValue(0.0, 5), 0);
      expect(sentenceIndexForSliderValue(2.0, 5), 2);
      expect(sentenceIndexForSliderValue(2.6, 5), 3);
      expect(sentenceIndexForSliderValue(99, 5), 4);
      expect(sentenceIndexForSliderValue(-3, 5), 0);
      expect(sentenceIndexForSliderValue(7, 1), 0);
      expect(sentenceIndexForSliderValue(7, 0), 0);
    });
  });

  group('续播解析四种结果', () {
    test('fresh：无进度 → 第 0 句，不自动开播', () async {
      final engine = FakeTtsQueueEngine();
      final playback = PodcastPlaybackController(
        episode: _episode(),
        engine: engine,
        progressStore: _CountingStore(),
      );
      final target = await playback.init();
      expect(target.reason, TtsResumeReason.fresh);
      expect(target.sentenceIndex, 0);
      expect(playback.positionedIndex, 0);
      expect(playback.phase, TtsPlaybackPhase.idle);
      expect(playback.speakingSentenceIndex, isNull);
      expect(engine.queues, isEmpty);
      playback.dispose();
    });

    test('exactMatch：哈希一致 → 精确定位到记录句，播放从该句入队', () async {
      final episode = _episode();
      final doc = episode.toTtsDocument();
      final store = _CountingStore();
      await store.save(TtsProgress.capture(doc, sentenceIndex: 2));
      final engine = FakeTtsQueueEngine();
      final playback = PodcastPlaybackController(
        episode: episode,
        engine: engine,
        progressStore: store,
      );
      final target = await playback.init();
      expect(target.reason, TtsResumeReason.exactMatch);
      expect(target.sentenceIndex, 2);
      expect(playback.positionedIndex, 2);
      await playback.play();
      expect(engine.queues, hasLength(1));
      final indices = engine.queues.single.utterances
          .map((u) => u.index)
          .toList();
      expect(indices, [2, 3, 4]);
      playback.dispose();
    });

    test('hashMismatchParagraph：哈希不一致 → 回退到所在段落第一句', () async {
      final episode = _episode();
      final doc = episode.toTtsDocument();
      final store = _CountingStore();
      await store.save(
        TtsProgress.capture(doc, sentenceIndex: 3).copyWithHash('0000dead'),
      );
      final engine = FakeTtsQueueEngine();
      final playback = PodcastPlaybackController(
        episode: episode,
        engine: engine,
        progressStore: store,
      );
      final target = await playback.init();
      expect(target.reason, TtsResumeReason.hashMismatchParagraph);
      // 旧句号 3 落在第 2 段（下标 2 起），回退到段落起点 2。
      expect(target.sentenceIndex, 2);
      expect(playback.positionedIndex, 2);
      playback.dispose();
    });

    test('indexClamped：句号越界 → 钳到末句', () async {
      final episode = _episode();
      final doc = episode.toTtsDocument();
      final store = _CountingStore();
      await store.save(
        TtsProgress(
          docId: doc.id,
          contentHash: doc.contentHash,
          sentenceIndex: 99,
          updatedAt: DateTime.utc(2027, 1, 2),
        ),
      );
      final engine = FakeTtsQueueEngine();
      final playback = PodcastPlaybackController(
        episode: episode,
        engine: engine,
        progressStore: store,
      );
      final target = await playback.init();
      expect(target.reason, TtsResumeReason.indexClamped);
      expect(target.sentenceIndex, 4);
      expect(playback.positionedIndex, 4);
      playback.dispose();
    });
  });

  group('播放 / 暂停 / 上一句 / 下一句 / 点句 / 倍速', () {
    test('播放 → 暂停（落盘）→ 原地继续', () async {
      final engine = FakeTtsQueueEngine();
      final store = _CountingStore();
      final playback = PodcastPlaybackController(
        episode: _episode(),
        engine: engine,
        progressStore: store,
      );
      await playback.init();
      await playback.play();
      expect(playback.phase, TtsPlaybackPhase.playing);
      expect(engine.queues, hasLength(1));
      engine.emitStart(0);
      await _flush();
      expect(playback.speakingSentenceIndex, 0);
      expect(playback.isPlaying, isTrue);

      final savesBeforePause = store.saves;
      await playback.pause();
      await _flush();
      expect(engine.pauseCalls, 1);
      expect(playback.phase, TtsPlaybackPhase.paused);
      expect(playback.speakingSentenceIndex, isNull, reason: '暂停态不画在播高亮');
      expect(playback.resumeInPlace, isTrue);
      expect(store.saves, savesBeforePause + 1);
      expect((await store.load('ep-ctrl'))!.sentenceIndex, 0);

      await playback.play();
      expect(engine.resumeCalls, 1);
      expect(engine.queues, hasLength(1), reason: '原地继续不重新入队');
      expect(playback.phase, TtsPlaybackPhase.playing);
      playback.dispose();
    });

    test('播放中上一句 / 下一句 / 点句：都从目标句句首重新入队', () async {
      final engine = FakeTtsQueueEngine();
      final playback = PodcastPlaybackController(
        episode: _episode(),
        engine: engine,
      );
      await playback.init();
      await playback.play();
      engine.emitStart(1);
      await _flush();
      expect(playback.positionedIndex, 1);

      await playback.next();
      expect(engine.queues, hasLength(2));
      expect(engine.queues.last.utterances.first.index, 2);
      engine.emitStart(2);
      await _flush();
      expect(playback.positionedIndex, 2);
      expect(playback.speakingSentenceIndex, 2);

      await playback.previous();
      expect(engine.queues.last.utterances.first.index, 1);
      engine.emitStart(1);
      await _flush();

      await playback.jumpToSentence(4);
      expect(engine.queues.last.utterances.first.index, 4);
      expect(engine.queues.last.utterances, hasLength(1));
      engine.emitStart(4);
      await _flush();

      // 末句再点下一句：不动。
      final queuesAtEnd = engine.queues.length;
      await playback.next();
      expect(engine.queues.length, queuesAtEnd);
      playback.dispose();
    });

    test('暂停态点句 / 上一句 / 下一句：只定位不开播、不误报在播；再播放从定位句起', () async {
      final engine = FakeTtsQueueEngine();
      final playback = PodcastPlaybackController(
        episode: _episode(),
        engine: engine,
      );
      await playback.init();
      await playback.play();
      engine.emitStart(1);
      await _flush();
      await playback.pause();
      await _flush();
      final queuesBefore = engine.queues.length;

      await playback.jumpToSentence(3);
      expect(playback.phase, TtsPlaybackPhase.paused);
      expect(playback.positionedIndex, 3);
      expect(playback.speakingSentenceIndex, isNull);
      expect(playback.resumeInPlace, isFalse);
      expect(engine.queues.length, queuesBefore);
      expect(engine.resumeCalls, 0);

      await playback.next();
      expect(playback.positionedIndex, 4);
      expect(playback.phase, TtsPlaybackPhase.paused);
      await playback.previous();
      expect(playback.positionedIndex, 3);
      expect(engine.queues.length, queuesBefore);

      await playback.play();
      expect(playback.phase, TtsPlaybackPhase.playing);
      expect(engine.queues.length, queuesBefore + 1);
      expect(engine.queues.last.utterances.first.index, 3);
      expect(engine.resumeCalls, 0);
      engine.emitStart(3);
      await _flush();
      expect(playback.speakingSentenceIndex, 3);
      playback.dispose();
    });

    test('倍速切换（播放中）：即时生效、不丢当前句、按平台校准换算', () async {
      final engine = FakeTtsQueueEngine(
        capabilities: const TtsCapabilities(
          sentenceCallbacks: true,
          wordCallbacks: true,
          backgroundPlayback: true,
          supportsPauseResume: true,
          engine: 'fake-ios',
        ),
      );
      final playback = PodcastPlaybackController(
        episode: _episode(),
        engine: engine,
      );
      await playback.init();
      await playback.play();
      engine.emitStart(1);
      await _flush();

      await playback.setRate(TtsRate.x200);
      expect(engine.rateChanges, [TtsRate.x200]);
      expect(playback.rate, TtsRate.x200);
      expect(engine.queues, hasLength(2));
      final request = engine.queues.last;
      expect(request.utterances.first.index, 1, reason: '从当前句重入队不丢当前句');
      expect(request.rate, TtsRate.x200);
      expect(request.engineRate, 0.65, reason: 'iOS 校准表 2×→0.65');
      expect(playback.positionedIndex, 1);
      playback.dispose();
    });

    test('倍速切换（暂停中）：保持暂停并更新档位，恢复仍在原句', () async {
      final engine = FakeTtsQueueEngine();
      final playback = PodcastPlaybackController(
        episode: _episode(),
        engine: engine,
      );
      await playback.init();
      await playback.play();
      engine.emitStart(2);
      await _flush();
      await playback.pause();
      await _flush();
      await playback.setRate(TtsRate.x075);
      expect(playback.rate, TtsRate.x075);
      expect(playback.phase, TtsPlaybackPhase.paused);
      expect(playback.positionedIndex, 2);
      expect(engine.queues.last.rate, TtsRate.x075);
      expect(engine.queues.last.utterances.first.index, 2);
      playback.dispose();
    });

    test('Android 能力如实暴露：无真暂停 API', () async {
      final engine = FakeTtsQueueEngine(
        capabilities: const TtsCapabilities(
          sentenceCallbacks: true,
          wordCallbacks: false,
          backgroundPlayback: true,
          supportsPauseResume: false,
          engine: 'system-android',
        ),
      );
      final playback = PodcastPlaybackController(
        episode: _episode(),
        engine: engine,
      );
      await playback.init();
      expect(playback.supportsPauseResume, isFalse);
      expect(playback.capabilities.engine, 'system-android');
      playback.dispose();
    });
  });

  group('进度落盘口径（节流 / 暂停 / 离开 / 播完）', () {
    test('播放中按节流写；到点再写；暂停立即写', () async {
      var now = DateTime.utc(2027, 1, 2, 10);
      final engine = FakeTtsQueueEngine();
      final store = _CountingStore();
      final playback = PodcastPlaybackController(
        episode: _episode(),
        engine: engine,
        progressStore: store,
        now: () => now,
        progressThrottle: const Duration(seconds: 2),
      );
      await playback.init();
      await playback.play();
      engine.emitStart(0);
      await _flush();
      expect(store.saves, 1);
      expect((await store.load('ep-ctrl'))!.sentenceIndex, 0);

      // 节流窗口内：不重复写盘。
      now = now.add(const Duration(milliseconds: 500));
      engine.emitStart(1);
      await _flush();
      expect(store.saves, 1);

      // 超过节流窗口：再写一次。
      now = now.add(const Duration(seconds: 2));
      engine.emitStart(2);
      await _flush();
      expect(store.saves, 2);
      expect((await store.load('ep-ctrl'))!.sentenceIndex, 2);

      // 暂停：无视节流立即写一次。
      await playback.pause();
      await _flush();
      expect(store.saves, 3);
      expect((await store.load('ep-ctrl'))!.sentenceIndex, 2);
      playback.dispose();
    });

    test('离开页面（shutdown）：停干净并写最后一次进度，引擎释放', () async {
      final engine = FakeTtsQueueEngine();
      final store = _CountingStore();
      final playback = PodcastPlaybackController(
        episode: _episode(),
        engine: engine,
        progressStore: store,
      );
      await playback.init();
      await playback.play();
      engine.emitStart(3);
      await _flush();
      await playback.shutdown();
      expect(engine.stopCalls, greaterThanOrEqualTo(1));
      expect(engine.disposeCalls, 1);
      expect((await store.load('ep-ctrl'))!.sentenceIndex, 3);
      // 重复 shutdown 幂等。
      await playback.shutdown();
    });

    test('自然播完：清进度并回到第 1 句；再播放从头开始', () async {
      final engine = FakeTtsQueueEngine();
      final store = _CountingStore();
      final playback = PodcastPlaybackController(
        episode: _episode(),
        engine: engine,
        progressStore: store,
      );
      await playback.init();
      await playback.play();
      engine.emitStart(0);
      await _flush();
      engine.emitFinish(4);
      engine.emitQueueFinished();
      await _flush();
      await _flush();
      expect(playback.phase, TtsPlaybackPhase.finished);
      expect(playback.isFinished, isTrue);
      expect(playback.positionedIndex, 0);
      expect(store.clears, 1);
      expect(await store.load('ep-ctrl'), isNull, reason: '播完清进度');

      await playback.play();
      expect(playback.isFinished, isFalse);
      expect(engine.queues.last.utterances.first.index, 0);
      playback.dispose();
    });

    test('只有打开页面没动过：离开不覆盖已有进度', () async {
      final episode = _episode();
      final doc = episode.toTtsDocument();
      final store = _CountingStore();
      await store.save(TtsProgress.capture(doc, sentenceIndex: 2));
      final playback = PodcastPlaybackController(
        episode: episode,
        engine: FakeTtsQueueEngine(),
        progressStore: store,
      );
      await playback.init();
      final savesBefore = store.saves;
      await playback.shutdown();
      expect(store.saves, savesBefore);
      expect((await store.load('ep-ctrl'))!.sentenceIndex, 2);
    });
  });

  group('打断与错误', () {
    test('系统打断：自动暂停并落盘；允许恢复时自动回在播', () async {
      final engine = FakeTtsQueueEngine();
      final store = _CountingStore();
      final playback = PodcastPlaybackController(
        episode: _episode(),
        engine: engine,
        progressStore: store,
      );
      await playback.init();
      await playback.play();
      engine.emitStart(2);
      await _flush();
      final savesBefore = store.saves;
      engine.emitInterruption(began: true);
      await _flush();
      expect(playback.phase, TtsPlaybackPhase.paused);
      expect(playback.speakingSentenceIndex, isNull);
      expect(store.saves, savesBefore + 1);
      expect((await store.load('ep-ctrl'))!.sentenceIndex, 2);

      engine.emitInterruption(began: false, shouldResume: true);
      await _flush();
      expect(playback.phase, TtsPlaybackPhase.playing);
      expect(playback.speakingSentenceIndex, 2);
      playback.dispose();
    });

    test('引擎错误：只暴露底座 TtsError（messageKey 取文案，原始 detail 仅在日志）', () async {
      final engine = FakeTtsQueueEngine();
      final playback = PodcastPlaybackController(
        episode: _episode(),
        engine: engine,
      );
      await playback.init();
      engine.emitError(
        TtsError.fromCategory(
          TtsErrorCategory.engineUnavailable,
          code: 'engine_unavailable',
          debugDetail: 'RAW_PLATFORM_DETAIL',
        ),
      );
      await _flush();
      expect(playback.phase, TtsPlaybackPhase.error);
      expect(playback.error!.messageKey, 'tts.error.engineUnavailable');
      expect(playback.error!.toJson().toString(), isNot(contains('RAW')));
      playback.dispose();
    });
  });
}

extension on TtsProgress {
  TtsProgress copyWithHash(String hash) => TtsProgress(
    docId: docId,
    contentHash: hash,
    sentenceIndex: sentenceIndex,
    updatedAt: updatedAt,
  );
}
