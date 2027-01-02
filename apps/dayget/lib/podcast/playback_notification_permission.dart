import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart';

/// 播客播放通知权限的请求结果（Android 13+ `POST_NOTIFICATIONS`）。
enum PlaybackNotificationPermissionResult {
  /// 已授权（含 Android 12 及以下 / 无需该权限的平台）。
  granted,

  /// 用户拒绝（或此前已拒绝过）：播放照常，只是通知栏 / 锁屏媒体控件不显示。
  denied,

  /// 通道不可用（iOS / 桌面端 / 测试未注册原生实现）：静默忽略。
  unavailable,
}

/// 首次开播时的通知权限请求（原生通道 `dayget/notifications`）。
///
/// - 只有第一次开播（[ensureOnFirstPlay] 首次调用）才真正向原生请求一次；
///   同一实例后续调用直接复用首次结果，不会再弹系统授权框；
/// - 原生侧另持久化「已问过」标记，被拒后跨启动也不再反复弹；已授权时每次
///   只查 `checkSelfPermission`；
/// - 拒绝不阻断播放：页面只弹一次降级提示（通知栏 / 锁屏媒体控件不可用）。
class PlaybackNotificationPermission {
  PlaybackNotificationPermission({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('dayget/notifications');

  static const String method = 'ensureNotificationPermission';

  final MethodChannel _channel;
  Future<PlaybackNotificationPermissionResult>? _firstRequest;

  /// 首次开播时调用；幂等（只真正请求一次）。
  Future<PlaybackNotificationPermissionResult> ensureOnFirstPlay() =>
      _firstRequest ??= _ensure();

  Future<PlaybackNotificationPermissionResult> _ensure() async {
    try {
      final raw = await _channel.invokeMethod<String>(method);
      return switch (raw) {
        'granted' => PlaybackNotificationPermissionResult.granted,
        'denied' => PlaybackNotificationPermissionResult.denied,
        // 'pending'（已有一次请求在等结果）或未知值不当作拒绝（不误弹提示）。
        _ => PlaybackNotificationPermissionResult.unavailable,
      };
    } on MissingPluginException {
      // 非 Android（iOS / 桌面 / 测试）没有该通道实现：无需权限。
      return PlaybackNotificationPermissionResult.unavailable;
    } catch (e) {
      debugPrint('[dayget-podcast] notification permission request failed: $e');
      return PlaybackNotificationPermissionResult.unavailable;
    }
  }
}
