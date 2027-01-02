import 'dart:io';

import 'package:dayget/app.dart';
import 'package:dayget/chat/document_import.dart';
import 'package:dayget/chat/document_picker.dart';
import 'package:dayget/chat/dayget_storage.dart';
import 'package:dayget/i18n/dayget_strings.dart';
import 'package:dayget/pages/chat_page.dart';
import 'package:dayget/pages/home_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart'
    show JsonCodec, MemoryEntityStore, MemoryStorageBackend;
import 'package:kit/kit_ui.dart'
    show AnswerChip, ComposerField, Header, KitSidebar;
import 'package:kit_agent/kit_agent.dart';
import 'package:material_ui/material_ui.dart';

import 'annotation_test_support.dart';

class _CountingPicker implements DocumentPicker {
  int calls = 0;

  @override
  Future<PickedDocument?> pick() async {
    calls++;
    return null;
  }
}

Future<void> _phone(WidgetTester tester, {double w = 390, double h = 844}) async {
  tester.view.physicalSize = Size(w * 3, h * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

void main() {
  test('DayGet lib 静态去重断言：raw IconButton / InputChip / showModalBottomSheet / 长按删除 sheet / 批问生词为零', () {
    final files = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList();
    expect(files, isNotEmpty);
    final rawIconButton = RegExp(r'(?<![A-Za-z_])IconButton\s*\(');
    final rawInputChip = RegExp(r'(?<![A-Za-z_])InputChip\s*\(');
    final rawDismissible = RegExp(r'(?<![A-Za-z_])Dismissible\s*\(');
    for (final file in files) {
      final src = file.readAsStringSync();
      expect(
        rawIconButton.hasMatch(src),
        isFalse,
        reason: '${file.path} 仍有 raw IconButton，应改接底座 KitIconButton',
      );
      expect(
        rawInputChip.hasMatch(src),
        isFalse,
        reason: '${file.path} 仍有 Material InputChip，应改接底座 KitRemovableChip',
      );
      expect(
        src.contains('showModalBottomSheet'),
        isFalse,
        reason: '${file.path} 仍有 raw showModalBottomSheet，应改接底座 KitBottomSheet',
      );
      expect(
        src.contains('ui:allow-raw'),
        isFalse,
        reason: '${file.path} 仍有 ui:allow-raw 豁免',
      );
      expect(
        rawDismissible.hasMatch(src),
        isFalse,
        reason: '${file.path} 仍有 raw Dismissible，应改接底座 KitSwipeDelete',
      );
      expect(
        src.contains('list-longpress-') || src.contains('_showCardActions'),
        isFalse,
        reason: '${file.path} 仍有标注清单长按删除 sheet 残留',
      );
      expect(
        src.contains('batchAskButton'),
        isFalse,
        reason: '${file.path} 仍有旧入口 getter batchAskButton，应为 batchAskTogether(count)',
      );
    }
    // 四语言用户可见文案里「批问」生词清零（注释里作为内部命名可留）。
    final i18nFiles = Directory('lib/i18n')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'));
    for (final file in i18nFiles) {
      final visible = file
          .readAsLinesSync()
          .where((line) => !line.trimLeft().startsWith('//'))
          .map((line) => line.replaceAll(RegExp(r'//.*$'), ''))
          .join('\n');
      expect(
        visible.contains('批问'),
        isFalse,
        reason: '${file.path} 用户可见文案仍有「批问」生词',
      );
    }
  });

  testWidgets('空状态：示例恰好一个、下方三个 AnswerChip 问题 chip 同屏且不挡输入框（含小屏/键盘）', (
    tester,
  ) async {
    await _phone(tester);
    await tester.pumpWidget(const DayGetApp(initialRoute: 'chat'));
    await tester.pumpAndSettle();
    final demoStrip = find.byKey(const ValueKey('ask-demo-strip'));
    expect(demoStrip, findsOneWidget);
    expect(find.byType(AnswerChip), findsNWidgets(3));
    expect(
      find.descendant(of: demoStrip, matching: find.byType(AnswerChip)),
      findsNothing,
      reason: '问题 chip 在示例下方，不是示例本身/不塞进示例条',
    );
    final demoBottom = tester.getBottomLeft(demoStrip).dy;
    for (var i = 0; i < 3; i++) {
      final chip = find.byKey(ValueKey('preset-chip-$i'));
      expect(chip, findsOneWidget);
      expect(tester.getTopLeft(chip).dy, greaterThanOrEqualTo(demoBottom - 0.5));
    }
    // 同屏：三个 chip 与输入框都在首屏内、互不重叠。
    final attach = tester.getRect(
      find.byKey(const ValueKey('composer-attach-button')),
    );
    final lastChip = tester.getRect(find.byKey(const ValueKey('preset-chip-2')));
    expect(attach.bottom, lessThanOrEqualTo(844));
    expect(lastChip.bottom, lessThanOrEqualTo(attach.top));

    // 小屏 + 键盘弹起：输入框仍完整可见且不被 chip 遮挡（空态区域可滚动）。
    await _phone(tester, w: 320, h: 568);
    tester.view.viewInsets = const FakeViewPadding(bottom: 240 * 3);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpWidget(
      DayGetApp(key: UniqueKey(), initialRoute: 'chat'),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final smallAttach = tester.getRect(
      find.byKey(const ValueKey('composer-attach-button')),
    );
    expect(smallAttach.bottom, lessThanOrEqualTo(568 - 240 + 0.5));
    expect(smallAttach.top, greaterThanOrEqualTo(0));
    // 空态滚动区可滚到第三个 chip，且输入框位置不被遮挡。
    await tester.ensureVisible(find.byKey(const ValueKey('preset-chip-2')));
    await tester.pumpAndSettle();
    final afterAttach = tester.getRect(
      find.byKey(const ValueKey('composer-attach-button')),
    );
    expect(afterAttach.bottom, lessThanOrEqualTo(568 - 240 + 0.5));
  });

  testWidgets('导入入口恰一个：对话页输入框附件钮；侧栏无导入行/图标', (tester) async {
    await _phone(tester);
    final picker = _CountingPicker();
    await tester.pumpWidget(
      DayGetApp(initialRoute: 'chat', documentPicker: picker),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('composer-attach-button')), findsOneWidget);
    expect(find.byTooltip('导入文件'), findsOneWidget);
    expect(find.byKey(const ValueKey('sidebar-import-row')), findsNothing);
    expect(
      find.descendant(
        of: find.byType(KitSidebar),
        matching: find.byTooltip('导入文件'),
      ),
      findsNothing,
    );
    await tester.tap(find.byKey(const ValueKey('composer-attach-button')));
    await tester.pumpAndSettle();
    expect(picker.calls, 1);
  });

  testWidgets('新建对话入口：首页主按钮 + 侧栏新建各一；对话页头无新建钮', (tester) async {
    await _phone(tester);
    await tester.pumpWidget(const DayGetApp());
    await tester.pumpAndSettle();
    expect(find.byType(HomePage), findsOneWidget);
    expect(find.byKey(const ValueKey('home-new-chat')), findsOneWidget);
    await tester.tap(find.byTooltip('侧边栏'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('kit_sidebar_bottom_new')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('kit_sidebar_bottom_new')));
    await tester.pumpAndSettle();
    expect(find.byType(ChatPage), findsOneWidget);
    expect(
      find.byKey(const ValueKey('chat-new-conversation-button')),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byType(Header),
        matching: find.byTooltip('新建对话'),
      ),
      findsNothing,
    );
  });

  testWidgets('对话页发送/停止恰一个且都在 ComposerField 框内', (tester) async {
    final consent = MemoryStorageBackend();
    await consent.write('{"aiConsentGiven.anthropic":true}');
    final runtime = FakeAgentRuntime(
      replies: [const FakeReply.text('流式回答内容', chunkSize: 100)],
      chunkDelay: const Duration(milliseconds: 200),
    );
    await tester.pumpWidget(
      DayGetApp(
        initialRoute: 'chat',
        storage: DayGetStorage(
          chatMessages: MemoryEntityStore(const JsonCodec()),
          aiConsent: consent,
        ),
        agentRuntime: runtime,
      ),
    );
    await tester.pumpAndSettle();
    final composer = find.byType(ComposerField);
    final send = find.byKey(const ValueKey('composer-send-button'));
    final stop = find.byKey(const ValueKey('stop-generating-button'));
    await tester.enterText(find.byType(TextField), '你好');
    await tester.pump();
    expect(send, findsOneWidget);
    expect(stop, findsNothing);
    expect(
      find.descendant(of: composer, matching: send),
      findsOneWidget,
      reason: '发送钮必须在输入框内',
    );

    await tester.tap(find.byTooltip('发送'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));
    expect(stop, findsOneWidget);
    expect(send, findsNothing);
    expect(
      find.descendant(of: composer, matching: stop),
      findsOneWidget,
      reason: '停止钮与发送钮同位、都在输入框内',
    );
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('流式回答内容'), findsOneWidget);
  });

  testWidgets('批问入口：「一起问这N个」N 随待问数实时变化、无计数 chip、无「批问」文案', (
    tester,
  ) async {
    final store = await seedStore();
    await pumpSeeded(tester, store: store);
    final s = DayGetStrings.chinese;
    final ask = find.byKey(const ValueKey('batch-ask-m1'));
    expect(ask, findsOneWidget);
    expect(
      find.descendant(of: ask, matching: find.text(s.batchAskTogether(2))),
      findsOneWidget,
      reason: '初始 2 个待问问题 → 一起问这2个',
    );
    expect(find.textContaining('批问'), findsNothing);

    // 删掉 a2 那条带问题的标注 → 待问数变 1，入口文案实时变为「一起问这1个」。
    await tester.tap(find.byKey(const ValueKey('annotation-badge-a2')));
    await tester.pumpAndSettle();
    await deleteViaMenu(tester, 'a2');
    expect(
      find.descendant(of: ask, matching: find.text(s.batchAskTogether(1))),
      findsOneWidget,
    );
    expect(find.text(s.batchAskTogether(2)), findsNothing);
    expect(find.textContaining('批问'), findsNothing);
    expect(find.textContaining(RegExp(r'批问\s*\d')), findsNothing);
  });
}
