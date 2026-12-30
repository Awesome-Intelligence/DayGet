import 'dart:io' show Platform;

import 'package:dayget/ai/ai_config_controller.dart';
import 'package:dayget/ai/ai_connection_tester.dart';
import 'package:dayget/ai/ai_key_store.dart';
import 'package:dayget/app.dart';
import 'package:dayget/chat/dayget_storage.dart';
import 'package:dayget/chat/document_picker.dart';
import 'package:dayget/pages/settings_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart' show AppLanguage, AppSettings, MemoryStorageBackend;
import 'package:kit_agent/kit_agent.dart'
    show AiAvailabilityController, AiConsentController;
import 'package:material_ui/material_ui.dart';

/// 桌面端（macOS / Windows / Linux）没有原生 `dayget/secure_store` 与
/// `dayget/document` 通道：必须优雅降级不崩、不明文落盘。
void main() {
  test('桌面无原生通道：安全存储读写/清除不抛错并按未配置降级', () async {
    const store = MethodChannelAiKeyStore();
    expect(await store.readKey('anthropic'), isEmpty);
    expect(await store.writeKey('anthropic', 'sk-fake-should-not-persist'), isFalse);
    await store.clearKey('anthropic');
  });

  test('桌面无原生通道：文件选择抛 DocumentPickerUnavailable（由对话页提示）', () async {
    const picker = MethodChannelDocumentPicker();
    await expectLater(picker.pick(), throwsA(isA<DocumentPickerUnavailable>()));
  });

  testWidgets('macOS 已接 Keychain：设置页不展示「安全存储未接入」提示，也不回显明文', (tester) async {
    if (!(Platform.isMacOS || Platform.isWindows || Platform.isLinux)) return;
    await tester.pumpWidget(
      DayGetApp(initialRoute: 'settings', storage: DayGetStorage.memory()),
    );
    await tester.pumpAndSettle();
    // macOS 走原生 Keychain 通道（MainFlutterWindow.swift）；仅 Windows/Linux 降级。
    expect(
      find.textContaining('桌面端安全存储'),
      Platform.isMacOS ? findsNothing : findsOneWidget,
    );
    expect(find.textContaining('sk-'), findsNothing);
  });

  testWidgets('降级平台设置页可明示安全存储未接入（key 仅会话内存）', (tester) async {
    final settings = ValueNotifier(
      const AppSettings(language: AppLanguage.chinese),
    );
    final aiConfig = AiConfigController(
      configBackend: MemoryStorageBackend(),
      keyStorage: MemoryAiKeyStore(),
      connectionTester: const HttpAiConnectionTester(),
    );
    final consent = AiConsentController(
      read: () async => null,
      write: (_) async {},
    );
    final availability = AiAvailabilityController(consent: consent);
    addTearDown(settings.dispose);
    addTearDown(aiConfig.dispose);
    addTearDown(availability.dispose);
    addTearDown(consent.dispose);
    await tester.pumpWidget(
      DayGetAppShell(
        title: 'DayGet',
        settings: settings,
        initialRoute: 'settings',
        aiConfig: aiConfig,
        consent: consent,
        availability: availability,
        desktopKeyStorageNotice: true,
        storageMemoryNotice: false,
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.textContaining('桌面端安全存储'),
      200,
      scrollable: find
          .descendant(
            of: find.byType(SettingsPage),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.textContaining('桌面端安全存储'), findsOneWidget);
  });
}
