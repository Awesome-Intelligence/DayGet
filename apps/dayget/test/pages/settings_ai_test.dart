import 'dart:async';

import 'package:dayget/ai/ai_config.dart';
import 'package:dayget/ai/ai_connection_tester.dart';
import 'package:dayget/ai/ai_key_store.dart';
import 'package:dayget/app.dart';
import 'package:dayget/chat/dayget_storage.dart';
import 'package:dayget/pages/settings_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart'
    show JsonCodec, MemoryEntityStore, MemoryStorageBackend;
import 'package:kit/kit_ui.dart' show ConfirmDialog;
import 'package:kit_agent/kit_agent.dart' hide AiConnectionTester;
import 'package:material_ui/material_ui.dart';

class _ControllableTester implements AiConnectionTester {
  final List<AiConnectionRequest> requests = [];
  final List<Completer<AiConnectionResult>> _pending = [];

  int get calls => requests.length;

  @override
  Future<AiConnectionResult> test(AiConnectionRequest request) {
    requests.add(request);
    final completer = Completer<AiConnectionResult>();
    _pending.add(completer);
    return completer.future;
  }

  void completeNext(AiConnectionResult result) {
    _pending.removeAt(0).complete(result);
  }
}

class _RecordingSession implements AgentSession {
  _RecordingSession(this.runtime);

  final _RecordingRuntime runtime;

  @override
  Stream<AgentEvent> send(String input, {List<AgentTurn>? history}) async* {
    runtime.inputs.add(input);
    yield const AgentEventResult('ok');
  }

  @override
  void dispose() {}
}

class _RecordingRuntime implements AgentRuntime {
  final List<String?> skillModels = [];
  final List<String> inputs = [];

  @override
  AgentSession session(SkillDefinition skill, {ToolApprover? approver}) {
    skillModels.add(skill.model);
    return _RecordingSession(this);
  }
}

DayGetStorage _storage({
  MemoryStorageBackend? consent,
  MemoryStorageBackend? aiConfig,
}) => DayGetStorage(
  chatMessages: MemoryEntityStore(const JsonCodec()),
  aiConsent: consent ?? MemoryStorageBackend(),
  aiConfig: aiConfig ?? MemoryStorageBackend(),
);

Finder _rowValue(String rowKey, String value) => find.descendant(
  of: find.byKey(ValueKey(rowKey)),
  matching: find.text(value),
);

void main() {
  testWidgets('设置页 AI 分组：未配置状态真实反映（状态/服务商/模型/Key/同意）', (
    tester,
  ) async {
    await tester.pumpWidget(
      DayGetApp(
        initialRoute: 'settings',
        storage: _storage(),
        aiKeyStore: MemoryAiKeyStore(),
        connectionTester: _ControllableTester(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('AI'), findsOneWidget);
    expect(_rowValue('ai-status-row', '未配置'), findsOneWidget);
    expect(_rowValue('ai-provider-row', 'Anthropic'), findsOneWidget);
    expect(_rowValue('ai-model-row', defaultModelId), findsOneWidget);
    expect(_rowValue('ai-api-key-row', '未设置'), findsOneWidget);
    expect(find.byKey(const ValueKey('ai-clear-key-row')), findsNothing);
    expect(_rowValue('ai-consent-row', 'Anthropic · 未同意'), findsOneWidget);
  });

  testWidgets('API Key：密码输入 → 保存后只显示掩码、不回显明文 → 清除回未配置', (
    tester,
  ) async {
    final keys = MemoryAiKeyStore();
    final storage = _storage();
    await tester.pumpWidget(
      DayGetApp(
        initialRoute: 'settings',
        storage: storage,
        aiKeyStore: keys,
        connectionTester: _ControllableTester(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('ai-api-key-row')));
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.obscureText, isTrue);

    const fakeKey = 'sk-test-dayget-fake-1234567890';
    await tester.enterText(find.byType(TextField), fakeKey);
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    expect(keys.valueFor('anthropic'), fakeKey);
    expect(find.textContaining('1234567890'), findsNothing);
    expect(find.textContaining(fakeKey), findsNothing);
    expect(_rowValue('ai-api-key-row', 'sk-…7890'), findsOneWidget);
    // 有 key 但未同意：状态为未同意，不是假绿。
    expect(_rowValue('ai-status-row', '未同意'), findsOneWidget);
    expect(find.byKey(const ValueKey('ai-clear-key-row')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('ai-clear-key-row')));
    await tester.pumpAndSettle();
    expect(find.byType(ConfirmDialog), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(ConfirmDialog),
        matching: find.text('清除 API Key'),
      ),
    );
    await tester.pumpAndSettle();

    expect(keys.valueFor('anthropic'), isNull);
    expect(_rowValue('ai-api-key-row', '未设置'), findsOneWidget);
    expect(_rowValue('ai-status-row', '未配置'), findsOneWidget);
    expect(find.byKey(const ValueKey('ai-clear-key-row')), findsNothing);
  });

  testWidgets('服务商 / 模型选择（预设与自定义）持久化，重启恢复', (tester) async {
    final configStore = MemoryStorageBackend();
    final keys = MemoryAiKeyStore();
    final storage = _storage(aiConfig: configStore);
    await tester.pumpWidget(
      DayGetApp(
        initialRoute: 'settings',
        storage: storage,
        aiKeyStore: keys,
        connectionTester: _ControllableTester(),
      ),
    );
    await tester.pumpAndSettle();

    // Anthropic 预设模型选择。
    await tester.tap(find.byKey(const ValueKey('ai-model-row')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('claude-sonnet-5-5'));
    await tester.pumpAndSettle();
    expect(_rowValue('ai-model-row', 'claude-sonnet-5-5'), findsOneWidget);

    // 切服务商到 OpenAI：模型重置为该服务商默认模型。
    await tester.tap(find.byKey(const ValueKey('ai-provider-row')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OpenAI'));
    await tester.pumpAndSettle();
    expect(_rowValue('ai-provider-row', 'OpenAI'), findsOneWidget);
    expect(_rowValue('ai-model-row', 'gpt-5'), findsOneWidget);

    // OpenAI 走自定义模型输入框。
    await tester.tap(find.byKey(const ValueKey('ai-model-row')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('自定义…'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'gpt-test-model');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(_rowValue('ai-model-row', 'gpt-test-model'), findsOneWidget);

    // 模拟重启：同一份存储重新挂载。
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await tester.pumpWidget(
      DayGetApp(
        key: UniqueKey(),
        initialRoute: 'settings',
        storage: storage,
        aiKeyStore: keys,
        connectionTester: _ControllableTester(),
      ),
    );
    await tester.pumpAndSettle();
    expect(_rowValue('ai-provider-row', 'OpenAI'), findsOneWidget);
    expect(_rowValue('ai-model-row', 'gpt-test-model'), findsOneWidget);
  });

  testWidgets('连接测试：成功/失败明确提示，测试中防重复点击', (tester) async {
    final keys = MemoryAiKeyStore(initialKey: 'sk-test-conn-1234567890');
    final consentBackend = MemoryStorageBackend();
    await consentBackend.write('{"aiConsentGiven.anthropic":true}');
    final testerFake = _ControllableTester();
    await tester.pumpWidget(
      DayGetApp(
        initialRoute: 'settings',
        storage: _storage(consent: consentBackend),
        aiKeyStore: keys,
        connectionTester: testerFake,
      ),
    );
    await tester.pumpAndSettle();
    expect(_rowValue('ai-status-row', '已配置可用'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('ai-connection-test-row')));
    await tester.pump();
    expect(_rowValue('ai-connection-test-row', '测试中…'), findsOneWidget);
    expect(testerFake.calls, 1);

    // 测试中再点：不重复发请求。
    await tester.tap(find.byKey(const ValueKey('ai-connection-test-row')));
    await tester.pump();
    expect(testerFake.calls, 1);

    testerFake.completeNext(const AiConnectionResult(AiConnectionOutcome.success));
    await tester.pumpAndSettle();
    expect(_rowValue('ai-connection-test-row', '连接成功'), findsOneWidget);
    expect(find.text('连接测试成功，AI 服务可访问'), findsOneWidget);
    expect(testerFake.requests.single.apiKey, 'sk-test-conn-1234567890');

    await tester.tap(find.byKey(const ValueKey('ai-connection-test-row')));
    await tester.pump();
    testerFake.completeNext(const AiConnectionResult(AiConnectionOutcome.authFailed));
    await tester.pumpAndSettle();
    expect(_rowValue('ai-connection-test-row', '鉴权失败'), findsOneWidget);
    expect(find.text('连接测试失败：鉴权失败'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('ai-connection-test-row')));
    await tester.pump();
    testerFake.completeNext(const AiConnectionResult(AiConnectionOutcome.timeout));
    await tester.pumpAndSettle();
    expect(_rowValue('ai-connection-test-row', '请求超时'), findsOneWidget);
    expect(find.text('连接测试失败：请求超时'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('ai-connection-test-row')));
    await tester.pump();
    testerFake.completeNext(
      const AiConnectionResult(AiConnectionOutcome.serverError, statusCode: 503),
    );
    await tester.pumpAndSettle();
    expect(_rowValue('ai-connection-test-row', '服务端错误（503）'), findsOneWidget);
    expect(testerFake.calls, 4);
  });

  testWidgets('未保存 key / 模型时点连接测试：提示先补齐，不发请求', (tester) async {
    final testerFake = _ControllableTester();
    await tester.pumpWidget(
      DayGetApp(
        initialRoute: 'settings',
        storage: _storage(),
        aiKeyStore: MemoryAiKeyStore(),
        connectionTester: testerFake,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('ai-connection-test-row')));
    await tester.pumpAndSettle();
    expect(find.text('请先保存 API Key 再测试连接'), findsOneWidget);
    expect(testerFake.calls, 0);
  });

  testWidgets('AI 同意入口：可查看说明、撤回与重新同意，状态同步', (tester) async {
    final keys = MemoryAiKeyStore(initialKey: 'sk-test-consent-123456');
    final consentBackend = MemoryStorageBackend();
    await consentBackend.write('{"aiConsentGiven.anthropic":true}');
    await tester.pumpWidget(
      DayGetApp(
        initialRoute: 'settings',
        storage: _storage(consent: consentBackend),
        aiKeyStore: keys,
        connectionTester: _ControllableTester(),
      ),
    );
    await tester.pumpAndSettle();
    expect(_rowValue('ai-status-row', '已配置可用'), findsOneWidget);
    expect(_rowValue('ai-consent-row', 'Anthropic · 已同意'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('ai-consent-row')));
    await tester.pumpAndSettle();
    expect(find.text('AI 数据使用说明'), findsOneWidget);
    expect(find.textContaining('发送给 Anthropic'), findsOneWidget);
    await tester.tap(find.text('撤回同意'));
    await tester.pumpAndSettle();
    expect(_rowValue('ai-consent-row', 'Anthropic · 未同意'), findsOneWidget);
    expect(_rowValue('ai-status-row', '未同意'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('ai-consent-row')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('同意'));
    await tester.pumpAndSettle();
    expect(_rowValue('ai-consent-row', 'Anthropic · 已同意'), findsOneWidget);
    expect(_rowValue('ai-status-row', '已配置可用'), findsOneWidget);
  });

  testWidgets('无 key 进对话：明确引导并一键跳转到设置页 AI 分组', (tester) async {
    await tester.pumpWidget(
      DayGetApp(
        initialRoute: 'chat',
        storage: _storage(),
        aiKeyStore: MemoryAiKeyStore(),
        connectionTester: _ControllableTester(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('三步完成'), findsOneWidget);
    expect(find.byKey(const ValueKey('chat-open-ai-settings')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('chat-open-ai-settings')));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsPage), findsOneWidget);
    expect(find.byKey(const ValueKey('ai-status-row')), findsOneWidget);
    expect(_rowValue('ai-status-row', '未配置'), findsOneWidget);
  });

  testWidgets('未同意进对话：引导条提示并可跳转设置', (tester) async {
    await tester.pumpWidget(
      DayGetApp(
        initialRoute: 'chat',
        storage: _storage(),
        aiKeyStore: MemoryAiKeyStore(initialKey: 'sk-test-guide-123456'),
        connectionTester: _ControllableTester(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('需要同意后才能使用 AI 功能'), findsOneWidget);
    expect(find.byKey(const ValueKey('chat-open-ai-settings')), findsOneWidget);
  });

  testWidgets('改服务商 / 模型 / Key 后对话 runtime 立即重建（无需重启）', (tester) async {
    final keys = MemoryAiKeyStore(initialKey: 'sk-test-runtime-123456');
    final consentBackend = MemoryStorageBackend();
    await consentBackend.write('{"aiConsentGiven.anthropic":true}');
    final created = <({AiConfig config, String apiKey, _RecordingRuntime runtime})>[];
    await tester.pumpWidget(
      DayGetApp(
        initialRoute: 'settings',
        storage: _storage(consent: consentBackend),
        aiKeyStore: keys,
        connectionTester: _ControllableTester(),
        runtimeBuilder: (config, apiKey) {
          final runtime = _RecordingRuntime();
          created.add((config: config, apiKey: apiKey, runtime: runtime));
          return runtime;
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(created, isNotEmpty);
    expect(created.last.apiKey, 'sk-test-runtime-123456');
    expect(created.last.config.provider, ModelProvider.anthropic);
    expect(created.last.runtime.skillModels.last, defaultModelId);

    // 切 OpenAI：新建 runtime 用新服务商与默认模型；key 按服务商隔离，不沿用旧 key。
    await tester.tap(find.byKey(const ValueKey('ai-provider-row')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OpenAI'));
    await tester.pumpAndSettle();
    expect(created.last.config.provider, ModelProvider.openAi);
    expect(created.last.apiKey, '');
    expect(created.last.runtime.skillModels.last, 'gpt-5');

    // 选模型：rebind 后 skill 带新模型。
    await tester.tap(find.byKey(const ValueKey('ai-model-row')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('自定义…'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'gpt-runtime-model');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(created.last.config.provider, ModelProvider.openAi);
    expect(created.last.runtime.skillModels.last, 'gpt-runtime-model');

    // 换 key：新建 runtime 用新 key。
    await tester.tap(find.byKey(const ValueKey('ai-api-key-row')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'sk-test-runtime-new-654321');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(created.last.apiKey, 'sk-test-runtime-new-654321');
  });
}
