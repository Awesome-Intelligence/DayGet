import 'dart:io' show Platform;

import 'package:dayget/ai/ai_key_store.dart';
import 'package:dayget/app.dart';
import 'package:dayget/chat/dayget_storage.dart';
import 'package:dayget/chat/document_picker.dart';
import 'package:flutter_test/flutter_test.dart';

/// 桌面端（macOS / Windows / Linux）没有原生 `dayget/secure_store` 与
/// `dayget/document` 通道：必须优雅降级不崩、不明文落盘。
void main() {
  test('桌面无原生通道：安全存储读写/清除不抛错并按未配置降级', () async {
    const store = MethodChannelAiKeyStore();
    expect(await store.readKey('anthropic'), isEmpty);
    expect(await store.writeKey('sk-fake-should-not-persist'), isFalse);
    await store.clearKey('anthropic');
  });

  test('桌面无原生通道：文件选择抛 DocumentPickerUnavailable（由对话页提示）', () async {
    const picker = MethodChannelDocumentPicker();
    await expectLater(picker.pick(), throwsA(isA<DocumentPickerUnavailable>()));
  });

  testWidgets('桌面端设置页明示安全存储未接入（key 仅会话内存）', (tester) async {
    if (!(Platform.isMacOS || Platform.isWindows || Platform.isLinux)) return;
    await tester.pumpWidget(
      DayGetApp(initialRoute: 'settings', storage: DayGetStorage.memory()),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('桌面端安全存储'), findsOneWidget);
    // 桌面降级只存会话内存：不写任何文件、不展示明文。
    expect(find.textContaining('sk-'), findsNothing);
  });
}
