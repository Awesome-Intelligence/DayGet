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
import 'package:kit/kit_ui.dart'
    show
        AiApiKeyField,
        AiConnectionStatusRow,
        AiConnectionTestButton,
        DeleteConfirmDialog,
        InputDialog;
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

AiConnectionStatusRow _statusRow(WidgetTester tester) =>
    tester.widget<AiConnectionStatusRow>(find.byType(AiConnectionStatusRow));

void main() {
  testWidgets('设置页 AI 分组：未配置状态真实反映（状态/同意/底座面板服务商/模型/Key/连接）', (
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

    // DayGet 自己的可用状态 + 同意门行保留。
    expect(find.text('AI'), findsOneWidget);
    expect(_rowValue('ai-status-row', '未配置'), findsOneWidget);
    expect(_rowValue('ai-consent-row', 'Anthropic · 未同意'), findsOneWidget);

    // 服务商 / 模型 / API Key / 连接测试整段接底座 AiProviderSettingsPanel。
    expect(find.text('供应商'), findsOneWidget);
    expect(find.text('Anthropic'), findsOneWidget);
    expect(find.text('Claude Opus 5.5'), findsOneWidget);
    expect(find.text('未配置 API Key'), findsOneWidget);
    expect(find.byType(AiConnectionStatusRow), findsOneWidget);
    expect(_statusRow(tester).providerStatus, AiProviderStatus.notConfigured);
    expect(find.text('测试连接'), findsOneWidget);
    // 未配置时连接测试按钮禁用。
    expect(
      tester.widget<AiConnectionTestButton>(find.byType(AiConnectionTestButton)).enabled,
      isFalse,
    );
  });

  testWidgets('API Key：密码输入 → 保存后只显示掩码、不回显明文 → 清除（二次确认）回未配置', (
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

    final field = tester.widget<TextField>(
      find.descendant(
        of: find.byType(AiApiKeyField),
        matching: find.byType(TextField),
      ),
    );
    expect(field.obscureText, isTrue);

    const fakeKey = 'sk-test-dayget-fake-1234567890';
    await tester.enterText(
      find.descendant(
        of: find.byType(AiApiKeyField),
        matching: find.byType(TextField),
      ),
      fakeKey,
    );
    await tester.pump();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    expect(keys.valueFor('anthropic'), fakeKey);
    expect(find.textContaining('1234567890'), findsNothing);
    expect(find.textContaining(fakeKey), findsNothing);
    // 底座掩码口径（前 3 + 圆点 + 后 4），只显示掩码。
    expect(find.text('已保存：sk-••••••7890'), findsOneWidget);
    // 有 key 但未同意：状态为未同意，不是假绿。
    expect(_rowValue('ai-status-row', '未同意'), findsOneWidget);

    // 清除 API Key：底座 DeleteConfirmDialog 二次确认（先取消保留）。
    await tester.tap(find.text('清除'));
    await tester.pumpAndSettle();
    expect(find.byType(DeleteConfirmDialog), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(DeleteConfirmDialog),
        matching: find.text('清除 API Key？'),
      ),
      findsOneWidget,
    );
    await tester.tap(
      find.descendant(
        of: find.byType(DeleteConfirmDialog),
        matching: find.text('取消'),
      ),
    );
    await tester.pumpAndSettle();
    expect(keys.valueFor('anthropic'), fakeKey);

    await tester.tap(find.text('清除'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(DeleteConfirmDialog),
        matching: find.text('删除'),
      ),
    );
    await tester.pumpAndSettle();

    expect(keys.valueFor('anthropic'), isNull);
    expect(find.text('未配置 API Key'), findsOneWidget);
    expect(_rowValue('ai-status-row', '未配置'), findsOneWidget);
    expect(find.text('清除'), findsNothing);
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

    // Anthropic 预设模型选择（底座模型弹窗：显示名 + id 副标题）。
    await tester.tap(find.text('Claude Opus 5.5'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Claude Sonnet 5.5'));
    await tester.pumpAndSettle();
    expect(find.text('Claude Sonnet 5.5'), findsOneWidget);

    // 切服务商到 OpenAI：模型重置为该服务商默认模型。
    await tester.tap(find.text('Anthropic'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OpenAI'));
    await tester.pumpAndSettle();
    expect(find.text('OpenAI'), findsOneWidget);
    expect(find.text('GPT-5'), findsOneWidget);

    // OpenAI 走底座模型弹窗里的「自定义模型…」入口（DayGet 注入文案「自定义…」）。
    await tester.tap(find.text('GPT-5'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('自定义…'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byType(InputDialog),
        matching: find.byType(TextField),
      ),
      'gpt-test-model',
    );
    await tester.tap(find.text('保存').last);
    await tester.pumpAndSettle();
    expect(find.text('gpt-test-model'), findsOneWidget);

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
    expect(find.text('OpenAI'), findsOneWidget);
    expect(find.text('gpt-test-model'), findsOneWidget);
  });

  testWidgets('连接测试：成功/失败明确反映在底座状态行，测试中防重复点击', (tester) async {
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
    expect(_statusRow(tester).providerStatus, AiProviderStatus.configured);

    Future<void> tapTestButton() async {
      final button = find.byType(AiConnectionTestButton);
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pump();
    }

    await tapTestButton();
    expect(
      tester.widget<AiConnectionTestButton>(find.byType(AiConnectionTestButton)).testing,
      isTrue,
    );
    expect(testerFake.calls, 1);

    // 测试中再点：不重复发请求。
    await tester.tap(find.byType(AiConnectionTestButton), warnIfMissed: false);
    await tester.pump();
    expect(testerFake.calls, 1);

    testerFake.completeNext(
      const AiConnectionResult(AiConnectionOutcome.success),
    );
    await tester.pumpAndSettle();
    expect(_statusRow(tester).providerStatus, AiProviderStatus.verified);
    expect(
      _statusRow(tester).result?.status,
      AiConnectionTestStatus.success,
    );
    expect(testerFake.requests.single.apiKey, 'sk-test-conn-1234567890');

    // 鉴权失败。
    await tapTestButton();
    testerFake.completeNext(
      const AiConnectionResult(AiConnectionOutcome.authFailed),
    );
    await tester.pumpAndSettle();
    expect(_statusRow(tester).providerStatus, AiProviderStatus.failed);
    expect(
      _statusRow(tester).result?.status,
      AiConnectionTestStatus.unauthorized,
    );

    // 请求超时。
    await tapTestButton();
    testerFake.completeNext(
      const AiConnectionResult(AiConnectionOutcome.timeout),
    );
    await tester.pumpAndSettle();
    expect(
      _statusRow(tester).result?.status,
      AiConnectionTestStatus.timeout,
    );

    // 服务端错误（503）。
    await tapTestButton();
    testerFake.completeNext(
      const AiConnectionResult(AiConnectionOutcome.serverError, statusCode: 503),
    );
    await tester.pumpAndSettle();
    expect(
      _statusRow(tester).result?.status,
      AiConnectionTestStatus.serverError,
    );
    expect(_statusRow(tester).result?.httpStatus, 503);
    expect(testerFake.calls, 4);
  });

  testWidgets('未保存 key 时连接测试按钮禁用：点击不发请求', (tester) async {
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
    final button = find.byType(AiConnectionTestButton);
    expect(
      tester.widget<AiConnectionTestButton>(button).enabled,
      isFalse,
    );
    await tester.tap(button, warnIfMissed: false);
    await tester.pumpAndSettle();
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
    await tester.tap(find.text('Anthropic'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OpenAI'));
    await tester.pumpAndSettle();
    expect(created.last.config.provider, ModelProvider.openAi);
    expect(created.last.apiKey, '');
    expect(created.last.runtime.skillModels.last, 'gpt-5');

    // 选模型：rebind 后 skill 带新模型。
    await tester.tap(find.text('GPT-5'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('自定义…'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byType(InputDialog),
        matching: find.byType(TextField),
      ),
      'gpt-runtime-model',
    );
    await tester.tap(find.text('保存').last);
    await tester.pumpAndSettle();
    expect(created.last.config.provider, ModelProvider.openAi);
    expect(created.last.runtime.skillModels.last, 'gpt-runtime-model');

    // 换 key：新建 runtime 用新 key。
    await tester.enterText(
      find.descendant(
        of: find.byType(AiApiKeyField),
        matching: find.byType(TextField),
      ),
      'sk-test-runtime-new-654321',
    );
    await tester.pump();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(created.last.apiKey, 'sk-test-runtime-new-654321');
  });
}
