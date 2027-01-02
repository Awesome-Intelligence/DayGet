import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dayget/podcast/podcast_generation_controller.dart';
import 'package:dayget/podcast/podcast_library_controller.dart';
import 'package:dayget/podcast/podcast_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart'
    show
        PodcastDepth,
        PodcastDurationTier,
        PodcastPromptBuilder,
        PodcastScriptCodec,
        PodcastStatus;
import 'package:kit_agent/kit_agent.dart';

const String validJson =
    '{"title":"天空为什么是蓝的","sentences":['
    '{"speaker":"host","text":"先说结论：天空呈蓝色是因为阳光被空气分子散射。"},'
    '{"speaker":"host","text":"波长越短的蓝紫光越容易被散射，于是我们抬头看到蓝色。"}'
    ']}';

Stream<AgentEvent> _textReply(String text) async* {
  yield AgentEventText(text);
  yield AgentEventResult(text);
}

class _ScriptedRuntime implements AgentRuntime {
  _ScriptedRuntime(this.scripts);

  final List<Stream<AgentEvent> Function()> scripts;
  final List<SkillDefinition> skills = <SkillDefinition>[];
  final List<String> inputs = <String>[];
  final List<List<AgentTurn>?> histories = <List<AgentTurn>?>[];
  int _index = 0;

  @override
  AgentSession session(SkillDefinition skill, {ToolApprover? approver}) {
    skills.add(skill);
    final script = scripts[_index.clamp(0, scripts.length - 1)];
    _index++;
    return _ScriptedSession(this, script);
  }
}

class _ScriptedSession implements AgentSession {
  _ScriptedSession(this._runtime, this._script);

  final _ScriptedRuntime _runtime;
  final Stream<AgentEvent> Function() _script;
  bool disposed = false;

  @override
  Stream<AgentEvent> send(String input, {List<AgentTurn>? history}) {
    _runtime.inputs.add(input);
    _runtime.histories.add(history);
    return _script();
  }

  @override
  void dispose() {
    disposed = true;
  }
}

class _ManualRuntime implements AgentRuntime {
  final List<_ManualSession> sessions = <_ManualSession>[];
  final List<SkillDefinition> skills = <SkillDefinition>[];

  @override
  AgentSession session(SkillDefinition skill, {ToolApprover? approver}) {
    skills.add(skill);
    final session = _ManualSession();
    sessions.add(session);
    return session;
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

PodcastGenerationController _controller({
  required AgentRuntime runtime,
  required PodcastLibraryController library,
  bool Function()? isAvailable,
  List<String>? logs,
  int Function()? idSeed,
  DateTime? now,
}) {
  return PodcastGenerationController(
    runtime: runtime,
    library: library,
    model: 'test-model',
    isAvailable: isAvailable,
    clock: now == null ? null : () => now,
    idGenerator: idSeed == null ? null : () => 'ep-${idSeed()}',
    log: logs == null ? (_) {} : logs.add,
  );
}

void main() {
  late PodcastLibraryController library;

  setUp(() {
    library = PodcastLibraryController(store: MemoryPodcastLibraryStore());
  });

  test('默认值：5 分钟 / 入门；可改档位与主题', () {
    final controller = _controller(
      runtime: _ScriptedRuntime([]),
      library: library,
    );
    expect(controller.topic, '');
    expect(controller.duration, PodcastDurationTier.five);
    expect(controller.depth, PodcastDepth.intro);
    expect(controller.generating, isFalse);
    controller
      ..setTopic(' 为什么天空是蓝的 ')
      ..setDuration(PodcastDurationTier.ten)
      ..setDepth(PodcastDepth.advanced);
    expect(controller.topic, ' 为什么天空是蓝的 ');
    expect(controller.duration, PodcastDurationTier.ten);
    expect(controller.depth, PodcastDepth.advanced);
  });

  test('成功：复用底座 prompt（system/user + model + 空历史），落库、清主题保留档位', () async {
    final runtime = _ScriptedRuntime([() => _textReply(validJson)]);
    var seq = 0;
    final fixedNow = DateTime.utc(2027, 1, 2, 12);
    final controller = _controller(
      runtime: runtime,
      library: library,
      idSeed: () => ++seq,
      now: fixedNow,
    );
    controller
      ..setTopic('为什么天空是蓝的')
      ..setDuration(PodcastDurationTier.ten)
      ..setDepth(PodcastDepth.advanced);

    final ok = await controller.generate(languageTag: 'zh-Hans');

    expect(ok, isTrue);
    expect(controller.generating, isFalse);
    expect(controller.failure, isNull);
    expect(controller.lastCreatedEpisodeId, 'ep-1');
    // 成功后主题清空、档位保留。
    expect(controller.topic, '');
    expect(controller.duration, PodcastDurationTier.ten);
    expect(controller.depth, PodcastDepth.advanced);

    // 底座 prompt 契约原样调用。
    final spec = PodcastPromptBuilder.build(
      topic: '为什么天空是蓝的',
      duration: PodcastDurationTier.ten,
      depth: PodcastDepth.advanced,
      languageTag: 'zh-Hans',
    );
    expect(runtime.skills.single.systemPrompt, spec.systemPrompt);
    expect(runtime.skills.single.model, 'test-model');
    expect(runtime.inputs.single, spec.userPrompt);
    expect(runtime.histories.single, isEmpty);

    // 落库全量 + 库列表可见。
    final saved = library.episodeById('ep-1');
    expect(saved, isNotNull);
    expect(saved!.topic, '为什么天空是蓝的');
    expect(saved.title, '天空为什么是蓝的');
    expect(saved.durationTier, PodcastDurationTier.ten);
    expect(saved.depth, PodcastDepth.advanced);
    expect(saved.createdAt, fixedNow);
    expect(saved.status, PodcastStatus.ready);
    expect(saved.sentences.length, 2);
    expect(library.episodes.single.id, 'ep-1');

    // JSON 全量写盘（toJson 字段齐全）。
    final tempDir = await Directory.systemTemp.createTemp('podcast-gen-');
    addTearDown(() => tempDir.delete(recursive: true));
    final fileStore = FilePodcastLibraryStore('${tempDir.path}/podcasts');
    await fileStore.save(saved);
    final raw = jsonEncode(saved.toJson());
    expect(raw.contains('"sentences"'), isTrue);
    expect(raw.contains('"durationTier":10'), isTrue);
    expect(raw.contains('"depth":"advanced"'), isTrue);
  });

  test('解析拒绝：只给底座文案键，保留主题与选择，重试可成功', () async {
    final runtime = _ScriptedRuntime([
      () => _textReply('抱歉，我不会输出 JSON'),
      () => _textReply(validJson),
    ]);
    final logs = <String>[];
    final controller = _controller(runtime: runtime, library: library, logs: logs);
    controller
      ..setTopic('为什么天空是蓝的')
      ..setDuration(PodcastDurationTier.fifteen)
      ..setDepth(PodcastDepth.advanced);

    final ok = await controller.generate();
    expect(ok, isFalse);
    expect(controller.failure!.kind, PodcastFailureKind.parseRejected);
    expect(
      controller.failure!.parseMessageKey,
      PodcastScriptCodec.errorUnreadable,
    );
    expect(controller.failure!.goToSettings, isFalse);
    expect(library.episodes, isEmpty);
    // 失败保留主题 / 时长 / 深度。
    expect(controller.topic, '为什么天空是蓝的');
    expect(controller.duration, PodcastDurationTier.fifteen);
    expect(controller.depth, PodcastDepth.advanced);
    // debugReason 只进日志。
    expect(logs.any((l) => l.contains('parse rejected')), isTrue);

    final retried = await controller.generate();
    expect(retried, isTrue);
    expect(controller.failure, isNull);
    expect(library.episodes.length, 1);
    expect(runtime.inputs.length, 2);
  });

  test('网络失败：分类为 network，保留输入可重试', () async {
    final runtime = _ScriptedRuntime([
      () async* {
        yield const AgentEventError('SocketException: connection timed out');
      },
      () => _textReply(validJson),
    ]);
    final controller = _controller(runtime: runtime, library: library);
    controller
      ..setTopic('网络主题')
      ..setDuration(PodcastDurationTier.ten);

    final ok = await controller.generate();
    expect(ok, isFalse);
    expect(controller.failure!.kind, PodcastFailureKind.network);
    expect(controller.failure!.goToSettings, isFalse);
    expect(controller.topic, '网络主题');
    expect(controller.duration, PodcastDurationTier.ten);
    expect(library.episodes, isEmpty);

    expect(await controller.generate(), isTrue);
    expect(library.episodes.single.topic, '网络主题');
  });

  test('模型报错：鉴权错误建议去设置，服务端错误建议重试', () async {
    final authRuntime = _ScriptedRuntime([
      () async* {
        yield const AgentEventError('401 Unauthorized: invalid api key');
      },
    ]);
    final authController = _controller(
      runtime: authRuntime,
      library: library,
    );
    authController.setTopic('鉴权主题');
    expect(await authController.generate(), isFalse);
    expect(authController.failure!.kind, PodcastFailureKind.model);
    expect(authController.failure!.goToSettings, isTrue);

    final serverRuntime = _ScriptedRuntime([
      () async* {
        yield const AgentEventError('500 server error: overloaded');
      },
    ]);
    final serverController = _controller(
      runtime: serverRuntime,
      library: library,
    );
    serverController.setTopic('服务端主题');
    expect(await serverController.generate(), isFalse);
    expect(serverController.failure!.kind, PodcastFailureKind.model);
    expect(serverController.failure!.goToSettings, isFalse);
  });

  test('无 AI 配置 / 不可用：notConfigured + 去设置，不发请求', () async {
    final runtime = _ScriptedRuntime([() => _textReply(validJson)]);
    final controller = _controller(
      runtime: runtime,
      library: library,
      isAvailable: () => false,
    );
    controller.setTopic('未配置主题');
    final ok = await controller.generate();
    expect(ok, isFalse);
    expect(controller.failure!.kind, PodcastFailureKind.notConfigured);
    expect(controller.failure!.goToSettings, isTrue);
    expect(runtime.inputs, isEmpty);
    expect(library.episodes, isEmpty);
    expect(controller.topic, '未配置主题');
  });

  test('空主题不可提交：不发起请求也不改状态', () async {
    final runtime = _ScriptedRuntime([() => _textReply(validJson)]);
    final controller = _controller(runtime: runtime, library: library);
    controller.setTopic('   ');
    expect(await controller.generate(), isFalse);
    expect(runtime.inputs, isEmpty);
    expect(controller.failure, isNull);
    expect(controller.generating, isFalse);
  });

  test('防重复提交：生成中再次调用直接忽略，只发一次请求', () async {
    final runtime = _ManualRuntime();
    final controller = _controller(runtime: runtime, library: library);
    controller.setTopic('慢主题');

    final first = controller.generate();
    await Future<void>.delayed(Duration.zero);
    expect(controller.generating, isTrue);
    expect(runtime.sessions.length, 1);
    expect(runtime.sessions.single.inputs.length, 1);

    final second = await controller.generate();
    expect(second, isFalse);
    expect(runtime.sessions.length, 1);
    expect(runtime.sessions.single.inputs.length, 1);

    final session = runtime.sessions.single;
    session.controller
      ..add(const AgentEventText(validJson))
      ..add(const AgentEventResult(validJson));
    await session.controller.close();
    expect(await first, isTrue);
    expect(library.episodes.length, 1);
    expect(controller.generating, isFalse);
  });

  test('取消：生成中离开/取消后状态复位，迟到结果不落库', () async {
    final runtime = _ManualRuntime();
    final controller = _controller(runtime: runtime, library: library);
    controller.setTopic('取消主题');

    final future = controller.generate();
    await Future<void>.delayed(Duration.zero);
    expect(controller.generating, isTrue);

    controller.cancel();
    expect(controller.generating, isFalse);
    expect(controller.failure, isNull);
    expect(controller.topic, '取消主题');

    // 迟到结果（即使流还在 / 事件后到）一律丢弃。
    final session = runtime.sessions.single;
    if (!session.controller.isClosed) {
      session.controller
        ..add(const AgentEventText(validJson))
        ..add(const AgentEventResult(validJson));
      await session.controller.close();
    }
    expect(await future, isFalse);
    expect(library.episodes, isEmpty);
    expect(controller.generating, isFalse);
    expect(controller.failure, isNull);
  });

  test('生成中离开再回来：控制器仍保持生成中，完成后自动进库', () async {
    final runtime = _ManualRuntime();
    final controller = _controller(runtime: runtime, library: library);
    controller.setTopic('离开主题');
    final future = controller.generate();
    await Future<void>.delayed(Duration.zero);
    // 模拟页面离开后再回来读同一个控制器状态。
    expect(controller.generating, isTrue);
    expect(controller.topic, '离开主题');

    final session = runtime.sessions.single;
    session.controller
      ..add(const AgentEventText(validJson))
      ..add(const AgentEventResult(validJson));
    await session.controller.close();
    expect(await future, isTrue);
    expect(library.episodes.single.topic, '离开主题');
    expect(controller.generating, isFalse);
  });

  test('解析修复告警只记日志不打扰用户；同内容两次生成 id 不覆盖', () async {
    final fenced = '```json\n$validJson\n```';
    final runtime = _ScriptedRuntime([
      () => _textReply(fenced),
      () => _textReply(fenced),
    ]);
    final logs = <String>[];
    var seq = 0;
    final controller = _controller(
      runtime: runtime,
      library: library,
      logs: logs,
      idSeed: () => ++seq,
    );
    controller.setTopic('修复主题');
    expect(await controller.generate(), isTrue);
    controller.setTopic('修复主题');
    expect(await controller.generate(), isTrue);
    expect(library.episodes.length, 2);
    expect(library.episodes.map((e) => e.id).toSet(), {'ep-1', 'ep-2'});
    expect(controller.failure, isNull);
    expect(
      logs.any((l) => l.contains('fencedOutputStripped')),
      isTrue,
    );
  });

  test('无可用模型时也能走通（model 为空由底座回退默认）', () async {
    final runtime = _ScriptedRuntime([() => _textReply(validJson)]);
    final controller = PodcastGenerationController(
      runtime: runtime,
      library: library,
      log: (_) {},
    );
    controller.setTopic('主题');
    expect(await controller.generate(), isTrue);
    expect(runtime.skills.single.model, isNull);
  });
}
