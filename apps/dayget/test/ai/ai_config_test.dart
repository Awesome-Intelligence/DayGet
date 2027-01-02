import 'dart:async';
import 'dart:convert';

import 'package:dayget/ai/ai_config.dart';
import 'package:dayget/ai/ai_config_controller.dart';
import 'package:dayget/ai/ai_connection_tester.dart';
import 'package:dayget/ai/ai_key_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart' show MemoryStorageBackend;
import 'package:kit_agent/kit_agent.dart'
    hide AiConnectionTester, HttpAiConnectionTester;

class _FakeTester implements AiConnectionTester {
  _FakeTester(this.result);

  final AiConnectionResult result;
  final List<AiConnectionRequest> requests = [];
  int calls = 0;
  Completer<AiConnectionResult>? pending;

  @override
  Future<AiConnectionResult> test(AiConnectionRequest request) {
    calls++;
    requests.add(request);
    final completer = pending;
    if (completer != null) return completer.future;
    return Future.value(result);
  }
}

AiConfigController _controller({
  MemoryStorageBackend? config,
  MemoryAiKeyStore? keys,
  AiConnectionTester? tester,
}) => AiConfigController(
  configBackend: config ?? MemoryStorageBackend(),
  keyStorage: keys ?? MemoryAiKeyStore(),
  connectionTester: tester ?? _FakeTester(const AiConnectionResult(AiConnectionOutcome.success)),
);

void main() {
  group('shortModelLabel（顶栏模型短名：完整显示不截断）', () {
    test('优先用已有配置显示名（底座模型目录 displayName），原样完整返回', () {
      for (final preset in providerCatalog) {
        for (final model in preset.modelCatalog) {
          final label = shortModelLabel(
            model.id,
            displayName: model.displayName,
          );
          expect(label, model.displayName.trim());
          expect(label.contains('…'), isFalse);
        }
      }
      expect(
        shortModelLabel(
          'claude-sonnet-4-5-20250929',
          displayName: 'Claude Sonnet 4.5',
        ),
        'Claude Sonnet 4.5',
      );
      // 空白显示名视为没配置，回退到从 id 派生。
      expect(shortModelLabel('gpt-5-mini', displayName: '   '), 'gpt-5-mini');
      expect(shortModelLabel('   '), '');
    });

    test('无显示名时从 id 派生：去服务商前缀与冗余日期/通道后缀，超长丢冗余段，不出现省略号', () {
      expect(shortModelLabel('gpt-5-mini'), 'gpt-5-mini');
      expect(shortModelLabel('deepseek/deepseek-chat'), 'deepseek-chat');
      expect(shortModelLabel('openrouter/anthropic/claude'), 'claude');
      // 典型长名：日期戳 / 发布标记 / 超长时丢品牌段或尾段。
      expect(shortModelLabel('claude-sonnet-4-5-20250929'), 'sonnet-4-5');
      expect(shortModelLabel('claude-opus-5-5-20250929'), 'claude-opus-5-5');
      expect(shortModelLabel('gpt-4o-mini-2024-07-18'), 'gpt-4o-mini');
      expect(
        shortModelLabel('gemini-2.5-flash-preview-04-17'),
        'gemini-2.5-flash',
      );
      expect(shortModelLabel('MiniMax-M4-Highspeed'), 'M4-Highspeed');
      expect(
        shortModelLabel('meta-llama/llama-3.3-70b-instruct-turbo'),
        '3.3-70b-instruct',
      );
      expect(
        shortModelLabel('openrouter/anthropic/claude-3.5-sonnet:beta'),
        '3.5-sonnet',
      );
      expect(shortModelLabel('qwen/qwen3:32b'), 'qwen3:32b');
      // 中文模型名不截断（不出现「…」）。
      for (final name in [
        '中文名超长测试模型名',
        '中文名超长测试模型名字',
        '中文名超过十六个字符的测试模型名称',
      ]) {
        final label = shortModelLabel('模型/$name');
        expect(label, name);
        expect(label.contains('…'), isFalse);
      }
    });
  });

  group('maskApiKey', () {
    test('长 key 只露首 3 尾 4，中间用圆点掩码（底座 maskApiKey 口径）', () {
      const key = 'sk-test-dayget-fake-1234567890';
      final masked = maskApiKey(key);
      expect(masked, 'sk-••••••7890');
      expect(masked.contains('123456'), isFalse);
    });

    test('短 key 全/半掩码，空 key 空串', () {
      expect(maskApiKey('sk-1234'), '••••34');
      expect(maskApiKey('abcd'), '••••');
      expect(maskApiKey(''), '');
      expect(maskApiKey('   '), '');
    });
  });

  group('AiConfig 序列化', () {
    test('往返保留服务商与模型', () {
      for (final preset in providerCatalog) {
        final config = AiConfig(
          presetId: preset.id,
          model: preset.defaultModel.isEmpty ? 'some-model' : preset.defaultModel,
          baseUrl: preset.isCustomEndpoint ? 'https://host/v1' : '',
        );
        final decoded = AiConfig.fromJson(jsonDecode(jsonEncode(config.toJson())));
        expect(decoded, config);
      }
    });

    test('未知服务商 / 坏数据回退默认，不抛错', () {
      expect(AiConfig.fromJson('not-a-map'), const AiConfig());
      final unknown = AiConfig.fromJson({'provider': 'nope', 'model': 'x'});
      expect(unknown.provider, ModelProvider.anthropic);
      expect(unknown.model, 'x');
      final empty = AiConfig.fromJson({'provider': 'anthropic'});
      expect(empty.provider, ModelProvider.anthropic);
      expect(empty.model, defaultModelId);
    });
  });

  group('AiConfigController 持久化', () {
    test('服务商 / 模型 / key 往返：重启后恢复且 key 不回显明文', () async {
      final configStore = MemoryStorageBackend();
      final keys = MemoryAiKeyStore();
      final first = _controller(config: configStore, keys: keys);
      await first.load();

      await first.setPreset(providerPresetById('openai')!);
      expect(first.config.provider, ModelProvider.openAi);
      expect(first.config.model, 'gpt-5');
      expect(first.isComplete, isFalse);

      await first.setModel('gpt-test-model');
      const fakeKey = 'sk-test-dayget-fake-1234567890';
      expect(await first.saveKey(fakeKey), isTrue);
      expect(first.hasKey, isTrue);
      expect(first.isComplete, isTrue);
      expect(first.maskedKey, 'sk-••••••7890');
      expect(first.maskedKey, isNot(contains('1234567890')));

      // 持久化内容只含服务商/模型，不含 key。
      final savedConfig = configStore.lastWritten ?? '';
      expect(savedConfig, contains('openai'));
      expect(savedConfig, contains('gpt-test-model'));
      expect(savedConfig, isNot(contains(fakeKey)));

      // 模拟重启：同一份存储新建控制器。
      final second = _controller(config: configStore, keys: keys);
      await second.load();
      expect(second.config.provider, ModelProvider.openAi);
      expect(second.config.model, 'gpt-test-model');
      expect(second.hasKey, isTrue);
      expect(second.maskedKey, 'sk-••••••7890');
      expect(second.apiKeyForRuntime, fakeKey);
    });

    test('清除 key 后状态回未配置（重启仍无 key）', () async {
      final configStore = MemoryStorageBackend();
      final keys = MemoryAiKeyStore();
      final controller = _controller(config: configStore, keys: keys);
      await controller.load();
      await controller.saveKey('sk-test-clear-123456');
      expect(controller.isComplete, isTrue);

      await controller.clearKey();
      expect(controller.hasKey, isFalse);
      expect(controller.maskedKey, '');
      expect(controller.isComplete, isFalse);
      expect(keys.valueFor('anthropic'), isNull);

      final restarted = _controller(config: configStore, keys: keys);
      await restarted.load();
      expect(restarted.hasKey, isFalse);
      expect(restarted.isComplete, isFalse);
    });

    test('空 key / 写入失败不保存、不假成功', () async {
      final keys = MemoryAiKeyStore();
      final controller = _controller(keys: keys);
      await controller.load();
      expect(await controller.saveKey('   '), isFalse);
      expect(controller.hasKey, isFalse);

      keys.failWrites = true;
      expect(await controller.saveKey('sk-test-fail'), isFalse);
      expect(controller.hasKey, isFalse);
      expect(keys.valueFor('anthropic'), isNull);
    });

    test('切换服务商不串 key：各槽独立，未填的服务商为未配置', () async {
      final keys = MemoryAiKeyStore();
      final controller = _controller(keys: keys);
      await controller.load();
      await controller.saveKey('sk-anthropic-only');
      expect(controller.hasKey, isTrue);

      await controller.setPreset(providerPresetById('openai')!);
      expect(controller.hasKey, isFalse);
      expect(controller.apiKeyForRuntime, isEmpty);
      await controller.saveKey('sk-openai-only');

      await controller.setPreset(providerPresetById('anthropic')!);
      expect(controller.apiKeyForRuntime, 'sk-anthropic-only');
      await controller.setPreset(providerPresetById('openai')!);
      expect(controller.apiKeyForRuntime, 'sk-openai-only');
      expect(keys.valueFor('anthropic'), 'sk-anthropic-only');
      expect(keys.valueFor('openai'), 'sk-openai-only');
    });

    test('旧版单槽 key 迁移绑定到迁移前服务商，之后不串', () async {
      final keys = MemoryAiKeyStore(initialKey: 'sk-legacy');
      final controller = _controller(keys: keys);
      await controller.load();
      // 默认服务商 anthropic：旧 key 迁入其槽位，旧槽清除。
      expect(controller.apiKeyForRuntime, 'sk-legacy');
      expect(keys.valueFor('anthropic'), 'sk-legacy');
      expect(keys.valueFor(AiKeyStore.legacySlot), isNull);

      await controller.setPreset(providerPresetById('gemini')!);
      expect(controller.hasKey, isFalse);
    });

    test('切换服务商重置模型为目录默认', () async {
      final controller = _controller();
      await controller.load();
      expect(controller.config.model, defaultModelId);
      await controller.setPreset(providerPresetById('gemini')!);
      expect(controller.config.provider, ModelProvider.gemini);
      expect(controller.config.model, 'gemini-2.5-flash');
    });
  });

  group('可用性状态机', () {
    test('未配置 → 未同意 → 已配置可用 → 撤回 → 不可用', () async {
      final consentBackend = MemoryStorageBackend();
      final consent = AiConsentController(
        read: consentBackend.read,
        write: consentBackend.write,
      );
      await consent.load();
      final availability = AiAvailabilityController(consent: consent, configured: false);
      addTearDown(() {
        availability.dispose();
        consent.dispose();
      });

      expect(availability.current.reason, AiAvailabilityReason.notConfigured);

      availability.update(configured: true);
      expect(availability.current.reason, AiAvailabilityReason.consentRequired);

      var notifications = 0;
      void listener() => notifications++;
      availability.addListener(listener);
      consent.resolve(true);
      expect(availability.current.reason, AiAvailabilityReason.available);
      expect(notifications, greaterThan(0));

      consent.revoke();
      expect(availability.current.reason, AiAvailabilityReason.consentRequired);

      consent.setUserDisabled(true);
      expect(availability.current.reason, AiAvailabilityReason.userDisabled);
      consent.setUserDisabled(false);
      expect(availability.current.reason, AiAvailabilityReason.consentRequired);

      availability.update(configured: false);
      expect(availability.current.reason, AiAvailabilityReason.notConfigured);
      availability.removeListener(listener);
    });
  });

  group('连接测试', () {
    test('fake 成功：透传请求（含服务商/模型/key）且 testing 状态回落', () async {
      final tester = _FakeTester(const AiConnectionResult(AiConnectionOutcome.success));
      final controller = _controller(tester: tester);
      await controller.load();
      await controller.saveKey('sk-test-conn-123456');
      await controller.setModel('claude-sonnet-5-5');

      expect(controller.testing, isFalse);
      final result = await controller.testConnection();
      expect(result.ok, isTrue);
      expect(result.outcome, AiConnectionOutcome.success);
      expect(controller.testing, isFalse);
      expect(tester.calls, 1);
      final request = tester.requests.single;
      expect(request.provider, ModelProvider.anthropic);
      expect(request.model, 'claude-sonnet-5-5');
      expect(request.apiKey, 'sk-test-conn-123456');
    });

    test('fake 失败分类原样返回（鉴权/网络/超时/服务端）', () async {
      for (final outcome in [
        AiConnectionOutcome.authFailed,
        AiConnectionOutcome.network,
        AiConnectionOutcome.timeout,
        AiConnectionOutcome.serverError,
        AiConnectionOutcome.invalidConfig,
      ]) {
        final tester = _FakeTester(AiConnectionResult(outcome, statusCode: 503));
        final controller = _controller(tester: tester);
        await controller.load();
        await controller.saveKey('sk-test-fail-123456');
        final result = await controller.testConnection();
        expect(result.ok, isFalse);
        expect(result.outcome, outcome);
        expect(controller.testing, isFalse);
      }
    });

    test('测试进行中重复调用被挡住，不重复打测试器', () async {
      final pending = Completer<AiConnectionResult>();
      final tester = _FakeTester(const AiConnectionResult(AiConnectionOutcome.success))
        ..pending = pending;
      final controller = _controller(tester: tester);
      await controller.load();
      await controller.saveKey('sk-test-pending-123456');

      final first = controller.testConnection();
      expect(controller.testing, isTrue);
      final second = await controller.testConnection();
      expect(second.ok, isFalse);
      expect(tester.calls, 1);

      pending.complete(const AiConnectionResult(AiConnectionOutcome.authFailed));
      final firstResult = await first;
      expect(firstResult.outcome, AiConnectionOutcome.authFailed);
      expect(controller.testing, isFalse);
    });

    test('真实 tester：空 key / 空模型 / 不支持的服务商判 invalidConfig 且不联网', () async {
      const tester = HttpAiConnectionTester();
      expect(
        (await tester.test(const AiConnectionRequest(
          provider: ModelProvider.anthropic,
          apiKey: '',
          model: 'claude-opus-5-5',
        ))).outcome,
        AiConnectionOutcome.invalidConfig,
      );
      expect(
        (await tester.test(const AiConnectionRequest(
          provider: ModelProvider.anthropic,
          apiKey: 'sk-test-x',
          model: '',
        ))).outcome,
        AiConnectionOutcome.invalidConfig,
      );
      expect(
        (await tester.test(const AiConnectionRequest(
          provider: ModelProvider.bedrock,
          apiKey: 'sk-test-x',
          model: 'claude-opus-5-5',
        ))).outcome,
        AiConnectionOutcome.invalidConfig,
      );
    });
  });
  group('配 key 引导预设', () {
    test('每个支持的服务商都有模型预设与官方控制台域名', () {
      for (final preset in providerCatalog.where((p) => !p.isCustomEndpoint)) {
        expect(preset.models, isNotEmpty);
        expect(preset.consoleHost, isNotEmpty);
      }
    });
  });
}
