import 'dart:convert';

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:kit/kit.dart' show StorageBackend;
import 'package:kit_agent/kit_agent.dart' show ModelProvider;

import 'ai_config.dart';
import 'ai_connection_tester.dart';
import 'ai_key_store.dart';

/// 把 API Key 变成可展示的掩码：只露首尾少量字符，短串全掩码。
String maskApiKey(String key) {
  final k = key.trim();
  if (k.isEmpty) return '';
  if (k.length <= 8) return '••••••••';
  return '${k.substring(0, 3)}…${k.substring(k.length - 4)}';
}

/// 设置页 AI 配置控制器：持有服务商/模型（普通配置存储）与 API Key
/// （安全存储），对外只暴露掩码；变更后通知入口重建 runtime。
class AiConfigController extends ChangeNotifier {
  AiConfigController({
    required StorageBackend configBackend,
    required AiKeyStore keyStorage,
    required AiConnectionTester connectionTester,
  }) : _configStore = configBackend,
       _keyStore = keyStorage,
       _tester = connectionTester;

  final StorageBackend _configStore;
  final AiKeyStore _keyStore;
  final AiConnectionTester _tester;

  AiConfig _config = const AiConfig();
  String _apiKey = '';
  bool _loaded = false;
  bool _testing = false;
  bool _disposed = false;
  Future<void>? _loading;

  AiConfig get config => _config;
  bool get loaded => _loaded;
  bool get hasKey => _apiKey.isNotEmpty;
  bool get testing => _testing;
  String get maskedKey => maskApiKey(_apiKey);

  /// 仅供运行时取 key，绝不用于界面展示 / 日志。
  String get apiKeyForRuntime => _apiKey;

  /// 配置是否完整（有 key 且模型非空）。
  bool get isComplete => _apiKey.isNotEmpty && _config.model.trim().isNotEmpty;

  /// 读配置 + 读安全存储里的 key（幂等）。
  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    try {
      final raw = await _configStore.read();
      if (raw != null && raw.isNotEmpty) {
        _config = AiConfig.fromJson(jsonDecode(raw));
      }
    } catch (_) {
      // 配置读坏按默认。
    }
    try {
      final key = (await _keyStore.readKey()).trim();
      if (key.isNotEmpty) _apiKey = key;
    } catch (_) {
      // 安全存储不可用按未配置降级。
    }
    _loaded = true;
    _notify();
  }

  Future<void> _saveConfig() async {
    try {
      await _configStore.write(jsonEncode(_config.toJson()));
    } catch (_) {
      // 配置落盘失败不拦本次会话；下次变更再试。
    }
  }

  /// 切换服务商：模型重置为该服务商默认值（无默认值则待用户选择）。
  Future<void> setProvider(ModelProvider provider) async {
    if (!supportedAiProviders.contains(provider)) return;
    if (provider == _config.provider) return;
    _config = AiConfig(provider: provider, model: defaultAiModelFor(provider));
    await _saveConfig();
    _notify();
  }

  Future<void> setModel(String model) async {
    final trimmed = model.trim();
    if (trimmed.isEmpty || trimmed == _config.model) return;
    _config = _config.copyWith(model: trimmed);
    await _saveConfig();
    _notify();
  }

  /// 保存 API Key 到安全存储；成功后只留在内存与掩码展示。
  Future<bool> saveKey(String rawKey) async {
    final key = rawKey.trim();
    if (key.isEmpty) return false;
    var ok = false;
    try {
      ok = await _keyStore.writeKey(key);
    } catch (_) {
      ok = false;
    }
    if (!ok) return false;
    _apiKey = key;
    _notify();
    return true;
  }

  Future<void> clearKey() async {
    try {
      await _keyStore.clearKey();
    } catch (_) {
      // 清不掉也把内存态清空，UI 回到未配置。
    }
    _apiKey = '';
    _notify();
  }

  /// 用当前已保存配置发最小请求验证（测试中注入 fake 实现）。
  Future<AiConnectionResult> testConnection() async {
    if (_testing) {
      return const AiConnectionResult(AiConnectionOutcome.invalidConfig);
    }
    _testing = true;
    _notify();
    try {
      return await _tester.test(
        AiConnectionRequest(
          provider: _config.provider,
          apiKey: _apiKey,
          model: _config.model,
        ),
      );
    } catch (_) {
      return const AiConnectionResult(AiConnectionOutcome.network);
    } finally {
      _testing = false;
      _notify();
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
