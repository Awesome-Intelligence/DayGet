import 'dart:convert';

import 'package:dayget/ai/ai_key_store.dart';
import 'package:dayget/app.dart';
import 'package:dayget/chat/annotation.dart';
import 'package:dayget/chat/answer_document.dart';
import 'package:dayget/chat/conversation_message.dart';
import 'package:dayget/chat/conversation_repository.dart';
import 'package:dayget/chat/dayget_storage.dart';
import 'package:dayget/i18n/dayget_strings.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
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
    show
        AppBottomNavigation,
        ConfirmDialog,
        Header,
        KitAnchoredMenu,
        KitMessageActionBar,
        KitSelectionMenu,
        PrimaryButton,
        SmallSecondaryButton,
        themedDisabledContentColor,
        themedIcon;
import 'package:kit_agent/kit_agent.dart';
import 'package:material_ui/material_ui.dart';

import '../chat/conversation_test_support.dart';

/// Juno 批 B 反馈 7 条回归断言（对话页）：
/// ①反馈态尺寸统一不跳动 ②编辑态主按钮文案 + 隐藏 composer/tab + 键盘不遮挡
/// ③编辑图标与新建图标区分 ④截断弹窗措辞（替换 + 不能撤销 + 条数）
/// ⑤流式中编辑/输入置灰、停止可用 ⑥仅最新回答常驻操作行、旧回答长按唤出且不抢选字
/// ⑦顶栏模型短名完整显示不截断。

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
  Size size = const Size(402, 1400),
  double dpr = 1.0,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = dpr;
  addTearDown(tester.view.reset);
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

void mockClipboard(List<String> copied) {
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
}

/// 长按旧回答气泡的非文本留白（左侧 14pt 内边距）唤出操作菜单。
Future<void> longPressOldAnswer(WidgetTester tester, String id) async {
  final rect = tester.getRect(find.byKey(ValueKey('msg-$id')));
  await tester.longPressAt(Offset(rect.left + 6, rect.center.dy));
  await tester.pumpAndSettle();
}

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

InkWell inkOf(WidgetTester tester, Finder finder) =>
    tester.widget<InkWell>(finder);

void main() {
  testWidgets('①反馈态尺寸统一不跳动：复制成功/朗读切换按钮宽高与行高不变、状态文案不挪位', (tester) async {
    final copied = <String>[];
    mockClipboard(copied);
    final store = MemoryEntityStore(const JsonCodec());
    await saveMsg(store, id: 'u1', seq: 1, role: MessageRole.user, text: '问');
    await saveMsg(store, id: 'a1', seq: 2, role: MessageRole.assistant, text: '回答。');
    final tts = MemoryTtsService(autoComplete: false);
    await pumpDayGet(tester, store: store, ttsService: tts);

    final copyKey = find.byKey(const ValueKey('msg-copy-a1'));
    final regenKey = find.byKey(const ValueKey('msg-regenerate-a1'));
    final speakKey = find.byKey(const ValueKey('msg-speak-a1'));
    final bar = find.ancestor(
      of: copyKey,
      matching: find.byType(KitMessageActionBar),
    );
    final copy0 = tester.getRect(copyKey);
    final regen0 = tester.getRect(regenKey);
    final speak0 = tester.getRect(speakKey);
    final bar0 = tester.getRect(bar);
    expect(copy0.size, const Size(44, 44));
    expect(bar0.height, KitMessageActionBar.tapTarget);

    // 复制成功反馈态：只换对勾图标 + 状态文案，按钮与行尺寸/位置不变。
    await tester.tap(copyKey);
    await tester.pump();
    expect(copied, ['回答。']);
    expect(find.text('已复制'), findsOneWidget);
    expect(
      tester.widget<Icon>(
        find.descendant(of: copyKey, matching: find.byType(Icon)),
      ).icon,
      themedIcon(tester.element(copyKey), Icons.check),
    );
    expect(tester.getRect(copyKey), copy0, reason: '复制成功反馈态按钮尺寸位置不变');
    expect(tester.getRect(regenKey), regen0);
    expect(tester.getRect(speakKey), speak0);
    expect(tester.getRect(bar).height, bar0.height, reason: '行高不变');
    expect(tester.getRect(bar).topLeft, bar0.topLeft, reason: '整行起点不动');
    await tester.pump(const Duration(milliseconds: 1700));
    expect(find.text('已复制'), findsNothing, reason: '反馈自动消失');
    expect(tester.getRect(copyKey), copy0);
    expect(tester.getRect(bar), bar0, reason: '反馈消失后整行尺寸与常态一致');

    // 朗读播放 / 停止切换：只换图标/颜色与状态文案，尺寸不跳动。
    await tester.tap(speakKey);
    await tester.pump();
    expect(find.text('正在朗读…'), findsOneWidget);
    expect(
      tester.widget<Icon>(
        find.descendant(of: speakKey, matching: find.byType(Icon)),
      ).icon,
      themedIcon(tester.element(speakKey), Icons.stop_circle_outlined),
    );
    expect(tester.getRect(speakKey), speak0, reason: '播放态按钮尺寸位置不变');
    expect(tester.getRect(copyKey), copy0);
    expect(tester.getRect(regenKey), regen0);
    expect(tester.getRect(bar).height, bar0.height);
    expect(tester.getRect(bar).topLeft, bar0.topLeft);
    await tester.tap(speakKey);
    await tester.pump();
    expect(find.text('正在朗读…'), findsNothing);
    expect(tester.getRect(speakKey), speak0, reason: '停止后回到常态尺寸一致');
    expect(tester.getRect(bar), bar0, reason: '反馈消失后整行尺寸与常态一致');
  });

  testWidgets('②编辑态：主按钮「改好，重新回答」（PrimaryButton）+ 隐藏 composer/底栏；取消恢复；键盘不遮挡', (
    tester,
  ) async {
    final store = MemoryEntityStore(const JsonCodec());
    await saveMsg(store, id: 'u1', seq: 1, role: MessageRole.user, text: '第一问');
    await saveMsg(store, id: 'a1', seq: 2, role: MessageRole.assistant, text: '第一答。');
    await saveMsg(store, id: 'u2', seq: 3, role: MessageRole.user, text: '第二问');
    await saveMsg(store, id: 'a2', seq: 4, role: MessageRole.assistant, text: '第二答。');
    await saveMsg(store, id: 'u3', seq: 5, role: MessageRole.user, text: '第三问');
    await saveMsg(store, id: 'a3', seq: 6, role: MessageRole.assistant, text: '第三答。');
    await pumpDayGet(
      tester,
      store: store,
      size: const Size(390 * 3, 844 * 3),
      dpr: 3,
    );
    expect(find.byKey(const ValueKey('chat-composer')), findsOneWidget);
    expect(find.byType(AppBottomNavigation), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('msg-edit-u3')));
    await tester.pumpAndSettle();
    final editField = find.byKey(const ValueKey('edit-field-u3'));
    expect(editField, findsOneWidget);

    // 主按钮：明确主操作形态（PrimaryButton）+ 文案「改好，重新回答」；取消是次要操作。
    final save = find.byKey(const ValueKey('message-edit-save'));
    final cancel = find.byKey(const ValueKey('message-edit-cancel'));
    expect(tester.widget(save), isA<PrimaryButton>());
    expect(tester.widget(cancel), isA<SmallSecondaryButton>());
    expect(find.text('改好，重新回答'), findsOneWidget);
    expect(find.text('保存并重答'), findsNothing, reason: '不再用含糊的保存文案');

    // 编辑态：composer 与底部 tab（悬浮胶囊形态）都隐藏，同一时刻只有一个输入区。
    expect(find.byKey(const ValueKey('chat-composer')), findsNothing);
    expect(find.byType(AppBottomNavigation), findsNothing);
    expect(find.text('首页'), findsNothing);
    expect(
      find.descendant(of: editField, matching: find.byType(TextField)),
      findsOneWidget,
      reason: '编辑区是当前唯一可输入区域（composer 已隐藏）',
    );

    // 空内容：主按钮禁用。
    await tester.enterText(
      find.descendant(of: editField, matching: find.byType(TextField)),
      '   ',
    );
    await tester.pump();
    expect(tester.widget<PrimaryButton>(save).enabled, isFalse);
    expect(tester.widget<PrimaryButton>(save).onPressed, isNull);
    await tester.enterText(
      find.descendant(of: editField, matching: find.byType(TextField)),
      '第三问（改）',
    );
    await tester.pump();
    expect(tester.widget<PrimaryButton>(save).enabled, isTrue);

    // 键盘弹起（300pt）：编辑区与主按钮滚到可见区上方，不被遮挡、不双重避让。
    tester.view.viewInsets = const FakeViewPadding(bottom: 300 * 3);
    await tester.pumpAndSettle();
    const keyboardTop = 844.0 - 300.0;
    final saveRect = tester.getRect(save);
    final fieldRect = tester.getRect(editField);
    expect(saveRect.bottom, lessThanOrEqualTo(keyboardTop + 0.5));
    expect(saveRect.top, greaterThanOrEqualTo(0));
    expect(fieldRect.bottom, lessThanOrEqualTo(keyboardTop + 0.5));
    expect(fieldRect.top, greaterThanOrEqualTo(0));
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();

    // 取消：原样恢复不丢原文，composer 与底部 tab 恢复可见。
    await tester.tap(cancel);
    await tester.pumpAndSettle();
    expect(editField, findsNothing);
    expect(find.text('第三问'), findsWidgets, reason: '取消后原文恢复');
    expect(find.text('第三问（改）'), findsNothing);
    expect(find.byKey(const ValueKey('chat-composer')), findsOneWidget);
    expect(find.byType(AppBottomNavigation), findsOneWidget);
    expect(find.text('首页'), findsWidgets);
  });

  testWidgets('②续：提交编辑（确认后）退出编辑态，composer 与底部 tab 恢复', (tester) async {
    final store = MemoryEntityStore(const JsonCodec());
    await saveMsg(store, id: 'u1', seq: 1, role: MessageRole.user, text: '原问题');
    await saveMsg(store, id: 'a1', seq: 2, role: MessageRole.assistant, text: '原回答。');
    final runtime = FakeAgentRuntime(replies: [const FakeReply.text('编辑后回答。')]);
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
    expect(find.text('改好，重新回答？'), findsOneWidget);
    await tapDialogButton(tester, '删除并重答');
    expect(find.text('编辑后回答。'), findsOneWidget);
    expect(find.byKey(const ValueKey('edit-field-u1')), findsNothing);
    expect(find.byKey(const ValueKey('chat-composer')), findsOneWidget);
    expect(find.byType(AppBottomNavigation), findsOneWidget);
  });

  testWidgets('③编辑图标与新建对话入口区分：图形不同、无障碍/工具提示标签不混用', (tester) async {
    final store = MemoryEntityStore(const JsonCodec());
    await saveMsg(store, id: 'u1', seq: 1, role: MessageRole.user, text: '问');
    await saveMsg(store, id: 'a1', seq: 2, role: MessageRole.assistant, text: '答。');
    await pumpDayGet(tester, store: store);

    // 对话页头不再放新建对话钮：只留编辑入口（裸铅笔）。
    final edit = find.byKey(const ValueKey('msg-edit-u1'));
    expect(edit, findsOneWidget);
    expect(
      find.byKey(const ValueKey('chat-new-conversation-button')),
      findsNothing,
    );
    expect(find.byTooltip('编辑提问'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(Header),
        matching: find.byTooltip('新建对话'),
      ),
      findsNothing,
    );
    final editIcon = tester
        .widget<Icon>(
          find.descendant(of: edit, matching: find.byType(Icon)),
        )
        .icon!;
    expect(
      editIcon,
      themedIcon(tester.element(edit), Icons.mode_edit_outline),
    );

    // 侧栏底部新建圆钮（加号）与编辑（裸铅笔）图形不同、标签不混用。
    await tester.tap(find.byTooltip('侧边栏'));
    await tester.pumpAndSettle();
    final newChat = find.byKey(const ValueKey('kit_sidebar_bottom_new'));
    expect(newChat, findsOneWidget);
    expect(find.byTooltip('新建对话'), findsOneWidget);
    final newIcon = tester
        .widget<Icon>(
          find.descendant(of: newChat, matching: find.byType(Icon)),
        )
        .icon!;
    expect(newIcon, themedIcon(tester.element(newChat), Icons.add));
    expect(
      editIcon != newIcon,
      isTrue,
      reason: '编辑（裸铅笔）与新建（加号）图形不同，不再同形/近形',
    );
  });

  test('④截断弹窗四语言措辞：明示替换原回答（含后续内容）且不能撤销', () {
    for (final s in [
      DayGetStrings.chinese,
      DayGetStrings.traditionalChinese,
      DayGetStrings.english,
      DayGetStrings.japanese,
    ]) {
      final regen = s.regenerateConfirmMessage(2);
      final edit = s.editConfirmMessage(3);
      expect(regen, contains('2'), reason: '重新生成弹窗含删除条数');
      expect(edit, contains('3'), reason: '编辑弹窗含删除条数');
    }
    final zh = DayGetStrings.chinese;
    expect(zh.editSaveAction, '改好，重新回答');
    expect(zh.editConfirmTitle, '改好，重新回答？');
    expect(zh.regenerateConfirmMessage(2), contains('替换'));
    expect(zh.regenerateConfirmMessage(2), contains('不能撤销'));
    expect(zh.editConfirmMessage(3), contains('替换原回答及后续内容'));
    expect(zh.editConfirmMessage(3), contains('包含原回答'));
    expect(zh.editConfirmMessage(3), contains('不能撤销'));
    expect(DayGetStrings.traditionalChinese.regenerateConfirmMessage(2), contains('替換'));
    expect(DayGetStrings.traditionalChinese.editConfirmMessage(3), contains('無法復原'));
    expect(DayGetStrings.english.regenerateConfirmMessage(2), contains('replaces'));
    expect(DayGetStrings.english.editConfirmMessage(3), contains('cannot be undone'));
    expect(DayGetStrings.japanese.regenerateConfirmMessage(2), contains('置き換え'));
    expect(DayGetStrings.japanese.editConfirmMessage(3), contains('元に戻せません'));
  });

  testWidgets('④截断弹窗：重新生成/编辑均含替换+不能撤销+条数；取消不删消息，确认后截断沿用批 B', (
    tester,
  ) async {
    final store = await seededTwoTurns();
    final runtime = FakeAgentRuntime(replies: [const FakeReply.text('新回答。')]);
    await pumpDayGet(tester, store: store, runtime: runtime);

    // 重新生成旧回答 a1：后续 2 条（u2、a2）。
    await longPressOldAnswer(tester, 'a1');
    await tester.tap(find.byKey(const ValueKey('menu-regenerate-a1')));
    await tester.pumpAndSettle();
    expect(find.text('重新生成这条回答？'), findsOneWidget);
    expect(find.textContaining('2 条'), findsOneWidget);
    expect(find.textContaining('替换'), findsOneWidget);
    expect(find.textContaining('不能撤销'), findsOneWidget);
    await tester.tap(
      find.descendant(of: find.byType(ConfirmDialog), matching: find.text('取消')),
    );
    await tester.pumpAndSettle();
    expect(await ConversationRepository(store).loadAll(), hasLength(4), reason: '取消不删任何消息');
    expect(runtime.inputs, isEmpty);

    // 编辑提 u1：之后 3 条（a1、u2、a2）。
    await tester.tap(find.byKey(const ValueKey('msg-edit-u1')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey('edit-field-u1')),
        matching: find.byType(TextField),
      ),
      '改后问题',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('message-edit-save')));
    await tester.pumpAndSettle();
    expect(find.text('改好，重新回答？'), findsOneWidget);
    expect(find.textContaining('3 条'), findsOneWidget);
    expect(find.textContaining('包含原回答'), findsOneWidget);
    expect(find.textContaining('替换原回答及后续内容'), findsOneWidget);
    expect(find.textContaining('不能撤销'), findsOneWidget);
    await tester.tap(
      find.descendant(of: find.byType(ConfirmDialog), matching: find.text('取消')),
    );
    await tester.pumpAndSettle();
    expect(await ConversationRepository(store).loadAll(), hasLength(4), reason: '取消保留编辑态不删消息');
    expect(find.byKey(const ValueKey('edit-field-u1')), findsOneWidget);

    // 确认后截断落盘口径沿用批 B。
    await tester.tap(find.byKey(const ValueKey('message-edit-save')));
    await tester.pumpAndSettle();
    await tapDialogButton(tester, '删除并重答');
    expect(runtime.inputs, ['改后问题']);
    final saved = await ConversationRepository(store).loadAll();
    expect(saved.map((m) => m.text).toList(), ['改后问题', '新回答。']);
  });

  testWidgets('⑤流式中：编辑入口与底部输入置灰禁用，停止钮可用且同位；结束后恢复；长按旧消息截断类动作禁用', (
    tester,
  ) async {
    final store = MemoryEntityStore(const JsonCodec());
    await saveMsg(store, id: 'u1', seq: 1, role: MessageRole.user, text: '旧问题');
    await saveMsg(store, id: 'a1', seq: 2, role: MessageRole.assistant, text: '旧回答。');
    final gated = GatedRuntime();
    await pumpDayGet(tester, store: store, runtime: gated);

    // 发送新问题进入流式。
    final composer = find.byKey(const ValueKey('chat-composer'));
    await tester.enterText(
      find.descendant(of: composer, matching: find.byType(TextField)),
      '流式问题',
    );
    await tester.pump();
    final sendRect = tester.getRect(find.byKey(const ValueKey('composer-send-button')));
    await tester.tap(find.byKey(const ValueKey('composer-send-button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    // 底部输入框可见但禁用（走底座禁用 token 压暗）；停止钮同槽位可用。
    final field = tester.widget<TextField>(
      find.descendant(of: composer, matching: find.byType(TextField)),
    );
    expect(field.enabled, isFalse, reason: '流式中输入框置灰禁用');
    expect(
      field.decoration?.hintStyle?.color,
      themedDisabledContentColor(tester.element(composer)),
    );
    final stop = find.byKey(const ValueKey('stop-generating-button'));
    expect(stop, findsOneWidget);
    final stopInk = find.descendant(of: stop, matching: find.byType(InkWell));
    expect(inkOf(tester, stopInk).onTap, isNotNull, reason: '停止钮保持可用');
    final stopRect = tester.getRect(stop);
    expect(stopRect.center.dx, closeTo(sendRect.center.dx, 0.01), reason: '停止与发送同一位置');
    expect(stopRect.center.dy, closeTo(sendRect.center.dy, 0.01));

    // 编辑入口可见但禁用置灰（不能用默认色）。
    final editKey = find.byKey(const ValueKey('msg-edit-u1'));
    expect(editKey, findsOneWidget);
    expect(inkOf(tester, editKey).onTap, isNull, reason: '流式中编辑入口不可点');
    final editIcon = tester.widget<Icon>(
      find.descendant(of: editKey, matching: find.byType(Icon)),
    );
    expect(editIcon.color, themedDisabledContentColor(tester.element(editKey)));

    // 旧回答（此时 a1 为最新已完成回答）的重新生成禁用置灰；复制/朗读只读动作保留。
    final regenKey = find.byKey(const ValueKey('msg-regenerate-a1'));
    expect(inkOf(tester, regenKey).onTap, isNull);
    expect(inkOf(tester, find.byKey(const ValueKey('msg-copy-a1'))).onTap, isNotNull);
    expect(inkOf(tester, find.byKey(const ValueKey('msg-speak-a1'))).onTap, isNotNull);

    gated.events.add(const AgentEventText('流式完整回答'));
    gated.events.add(const AgentEventResult('流式完整回答'));
    await gated.events.close();
    await tester.pumpAndSettle();

    // 结束后自动恢复可用：编辑入口与输入框恢复、停止钮消失。
    expect(stop, findsNothing);
    expect(
      tester.widget<TextField>(
        find.descendant(of: composer, matching: find.byType(TextField)),
      ).enabled,
      isTrue,
      reason: '生成结束后输入框恢复可用',
    );
    expect(inkOf(tester, editKey).onTap, isNotNull, reason: '生成结束后编辑入口恢复可用');
    expect(find.text('流式完整回答'), findsOneWidget);
  });

  testWidgets('⑤续：流式中长按旧回答唤出的菜单不可触发截断类动作（重新生成禁用），复制只读保留', (
    tester,
  ) async {
    final store = MemoryEntityStore(const JsonCodec());
    await saveMsg(store, id: 'u1', seq: 1, role: MessageRole.user, text: '旧问题');
    await saveMsg(store, id: 'a1', seq: 2, role: MessageRole.assistant, text: '旧回答。');
    await saveMsg(store, id: 'u2', seq: 3, role: MessageRole.user, text: '后续问题');
    await saveMsg(store, id: 'a2', seq: 4, role: MessageRole.assistant, text: '后续回答。');
    final gated = GatedRuntime();
    await pumpDayGet(tester, store: store, runtime: gated);

    final composer = find.byKey(const ValueKey('chat-composer'));
    await tester.enterText(
      find.descendant(of: composer, matching: find.byType(TextField)),
      '流式问题',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('composer-send-button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    // a1 旧回答：长按唤出菜单——重新生成禁用（不可触发截断），复制保留可用。
    await longPressOldAnswer(tester, 'a1');
    final menuRegen = find.byKey(const ValueKey('menu-regenerate-a1'));
    expect(menuRegen, findsOneWidget);
    expect(inkOf(tester, menuRegen).onTap, isNull, reason: '流式中不可触发截断类动作');
    expect(
      inkOf(tester, find.byKey(const ValueKey('menu-copy-a1'))).onTap,
      isNotNull,
      reason: '复制只读动作保留',
    );
    await tester.tap(menuRegen);
    await tester.pumpAndSettle();
    expect(find.text('重新生成这条回答？'), findsNothing);

    gated.events.add(const AgentEventText('回答'));
    gated.events.add(const AgentEventResult('回答'));
    await gated.events.close();
    await tester.pumpAndSettle();
  });

  testWidgets('⑥仅最新已完成回答常驻操作行；旧回答无常驻行、长按唤出同样操作可执行、点别处收起', (
    tester,
  ) async {
    final store = await seededTwoTurns();
    final copied = <String>[];
    mockClipboard(copied);
    final tts = MemoryTtsService(autoComplete: false);
    final runtime = FakeAgentRuntime(replies: [const FakeReply.text('重生成回答。')]);
    await pumpDayGet(tester, store: store, runtime: runtime, ttsService: tts);

    // 仅 a2（最新已完成）常驻三个整答动作；a1 没有常驻行。
    expect(find.byKey(const ValueKey('msg-copy-a2')), findsOneWidget);
    expect(find.byKey(const ValueKey('msg-regenerate-a2')), findsOneWidget);
    expect(find.byKey(const ValueKey('msg-speak-a2')), findsOneWidget);
    expect(find.byKey(const ValueKey('msg-copy-a1')), findsNothing);
    expect(find.byKey(const ValueKey('msg-regenerate-a1')), findsNothing);
    expect(find.byKey(const ValueKey('msg-speak-a1')), findsNothing);
    // 3 行：a2 常驻操作行 + u1/u2 编辑入口。
    expect(find.byType(KitMessageActionBar), findsNWidgets(3));

    // 长按 a1 气泡留白：唤出同样的三个操作（底座锚点横排胶囊菜单）。
    await longPressOldAnswer(tester, 'a1');
    expect(find.byKey(KitAnchoredMenu.menuKey), findsOneWidget);
    expect(find.byKey(const ValueKey('menu-copy-a1')), findsOneWidget);
    expect(find.byKey(const ValueKey('menu-regenerate-a1')), findsOneWidget);
    expect(find.byKey(const ValueKey('menu-speak-a1')), findsOneWidget);
    // 点别处收起。
    await tester.tapAt(const Offset(20, 900));
    await tester.pumpAndSettle();
    expect(find.byKey(KitAnchoredMenu.menuKey), findsNothing);

    // 唤出后可正常执行：朗读（状态进菜单标签）→ 再长按变停止朗读；复制走剪贴板并轻提示。
    await longPressOldAnswer(tester, 'a1');
    await tester.tap(find.byKey(const ValueKey('menu-speak-a1')));
    await tester.pumpAndSettle();
    expect(tts.spoken, hasLength(1));
    expect(tts.spoken.first.text, '原回答。');
    await longPressOldAnswer(tester, 'a1');
    expect(find.text('停止朗读'), findsOneWidget, reason: '播放中菜单项切停止朗读');
    await tester.tapAt(const Offset(20, 900));
    await tester.pumpAndSettle();
    await longPressOldAnswer(tester, 'a1');
    await tester.tap(find.byKey(const ValueKey('menu-copy-a1')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(copied, ['原回答。'], reason: '长按菜单复制执行');
    expect(find.text('已复制'), findsOneWidget, reason: '旧回答无常态行，用轻提示反馈');
    expect(find.byKey(KitAnchoredMenu.menuKey), findsNothing);

    // 重新生成（旧回答）：有后续消息先弹确认；取消不改数据。
    await longPressOldAnswer(tester, 'a1');
    await tester.tap(find.byKey(const ValueKey('menu-regenerate-a1')));
    await tester.pumpAndSettle();
    expect(find.text('重新生成这条回答？'), findsOneWidget);
    expect(find.textContaining('2 条'), findsOneWidget);
    await tester.tap(
      find.descendant(of: find.byType(ConfirmDialog), matching: find.text('取消')),
    );
    await tester.pumpAndSettle();
    expect(await ConversationRepository(store).loadAll(), hasLength(4));
  });

  testWidgets('⑥手势共存：长按旧回答文本仍走原生选字/标注选区菜单，不弹出操作菜单；涂选标注回归', (
    tester,
  ) async {
    final store = await seededTwoTurns();
    await pumpDayGet(tester, store: store);

    final text = find.descendant(
      of: find.byKey(const ValueKey('msg-a1')),
      matching: find.byType(SelectableText),
    );
    expect(text, findsOneWidget);
    await tester.longPressAt(tester.getTopLeft(text) + const Offset(30, 14));
    await tester.pumpAndSettle();

    // 选区菜单（标注提问/高亮/复制）照常出现；不出现消息操作菜单。
    expect(find.byType(KitSelectionMenu), findsOneWidget);
    expect(find.byKey(const ValueKey('selection-menu-ask')), findsOneWidget);
    expect(find.byKey(const ValueKey('selection-menu-highlight')), findsOneWidget);
    expect(find.byKey(const ValueKey('selection-menu-copy')), findsOneWidget);
    expect(find.byKey(KitAnchoredMenu.menuKey), findsNothing);
    expect(find.byKey(const ValueKey('menu-copy-a1')), findsNothing);

    // 点「标注提问」进提问框（选区标注核心手势不回退）。
    await tester.tap(find.byKey(const ValueKey('selection-menu-ask')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('annotation-composer')), findsOneWidget);
  });

  testWidgets('⑦顶栏模型短名完整显示不截断：长模型 id 派生短名 + 最长目录显示名均无省略号', (
    tester,
  ) async {
    Future<void> pumpWith({
      required String preset,
      required String model,
    }) async {
      final aiConfig = MemoryStorageBackend();
      await aiConfig.write(
        jsonEncode({
          'preset': preset,
          'provider': preset,
          'model': model,
          'baseUrl': '',
        }),
      );
      final consent = MemoryStorageBackend();
      await consent.write(jsonEncode({'aiConsentGiven.$preset': true}));
      tester.view.physicalSize = const Size(390 * 3, 844 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        DayGetApp(
          key: UniqueKey(),
          initialRoute: 'chat',
          storage: DayGetStorage(
            chatMessages: MemoryEntityStore(const JsonCodec()),
            aiConsent: consent,
            aiConfig: aiConfig,
          ),
          aiKeyStore: MemoryAiKeyStore(initialKeys: {preset: 'sk-test-key'}),
        ),
      );
      await tester.pumpAndSettle();
    }

    // 长模型 id（不在目录）：派生短名 sonnet-4-5，完整可见。
    await pumpWith(preset: 'anthropic', model: 'claude-sonnet-4-5-20250929');
    final switcher = find.byKey(const ValueKey('chat-model-switcher'));
    final derived = find.descendant(
      of: switcher,
      matching: find.text('sonnet-4-5'),
    );
    expect(derived, findsOneWidget);
    expect(find.descendant(of: switcher, matching: find.textContaining('…')), findsNothing);
    expect(tester.renderObject<RenderParagraph>(derived).didExceedMaxLines, isFalse);

    // 最长目录显示名（MiniMax M4 高速版）：完整显示、无省略号、不挤标题。
    await pumpWith(preset: 'minimax', model: 'MiniMax-M4-Highspeed');
    final display = find.descendant(
      of: find.byKey(const ValueKey('chat-model-switcher')),
      matching: find.text('MiniMax M4 高速版'),
    );
    expect(display, findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('chat-model-switcher')),
        matching: find.textContaining('…'),
      ),
      findsNothing,
    );
    expect(tester.renderObject<RenderParagraph>(display).didExceedMaxLines, isFalse);
    final sw = tester.getRect(find.byKey(const ValueKey('chat-model-switcher')));
    expect(sw.right, lessThanOrEqualTo(390));
  });
}
