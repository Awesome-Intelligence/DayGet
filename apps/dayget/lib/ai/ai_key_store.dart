import 'package:flutter/services.dart';

/// API Key 的安全存储通道。
///
/// 底座 kit / kit-agent 目前只有普通文件 / 内存 `StorageBackend`，没有安全存储
/// 能力（已登记底座诉求）。按规则 app 层用平台原生安全存储实现：
/// - iOS：Keychain（`SecItemAdd/Copy/Update/Delete`，`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`）；
/// - Android：AndroidKeyStore 里的不可导出 AES 密钥做 AES/GCM 加密，
///   密文 + IV 存 app 私有 SharedPreferences（绝不明文落普通文件）。
///
/// 自动化测试注入 [MemoryAiKeyStore]，不打平台通道。
abstract class AiKeyStore {
  /// 旧版单槽 key 的槽位名（迁移用）：历史版本所有服务商共用一个槽，
  /// 切换服务商会把旧 key 带过去。迁移时绑定到迁移前的服务商后清除。
  static const String legacySlot = '';

  /// 读出某槽位已保存的 key；没有返回空串；平台不可用也不抛错（按未配置降级）。
  /// [slot] 按服务商分槽（如 `anthropic` / `openai` / `gemini`），
  /// [legacySlot] 读旧版单槽。
  Future<String> readKey(String slot);

  /// 写入某槽位的 key；成功返回 true。
  Future<bool> writeKey(String slot, String key);

  /// 清除某槽位的 key（不存在也算成功）。
  Future<void> clearKey(String slot);
}

/// 平台原生通道实现（方法名 `dayget/secure_store`，见 AppDelegate.swift /
/// MainActivity.kt 的同名实现）。
class MethodChannelAiKeyStore implements AiKeyStore {
  const MethodChannelAiKeyStore([
    this._channel = const MethodChannel('dayget/secure_store'),
  ]);

  final MethodChannel _channel;

  @override
  Future<String> readKey(String slot) async {
    try {
      final value = await _channel.invokeMethod<String>('readKey', {
        'slot': slot,
      });
      return (value ?? '').trim();
    } on MissingPluginException {
      return '';
    } on PlatformException {
      return '';
    }
  }

  @override
  Future<bool> writeKey(String slot, String key) async {
    try {
      await _channel.invokeMethod<void>('writeKey', {
        'slot': slot,
        'value': key,
      });
      return true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<void> clearKey(String slot) async {
    try {
      await _channel.invokeMethod<void>('clearKey', {'slot': slot});
    } on MissingPluginException {
      // 没有原生通道（测试 / 桌面）时没有可清的持久化内容。
    } on PlatformException {
      // 清不掉也不拦 UI；状态按内存清空处理。
    }
  }
}

/// 测试 / 注入用内存实现。
class MemoryAiKeyStore implements AiKeyStore {
  /// [initialKey] 模拟旧版单槽里已保存的 key（迁移路径测试用）；
  /// [initialKeys] 按槽位预置。
  MemoryAiKeyStore({
    String? initialKey,
    Map<String, String>? initialKeys,
    this.failWrites = false,
  }) : _values = <String, String>{
         if (initialKey != null) AiKeyStore.legacySlot: initialKey,
         ...?initialKeys,
       };

  final Map<String, String> _values;
  bool failWrites;
  int writeCalls = 0;
  int readCalls = 0;
  int clearCalls = 0;

  /// 某槽位当前值（测试断言用）。
  String? valueFor(String slot) => _values[slot];

  @override
  Future<String> readKey(String slot) async {
    readCalls++;
    return _values[slot] ?? '';
  }

  @override
  Future<bool> writeKey(String slot, String key) async {
    writeCalls++;
    if (failWrites) return false;
    _values[slot] = key;
    return true;
  }

  @override
  Future<void> clearKey(String slot) async {
    clearCalls++;
    _values.remove(slot);
  }
}
