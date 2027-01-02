import 'dart:convert';

import 'package:dayget/app.dart';
import 'package:dayget/chat/conversation_repository.dart';
import 'package:dayget/chat/dayget_storage.dart';
import 'package:dayget/i18n/dayget_strings.dart';
import 'package:dayget/podcast/podcast_progress_store.dart';
import 'package:dayget/podcast/podcast_storage.dart';
import 'package:flutter/gestures.dart' show TapGestureRecognizer;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart'
    show
        FakeTtsQueueEngine,
        JsonCodec,
        MemoryEntityStore,
        MemoryStorageBackend,
        PodcastDepth,
        PodcastDurationTier,
        PodcastEpisode,
        PodcastSentence,
        PodcastStatus,
        TtsCapabilities,
        TtsError,
        TtsErrorCategory,
        TtsProgress,
        TtsRate;
import 'package:kit/kit_ui.dart'
    show DeleteConfirmDialog, KitStrings, KitStringsTts;
import 'package:kit_agent/kit_agent.dart';
import 'package:material_ui/material_ui.dart';

const List<String> _sentences = [
  '第一句话在这里。',
  '第二句话在这里。',
  '第三句话在这里。',
  '第四句话在这里。',
];

PodcastEpisode _episode({
  String id = 'ep1',
  PodcastStatus status = PodcastStatus.ready,
}) => PodcastEpisode(
  id: id,
  topic: '测试主题',
  title: '测试播客',
  durationTier: PodcastDurationTier.five,
  depth: PodcastDepth.intro,
  createdAt: DateTime(2027, 1, 2, 10),
  status: status,
  sentences: [
    for (var i = 0; i < _sentences.length; i++)
      PodcastSentence(
        text: _sentences[i],
        paragraphIndex: i < 2 ? 0 : 1,
        estimatedDurationMs: 1500,
      ),
  ],
);

Future<MemoryStorageBackend> _consented() async {
  final backend = MemoryStorageBackend();
  await backend.write('{"aiConsentGiven.anthropic":true}');
  return backend;
}

/// 批问回包替身：按提示词里的 annotationId 逐条回答案，并记下输入与历史。
class _EchoBatchRuntime implements AgentRuntime {
  final List<String> inputs = <String>[];
  final List<List<AgentTurn>?> histories = <List<AgentTurn>?>[];

  @override
  AgentSession session(SkillDefinition skill, {ToolApprover? approver}) =>
      _EchoSession(this);
}

class _EchoSession implements AgentSession {
  _EchoSession(this._runtime);
  final _EchoBatchRuntime _runtime;

  @override
  Stream<AgentEvent> send(String input, {List<AgentTurn>? history}) async* {
    _runtime.inputs.add(input);
    _runtime.histories.add(history);
    final ids = RegExp(r'annotationId=([A-Za-z0-9_-]+)')
        .allMatches(input)
        .map((m) => m.group(1)!)
        .toList();
    final reply = jsonEncode([
      for (final id in ids) {'annotationId': id, 'answer': '这是 AI 答案'},
    ]);
    yield AgentEventText(reply);
    yield AgentEventResult(reply);
  }

  @override
  void dispose() {}
}

class _Harness {
  _Harness({
    required this.engine,
    required this.chatStore,
    required this.progressBackend,
  });

  final FakeTtsQueueEngine engine;
  final MemoryEntityStore chatStore;
  final MemoryStorageBackend progressBackend;
}

Future<_Harness> _pumpApp(
  WidgetTester tester, {
  required PodcastEpisode episode,
  FakeTtsQueueEngine? engine,
  AgentRuntime? runtime,
  MemoryStorageBackend? progressBackend,
  PodcastLibraryStore? libraryStore,
}) async {
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final chatStore = MemoryEntityStore(const JsonCodec());
  final library = libraryStore ?? MemoryPodcastLibraryStore();
  if (libraryStore == null) await library.save(episode);
  final progress = progressBackend ?? MemoryStorageBackend();
  final fakeEngine = engine ?? FakeTtsQueueEngine();
  await tester.pumpWidget(
    DayGetApp(
      key: UniqueKey(),
      initialRoute: 'home',
      storage: DayGetStorage(
        chatMessages: chatStore,
        aiConsent: await _consented(),
        aiConfig: MemoryStorageBackend(),
        podcastLibrary: library,
        podcastProgress: progress,
      ),
      agentRuntime: runtime ?? FakeAgentRuntime(),
      podcastTtsEngineBuilder: () => fakeEngine,
    ),
  );
  await tester.pumpAndSettle();
  return _Harness(
    engine: fakeEngine,
    chatStore: chatStore,
    progressBackend: progress,
  );
}

Future<void> _openDetail(WidgetTester tester, String id) async {
  final entry = find.byKey(const ValueKey('home-podcast-entry'));
  await tester.ensureVisible(entry);
  await tester.pumpAndSettle();
  await tester.tap(entry);
  await tester.pumpAndSettle();
  final item = find.byKey(ValueKey('podcast-item-$id'));
  await tester.ensureVisible(item);
  await tester.pumpAndSettle();
  await tester.tap(item);
  await tester.pumpAndSettle();
}

String _counter(WidgetTester tester) => tester
    .widget<Text>(find.byKey(const ValueKey('podcast-sentence-counter')))
    .data!;

String _timeText(WidgetTester tester) => tester
    .widget<Text>(find.byKey(const ValueKey('podcast-playback-time')))
    .data!;

Finder get _manuscriptText => find.descendant(
  of: find.byKey(const ValueKey('podcast-manuscript')),
  matching: find.byType(SelectableText),
);

TextSpan _rootSpan(WidgetTester tester) =>
    tester.widget<SelectableText>(_manuscriptText).textSpan!;

List<TextSpan> _allSpans(WidgetTester tester) {
  final out = <TextSpan>[];
  void walk(InlineSpan node) {
    if (node is TextSpan) {
      out.add(node);
      for (final child in node.children ?? const <InlineSpan>[]) {
        walk(child);
      }
    }
  }

  walk(_rootSpan(tester));
  return out;
}

List<String> _highlightedTexts(WidgetTester tester) => [
  for (final span in _allSpans(tester))
    if (span.style?.backgroundColor != null && span.text != null) span.text!,
];

TextSpan? _spanWithText(WidgetTester tester, String text) {
  for (final span in _allSpans(tester)) {
    if (span.text == text) return span;
  }
  return null;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _emitStart(
  WidgetTester tester,
  FakeTtsQueueEngine engine,
  int i,
) async {
  engine.emitStart(i);
  await tester.pumpAndSettle();
}

Future<void> _tapPlay(WidgetTester tester) =>
    _tap(tester, find.byKey(const ValueKey('podcast-play-toggle')));

Future<TtsProgress?> _loadProgress(_Harness harness, String docId) =>
    StorageTtsProgressStore(harness.progressBackend).load(docId);

void main() {
  testWidgets('播放页：元信息 + 文稿 + 控制条；播放后逐句高亮与计数/时长同步', (tester) async {
    final harness = await _pumpApp(tester, episode: _episode());
    await _openDetail(tester, 'ep1');

    expect(
      find.byKey(const ValueKey('podcast-progress-slider')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('podcast-resume-notice')), findsNothing);
    expect(find.byKey(const ValueKey('podcast-annotate-hint')), findsOneWidget);
    expect(_counter(tester), '第 1 / 4 句');
    expect(
      _timeText(tester),
      DayGetStrings.chinese.podcastPlaybackTime('0:00', '0:07'),
    );
    expect(_highlightedTexts(tester), isEmpty, reason: '未播放不高亮');

    await _tapPlay(tester);
    expect(harness.engine.queues, hasLength(1));
    expect(harness.engine.queues.single.utterances.first.index, 0);
    await _emitStart(tester, harness.engine, 1);

    expect(find.text(DayGetStrings.chinese.podcastPauseAction), findsOneWidget);
    expect(_counter(tester), '第 2 / 4 句');
    expect(_highlightedTexts(tester), ['第二句话在这里。']);
    expect(
      _timeText(tester),
      DayGetStrings.chinese.podcastPlaybackTime('0:02', '0:07'),
    );
  });

  testWidgets('暂停：清在播高亮并落盘；暂停态点句只定位不开播；再播放从该句起', (tester) async {
    final harness = await _pumpApp(tester, episode: _episode());
    await _openDetail(tester, 'ep1');
    await _tapPlay(tester);
    await _emitStart(tester, harness.engine, 1);
    expect(_highlightedTexts(tester), ['第二句话在这里。']);

    await _tapPlay(tester); // 暂停
    expect(harness.engine.pauseCalls, 1);
    expect(
      find.text(DayGetStrings.chinese.podcastResumeAction),
      findsOneWidget,
    );
    expect(_highlightedTexts(tester), isEmpty, reason: '暂停态不画在播高亮');
    expect((await _loadProgress(harness, 'ep1'))!.sentenceIndex, 1);

    // 暂停态点第 4 句：只定位，不重新入队、不高亮。
    final queuesBefore = harness.engine.queues.length;
    final span = _spanWithText(tester, '第四句话在这里。')!;
    expect(span.recognizer, isA<TapGestureRecognizer>());
    (span.recognizer! as TapGestureRecognizer).onTap!.call();
    await tester.pumpAndSettle();
    expect(_counter(tester), '第 4 / 4 句');
    expect(_highlightedTexts(tester), isEmpty);
    expect(harness.engine.queues.length, queuesBefore);
    expect(find.text(DayGetStrings.chinese.podcastPlayAction), findsOneWidget);
    expect((await _loadProgress(harness, 'ep1'))!.sentenceIndex, 3);

    // 再点播放：从定位的第 4 句起播（不是原地继续第 2 句）。
    await _tapPlay(tester);
    expect(harness.engine.queues.length, queuesBefore + 1);
    expect(harness.engine.queues.last.utterances.first.index, 3);
    await _emitStart(tester, harness.engine, 3);
    expect(_highlightedTexts(tester), ['第四句话在这里。']);
    expect(_counter(tester), '第 4 / 4 句');
  });

  testWidgets('上一句 / 下一句：播放中切句重入队；暂停时只定位', (tester) async {
    final harness = await _pumpApp(tester, episode: _episode());
    await _openDetail(tester, 'ep1');
    await _tapPlay(tester);
    await _emitStart(tester, harness.engine, 0);

    await _tap(tester, find.byKey(const ValueKey('podcast-next-sentence')));
    expect(harness.engine.queues.last.utterances.first.index, 1);
    await _emitStart(tester, harness.engine, 1);
    expect(_counter(tester), '第 2 / 4 句');

    await _tap(tester, find.byKey(const ValueKey('podcast-prev-sentence')));
    expect(harness.engine.queues.last.utterances.first.index, 0);
    await _emitStart(tester, harness.engine, 0);

    await _tapPlay(tester); // 暂停
    final queuesBefore = harness.engine.queues.length;
    await _tap(tester, find.byKey(const ValueKey('podcast-next-sentence')));
    expect(harness.engine.queues.length, queuesBefore);
    expect(_counter(tester), '第 2 / 4 句');
    expect(_highlightedTexts(tester), isEmpty);
  });

  testWidgets('倍速：五档选择浮层；切换即时生效不丢当前句', (tester) async {
    final harness = await _pumpApp(tester, episode: _episode());
    await _openDetail(tester, 'ep1');
    await _tapPlay(tester);
    await _emitStart(tester, harness.engine, 1);

    await _tap(tester, find.byKey(const ValueKey('podcast-rate-button')));
    expect(
      find.byKey(const ValueKey('podcast-rate-sheet-title')),
      findsOneWidget,
    );
    for (final rate in TtsRate.values) {
      expect(find.text(rate.label), findsWidgets, reason: '倍速档位 ${rate.label}');
    }
    await _tap(tester, find.byKey(const ValueKey('podcast-rate-chip-x200')));
    expect(harness.engine.rateChanges, [TtsRate.x200]);
    expect(harness.engine.queues.last.rate, TtsRate.x200);
    expect(
      harness.engine.queues.last.utterances.first.index,
      1,
      reason: '切倍速从当前句重入队，不丢当前句',
    );
    expect(_counter(tester), '第 2 / 4 句');
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('podcast-rate-button')),
        matching: find.text('2×'),
      ),
      findsOneWidget,
    );
    await _emitStart(tester, harness.engine, 1);
    expect(_highlightedTexts(tester), ['第二句话在这里。']);
  });

  testWidgets('进度条按句定位：拖动落点高亮同步；松手按播放态跳播/定位', (tester) async {
    final harness = await _pumpApp(tester, episode: _episode());
    await _openDetail(tester, 'ep1');

    // 未播放：拖动只预览+定位，不开播。
    var slider = tester.widget<Slider>(
      find.descendant(
        of: find.byKey(const ValueKey('podcast-progress-slider')),
        matching: find.byType(Slider),
      ),
    );
    expect(slider.max, 3.0);
    expect(slider.divisions, 3);
    slider.onChanged!(1.0);
    await tester.pumpAndSettle();
    expect(_counter(tester), '第 2 / 4 句');
    expect(_highlightedTexts(tester), ['第二句话在这里。'], reason: '拖动落点高亮同步');
    slider = tester.widget<Slider>(
      find.descendant(
        of: find.byKey(const ValueKey('podcast-progress-slider')),
        matching: find.byType(Slider),
      ),
    );
    slider.onChangeEnd!(1.0);
    await tester.pumpAndSettle();
    expect(harness.engine.queues, isEmpty);
    expect(_counter(tester), '第 2 / 4 句');
    expect(_highlightedTexts(tester), isEmpty, reason: '未播定位不高亮在播');

    // 播放中：松手跳到落点句重新入队。
    await _tapPlay(tester);
    expect(harness.engine.queues.single.utterances.first.index, 1);
    await _emitStart(tester, harness.engine, 1);
    slider = tester.widget<Slider>(
      find.descendant(
        of: find.byKey(const ValueKey('podcast-progress-slider')),
        matching: find.byType(Slider),
      ),
    );
    slider.onChanged!(3.0);
    await tester.pumpAndSettle();
    expect(_counter(tester), '第 4 / 4 句');
    slider = tester.widget<Slider>(
      find.descendant(
        of: find.byKey(const ValueKey('podcast-progress-slider')),
        matching: find.byType(Slider),
      ),
    );
    slider.onChangeEnd!(3.0);
    await tester.pumpAndSettle();
    expect(harness.engine.queues.last.utterances.first.index, 3);
    await _emitStart(tester, harness.engine, 3);
    expect(_highlightedTexts(tester), ['第四句话在这里。']);
  });

  testWidgets('续播记忆四种结果：fresh 无提示；exactMatch/hashMismatch/indexClamped 各有文案', (
    tester,
  ) async {
    final episode = _episode();
    final doc = episode.toTtsDocument();

    // exactMatch：第 3 句继续。
    var backend = MemoryStorageBackend();
    await StorageTtsProgressStore(backend)
        .save(TtsProgress.capture(doc, sentenceIndex: 2));
    var harness = await _pumpApp(
      tester,
      episode: episode,
      progressBackend: backend,
    );
    await _openDetail(tester, 'ep1');
    expect(
      find.text(DayGetStrings.chinese.podcastResumeFromSentence(3)),
      findsOneWidget,
    );
    expect(_counter(tester), '第 3 / 4 句');
    await _tapPlay(tester);
    expect(harness.engine.queues.single.utterances.first.index, 2);
    // 开播后提示收起。
    expect(find.byKey(const ValueKey('podcast-resume-notice')), findsNothing);

    // indexClamped：记录句号越界 → 钳到末句。
    backend = MemoryStorageBackend();
    await StorageTtsProgressStore(backend).save(
      TtsProgress(
        docId: doc.id,
        contentHash: doc.contentHash,
        sentenceIndex: 99,
        updatedAt: DateTime.utc(2027, 1, 2),
      ),
    );
    harness = await _pumpApp(
      tester,
      episode: episode,
      progressBackend: backend,
    );
    await _openDetail(tester, 'ep1');
    expect(
      find.text(DayGetStrings.chinese.podcastResumeClamped(4)),
      findsOneWidget,
    );
    expect(_counter(tester), '第 4 / 4 句');
    expect(harness.engine.queues, isEmpty);

    // hashMismatchParagraph：文稿变过 → 回退到所在段落第一句（第 3 句）。
    backend = MemoryStorageBackend();
    await StorageTtsProgressStore(backend).save(
      TtsProgress(
        docId: doc.id,
        contentHash: '0000dead',
        sentenceIndex: 3,
        updatedAt: DateTime.utc(2027, 1, 2),
      ),
    );
    harness = await _pumpApp(
      tester,
      episode: episode,
      progressBackend: backend,
    );
    await _openDetail(tester, 'ep1');
    expect(
      find.text(DayGetStrings.chinese.podcastResumeHashMismatch(3)),
      findsOneWidget,
    );
    expect(_counter(tester), '第 3 / 4 句');
  });

  testWidgets('离开页面：停播并写最后一次进度（节流窗口内也写）', (tester) async {
    final harness = await _pumpApp(tester, episode: _episode());
    await _openDetail(tester, 'ep1');
    await _tapPlay(tester);
    await _emitStart(tester, harness.engine, 0);
    harness.engine.emitStart(1); // 节流窗口内：不落盘
    await tester.pumpAndSettle();
    expect((await _loadProgress(harness, 'ep1'))!.sentenceIndex, 0);

    await _tap(tester, find.byTooltip(KitStrings.chinese.back).first);
    expect(harness.engine.stopCalls, greaterThanOrEqualTo(1));
    expect((await _loadProgress(harness, 'ep1'))!.sentenceIndex, 1);
    // 回到播客库列表。
    expect(find.byKey(const ValueKey('podcast-item-ep1')), findsOneWidget);
  });

  testWidgets('自然播完：提示已播完、清进度、计数回第 1 句；再播放从头开始', (tester) async {
    final harness = await _pumpApp(tester, episode: _episode());
    await _openDetail(tester, 'ep1');
    await _tapPlay(tester);
    await _emitStart(tester, harness.engine, 3);
    expect((await _loadProgress(harness, 'ep1'))!.sentenceIndex, 3);

    harness.engine.emitFinish(3);
    harness.engine.emitQueueFinished();
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('podcast-finished-notice')),
      findsOneWidget,
    );
    expect(
      find.text(DayGetStrings.chinese.podcastFinishedNotice),
      findsOneWidget,
    );
    expect(await _loadProgress(harness, 'ep1'), isNull);
    expect(_counter(tester), '第 1 / 4 句');
    expect(_highlightedTexts(tester), isEmpty);

    await _tapPlay(tester);
    expect(harness.engine.queues.last.utterances.first.index, 0);
  });

  testWidgets('播放错误：只显示底座 messageKey 对应文案，原始报错不直达用户', (tester) async {
    final harness = await _pumpApp(tester, episode: _episode());
    await _openDetail(tester, 'ep1');
    await _tapPlay(tester);
    harness.engine.emitError(
      TtsError.fromCategory(
        TtsErrorCategory.engineUnavailable,
        code: 'engine_unavailable',
        debugDetail: 'RAW_PLATFORM_DETAIL_SHOULD_NOT_SHOW',
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('podcast-playback-error')),
      findsOneWidget,
    );
    expect(
      find.text(KitStrings.chinese.ttsErrorFor('tts.error.engineUnavailable')),
      findsOneWidget,
    );
    expect(
      find.textContaining('RAW_PLATFORM_DETAIL_SHOULD_NOT_SHOW'),
      findsNothing,
    );
  });

  testWidgets('Android 无真暂停：界面如实给出句首重播说明', (tester) async {
    final engine = FakeTtsQueueEngine(
      capabilities: const TtsCapabilities(
        sentenceCallbacks: true,
        wordCallbacks: false,
        backgroundPlayback: true,
        supportsPauseResume: false,
        engine: 'system-android',
      ),
    );
    await _pumpApp(tester, episode: _episode(), engine: engine);
    await _openDetail(tester, 'ep1');
    expect(
      find.byKey(const ValueKey('podcast-android-pause-note')),
      findsOneWidget,
    );
    expect(
      find.text(DayGetStrings.chinese.podcastAndroidPauseNote),
      findsOneWidget,
    );
  });

  testWidgets('非 ready 节目如实呈现「还没准备好」，无控制条/无假按钮', (tester) async {
    await _pumpApp(tester, episode: _episode(status: PodcastStatus.generating));
    await _openDetail(tester, 'ep1');
    expect(find.byKey(const ValueKey('podcast-not-ready')), findsOneWidget);
    expect(find.text(DayGetStrings.chinese.podcastNotReady), findsOneWidget);
    expect(find.byKey(const ValueKey('podcast-play-toggle')), findsNothing);
    expect(find.byKey(const ValueKey('podcast-progress-slider')), findsNothing);
  });

  testWidgets('删除播放中的节目：先停播，回库列表且不崩溃', (tester) async {
    final harness = await _pumpApp(tester, episode: _episode());
    await _openDetail(tester, 'ep1');
    await _tapPlay(tester);
    await _emitStart(tester, harness.engine, 1);
    final stopsBefore = harness.engine.stopCalls;

    await _tap(tester, find.byKey(const ValueKey('podcast-detail-delete')));
    await tester.tap(
      find.descendant(
        of: find.byType(DeleteConfirmDialog),
        matching: find.text(KitStrings.chinese.delete),
      ),
    );
    await tester.pumpAndSettle();
    expect(harness.engine.stopCalls, greaterThan(stopsBefore));
    expect(find.byKey(const ValueKey('podcast-empty-state')), findsOneWidget);
    expect(await _loadProgress(harness, 'ep1'), isNull);
  });

  testWidgets('划线批问复用管线：播放页文稿选区 → 提问框 → 落外部文档 → 批问回填', (tester) async {
    final runtime = _EchoBatchRuntime();
    final harness = await _pumpApp(
      tester,
      episode: _episode(),
      runtime: runtime,
    );
    await _openDetail(tester, 'ep1');

    // 长按文稿触发选区菜单 → 标注提问 → 提问框。
    final topLeft = tester.getTopLeft(_manuscriptText);
    await tester.longPressAt(topLeft + const Offset(30, 14));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('selection-menu-ask')), findsOneWidget);
    await _tap(tester, find.byKey(const ValueKey('selection-menu-ask')));
    expect(find.byKey(const ValueKey('annotation-composer')), findsOneWidget);
    // 快捷问法第 1 条直接提交为问题。
    await _tap(tester, find.byKey(const ValueKey('composer-quick-0')));
    await tester.pumpAndSettle();

    // 批问入口出现（底座 BatchQuestionBar），标注落在外部文档消息上。
    expect(
      find.byKey(const ValueKey('batch-ask-ext-podcast-ep1')),
      findsOneWidget,
    );
    expect(
      find.text(DayGetStrings.chinese.batchAskTogether(1)),
      findsOneWidget,
    );
    final saved = await ConversationRepository(harness.chatStore).loadAll();
    final external = saved.where((m) => m.id == 'ext-podcast-ep1').toList();
    expect(external, hasLength(1));
    expect(external.single.conversationId, 'ext:podcast:ep1');
    expect(
      external.single.annotations.single.question,
      DayGetStrings.chinese.composerQuickQuestions.first,
    );

    // 批问：一次请求带回答案（不带聊天多轮上下文），答案就近展开。
    await _tap(tester, find.byKey(const ValueKey('batch-ask-ext-podcast-ep1')));
    expect(runtime.inputs, hasLength(1));
    expect(runtime.histories.single ?? const <AgentTurn>[], isEmpty);
    expect(find.text('已回填 1 条'), findsOneWidget);
    // 新标注默认展开大卡片：答案直接就近显示在卡片里。
    final expansion = find.byWidgetPredicate(
      (w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith(
            'annotation-expansion-m-',
          ),
    );
    expect(expansion, findsOneWidget);
    expect(
      find.descendant(of: expansion, matching: find.textContaining('这是 AI 答案')),
      findsWidgets,
    );
  });

  testWidgets('切节目：离开旧节目停干净，新节目独立起播（不串播）', (tester) async {
    final library = MemoryPodcastLibraryStore();
    await library.save(_episode(id: 'ep1'));
    await library.save(
      PodcastEpisode(
        id: 'ep2',
        topic: '第二期',
        title: '第二期播客',
        durationTier: PodcastDurationTier.five,
        depth: PodcastDepth.intro,
        createdAt: DateTime(2027, 1, 2, 11),
        status: PodcastStatus.ready,
        sentences: const [
          PodcastSentence(text: '第二期第一句。', estimatedDurationMs: 1500),
          PodcastSentence(text: '第二期第二句。', estimatedDurationMs: 1500),
        ],
      ),
    );
    final harness = await _pumpApp(
      tester,
      episode: _episode(),
      libraryStore: library,
    );
    await _openDetail(tester, 'ep1');
    await _tapPlay(tester);
    await _emitStart(tester, harness.engine, 0);
    await _tap(tester, find.byTooltip(KitStrings.chinese.back).first);
    final stopsAfterLeave = harness.engine.stopCalls;
    expect(stopsAfterLeave, greaterThanOrEqualTo(1));

    await _tap(tester, find.byKey(const ValueKey('podcast-item-ep2')));
    expect(_counter(tester), '第 1 / 2 句');
    await _tapPlay(tester);
    expect(harness.engine.queues.last.utterances.map((u) => u.index).toList(), [
      0,
      1,
    ]);
    expect(harness.engine.queues.last.title, '第二期播客');
    expect(harness.engine.stopCalls, greaterThanOrEqualTo(stopsAfterLeave));
  });

  testWidgets('首次开播请求通知权限一次；拒绝仍可播放、只提示一次降级、再播不再请求', (tester) async {
    const notificationsChannel = MethodChannel('dayget/notifications');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var calls = 0;
    messenger.setMockMethodCallHandler(notificationsChannel, (call) async {
      calls++;
      expect(call.method, 'ensureNotificationPermission');
      return 'denied';
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(notificationsChannel, null),
    );
    final harness = await _pumpApp(tester, episode: _episode());
    await _openDetail(tester, 'ep1');
    expect(calls, 0, reason: '进页面不请求，首次开播才请求');

    await _tapPlay(tester);
    expect(calls, 1);
    expect(harness.engine.queues, hasLength(1), reason: '拒绝通知权限不影响播放');
    await tester.pumpAndSettle();
    final notice = DayGetStrings.chinese.podcastNotificationDeniedNotice;
    expect(find.text(notice), findsOneWidget);

    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(find.text(notice), findsNothing);

    // 暂停再继续：不再请求原生、也不再弹提示（拒绝后不反复弹）。
    await _tapPlay(tester);
    await _tapPlay(tester);
    expect(calls, 1);
    expect(harness.engine.resumeCalls, 1);
    await tester.pumpAndSettle();
    expect(find.text(notice), findsNothing);
  });

  testWidgets('已授权：首次开播请求一次、不弹降级提示；后续开播不再请求', (tester) async {
    const notificationsChannel = MethodChannel('dayget/notifications');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var calls = 0;
    messenger.setMockMethodCallHandler(notificationsChannel, (call) async {
      calls++;
      return 'granted';
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(notificationsChannel, null),
    );
    final harness = await _pumpApp(tester, episode: _episode());
    await _openDetail(tester, 'ep1');
    await _tapPlay(tester);
    expect(calls, 1);
    expect(harness.engine.queues, hasLength(1));
    await tester.pumpAndSettle();
    expect(
      find.text(DayGetStrings.chinese.podcastNotificationDeniedNotice),
      findsNothing,
    );
    await _tapPlay(tester);
    await _tapPlay(tester);
    expect(calls, 1);
    expect(harness.engine.resumeCalls, 1);
  });
}
