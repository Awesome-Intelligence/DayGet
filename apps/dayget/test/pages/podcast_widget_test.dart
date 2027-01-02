import 'dart:async';

import 'package:dayget/app.dart';
import 'package:dayget/chat/dayget_storage.dart';
import 'package:dayget/i18n/dayget_strings.dart';
import 'package:dayget/podcast/podcast_format.dart';
import 'package:dayget/podcast/podcast_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart'
    show
        JsonCodec,
        MemoryEntityStore,
        MemoryStorageBackend,
        PodcastDepth,
        PodcastDurationTier,
        PodcastEpisode,
        PodcastSentence,
        PodcastStatus;
import 'package:kit/kit_ui.dart'
    show DeleteConfirmDialog, KitFilterChip, KitStrings, KitStringsTts;
import 'package:kit_agent/kit_agent.dart';
import 'package:material_ui/material_ui.dart';

const String _validJson =
    '{"title":"天空为什么是蓝的","sentences":['
    '{"speaker":"host","text":"先说结论：天空呈蓝色是因为阳光被空气分子散射。"},'
    '{"speaker":"host","text":"波长越短的蓝紫光越容易被散射，于是我们抬头看到蓝色。"}'
    ']}';

Stream<AgentEvent> _textReply(String text) async* {
  yield AgentEventText(text);
  yield AgentEventResult(text);
}

/// 每次 session 按顺序取一个脚本（跨 session 共享进度，重试能拿到第二条）。
class _SequenceRuntime implements AgentRuntime {
  _SequenceRuntime(this.scripts);

  final List<Stream<AgentEvent> Function()> scripts;
  final List<String> inputs = <String>[];
  int _index = 0;

  @override
  AgentSession session(SkillDefinition skill, {ToolApprover? approver}) {
    // 对话页也共用同一个 AgentRuntime，只给播客 skill 消费脚本。
    if (skill.id != 'dayget_podcast') {
      return _SequenceSession(
        this,
        () async* {
          yield const AgentEventResult('ok');
        },
        recordInput: false,
      );
    }
    final script = scripts[_index.clamp(0, scripts.length - 1)];
    _index++;
    return _SequenceSession(this, script);
  }
}

class _SequenceSession implements AgentSession {
  _SequenceSession(this._runtime, this._script, {this.recordInput = true});

  final _SequenceRuntime _runtime;
  final Stream<AgentEvent> Function() _script;
  final bool recordInput;

  @override
  Stream<AgentEvent> send(String input, {List<AgentTurn>? history}) {
    if (recordInput) _runtime.inputs.add(input);
    return _script();
  }

  @override
  void dispose() {}
}

/// 手动控制的运行时：测试决定何时吐出事件 / 结束流。
class _ManualRuntime implements AgentRuntime {
  final List<_ManualSession> sessions = <_ManualSession>[];

  @override
  AgentSession session(SkillDefinition skill, {ToolApprover? approver}) {
    if (skill.id != 'dayget_podcast') {
      return _SequenceSession(
        _SequenceRuntime(const []),
        () async* {
          yield const AgentEventResult('ok');
        },
        recordInput: false,
      );
    }
    final s = _ManualSession();
    sessions.add(s);
    return s;
  }
}

class _ManualSession implements AgentSession {
  final StreamController<AgentEvent> controller =
      StreamController<AgentEvent>();
  final List<String> inputs = <String>[];

  @override
  Stream<AgentEvent> send(String input, {List<AgentTurn>? history}) {
    inputs.add(input);
    return controller.stream;
  }

  @override
  void dispose() {
    if (!controller.isClosed) unawaited(controller.close());
  }
}

Future<MemoryStorageBackend> _consented() async {
  final backend = MemoryStorageBackend();
  await backend.write('{"aiConsentGiven.anthropic":true}');
  return backend;
}

Future<void> _pumpApp(
  WidgetTester tester, {
  AgentRuntime? runtime,
  PodcastLibraryStore? libraryStore,
  bool injectRuntime = true,
}) async {
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    DayGetApp(
      key: UniqueKey(),
      initialRoute: 'home',
      storage: DayGetStorage(
        chatMessages: MemoryEntityStore(const JsonCodec()),
        aiConsent: await _consented(),
        aiConfig: MemoryStorageBackend(),
        podcastLibrary: libraryStore ?? MemoryPodcastLibraryStore(),
        podcastProgress: MemoryStorageBackend(),
      ),
      agentRuntime: injectRuntime
          ? (runtime ?? _SequenceRuntime([() => _textReply(_validJson)]))
          : null,
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openLibrary(WidgetTester tester) async {
  final entry = find.byKey(const ValueKey('home-podcast-entry'));
  await tester.ensureVisible(entry);
  await tester.pumpAndSettle();
  await tester.tap(entry);
  await tester.pumpAndSettle();
}

Future<void> _openGenerateFromEmpty(
  WidgetTester tester, {
  bool settle = true,
}) async {
  await tester.tap(find.text(DayGetStrings.chinese.podcastCreateAction));
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    // 生成中页面有持续动画（活动指示器），不能用 pumpAndSettle。
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }
}

Future<void> _enterTopic(WidgetTester tester, String topic) async {
  await tester.enterText(find.byType(TextField), topic);
  await tester.pump();
}

Finder _dialogText(String text) => find.descendant(
  of: find.byType(DeleteConfirmDialog),
  matching: find.text(text),
);

Future<void> _tapBack(WidgetTester tester) async {
  await tester.tap(find.byTooltip(KitStrings.chinese.back).first);
  await tester.pumpAndSettle();
}

bool _chipSelected(WidgetTester tester, String label) {
  final chip = tester.widget<KitFilterChip>(
    find.ancestor(of: find.text(label), matching: find.byType(KitFilterChip)),
  );
  return chip.isSelected;
}

PodcastEpisode _seedEpisode({
  required String id,
  required String topic,
  String? title,
  required DateTime createdAt,
  PodcastDurationTier tier = PodcastDurationTier.five,
  PodcastDepth depth = PodcastDepth.intro,
}) => PodcastEpisode(
  id: id,
  topic: topic,
  title: title,
  durationTier: tier,
  depth: depth,
  createdAt: createdAt,
  status: PodcastStatus.ready,
  sentences: const [
    PodcastSentence(text: '第一句文稿内容。', estimatedDurationMs: 1824),
    PodcastSentence(text: '第二句文稿内容。', estimatedDurationMs: 1824),
  ],
);

void main() {
  testWidgets('首页入口打开播客库：空库有空态 + 去生成入口，不新增底栏 tab', (tester) async {
    await _pumpApp(tester);

    final entry = find.byKey(const ValueKey('home-podcast-entry'));
    expect(entry, findsOneWidget);
    expect(find.text(DayGetStrings.chinese.homePodcastSubtitle), findsOneWidget);

    await _openLibrary(tester);
    expect(
      find.byKey(const ValueKey('podcast-empty-state')),
      findsOneWidget,
    );
    expect(find.text(DayGetStrings.chinese.podcastEmptyTitle), findsOneWidget);
    // 空态里的「生成播客」入口（唯一入口：顶栏不再重复放主操作）。
    expect(
      find.text(DayGetStrings.chinese.podcastCreateAction),
      findsOneWidget,
    );
  });

  testWidgets('生成表单默认 5 分钟/入门；空主题不可提交并明确提示', (tester) async {
    final runtime = _SequenceRuntime([() => _textReply(_validJson)]);
    await _pumpApp(tester, runtime: runtime);
    await _openLibrary(tester);
    await _openGenerateFromEmpty(tester);

    expect(find.text(DayGetStrings.chinese.podcastGenerateTitle), findsOneWidget);
    expect(_chipSelected(tester, '5 分钟'), isTrue);
    expect(_chipSelected(tester, '10 分钟'), isFalse);
    expect(_chipSelected(tester, '15 分钟'), isFalse);
    expect(_chipSelected(tester, '入门'), isTrue);
    expect(_chipSelected(tester, '进阶'), isFalse);

    // 空主题提交：明确提示、不发请求。
    await tester.tap(find.byKey(const ValueKey('podcast-submit')));
    await tester.pumpAndSettle();
    expect(
      find.text(DayGetStrings.chinese.podcastTopicRequired),
      findsOneWidget,
    );
    expect(runtime.inputs, isEmpty);
    expect(
      find.byKey(const ValueKey('podcast-generation-error')),
      findsNothing,
    );
  });

  testWidgets('假 AI 成功生成：落库自动回列表可见 → 进详情看元信息与批 3 播放页（文稿 + 控制条）→ 删除确认同步', (
    tester,
  ) async {
    final runtime = _SequenceRuntime([() => _textReply(_validJson)]);
    final store = MemoryPodcastLibraryStore();
    await _pumpApp(tester, runtime: runtime, libraryStore: store);
    await _openLibrary(tester);
    await _openGenerateFromEmpty(tester);

    await _enterTopic(tester, '为什么天空是蓝的');
    await tester.tap(find.text('10 分钟'));
    await tester.pump();
    await tester.tap(find.text('进阶'));
    await tester.pump();
    expect(_chipSelected(tester, '10 分钟'), isTrue);
    expect(_chipSelected(tester, '进阶'), isTrue);

    await tester.tap(find.byKey(const ValueKey('podcast-submit')));
    await tester.pumpAndSettle();

    // 假 AI 收到的是 prompt 契约里的 userPrompt。
    expect(runtime.inputs.length, 1);
    expect(runtime.inputs.single, contains('为什么天空是蓝的'));

    // 生成成功自动回播客库，新节目可见 + 提示 + 占用空间。
    expect(find.text(DayGetStrings.chinese.podcastLibraryTitle), findsOneWidget);
    expect(find.text('天空为什么是蓝的'), findsOneWidget);
    expect(find.text(DayGetStrings.chinese.podcastGeneratedNotice), findsOneWidget);
    final snapshot = await store.loadAll();
    expect(snapshot.episodes.length, 1);
    final episode = snapshot.episodes.single;
    expect(episode.topic, '为什么天空是蓝的');
    expect(episode.durationTier, PodcastDurationTier.ten);
    expect(episode.depth, PodcastDepth.advanced);
    expect(find.textContaining('10 分钟 · 预计'), findsOneWidget);
    expect(
      find.text(
        DayGetStrings.chinese.podcastStorageUsage(
          snapshot.episodes.length,
          formatByteSize(snapshot.totalBytes),
        ),
      ),
      findsOneWidget,
    );

    // 点条目进详情（批 3 播放页）：元信息 + 连续文稿（复用标注管线）+ 真实播放控制条。
    await tester.tap(find.byKey(ValueKey('podcast-item-${episode.id}')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('podcast-detail-meta')), findsOneWidget);
    expect(find.text('天空为什么是蓝的'), findsWidgets);
    expect(find.text('主题：为什么天空是蓝的'), findsOneWidget);
    expect(find.textContaining('10 分钟 · 预计'), findsOneWidget);
    expect(find.textContaining('进阶'), findsOneWidget);
    expect(find.byKey(const ValueKey('podcast-manuscript')), findsOneWidget);
    final manuscript = tester
        .widget<SelectableText>(
          find.descendant(
            of: find.byKey(const ValueKey('podcast-manuscript')),
            matching: find.byType(SelectableText),
          ),
        )
        .textSpan!
        .toPlainText();
    expect(manuscript, contains('先说结论：天空呈蓝色是因为阳光被空气分子散射。'));
    expect(manuscript, contains('波长越短的蓝紫光越容易被散射，于是我们抬头看到蓝色。'));
    expect(find.byKey(const ValueKey('podcast-play-toggle')), findsOneWidget);
    expect(
      find.text(DayGetStrings.chinese.podcastPlayAction),
      findsOneWidget,
    );

    // 详情页删除：先弹底座确认框，取消不删，确认后回列表且列表/占用同步为空。
    await tester.tap(find.byKey(const ValueKey('podcast-detail-delete')));
    await tester.pumpAndSettle();
    expect(find.text(DayGetStrings.chinese.podcastDeleteConfirmTitle), findsOneWidget);
    await tester.tap(_dialogText(KitStrings.chinese.cancel));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('podcast-detail-meta')), findsOneWidget);
    expect((await store.loadAll()).episodes.length, 1);

    await tester.tap(find.byKey(const ValueKey('podcast-detail-delete')));
    await tester.pumpAndSettle();
    await tester.tap(_dialogText(KitStrings.chinese.delete));
    await tester.pumpAndSettle();
    // 回到空库：空态 + 占用从库里消失。
    expect(find.byKey(const ValueKey('podcast-empty-state')), findsOneWidget);
    expect(find.byKey(const ValueKey('podcast-storage-usage')), findsNothing);
    final after = await store.loadAll();
    expect(after.episodes, isEmpty);
    expect(after.totalBytes, 0);
  });

  testWidgets('网络失败：错误文案 + 重试保留主题/档位；重试成功落库', (tester) async {
    final runtime = _SequenceRuntime([
      () async* {
        yield const AgentEventError('SocketException: connection timed out');
      },
      () => _textReply(_validJson),
    ]);
    await _pumpApp(tester, runtime: runtime);
    await _openLibrary(tester);
    await _openGenerateFromEmpty(tester);

    await _enterTopic(tester, '重试主题');
    await tester.tap(find.text('15 分钟'));
    await tester.pump();
    await tester.tap(find.text('进阶'));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('podcast-submit')));
    await tester.pumpAndSettle();

    expect(
      find.text(DayGetStrings.chinese.podcastErrorNetwork),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('podcast-retry')), findsOneWidget);
    expect(find.byKey(const ValueKey('podcast-go-settings')), findsNothing);
    // 失败保留主题与档位。
    expect(find.text('重试主题'), findsOneWidget);
    expect(_chipSelected(tester, '15 分钟'), isTrue);
    expect(_chipSelected(tester, '进阶'), isTrue);

    await tester.tap(find.byKey(const ValueKey('podcast-retry')));
    await tester.pumpAndSettle();
    expect(runtime.inputs.length, 2);
    expect(find.text('天空为什么是蓝的'), findsOneWidget);
    expect(find.textContaining('15 分钟 · 预计'), findsOneWidget);
  });

  testWidgets('解析拒绝：只显示底座文案键对应文案，重试成功', (tester) async {
    final runtime = _SequenceRuntime([
      () => _textReply('抱歉，这次不是 JSON 输出'),
      () => _textReply(_validJson),
    ]);
    await _pumpApp(tester, runtime: runtime);
    await _openLibrary(tester);
    await _openGenerateFromEmpty(tester);

    await _enterTopic(tester, '解析主题');
    await tester.tap(find.byKey(const ValueKey('podcast-submit')));
    await tester.pumpAndSettle();

    final expected = KitStrings.chinese.podcastParseErrorFor(
      'podcast.error.unreadableOutput',
    );
    expect(find.text(expected), findsOneWidget);
    // 原始拒绝细节不直达用户。
    expect(find.textContaining('debugReason'), findsNothing);
    expect(find.textContaining('json decode failed'), findsNothing);
    expect(find.text('解析主题'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('podcast-retry')));
    await tester.pumpAndSettle();
    expect(find.text('天空为什么是蓝的'), findsOneWidget);
  });

  testWidgets('无 AI 配置：失败提示 + 去设置跳到设置分区，不发起请求', (tester) async {
    await _pumpApp(tester, injectRuntime: false);
    await _openLibrary(tester);
    await _openGenerateFromEmpty(tester);

    await _enterTopic(tester, '未配置主题');
    await tester.tap(find.byKey(const ValueKey('podcast-submit')));
    await tester.pumpAndSettle();

    expect(
      find.text(DayGetStrings.chinese.podcastErrorNotConfigured),
      findsOneWidget,
    );
    final goSettings = find.byKey(const ValueKey('podcast-go-settings'));
    expect(goSettings, findsOneWidget);
    expect(find.text(DayGetStrings.chinese.aiGoToSettings), findsOneWidget);

    await tester.ensureVisible(goSettings);
    await tester.pumpAndSettle();
    await tester.tap(goSettings);
    await tester.pumpAndSettle();
    // 回到外壳并切到设置分区（AI 分组可见）。
    expect(find.byKey(const ValueKey('ai-status-row')), findsOneWidget);
  });

  testWidgets('生成中状态明确、可离开再回来不丢不重、取消后迟到结果不落库', (tester) async {
    final runtime = _ManualRuntime();
    final store = MemoryPodcastLibraryStore();
    await _pumpApp(tester, runtime: runtime, libraryStore: store);
    await _openLibrary(tester);
    await _openGenerateFromEmpty(tester);

    await _enterTopic(tester, '慢主题');
    await tester.tap(find.byKey(const ValueKey('podcast-submit')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));
    expect(runtime.sessions.length, 1);
    // 生成中：进度文案说明在生成脚本 + 取消按钮；表单禁用。
    expect(find.byKey(const ValueKey('podcast-generating')), findsOneWidget);
    expect(
      find.text(DayGetStrings.chinese.podcastGeneratingTitle),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('podcast-cancel')), findsOneWidget);
    expect(find.byKey(const ValueKey('podcast-submit')), findsNothing);
    expect(find.text(DayGetStrings.chinese.podcastTopicRequired), findsNothing);

    // 生成中离开回库：库仍空（未完成不落库），不崩溃。
    await _tapBack(tester);
    expect(find.byKey(const ValueKey('podcast-empty-state')), findsOneWidget);
    // 再回到生成页：生成中状态仍在、主题保留、没有重复请求。
    await _openGenerateFromEmpty(tester, settle: false);
    expect(find.byKey(const ValueKey('podcast-generating')), findsOneWidget);
    expect(find.text('慢主题'), findsOneWidget);
    expect(runtime.sessions.length, 1);
    expect(runtime.sessions.single.inputs.length, 1);

    // 取消：回到表单、无错误；待流迟到也不落库。
    await tester.tap(find.byKey(const ValueKey('podcast-cancel')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('podcast-submit')), findsOneWidget);
    expect(find.text('慢主题'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('podcast-generation-error')),
      findsNothing,
    );
    await tester.pump(const Duration(milliseconds: 10));
    expect((await store.loadAll()).episodes, isEmpty);

    // 再次提交（新 session），离开到库页后完成：自动进库可见。
    await tester.tap(find.byKey(const ValueKey('podcast-submit')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));
    expect(runtime.sessions.length, 2);
    await _tapBack(tester);
    expect(find.byKey(const ValueKey('podcast-empty-state')), findsOneWidget);

    final session2 = runtime.sessions[1];
    session2.controller
      ..add(const AgentEventText(_validJson))
      ..add(const AgentEventResult(_validJson));
    await session2.controller.close();
    await tester.pumpAndSettle();
    expect(find.text('天空为什么是蓝的'), findsOneWidget);
    final snapshot = await store.loadAll();
    expect(snapshot.episodes.length, 1);
    expect(snapshot.episodes.single.topic, '慢主题');
  });

  testWidgets('库列表倒序、显示占用空间；左滑删除走确认，取消保留、确认后列表与占用同步', (
    tester,
  ) async {
    final store = MemoryPodcastLibraryStore();
    final oldEp = _seedEpisode(
      id: 'ep-old',
      topic: '旧主题',
      title: '旧标题',
      createdAt: DateTime(2027, 1, 1, 8),
    );
    final newEp = _seedEpisode(
      id: 'ep-new',
      topic: '新主题',
      title: '新标题',
      createdAt: DateTime(2027, 1, 2, 9),
      tier: PodcastDurationTier.ten,
      depth: PodcastDepth.advanced,
    );
    await store.save(oldEp);
    await store.save(newEp);

    await _pumpApp(tester, libraryStore: store);
    await _openLibrary(tester);

    // 倒序：新节目排在旧节目上方。
    final newY = tester.getTopLeft(find.text('新标题')).dy;
    final oldY = tester.getTopLeft(find.text('旧标题')).dy;
    expect(newY, lessThan(oldY));

    final before = await store.loadAll();
    final usageText = DayGetStrings.chinese.podcastStorageUsage(
      before.episodes.length,
      formatByteSize(before.totalBytes),
    );
    expect(find.text(usageText), findsOneWidget);

    // 左滑 → 确认框 → 取消：节目保留。
    final row = find.byKey(const ValueKey('podcast-item-ep-new'));
    await tester.drag(row, const Offset(-400, 0));
    await tester.pumpAndSettle();
    expect(
      find.text(DayGetStrings.chinese.podcastDeleteConfirmTitle),
      findsOneWidget,
    );
    await tester.tap(_dialogText(KitStrings.chinese.cancel));
    await tester.pumpAndSettle();
    expect(find.text('新标题'), findsOneWidget);
    expect((await store.loadAll()).episodes.length, 2);

    // 再左滑 → 确认删除：列表与占用空间同步（剩 1 期）。
    await tester.drag(row, const Offset(-400, 0));
    await tester.pumpAndSettle();
    await tester.tap(_dialogText(KitStrings.chinese.delete));
    await tester.pumpAndSettle();
    expect(find.text('新标题'), findsNothing);
    expect(find.text('旧标题'), findsOneWidget);
    final after = await store.loadAll();
    expect(after.episodes.map((e) => e.id).toList(), ['ep-old']);
    expect(
      find.text(
        DayGetStrings.chinese.podcastStorageUsage(
          after.episodes.length,
          formatByteSize(after.totalBytes),
        ),
      ),
      findsOneWidget,
    );
  });
  testWidgets('生成中删除库里的旧条目等边界不崩溃，生成完成后新节目正常进库', (tester) async {
    final runtime = _ManualRuntime();
    final store = MemoryPodcastLibraryStore();
    final oldEp = _seedEpisode(
      id: 'ep-old',
      topic: '旧主题',
      title: '旧标题',
      createdAt: DateTime(2027, 1, 1, 8),
    );
    await store.save(oldEp);

    await _pumpApp(tester, runtime: runtime, libraryStore: store);
    await _openLibrary(tester);
    // 非空库：顶栏主操作是唯一「生成播客」入口。
    await tester.tap(find.text(DayGetStrings.chinese.podcastCreateAction));
    await tester.pumpAndSettle();
    await _enterTopic(tester, '新主题');
    await tester.tap(find.byKey(const ValueKey('podcast-submit')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));
    expect(runtime.sessions.length, 1);
    expect(runtime.sessions.single.inputs.length, 1);

    // 生成中离开回库，删除旧条目（走确认）。
    await _tapBack(tester);
    final row = find.byKey(const ValueKey('podcast-item-ep-old'));
    expect(row, findsOneWidget);
    await tester.drag(row, const Offset(-400, 0));
    await tester.pumpAndSettle();
    await tester.tap(_dialogText(KitStrings.chinese.delete));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('podcast-empty-state')), findsOneWidget);
    expect((await store.loadAll()).episodes, isEmpty);

    // 生成仍在进行（控制器在 app 层没被删库影响）；完成后新节目正常进库。
    final session = runtime.sessions.single;
    expect(session.controller.isClosed, isFalse);
    session.controller
      ..add(const AgentEventText(_validJson))
      ..add(const AgentEventResult(_validJson));
    await session.controller.close();
    await tester.pumpAndSettle();
    expect(find.text('天空为什么是蓝的'), findsOneWidget);
    final snapshot = await store.loadAll();
    expect(snapshot.episodes.length, 1);
    expect(snapshot.episodes.single.topic, '新主题');
  });

}
