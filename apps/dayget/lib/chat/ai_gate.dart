import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:kit/kit.dart' show StorageBackend;
import 'package:kit_agent/kit_agent.dart';

/// `AIConsentGate` 的同步读写 → 异步单文件存储适配。
///
/// `AIConsentGate`（kit-agent）只接受同步回调且不碰平台 API；这里启动时把
/// 单文件读进内存缓存，之后同步读，写入排队落盘（失败静默：同意记录丢一次
/// 最多下次再问一遍，不能把对话弄崩）。
class PersistedConsentStore {
  PersistedConsentStore(this._backend);

  final StorageBackend _backend;
  final Map<String, bool> _values = <String, bool>{};
  Future<void>? _loaded;
  Future<void> _pending = Future<void>.value();

  /// 读盘；重复调用只读一次，坏文件当「没同意过」。
  Future<void> load() => _loaded ??= _load();

  Future<void> _load() async {
    try {
      final raw = await _backend.read();
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      for (final entry in decoded.entries) {
        if (entry.value is bool) {
          // 读盘前内存里已有写入时以内存为准，避免慢读盘把刚改的开关盖回去。
          _values.putIfAbsent('${entry.key}', () => entry.value as bool);
        }
      }
    } catch (_) {
      // 坏文件 = 没有同意记录：下次用 AI 前会重新征求。
    }
  }

  bool? read(String key) => _values[key];

  void write(String key, bool value) {
    _values[key] = value;
    final payload = jsonEncode(_values);
    _pending = _pending.then((_) async {
      try {
        await _backend.write(payload);
      } catch (_) {
        // 落盘失败不拦业务。
      }
    });
  }

  /// 等已排队的写入完成（测试用）。
  Future<void> flush() => _pending;
}

/// DayGet 的 AI 同意门接线：加载落盘记录 + 转发同意/拒绝。
///
/// 复用 kit-agent 的 `AIConsentGate` 状态机；同一份落盘文件还记着用户的
/// AI 总开关（`aiDisabled`），供 [DayGetAiAvailability] 作为 `userDisabled` 信号。
class DayGetAiConsentController extends ChangeNotifier {
  DayGetAiConsentController(StorageBackend backend)
      : _store = PersistedConsentStore(backend) {
    gate = AIConsentGate(read: _store.read, write: _store.write);
    unawaited(_loadAndNotify());
  }

  final PersistedConsentStore _store;
  late final AIConsentGate gate;
  bool _disposed = false;

  static const String disabledKey = 'aiDisabled';

  /// 用户是否在设置里关闭了 AI 功能。
  bool get userDisabled => _store.read(disabledKey) == true;

  /// 切换 AI 总开关（true = 关闭）。
  void setUserDisabled(bool disabled) {
    _store.write(disabledKey, disabled);
    _notify();
  }

  /// 读盘后征求同意：已同意直接 true；未同意时由 UI 弹窗，返回用户选择。
  Future<bool> ensureConsent() async {
    await _store.load();
    final result = await gate.ensureConsent();
    _notify();
    return result;
  }

  /// 用户响应同意弹窗（落盘 + 通知可用性状态刷新）。
  void resolve(bool agreed) {
    gate.resolve(agreed);
    _notify();
  }

  /// 撤销同意（设置页关闭 AI 功能时调用）。
  void revoke() {
    gate.revoke();
    _notify();
  }

  bool get hasConsented => gate.hasConsented;

  Future<void> load() async {
    await _store.load();
    _notify();
  }

  Future<void> flush() => _store.flush();

  Future<void> _loadAndNotify() async {
    await _store.load();
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    gate.dispose();
    super.dispose();
  }
}

/// DayGet 的 AI 可用性接线：所有 AI 入口只读 [current]，不各自判断信号。
///
/// 信号来源复用 kit-agent `AiAvailability.evaluate`；地区 / 远程关停 / 设备支持 /
/// 模型就绪目前没有对应产品能力，默认可用，保留 [update] 覆盖。
class DayGetAiAvailability extends ChangeNotifier {
  factory DayGetAiAvailability({
    required DayGetAiConsentController consent,
    bool regionAllowed = true,
    bool remotelyDisabled = false,
    bool deviceSupported = true,
    bool modelReady = true,
    bool configured = false,
  }) =>
      DayGetAiAvailability._(
        consent,
        regionAllowed,
        remotelyDisabled,
        deviceSupported,
        modelReady,
        configured,
      );

  DayGetAiAvailability._(
    this._consent,
    this._regionAllowed,
    this._remotelyDisabled,
    this._deviceSupported,
    this._modelReady,
    this._configured,
  ) {
    _consent.addListener(_onConsentChanged);
  }

  final DayGetAiConsentController _consent;
  bool _regionAllowed;
  bool _remotelyDisabled;
  bool _deviceSupported;
  bool _modelReady;
  bool _configured;
  bool _disposed = false;

  AiAvailabilitySignals get signals => AiAvailabilitySignals(
        regionAllowed: _regionAllowed,
        remotelyDisabled: _remotelyDisabled,
        userDisabled: _consent.userDisabled,
        deviceSupported: _deviceSupported,
        modelReady: _modelReady,
        configured: _configured,
        consented: _consent.hasConsented,
      );

  /// 当前唯一可用性状态。
  AiAvailability get current => AiAvailability.evaluate(signals);

  void update({
    bool? regionAllowed,
    bool? remotelyDisabled,
    bool? deviceSupported,
    bool? modelReady,
    bool? configured,
  }) {
    var changed = false;
    if (regionAllowed != null && regionAllowed != _regionAllowed) {
      _regionAllowed = regionAllowed;
      changed = true;
    }
    if (remotelyDisabled != null && remotelyDisabled != _remotelyDisabled) {
      _remotelyDisabled = remotelyDisabled;
      changed = true;
    }
    if (deviceSupported != null && deviceSupported != _deviceSupported) {
      _deviceSupported = deviceSupported;
      changed = true;
    }
    if (modelReady != null && modelReady != _modelReady) {
      _modelReady = modelReady;
      changed = true;
    }
    if (configured != null && configured != _configured) {
      _configured = configured;
      changed = true;
    }
    if (changed) _notify();
  }

  void _onConsentChanged() => _notify();

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _consent.removeListener(_onConsentChanged);
    super.dispose();
  }
}
