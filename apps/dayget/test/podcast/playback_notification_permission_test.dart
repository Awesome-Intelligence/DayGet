import 'dart:async';

import 'package:dayget/podcast/playback_notification_permission.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// `PlaybackNotificationPermission`（Android 13+ POST_NOTIFICATIONS 通道）：
/// 首次开播只真正请求一次、结果映射、拒绝不崩、缺通道静默降级。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('dayget/notifications');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
  });

  test('首次调用请求原生一次：granted 映射正确；再调复用结果不再请求', () async {
    var calls = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls++;
      expect(call.method, PlaybackNotificationPermission.method);
      return 'granted';
    });
    final permission = PlaybackNotificationPermission();
    expect(
      await permission.ensureOnFirstPlay(),
      PlaybackNotificationPermissionResult.granted,
    );
    expect(
      await permission.ensureOnFirstPlay(),
      PlaybackNotificationPermissionResult.granted,
    );
    expect(calls, 1);
  });

  test('用户拒绝：返回 denied；后续开播不重复请求（不反复弹）', () async {
    var calls = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls++;
      return 'denied';
    });
    final permission = PlaybackNotificationPermission();
    expect(
      await permission.ensureOnFirstPlay(),
      PlaybackNotificationPermissionResult.denied,
    );
    expect(
      await permission.ensureOnFirstPlay(),
      PlaybackNotificationPermissionResult.denied,
    );
    expect(calls, 1);
  });

  test('并发调用共享同一次请求（页面快速点播放不弹两次）', () async {
    final gate = Completer<String?>();
    var calls = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls++;
      return gate.future;
    });
    final permission = PlaybackNotificationPermission();
    final a = permission.ensureOnFirstPlay();
    final b = permission.ensureOnFirstPlay();
    gate.complete('granted');
    expect(
      await a,
      PlaybackNotificationPermissionResult.granted,
    );
    expect(
      await b,
      PlaybackNotificationPermissionResult.granted,
    );
    expect(calls, 1);
  });

  test('缺原生实现（iOS/桌面/测试未注册）：静默返回 unavailable，不抛错', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      throw MissingPluginException();
    });
    final permission = PlaybackNotificationPermission();
    expect(
      await permission.ensureOnFirstPlay(),
      PlaybackNotificationPermissionResult.unavailable,
    );
  });

  test('pending / 未知返回值不当作拒绝（不误弹降级提示）', () async {
    messenger.setMockMethodCallHandler(channel, (call) async => 'pending');
    expect(
      await PlaybackNotificationPermission().ensureOnFirstPlay(),
      PlaybackNotificationPermissionResult.unavailable,
    );
    messenger.setMockMethodCallHandler(channel, (call) async => null);
    expect(
      await PlaybackNotificationPermission().ensureOnFirstPlay(),
      PlaybackNotificationPermissionResult.unavailable,
    );
  });

  test('平台异常：吞掉并返回 unavailable（播放不受影响）', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      throw PlatformException(code: 'boom');
    });
    expect(
      await PlaybackNotificationPermission().ensureOnFirstPlay(),
      PlaybackNotificationPermissionResult.unavailable,
    );
  });
}
