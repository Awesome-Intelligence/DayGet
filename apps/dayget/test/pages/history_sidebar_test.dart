import 'dart:convert';

import 'package:dayget/app.dart';
import 'package:dayget/chat/answer_document.dart';
import 'package:dayget/chat/conversation_message.dart';
import 'package:dayget/chat/conversation_repository.dart';
import 'package:dayget/chat/dayget_storage.dart';
import 'package:dayget/i18n/dayget_strings.dart';
import 'package:dayget/pages/chat_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart'
    show JsonCodec, MemoryEntityStore, MemoryStorageBackend;
import 'package:kit/kit_ui.dart' show KitSidebar;
import 'package:material_ui/material_ui.dart';

var _seq = 0;

Future<void> _seed(
  MemoryEntityStore store, {
  required String id,
  required String question,
  required String answer,
  required DateTime at,
}) async {
  final document = AnswerDocument.parse(answer, messageId: '$id-a');
  final repo = ConversationRepository(store);
  await repo.save(
    ConversationMessage(
      id: '$id-u',
      seq: _seq++,
      role: MessageRole.user,
      text: question,
      createdAt: at.subtract(const Duration(minutes: 1)),
      conversationId: id,
    ),
  );
  await repo.save(
    ConversationMessage(
      id: '$id-a',
      seq: _seq++,
      role: MessageRole.assistant,
      text: answer,
      document: document,
      complete: true,
      createdAt: at,
      conversationId: id,
    ),
  );
}

Finder _inSidebar(Finder matching) =>
    find.descendant(of: find.byType(KitSidebar), matching: matching);

Future<void> _openSidebar(WidgetTester tester) async {
  await tester.tap(find.byTooltip('侧边栏'));
  await tester.pumpAndSettle();
}

void main() {
  late MemoryEntityStore store;
  late MemoryStorageBackend conversations;
  late DayGetStorage storage;

  setUp(() async {
    _seq = 0;
    store = MemoryEntityStore(const JsonCodec());
    final now = DateTime.now();
    await _seed(
      store,
      id: 'c1',
      question: '光合作用是什么？',
      answer: '叶绿体是光合作用的场所。',
      at: now.subtract(const Duration(hours: 3)),
    );
    await _seed(
      store,
      id: 'c2',
      question: '劳动合同试用期多久？',
      answer: '试用期最长六个月。',
      at: now.subtract(const Duration(hours: 2)),
    );
    await _seed(
      store,
      id: 'c3',
      question: '社保断缴有影响吗？',
      answer: '会影响部分待遇。',
      at: now.subtract(const Duration(hours: 1)),
    );
    await _seed(
      store,
      id: 'c4',
      question: '天空为什么是蓝的？',
      answer: '瑞利散射。',
      at: now.subtract(const Duration(hours: 4)),
    );
    conversations = MemoryStorageBackend();
    await conversations.write(
      jsonEncode([
        {'id': 'c1', 'title': '光合作用是什么？', 'updatedAt': '', 'pinned': false},
        {'id': 'c2', 'title': '劳动合同试用期多久？', 'updatedAt': '', 'pinned': false},
        {'id': 'c3', 'title': '社保断缴有影响吗？', 'updatedAt': '', 'pinned': false},
        {'id': 'c4', 'title': '天空为什么是蓝的？', 'updatedAt': '', 'pinned': true},
      ]),
    );
    final consent = MemoryStorageBackend();
    await consent.write('{"aiConsentGiven.anthropic":true}');
    storage = DayGetStorage(
      chatMessages: store,
      aiConsent: consent,
      conversations: conversations,
    );
  });

  Future<void> pumpApp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(DayGetApp(storage: storage));
    await tester.pumpAndSettle();
  }

  Color? rowColor(WidgetTester tester, String id) => tester
      .widget<Material>(find.byKey(ValueKey('sidebar-conversation-bg-$id')))
      .color;

  testWidgets('侧栏历史：更新时间序（置顶优先）、当前对话高亮、点选切换并收起侧栏', (tester) async {
    await pumpApp(tester);
    await _openSidebar(tester);

    // 标题 + 更新时间（真实时间标签）都显示。
    for (final id in ['c1', 'c2', 'c3', 'c4']) {
      expect(find.byKey(ValueKey('sidebar-conversation-$id')), findsOneWidget);
    }
    expect(_inSidebar(find.text('光合作用是什么？')), findsOneWidget);
    expect(_inSidebar(find.textContaining('今天')), findsWidgets);

    // 置顶优先排序：c4 在最上；其余按更新时间新 → 旧：c3, c2, c1。
    final top = <String, double>{
      for (final id in ['c4', 'c3', 'c2', 'c1'])
        id: tester.getTopLeft(find.byKey(ValueKey('sidebar-conversation-$id'))).dy,
    };
    expect(top['c4']!, lessThan(top['c3']!));
    expect(top['c3']!, lessThan(top['c2']!));
    expect(top['c2']!, lessThan(top['c1']!));

    // 当前对话（首个加载的 c1）高亮；其它行透明底。
    expect(rowColor(tester, 'c1'), isNot(Colors.transparent));
    expect(rowColor(tester, 'c2'), Colors.transparent);

    // 点选 c2：侧栏收起 + 切到对话页并显示 c2 对话；状态为当前高亮。
    await tester.tap(find.byKey(const ValueKey('sidebar-conversation-c2')));
    await tester.pumpAndSettle();
    expect(find.byType(ChatPage), findsOneWidget);
    expect(find.text('劳动合同试用期多久？'), findsWidgets);
    expect(find.text('试用期最长六个月。'), findsOneWidget);
    final content = find.byKey(const ValueKey('kit_push_sidebar_content'));
    expect(tester.getTopLeft(content).dx, closeTo(0, 0.5));

    await _openSidebar(tester);
    expect(rowColor(tester, 'c2'), isNot(Colors.transparent));
    expect(rowColor(tester, 'c1'), Colors.transparent);
  });

  testWidgets('侧栏搜索（底座搜索胶囊 → 全屏搜索页）：按标题与消息正文过滤，无结果有空态，清空恢复', (
    tester,
  ) async {
    await pumpApp(tester);
    await _openSidebar(tester);

    // 侧栏底部栏搜索胶囊（KitSidebarBottomBar）→ 全屏搜索页。
    await tester.tap(find.byKey(const ValueKey('kit_sidebar_bottom_search')));
    await tester.pumpAndSettle();
    final searchField = find.byKey(const ValueKey('kit_sidebar_search_field'));
    expect(searchField, findsOneWidget);

    // 标题匹配。
    await tester.enterText(searchField, '劳动合同');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('sidebar-conversation-c2')), findsOneWidget);
    expect(find.byKey(const ValueKey('sidebar-conversation-c1')), findsNothing);
    expect(find.byKey(const ValueKey('sidebar-conversation-c3')), findsNothing);

    // 正文匹配（标题不含「叶绿体」）。
    await tester.enterText(searchField, '叶绿体');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('sidebar-conversation-c1')), findsOneWidget);
    expect(find.byKey(const ValueKey('sidebar-conversation-c2')), findsNothing);

    // 无结果。
    await tester.enterText(searchField, '完全不存在的词');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('sidebar-conversation-c1')), findsNothing);
    expect(find.byKey(const ValueKey('sidebar-search-empty')), findsOneWidget);
    expect(find.text('未找到结果'), findsOneWidget);

    // 清空恢复全部历史（置顶 c4 仍优先）。
    await tester.enterText(searchField, '');
    await tester.pumpAndSettle();
    for (final id in ['c1', 'c2', 'c3', 'c4']) {
      expect(find.byKey(ValueKey('sidebar-conversation-$id')), findsOneWidget);
    }
  });

  testWidgets('侧栏置顶 / 取消置顶：菜单点选立即改排序并落盘', (tester) async {
    await pumpApp(tester);
    await _openSidebar(tester);

    final s = DayGetStrings.chinese;
    await tester.tap(find.byKey(const ValueKey('sidebar-conversation-menu-c2')));
    await tester.pumpAndSettle();
    // 菜单项「置顶」与分区标题同名：取最后一个（菜单浮层在最后）。
    expect(find.text(s.pinConversation), findsWidgets);
    await tester.tap(find.text(s.pinConversation).last);
    await tester.pumpAndSettle();

    // c2 置顶（更新时间比 c4 新）→ 排在 c4 前面。
    final c2Top = tester.getTopLeft(find.byKey(const ValueKey('sidebar-conversation-c2'))).dy;
    final c4Top = tester.getTopLeft(find.byKey(const ValueKey('sidebar-conversation-c4'))).dy;
    expect(c2Top, lessThan(c4Top));
    expect(await conversations.read(), contains('"pinned":true'));

    // 取消置顶 → 回到按更新时间排序（c4 重新最前）。
    await tester.tap(find.byKey(const ValueKey('sidebar-conversation-menu-c2')));
    await tester.pumpAndSettle();
    expect(find.text(s.unpinConversation), findsOneWidget);
    await tester.tap(find.text(s.unpinConversation));
    await tester.pumpAndSettle();
    final c2Top2 = tester.getTopLeft(find.byKey(const ValueKey('sidebar-conversation-c2'))).dy;
    final c4Top2 = tester.getTopLeft(find.byKey(const ValueKey('sidebar-conversation-c4'))).dy;
    expect(c4Top2, lessThan(c2Top2));
  });

  testWidgets('侧栏重命名：菜单 → 输入弹窗 → 列表与存储更新', (tester) async {
    await pumpApp(tester);
    await _openSidebar(tester);
    final s = DayGetStrings.chinese;

    await tester.tap(find.byKey(const ValueKey('sidebar-conversation-menu-c3')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(s.renameConversation));
    await tester.pumpAndSettle();
    // 重命名弹窗：初始值带原标题，可改写。
    expect(find.text('社保断缴有影响吗？'), findsWidgets);
    await tester.enterText(find.byType(TextField).last, '社保复习');
    await tester.pump();
    await tester.tap(find.text(s.renameConversation).last);
    await tester.pumpAndSettle();

    expect(_inSidebar(find.text('社保复习')), findsOneWidget);
    expect(_inSidebar(find.text('社保断缴有影响吗？')), findsNothing);
    expect(await conversations.read(), contains('社保复习'));
  });

  testWidgets('侧栏置顶与选中是两套视觉语言：分区标题+中性图钉 vs 背景高亮；并存时一目了然', (
    tester,
  ) async {
    await pumpApp(tester);
    await _openSidebar(tester);
    final s = DayGetStrings.chinese;

    // 置顶 c4 与其它条目分成「置顶 / 最近」两个分区（各自小标题）。
    expect(_inSidebar(find.byKey(const ValueKey('sidebar-pinned-header'))), findsOneWidget);
    expect(_inSidebar(find.byKey(const ValueKey('sidebar-recent-header'))), findsOneWidget);
    expect(_inSidebar(find.text(s.pinnedSectionTitle)), findsOneWidget);
    expect(_inSidebar(find.text(s.recentSectionTitle)), findsOneWidget);
    final c4Top = tester.getTopLeft(find.byKey(const ValueKey('sidebar-conversation-c4'))).dy;
    final pinnedHeaderBottom = tester
        .getBottomLeft(find.byKey(const ValueKey('sidebar-pinned-header')))
        .dy;
    final recentHeaderTop = tester
        .getTopLeft(find.byKey(const ValueKey('sidebar-recent-header')))
        .dy;
    expect(pinnedHeaderBottom, lessThanOrEqualTo(c4Top));
    expect(c4Top, lessThan(recentHeaderTop), reason: '置顶行在置顶分区，最近行在其后');

    // 置顶但未选中：行透明底 + 中性灰图钉（不跟选中强调色）。
    expect(rowColor(tester, 'c4'), Colors.transparent);
    final pinIconFinder = find.descendant(
      of: find.byKey(const ValueKey('sidebar-conversation-c4')),
      // 图钉图标走 themedIcon（iOS26 映射成 SF Symbol，IconData 不是 Icons.push_pin），
      // 以尺寸 14 区分行内 20pt 的「更多」按钮图标。
      matching: find.byWidgetPredicate(
        (w) => w is Icon && w.size == 14,
      ),
    );
    expect(pinIconFinder, findsOneWidget);
    final pinIcon = tester.widget<Icon>(pinIconFinder);
    expect(pinIcon.color, isNot(const Color(0xFF111111)));

    // 当前选中 c1（非置顶）：背景高亮 + 强调色加粗标题。
    expect(rowColor(tester, 'c1'), isNot(Colors.transparent));
    final selectedTitle = tester.widget<Text>(
      _inSidebar(find.text('光合作用是什么？')),
    );
    expect(selectedTitle.style?.fontWeight, FontWeight.w600);

    // 切到置顶的 c4（置顶且正打开）：分区/图钉仍在，同时行背景高亮 + 标题加粗。
    await tester.tap(find.byKey(const ValueKey('sidebar-conversation-c4')));
    await tester.pumpAndSettle();
    await _openSidebar(tester);
    expect(_inSidebar(find.byKey(const ValueKey('sidebar-pinned-header'))), findsOneWidget);
    final c4Pin = find.descendant(
      of: find.byKey(const ValueKey('sidebar-conversation-c4')),
      matching: find.byWidgetPredicate((w) => w is Icon && w.size == 14),
    );
    expect(c4Pin, findsOneWidget);
    expect(rowColor(tester, 'c4'), isNot(Colors.transparent), reason: '选中底色');
    expect(rowColor(tester, 'c1'), Colors.transparent);
    final c4Title = tester.widget<Text>(_inSidebar(find.text('天空为什么是蓝的？')));
    expect(c4Title.style?.fontWeight, FontWeight.w600, reason: '选中标题加粗');
    final pinColor = tester.widget<Icon>(c4Pin).color;
    expect(pinColor, isNot(c4Title.style?.color), reason: '图钉与选中标题不同色，不靠同一色块表达两件事');
  });

  testWidgets('侧栏删除：必须确认（取消不删，确认后移除行与消息）', (tester) async {
    await pumpApp(tester);
    await _openSidebar(tester);
    final s = DayGetStrings.chinese;

    // 取消：保留对话。
    await tester.tap(find.byKey(const ValueKey('sidebar-conversation-menu-c1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(s.deleteAction));
    await tester.pumpAndSettle();
    expect(find.text(s.deleteConversationConfirmTitle), findsOneWidget);
    expect(find.text(s.deleteConversationConfirmMessage), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('sidebar-conversation-c1')), findsOneWidget);

    // 确认：删除行 + 存储消息。
    await tester.tap(find.byKey(const ValueKey('sidebar-conversation-menu-c1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(s.deleteAction));
    await tester.pumpAndSettle();
    await tester.tap(find.text(s.deleteAction).last);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('sidebar-conversation-c1')), findsNothing);
    final saved = await ConversationRepository(store).loadAll();
    expect(saved.any((m) => m.conversationId == 'c1'), isFalse);
    expect(saved.any((m) => m.conversationId == 'c2'), isTrue);
  });
}
