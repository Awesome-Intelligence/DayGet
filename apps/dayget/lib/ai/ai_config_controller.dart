import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:kit/kit.dart' show StorageBackend;
import 'package:kit_agent/kit_agent.dart' as agent
    show
        AiConnectionTestRequest,
        AiConnectionTestResult,
        AiConnectionTestStatus,
        AiConnectionTester,
        AiProviderSelection,
        AiProviderSettingsController,
        SecureKeyStore;
import 'package:kit_agent/kit_agent.dart'
    show ProviderPreset, providerCatalog, providerPresetById;

import 'ai_config.dart';
import 'ai_connection_tester.dart';
import 'ai_key_store.dart';

/// 设置页 AI 配置控制器 —— DayGet 侧薄封装：底层全部交给底座
/// [agent.AiProviderSettingsController]（服务商 / 模型 / 自定义端点 / 安全存储
/// Key 分槽 / 连接测试 / 可用状态），DayGet 只保留：
/// - 持久化格式转换（旧 `AiConfig` JSON ↔ 底座 `AiProviderSelection` JSON，旧用户
///   配置无缝迁移、落盘格式保持兼容）；
/// - 安全存储槽位映射（底座 `ai_provider.<id>.api_key` → DayGet 原生通道槽位 `<id>`，
///   保留旧版单槽 key 迁移绑定到当前配置服务商）；
/// - 连接测试结果分类映射到底座 tester + 旧 `AiConnectionResult`；
/// - 供现有调用方（app.dart / 对话页顶栏模型快切 / 测试）使用的轻量 getter。
class AiConfigController extends ChangeNotifier {
  AiConfigController({
    required StorageBackend configBackend,
    required AiKeyStore keyStorage,
    required AiConnectionTester connectionTester,
  }) : _configStore = configBackend,
       _keyStore = keyStorage,
       _tester = connectionTester {
    _keyAdapter = _DayGetSecureKeyStore(_keyStore);
    _base = agent.AiProviderSettingsController(
      keyStore: _keyAdapter,
      readConfig: _readConfig,
      writeConfig: _writeConfig,
      connectionTester: _ConnectionTesterAdapter(_tester),
    );
    _keyAdapter.currentProviderId = () => _base.preset.id;
    _base.addListener(_notify);
  }

  final StorageBackend _configStore;
  final AiKeyStore _keyStore;
  final AiConnectionTester _tester;
  late final _DayGetSecureKeyStore _keyAdapter;
  late final agent.AiProviderSettingsController _base;
  bool _disposed = false;

  /// 底座多供应商设置控制器（设置页 [AiProviderSettingsPanel] 直接消费它）。
  agent.AiProviderSettingsController get providerController => _base;

  /// 当前生效配置（旧 `AiConfig` 视图，供运行时构造 / 顶栏模型快切 / 同意门使用）。
  AiConfig get config => AiConfig(
    presetId: _base.preset.id,
    model: _base.effectiveModelId,
    baseUrl: _base.isCustomEndpoint
        ? _base.selection.customBaseUrl.trim()
        : '',
  );

  bool get loaded => _readyDone;
  bool _readyDone = false;

  bool get hasKey => _base.hasCurrentKey;
  bool get testing => _base.isTesting;
  String get maskedKey => _base.maskedCurrentKey;

  /// 仅供运行时取 key，绝不用于界面展示 / 日志。
  String get apiKeyForRuntime => _base.apiKeyFor(_base.preset.id);

  /// 配置是否完整（沿用 DayGet 口径：有 key 且模型非空，自定义端点还需 baseUrl）。
  bool get isComplete => _base.hasCurrentKey && config.isComplete;

  /// 读配置 + 读安全存储里的 key（幂等；底座构造时已开始加载）。
  Future<void> load() async {
    try {
      await _base.ready;
    } finally {
      _readyDone = true;
    }
  }

  // ── 旧 AiConfig JSON ↔ 底座 AiProviderSelection JSON ────────────────────

  Future<String?> _readConfig() async {
    try {
      final raw = await _configStore.read();
      if (raw == null || raw.trim().isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      if (decoded.containsKey('providerId')) return raw;
      // 旧格式 {preset, provider, model, baseUrl} → 底座格式；读到时顺手迁移落盘。
      var presetId = 'anthropic';
      final rawPreset = decoded['preset'];
      final rawProvider = decoded['provider'];
      if (rawPreset is String && providerPresetById(rawPreset) != null) {
        presetId = rawPreset;
      } else if (rawProvider is String &&
          providerPresetById(rawProvider) != null) {
        presetId = rawProvider;
      }
      final preset = providerPresetById(presetId)!;
      final rawModel = decoded['model'];
      final model = rawModel is String ? rawModel.trim() : '';
      final rawBaseUrl = decoded['baseUrl'];
      final baseUrl = rawBaseUrl is String ? rawBaseUrl.trim() : '';
      final migrated = jsonEncode(
        preset.isCustomEndpoint
            ? {
                'providerId': presetId,
                'modelId': '',
                'customBaseUrl': baseUrl,
                'customModelId': model,
              }
            : {
                'providerId': presetId,
                'modelId': model.isEmpty ? preset.defaultModel : model,
                'customBaseUrl': '',
                'customModelId': '',
              },
      );
      try {
        await _configStore.write(migrated);
      } catch (_) {
        // 迁移落盘失败不拦本次会话；下次变更再写。
      }
      return migrated;
    } catch (_) {
      return null;
    }
  }

  Future<void> _writeConfig(String? content) async {
    if (content == null) return;
    final selection = agent.AiProviderSelection.fromJson(jsonDecode(content));
    final preset =
        providerPresetById(selection.providerId) ?? providerCatalog.first;
    final config = preset.isCustomEndpoint
        ? AiConfig(
            presetId: preset.id,
            model: selection.customModelId.trim(),
            baseUrl: selection.customBaseUrl.trim(),
          )
        : AiConfig(
            presetId: preset.id,
            model: selection.modelId.trim().isEmpty
                ? preset.defaultModel
                : selection.modelId.trim(),
          );
    try {
      await _configStore.write(jsonEncode(config.toJson()));
    } catch (_) {
      // 配置落盘失败不拦本次会话；下次变更再试。
    }
  }

  // ── 变更动作 ────────────────────────────────────────────────────────────

  /// 切换服务商：模型重置为该服务商默认值，key 按服务商分槽（绝不沿用上一家）。
  Future<void> setPreset(ProviderPreset preset) async {
    _base.selectProvider(preset.id);
    await _base.flush();
  }

  Future<void> setBaseUrl(String baseUrl) async {
    final trimmed = baseUrl.trim();
    if (trimmed == config.baseUrl) return;
    _base.setCustomBaseUrl(trimmed);
    await _base.flush();
  }

  Future<void> setModel(String model) async {
    final trimmed = model.trim();
    if (trimmed.isEmpty || trimmed == config.model) return;
    if (_base.isCustomEndpoint) {
      _base.setCustomModelId(trimmed);
    } else if (_base.preset.modelById(trimmed) != null) {
      _base.selectModel(trimmed);
    } else {
      _base.selectCustomModelId(trimmed);
    }
    await _base.flush();
  }

  /// 保存 API Key 到安全存储；成功后只留在内存与掩码展示。
  Future<bool> saveKey(String rawKey) async {
    final key = rawKey.trim();
    if (key.isEmpty) return false;
    try {
      return await _base.saveApiKey(_base.preset.id, key);
    } catch (_) {
      return false;
    }
  }

  Future<void> clearKey() async {
    try {
      await _base.clearApiKey(_base.preset.id);
    } catch (_) {
      // 清不掉也不拦 UI；状态按内存清空处理。
    }
  }

  /// 用当前已保存配置发最小请求验证（测试中注入 fake 实现）。
  Future<AiConnectionResult> testConnection() async {
    if (_base.isTesting) {
      return const AiConnectionResult(AiConnectionOutcome.invalidConfig);
    }
    try {
      final result = await _base.testConnection();
      return _mapTestResult(result);
    } catch (_) {
      return const AiConnectionResult(AiConnectionOutcome.network);
    }
  }

  AiConnectionResult _mapTestResult(agent.AiConnectionTestResult result) {
    return switch (result.status) {
      agent.AiConnectionTestStatus.success =>
        const AiConnectionResult(AiConnectionOutcome.success),
      agent.AiConnectionTestStatus.unauthorized ||
      agent.AiConnectionTestStatus.forbidden =>
        const AiConnectionResult(AiConnectionOutcome.authFailed),
      agent.AiConnectionTestStatus.networkError =>
        const AiConnectionResult(AiConnectionOutcome.network),
      agent.AiConnectionTestStatus.timeout =>
        const AiConnectionResult(AiConnectionOutcome.timeout),
      agent.AiConnectionTestStatus.serverError ||
      agent.AiConnectionTestStatus.rateLimited ||
      agent.AiConnectionTestStatus.requestError ||
      agent.AiConnectionTestStatus.notFound =>
        AiConnectionResult(
          AiConnectionOutcome.serverError,
          statusCode: result.httpStatus,
        ),
      agent.AiConnectionTestStatus.invalidConfiguration ||
      agent.AiConnectionTestStatus.unsupported =>
        const AiConnectionResult(AiConnectionOutcome.invalidConfig),
    };
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _base.removeListener(_notify);
    _base.dispose();
    super.dispose();
  }
}

/// DayGet 原生安全存储 → 底座 [agent.SecureKeyStore] 适配：
/// 底座槽位 `ai_provider.<id>.api_key` 映射回 DayGet 槽位 `<id>`；
/// 读取当前配置服务商槽位为空时，把旧版单槽 key 迁移绑定到该服务商并清除旧槽。
class _DayGetSecureKeyStore implements agent.SecureKeyStore {
  _DayGetSecureKeyStore(this._store);

  final AiKeyStore _store;
  String Function()? currentProviderId;

  static const String _prefix = 'ai_provider.';
  static const String _suffix = '.api_key';

  static String? _providerFor(String slot) {
    if (!slot.startsWith(_prefix) || !slot.endsWith(_suffix)) return null;
    final id = slot.substring(_prefix.length, slot.length - _suffix.length);
    return id.isEmpty ? null : id;
  }

  @override
  Future<String?> read(String key) async {
    final providerId = _providerFor(key);
    if (providerId == null) return null;
    try {
      final value = (await _store.readKey(providerId)).trim();
      if (value.isNotEmpty) return value;
      final current = currentProviderId?.call();
      if (current == providerId) {
        final legacy = (await _store.readKey(AiKeyStore.legacySlot)).trim();
        if (legacy.isNotEmpty) {
          final migrated = await _store.writeKey(providerId, legacy);
          if (migrated) {
            await _store.clearKey(AiKeyStore.legacySlot);
            return legacy;
          }
        }
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(String key, String value) async {
    final providerId = _providerFor(key);
    if (providerId == null) {
      throw StateError('Unknown secure key slot: $key');
    }
    final ok = await _store.writeKey(providerId, value);
    if (!ok) throw StateError('Secure key store write failed');
  }

  @override
  Future<void> delete(String key) async {
    final providerId = _providerFor(key);
    if (providerId == null) return;
    await _store.clearKey(providerId);
  }
}

/// DayGet 连接测试器 → 底座 [agent.AiConnectionTester] 适配：
/// 让设置页底座面板（测试按钮 / 状态行）继续使用 DayGet 注入的 tester。
class _ConnectionTesterAdapter implements agent.AiConnectionTester {
  const _ConnectionTesterAdapter(this.inner);

  final AiConnectionTester inner;

  @override
  Future<agent.AiConnectionTestResult> test(
    agent.AiConnectionTestRequest request,
  ) async {
    final result = await inner.test(
      AiConnectionRequest(
        provider: request.protocol,
        baseUrl: request.baseUrl,
        apiKey: request.apiKey,
        model: request.model,
      ),
    );
    final status = switch (result.outcome) {
      AiConnectionOutcome.success => agent.AiConnectionTestStatus.success,
      AiConnectionOutcome.authFailed =>
        agent.AiConnectionTestStatus.unauthorized,
      AiConnectionOutcome.network => agent.AiConnectionTestStatus.networkError,
      AiConnectionOutcome.timeout => agent.AiConnectionTestStatus.timeout,
      AiConnectionOutcome.serverError =>
        agent.AiConnectionTestStatus.serverError,
      AiConnectionOutcome.invalidConfig =>
        agent.AiConnectionTestStatus.invalidConfiguration,
    };
    return agent.AiConnectionTestResult(
      status: status,
      httpStatus: result.statusCode,
      providerId: request.providerId,
      model: request.model,
    );
  }
}
