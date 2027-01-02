import 'package:dayget/app.dart';
import 'package:dayget/chat/annotation.dart';
import 'package:dayget/chat/answer_document.dart';
import 'package:dayget/chat/conversation_message.dart';
import 'package:dayget/chat/conversation_repository.dart';
import 'package:dayget/chat/dayget_storage.dart';
import 'package:dayget/chat/detached_annotation.dart';
import 'package:dayget/pages/annotation_list_page.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart'
    show
        JsonCodec,
        MemoryEntityStore,
        MemoryStorageBackend,
        MemoryTtsService,
        TtsService;
import 'package:kit/kit_ui.dart'
    show ConfirmDialog, KitMessageActionBar, PrimaryButton, themedIcon;
import 'package:kit_agent/kit_agent.dart';
import 'package:material_ui/material_ui.dart';

import '../chat/conversation_test_support.dart';

Future<void> saveMsg(
  MemoryEntityStore store, {
  required String id,
  required int seq,
  required MessageRole role,
  required String text,
  List<Annotation> annotations = const [],
  List<AnnotationAnswer> answers = const [],
}) async {
  final document = role == MessageRole.assistant
      ? AnswerDocument.parse(text, messageId: id)
      : AnswerDocument.empty;
  await ConversationRepository(store).save(
    ConversationMessage(
      id: id,
      seq: seq,
      role: role,
      text: text,
      document: document,
      annotations: annotations,
      answers: answers,
      createdAt: DateTime.now(),
    ),
  );
}

/// 两轮对话种子：u1 → a1 → u2 → a2（id 固定便于点操作行）。
Future<MemoryEntityStore> seededTwoTurns() async {
  final store = MemoryEntityStore(const JsonCodec());
  await saveMsg(store, id: 'u1', seq: 1, role: MessageRole.user, text: '原问题');
  await saveMsg(store, id: 'a1', seq: 2, role: MessageRole.assistant, text: '原回答。');
  await saveMsg(store, id: 'u2', seq: 3, role: MessageRole.user, text: '后续问题');
  await saveMsg(store, id: 'a2', seq: 4, role: MessageRole.assistant, text: '后续回答。');
  return store;
}

Future<void> pumpDayGet(
  WidgetTester tester, {
  required MemoryEntityStore store,
  AgentRuntime? runtime,
  TtsService? ttsService,
  String initialRoute = 'chat',
}) async {
  // 高一点的视口：两轮对话 + 操作行 + 编辑态 + 确认弹窗同屏，避免点击落空。
  tester.view.physicalSize = const Size(402, 1400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final consent = MemoryStorageBackend();
  await consent.write('{"aiConsentGiven.anthropic":true}');
  await tester.pumpWidget(
    DayGetApp(
      key: UniqueKey(),
      initialRoute: initialRoute,
      storage: DayGetStorage(chatMessages: store, aiConsent: consent),
      agentRuntime: runtime ?? FakeAgentRuntime(),
      ttsService: ttsService,
    ),
  );
  await tester.pumpAndSettle();
}

/// 点确认弹窗按钮：弹窗关闭后页面等退场动画（320ms）才继续，推进时钟再 settle。
Future<void> tapDialogButton(WidgetTester tester, String label) async {
  await tester.tap(
    find.descendant(
      of: find.byType(ConfirmDialog),
      matching: find.text(label),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pumpAndSettle();
}

/// 页头左侧应保持侧栏入口图标（不能因确认弹窗退场时重建而误判为二级页返回钮）。
void expectSidebarHeader(WidgetTester tester) {
  final button = find.byKey(const ValueKey('dayget_sidebar_button'));
  expect(button, findsOneWidget);
  final ctx = tester.element(button);
  final icon = tester.widget<Icon>(
    find.descendant(of: button, matching: find.byType(Icon)),
  );
  expect(icon.icon, themedIcon(ctx, Icons.view_sidebar_outlined));
}

/// 旧回答（非最新已完成回答）没有常驻操作行：长按气泡非文本区（左侧留白）
/// 唤出底座锚点菜单（复制 / 重新生成 / 朗读）。
Future<void> longPressOldAnswer(WidgetTester tester, String id) async {
  final rect = tester.getRect(find.byKey(ValueKey('msg-$id')));
  await tester.longPressAt(Offset(rect.left + 6, rect.center.dy));
  await tester.pumpAndSettle();
}

Future<void> tapMenuItem(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('操作行：已完成回答显示复制/重新生成/朗读 + 用户提问编辑入口；流式中不显示且保留停止钮', (
    tester,
  ) async {
    final store = MemoryEntityStore(const JsonCodec());
    await saveMsg(store, id: 'u1', seq: 1, role: MessageRole.user, text: '截断测试');
    await saveMsg(store, id: 'a1', seq: 2, role: MessageRole.assistant, text: '已完成回答。');
    final gated = GatedRuntime();
    await pumpDayGet(tester, store: store, runtime: gated);

    // 已完成回答：三个整答动作；用户提问：编辑入口。
    expect(find.byKey(const ValueKey('msg-copy-a1')), findsOneWidget);
    expect(find.byKey(const ValueKey('msg-regenerate-a1')), findsOneWidget);
    expect(find.byKey(const ValueKey('msg-speak-a1')), findsOneWidget);
    expect(find.byKey(const ValueKey('msg-edit-u1')), findsOneWidget);
    // 不做赞踩 / 分享假按钮。
    expect(find.byIcon(Icons.thumb_up_outlined), findsNothing);
    expect(find.byIcon(Icons.thumb_down_outlined), findsNothing);
    expect(find.byIcon(Icons.share_outlined), findsNothing);

    // 发一条新问题进入流式生成：流式中的助手气泡不显示操作行，停止钮仍在。
    await tester.enterText(find.byType(TextField), '流式问题');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.byKey(const ValueKey('stop-generating-button')), findsOneWidget);
    // 流式气泡没有操作行（此时 3 行：旧回答 a1 + 两条用户提问的编辑入口）。
    expect(find.byType(KitMessageActionBar), findsNWidgets(3));
    expect(find.byKey(const ValueKey('msg-copy-a1')), findsOneWidget);

    gated.events.add(const AgentEventText('流式完整回答'));
    gated.events.add(const AgentEventResult('流式完整回答'));
    await gated.events.close();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('stop-generating-button')), findsNothing);
    expect(find.text('流式完整回答'), findsOneWidget);
    final newAnswer = find.ancestor(
      of: find.text('流式完整回答'),
      matching: find.byType(Column),
    );
    expect(newAnswer, findsWidgets);
    // 新回答完成后操作行只在新回答下常驻：旧回答 a1 不再有常驻操作行
    //（共 3 行：新回答 1 + 两条提问编辑入口 2；旧回答改长按唤出）。
    expect(find.byType(KitMessageActionBar), findsNWidgets(3));
    expect(find.byKey(const ValueKey('msg-copy-a1')), findsNothing);
    expect(find.byKey(const ValueKey('msg-speak-a1')), findsNothing);
    expect(find.byTooltip('复制整答'), findsOneWidget);
    // 旧回答长按仍可唤出同样操作。
    await longPressOldAnswer(tester, 'a1');
    expect(find.byKey(const ValueKey('menu-copy-a1')), findsOneWidget);
    expect(find.byKey(const ValueKey('menu-regenerate-a1')), findsOneWidget);
    expect(find.byKey(const ValueKey('menu-speak-a1')), findsOneWidget);
  });

  testWidgets('复制整答：复制 Markdown 原文并给短暂可见反馈（对勾 + 已复制），不弹窗', (tester) async {
    final store = MemoryEntityStore(const JsonCodec());
    const markdown = '**重点** 内容\n\n- 第一点';
    await saveMsg(store, id: 'u1', seq: 1, role: MessageRole.user, text: '问');
    await saveMsg(store, id: 'a1', seq: 2, role: MessageRole.assistant, text: markdown);
    final copied = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            copied.add((call.arguments as Map)['text'] as String);
          }
          return null;
        });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });
    await pumpDayGet(tester, store: store);

    await tester.tap(find.byKey(const ValueKey('msg-copy-a1')));
    await tester.pump();
    expect(copied, [markdown], reason: '复制 Markdown 原文，粘贴保留格式');
    final copyButton = find.byKey(const ValueKey('msg-copy-a1'));
    final copyContext = tester.element(copyButton);
    expect(find.text('已复制'), findsOneWidget, reason: '短暂可见文字反馈');
    expect(
      tester.widget<Icon>(
        find.descendant(of: copyButton, matching: find.byType(Icon)),
      ).icon,
      themedIcon(copyContext, Icons.check),
      reason: '复制成功换成对勾图标',
    );
    expect(find.byType(AlertDialog), findsNothing, reason: '不弹窗打断');

    // 1.6s 后反馈自动消失。
    await tester.pump(const Duration(milliseconds: 1700));
    expect(find.text('已复制'), findsNothing);
    final afterContext = tester.element(copyButton);
    expect(
      tester.widget<Icon>(
        find.descendant(of: copyButton, matching: find.byType(Icon)),
      ).icon,
      themedIcon(afterContext, Icons.content_copy_outlined),
    );
  });

  testWidgets('重新生成最后一条回答：不弹确认直接重生成，旧回答被替换并落盘', (tester) async {
    final store = MemoryEntityStore(const JsonCodec());
    await saveMsg(store, id: 'u1', seq: 1, role: MessageRole.user, text: '原问题');
    await saveMsg(store, id: 'a1', seq: 2, role: MessageRole.assistant, text: '旧回答。');
    final runtime = FakeAgentRuntime(replies: [const FakeReply.text('新回答。')]);
    await pumpDayGet(tester, store: store, runtime: runtime);

    await tester.tap(find.byKey(const ValueKey('msg-regenerate-a1')));
    await tester.pumpAndSettle();
    expect(find.text('重新生成这条回答？'), findsNothing, reason: '最后一条回答直接重生成');
    expect(runtime.inputs, ['原问题']);
    expect(find.text('旧回答。'), findsNothing);
    expect(find.text('新回答。'), findsOneWidget);
    final saved = await ConversationRepository(store).loadAll();
    expect(saved.map((m) => m.text).toList(), ['原问题', '新回答。']);
  });

  testWidgets('重新生成带后续消息：先弹确认明示删除条数，取消不动、确认后截断重答', (tester) async {
    final store = await seededTwoTurns();
    final runtime = FakeAgentRuntime(replies: [const FakeReply.text('新回答。')]);
    await pumpDayGet(tester, store: store, runtime: runtime);

    // 旧回答 a1 无常态行：长按唤出菜单 → 重新生成。
    await longPressOldAnswer(tester, 'a1');
    await tapMenuItem(tester, 'menu-regenerate-a1');
    expect(find.text('重新生成这条回答？'), findsOneWidget);
    expect(
      find.textContaining('2 条'),
      findsOneWidget,
      reason: '明示将删除后续 2 条消息',
    );
    expect(find.textContaining('替换'), findsOneWidget, reason: '明示新回答将替换原回答');
    expect(find.textContaining('不能撤销'), findsOneWidget, reason: '明示不能撤销');
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(runtime.inputs, isEmpty);
    expect(find.text('原回答。'), findsOneWidget);
    expect(find.text('后续回答。'), findsOneWidget);

    await longPressOldAnswer(tester, 'a1');
    await tapMenuItem(tester, 'menu-regenerate-a1');
    await tapDialogButton(tester, '重新生成');
    expect(runtime.inputs, ['原问题']);
    expect(find.text('新回答。'), findsOneWidget);
    expect(find.text('原回答。'), findsNothing);
    expect(find.text('后续问题'), findsNothing);
    expect(find.text('后续回答。'), findsNothing);
    final saved = await ConversationRepository(store).loadAll();
    expect(saved.map((m) => m.text).toList(), ['原问题', '新回答。']);
    expectSidebarHeader(tester);
  });

  testWidgets('编辑提问：原位编辑、取消原样恢复、空内容不可提交、确认后截断重答并落盘', (tester) async {
    final store = await seededTwoTurns();
    final runtime = FakeAgentRuntime(replies: [const FakeReply.text('编辑后回答。')]);
    await pumpDayGet(tester, store: store, runtime: runtime);

    await tester.tap(find.byKey(const ValueKey('msg-edit-u1')));
    await tester.pumpAndSettle();
    final editField = find.byKey(const ValueKey('edit-field-u1'));
    expect(editField, findsOneWidget);
    expect(
      find.descendant(of: editField, matching: find.text('原问题')),
      findsOneWidget,
      reason: '编辑态预填原提问',
    );
    // 主按钮为明确主操作形态 + 文案「改好，重新回答」；编辑态隐藏底部输入区与底栏。
    expect(
      find.descendant(of: editField, matching: find.text('改好，重新回答')),
      findsOneWidget,
    );
    expect(find.byType(PrimaryButton), findsOneWidget);
    expect(find.byKey(const ValueKey('chat-composer')), findsNothing);
    expect(find.text('首页'), findsNothing, reason: '编辑态底部 tab 隐藏');

    // 取消：原样恢复，不调用模型；输入区与底栏恢复。
    await tester.tap(find.byKey(const ValueKey('message-edit-cancel')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('edit-field-u1')), findsNothing);
    expect(find.text('原问题'), findsWidgets, reason: '取消后原文恢复（气泡 + 标题）');
    expect(find.byKey(const ValueKey('chat-composer')), findsOneWidget);
    expect(find.text('首页'), findsWidgets, reason: '退出编辑后底部 tab 恢复');
    expect(runtime.inputs, isEmpty);

    // 再进编辑态：空内容不可提交（保存按钮禁用，不弹确认、不改数据）。
    await tester.tap(find.byKey(const ValueKey('msg-edit-u1')));
    await tester.pumpAndSettle();
    final editTextField = find.descendant(
      of: find.byKey(const ValueKey('edit-field-u1')),
      matching: find.byType(TextField),
    );
    await tester.enterText(editTextField, '   ');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('message-edit-save')));
    await tester.pump();
    expect(find.text('改好，重新回答？'), findsNothing);
    expect(runtime.inputs, isEmpty);

    // 改文字保存：有后续消息 → 弹确认明示删除 3 条（含原回答）+ 替换 + 不能撤销；
    // 取消保留编辑态不改数据。
    await tester.enterText(editTextField, '  新问题  ');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('message-edit-save')));
    await tester.pumpAndSettle();
    expect(find.text('改好，重新回答？'), findsOneWidget);
    expect(find.textContaining('3 条'), findsOneWidget);
    expect(find.textContaining('含原回答'), findsOneWidget, reason: '明示包含原回答');
    expect(find.textContaining('替换'), findsOneWidget, reason: '明示新回答将替换原回答及后续内容');
    expect(find.textContaining('不能撤销'), findsOneWidget, reason: '明示不能撤销');
    await tester.tap(
      find.descendant(
        of: find.byType(ConfirmDialog),
        matching: find.text('取消'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('edit-field-u1')), findsOneWidget);
    expect(runtime.inputs, isEmpty);

    // 确认：截断后续全部消息并立即按新提问重答。
    await tester.tap(find.byKey(const ValueKey('message-edit-save')));
    await tester.pumpAndSettle();
    await tapDialogButton(tester, '删除并重答');
    expect(runtime.inputs, ['新问题']);
    expect(find.byKey(const ValueKey('edit-field-u1')), findsNothing);
    expect(find.text('新问题'), findsWidgets);
    expect(find.text('编辑后回答。'), findsOneWidget);
    expect(find.text('原回答。'), findsNothing);
    expect(find.text('后续问题'), findsNothing);
    expect(find.text('后续回答。'), findsNothing);
    final saved = await ConversationRepository(store).loadAll();
    expect(saved.map((m) => m.text).toList(), ['新问题', '编辑后回答。']);
    expectSidebarHeader(tester);
  });

  testWidgets('编辑最后一条提问：确认明示删除 1 条（原回答）后替换并重答', (tester) async {
    final store = MemoryEntityStore(const JsonCodec());
    await saveMsg(store, id: 'u1', seq: 1, role: MessageRole.user, text: '原问题');
    await saveMsg(store, id: 'a1', seq: 2, role: MessageRole.assistant, text: '原回答。');
    final runtime = FakeAgentRuntime(replies: [const FakeReply.text('新回答。')]);
    await pumpDayGet(tester, store: store, runtime: runtime);

    await tester.tap(find.byKey(const ValueKey('msg-edit-u1')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey('edit-field-u1')),
        matching: find.byType(TextField),
      ),
      '新问题',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('message-edit-save')));
    await tester.pumpAndSettle();
    // 该提问之后还有原回答 1 条 → 截断前如实明示条数。
    expect(find.text('改好，重新回答？'), findsOneWidget);
    expect(find.textContaining('1 条'), findsOneWidget);
    expect(find.textContaining('替换'), findsOneWidget);
    expect(find.textContaining('不能撤销'), findsOneWidget);
    await tapDialogButton(tester, '删除并重答');
    expect(runtime.inputs, ['新问题']);
    expect(find.text('新回答。'), findsOneWidget);
    expect(find.text('原回答。'), findsNothing);
    final saved = await ConversationRepository(store).loadAll();
    expect(saved.map((m) => m.text).toList(), ['新问题', '新回答。']);
    expectSidebarHeader(tester);
  });

  testWidgets('朗读：去 Markdown/跳代码块、播放中可见状态、单条互斥、重生成/编辑/离开对话自动停', (
    tester,
  ) async {
    final store = MemoryEntityStore(const JsonCodec());
    const mdAnswer = '# 标题\n\n**重点** 内容\n\n```dart\ncode();\n```';
    await saveMsg(store, id: 'u1', seq: 1, role: MessageRole.user, text: '问一');
    await saveMsg(store, id: 'a1', seq: 2, role: MessageRole.assistant, text: mdAnswer);
    await saveMsg(store, id: 'u2', seq: 3, role: MessageRole.user, text: '问二');
    await saveMsg(store, id: 'a2', seq: 4, role: MessageRole.assistant, text: '第二个回答。');
    final tts = MemoryTtsService(autoComplete: false);
    final runtime = FakeAgentRuntime(replies: [const FakeReply.text('重生成回答。')]);
    await pumpDayGet(tester, store: store, runtime: runtime, ttsService: tts);

    // 旧回答 a1 无常态操作行：长按唤出菜单 → 朗读（文本已去 Markdown）。
    await longPressOldAnswer(tester, 'a1');
    await tapMenuItem(tester, 'menu-speak-a1');
    expect(tts.spoken, hasLength(1));
    expect(tts.spoken.first.text, '标题 重点 内容', reason: '标题/加粗去壳，代码块跳过');
    expect(tts.spoken.first.languageTag, 'zh-CN', reason: '语言跟随内容 / app 语言');
    // 朗读状态在长按菜单里以「停止朗读」体现（旧回答无常驻行，不显示状态文案）。
    await longPressOldAnswer(tester, 'a1');
    expect(find.text('停止朗读'), findsOneWidget);
    await tester.tapAt(const Offset(20, 800));
    await tester.pumpAndSettle();

    // 开始读最新回答 a2：自动停上一条，同一时刻只读一条；最新行有状态文案 + 停止图标。
    await tester.tap(find.byKey(const ValueKey('msg-speak-a2')));
    await tester.pumpAndSettle();
    expect(tts.stopCalls, greaterThanOrEqualTo(1));
    expect(tts.spoken, hasLength(2));
    expect(tts.spoken.last.text, '第二个回答。');
    expect(find.text('正在朗读…'), findsOneWidget, reason: '只有当前朗读的一条有状态');
    expect(
      find.byKey(const ValueKey('message-action-status-a1')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('message-action-status-a2')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('msg-speak-a2')),
        matching: find.byIcon(Icons.stop_circle_outlined),
      ),
      findsOneWidget,
    );

    // 再点同一条停止。
    await tester.tap(find.byKey(const ValueKey('msg-speak-a2')));
    await tester.pumpAndSettle();
    expect(find.text('正在朗读…'), findsNothing);
    expect(
      find.byKey(const ValueKey('message-action-status-a2')),
      findsNothing,
    );

    // 重生成时自动停：先读 a2，再点重生成 a2。
    await tester.tap(find.byKey(const ValueKey('msg-speak-a2')));
    await tester.pumpAndSettle();
    expect(find.text('正在朗读…'), findsOneWidget);
    final beforeRegenStops = tts.stopCalls;
    await tester.tap(find.byKey(const ValueKey('msg-regenerate-a2')));
    await tester.pumpAndSettle();
    expect(find.text('正在朗读…'), findsNothing);
    expect(tts.stopCalls, greaterThan(beforeRegenStops));
    expect(find.text('重生成回答。'), findsOneWidget);

    // 编辑提问时自动停：先长按菜单读旧回答 a1（文本仍在），再点编辑 u1。
    await longPressOldAnswer(tester, 'a1');
    await tapMenuItem(tester, 'menu-speak-a1');
    expect(tts.stopCalls, greaterThan(beforeRegenStops));
    await tester.tap(find.byKey(const ValueKey('msg-edit-u1')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('edit-field-u1')), findsOneWidget);
    expect(find.text('正在朗读…'), findsNothing);

    // 离开对话页（切到首页）自动停：先退出编辑、再长按菜单读 a1，然后点底部「首页」。
    await tester.tap(find.byKey(const ValueKey('message-edit-cancel')));
    await tester.pumpAndSettle();
    await longPressOldAnswer(tester, 'a1');
    await tapMenuItem(tester, 'menu-speak-a1');
    await tester.tap(find.text('首页').last);
    await tester.pumpAndSettle();
    expect(find.text('正在朗读…'), findsNothing);
  });

  testWidgets('朗读不可用 / 无可读文字：明确提示，不卡在朗读态', (tester) async {
    final store = MemoryEntityStore(const JsonCodec());
    await saveMsg(store, id: 'u1', seq: 1, role: MessageRole.user, text: '问');
    await saveMsg(store, id: 'a1', seq: 2, role: MessageRole.assistant, text: '普通回答。');
    final tts = MemoryTtsService(unavailable: true);
    await pumpDayGet(tester, store: store, ttsService: tts);
    await tester.tap(find.byKey(const ValueKey('msg-speak-a1')));
    await tester.pumpAndSettle();
    expect(find.text('当前设备不支持系统朗读'), findsOneWidget);
    expect(find.text('正在朗读…'), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('msg-speak-a1')),
        matching: find.byIcon(Icons.volume_up_outlined),
      ),
      findsOneWidget,
      reason: '失败后回到未朗读态',
    );

    // 只有代码块：没有可朗读文字 → 提示且不进入朗读态。
    final store2 = MemoryEntityStore(const JsonCodec());
    await saveMsg(store2, id: 'u1', seq: 1, role: MessageRole.user, text: '问');
    await saveMsg(
      store2,
      id: 'a1',
      seq: 2,
      role: MessageRole.assistant,
      text: '```dart\nvoid main() {}\n```',
    );
    final tts2 = MemoryTtsService(autoComplete: false);
    await pumpDayGet(tester, store: store2, ttsService: tts2);
    await tester.tap(find.byKey(const ValueKey('msg-speak-a1')));
    await tester.pumpAndSettle();
    expect(find.text('这条回答没有可朗读的文字'), findsOneWidget);
    expect(find.text('正在朗读…'), findsNothing);
    expect(tts2.spoken, isEmpty);
  });

  testWidgets('生成出错：错误提示下方给重新生成，点它重新作答并替换错误', (tester) async {
    final store = MemoryEntityStore(const JsonCodec());
    final runtime = FakeAgentRuntime(
      replies: [
        const FakeReply.failure('网络断开'),
        const FakeReply.text('重试后回答。'),
      ],
    );
    await pumpDayGet(tester, store: store, runtime: runtime);
    await tester.enterText(find.byType(TextField), '会失败的问题');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();
    expect(find.text('网络连接失败，请检查网络后重试'), findsOneWidget);
    expect(find.byTooltip('重新生成'), findsOneWidget);

    await tester.tap(find.byTooltip('重新生成'));
    await tester.pumpAndSettle();
    expect(find.text('重试后回答。'), findsOneWidget);
    expect(find.text('网络连接失败，请检查网络后重试'), findsNothing);
    expect(runtime.inputs, ['会失败的问题', '会失败的问题']);
    final saved = await ConversationRepository(store).loadAll();
    expect(saved.map((m) => m.role).toList(), [
      MessageRole.user,
      MessageRole.assistant,
    ]);
  });

  testWidgets('标注清单：被截断回答上的标注快照保留文字并标来源已删除，可删除且落盘', (tester) async {
    final store = MemoryEntityStore(const JsonCodec());
    const answerText = '光合作用是植物利用光能合成有机物的过程。';
    final document = AnswerDocument.parse(answerText, messageId: 'a1');
    final annQ = Annotation.create(
      id: 'ann-q',
      messageId: 'a1',
      documentText: document.plainText,
      start: 0,
      end: 4,
      question: '什么是光合作用？',
    ).withAnswer('ans-1');
    final now = DateTime(2027, 1, 2, 10);
    await ConversationRepository(store).saveDetached(
      DetachedAnnotation(
        key: DetachedAnnotation.keyFor('a1', 'ann-q'),
        messageId: 'a1',
        conversationId: ConversationMessage.legacyConversationId,
        messageSeq: 2,
        annotation: annQ,
        answerText: '叶绿体把光能转成化学能。',
        topic: '光合作用是什么？',
        createdAt: now,
      ),
    );
    await pumpDayGet(tester, store: store, initialRoute: 'chat');

    await tester.tap(find.text('标注清单').last);
    await tester.pumpAndSettle();
    expect(find.byType(AnnotationListPage), findsOneWidget);
    final cardKey = const ValueKey('detached-item-a1_ann-q');
    expect(find.byKey(cardKey), findsOneWidget);
    expect(find.text('什么是光合作用？'), findsOneWidget);
    expect(
      find.textContaining('光合作用是什么？'),
      findsOneWidget,
      reason: '分组沿用截断时的对话主题',
    );

    // 展开：保留引用句 + 答案快照 + 来源已删除说明；没有「定位原文」死链。
    await tester.tap(find.byKey(cardKey));
    await tester.pumpAndSettle();
    expect(find.text('「光合作用」'), findsOneWidget);
    expect(find.textContaining('叶绿体把光能转成化学能'), findsWidgets);
    expect(
      find.byKey(const ValueKey('detached-source-missing-a1_ann-q')),
      findsOneWidget,
    );
    expect(find.text('来源回答已删除'), findsOneWidget);
    expect(find.byKey(const ValueKey('list-jump-ann-q')), findsNothing);
    expect(find.text('原文已变化，无法定位'), findsNothing);

    // 左滑删除：先弹 DeleteConfirmDialog 二次确认，确认后列表移除且快照从持久化删除。
    await tester.drag(
      find.byKey(const ValueKey('detached-dismiss-a1_ann-q')),
      const Offset(-600, 0),
    );
    await tester.pumpAndSettle();
    expect(find.text('删除这条标注？'), findsOneWidget);
    await tester.tap(find.text('删除').last);
    await tester.pumpAndSettle();
    expect(find.byKey(cardKey), findsNothing);
    expect(await ConversationRepository(store).loadDetached(), isEmpty);
  });
}
