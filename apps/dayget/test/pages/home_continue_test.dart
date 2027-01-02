import 'dart:convert';

import 'package:dayget/app.dart';
import 'package:dayget/chat/annotation.dart';
import 'package:dayget/chat/answer_document.dart';
import 'package:dayget/chat/conversation_message.dart';
import 'package:dayget/chat/conversation_repository.dart';
import 'package:dayget/chat/dayget_storage.dart';
import 'package:dayget/i18n/dayget_strings.dart';
import 'package:dayget/pages/annotation_list_page.dart';
import 'package:dayget/pages/chat_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart' show JsonCodec, MemoryEntityStore, MemoryStorageBackend;
import 'package:kit/kit_ui.dart' show AppBottomNavigation;
import 'package:kit_agent/kit_agent.dart';
import 'package:material_ui/material_ui.dart';

var _seq = 0;

Future<void> _seedConversation(
  EntityStorePowered store, {
  required String id,
  required String question,
  required String answer,
  required DateTime at,
  List<Annotation> annotations = const [],
  List<AnnotationAnswer> answers = const [],
}) async {
  final document = AnswerDocument.parse(answer, messageId: '$id-a');
  final repo = ConversationRepository(store.store);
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
      annotations: annotations,
      answers: answers,
      complete: true,
      createdAt: at,
      conversationId: id,
    ),
  );
}

class EntityStorePowered {
  EntityStorePowered(this.store);
  final MemoryEntityStore store;
}

Future<MemoryStorageBackend> _consented() async {
  final backend = MemoryStorageBackend();
  await backend.write('{"aiConsentGiven.anthropic":true}');
  return backend;
}

void main() {
  testWidgets('首页「继续学习」：无重复大标题、新建对话、最近 3 条真实对话（置顶优先）与真实时间', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final store = EntityStorePowered(MemoryEntityStore(const JsonCodec()));
    final now = DateTime.now();
    final doc = AnswerDocument.parse('呼吸作用释放能量。光合作用是植物利用光能合成有机物的过程。', messageId: 'c3-a');
    final text = doc.plainText;
    final start = text.indexOf('呼吸作用');
    final answered = Annotation.create(
      id: 'a1',
      messageId: 'c3-a',
      documentText: text,
      start: start,
      end: start + 4,
      question: '呼吸作用是什么？',
    ).withAnswer('ans1');
    final start2 = text.indexOf('光合作用');
    final pending = Annotation.create(
      id: 'a2',
      messageId: 'c3-a',
      documentText: text,
      start: start2,
      end: start2 + 4,
      question: '光合作用是什么？',
    );
    final highlight = Annotation.create(
      id: 'a3',
      messageId: 'c3-a',
      documentText: text,
      start: 0,
      end: 2,
    );
    await _seedConversation(
      store,
      id: 'c1',
      question: '最早的问题',
      answer: '最早的答复',
      at: now.subtract(const Duration(hours: 5)),
    );
    await _seedConversation(
      store,
      id: 'c2',
      question: '劳动合同试用期多久？',
      answer: '试用期最长六个月。',
      at: now.subtract(const Duration(hours: 1)),
    );
    await _seedConversation(
      store,
      id: 'c3',
      question: '社保断缴有影响吗？',
      answer: '呼吸作用释放能量。光合作用是植物利用光能合成有机物的过程。',
      at: now.subtract(const Duration(hours: 2)),
      annotations: [answered, pending, highlight],
      answers: const [AnnotationAnswer(id: 'ans1', text: '呼吸作用是…')],
    );
    final conversations = MemoryStorageBackend();
    await conversations.write(
      jsonEncode([
        {'id': 'c1', 'title': '最早的问题', 'updatedAt': '', 'pinned': false},
        {'id': 'c2', 'title': '劳动合同试用期多久？', 'updatedAt': '', 'pinned': false},
        {'id': 'c3', 'title': '社保断缴有影响吗？', 'updatedAt': '', 'pinned': false},
        {'id': 'c4', 'title': '天空为什么是蓝的？', 'updatedAt': '', 'pinned': true},
      ]),
    );
    // c4 只有置顶标题、没有消息 → 不算真实对话，不应出现在最近列表。
    await tester.pumpWidget(
      DayGetApp(
        storage: DayGetStorage(
          chatMessages: store.store,
          aiConsent: await _consented(),
          conversations: conversations,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final s = DayGetStrings.chinese;
    // 去重复大标题：首页只有页头一个 DayGet，无正文大标题。
    expect(find.text('DayGet'), findsOneWidget);
    expect(find.text(s.homeContinueTitle), findsOneWidget);
    expect(find.text(s.homeTagline), findsOneWidget);
    // 明确「新建对话」按钮；旧的泛「开始对话」已删。
    expect(find.byKey(const ValueKey('home-new-chat')), findsOneWidget);
    expect(find.text(s.newChatAction), findsOneWidget);
    expect(find.text(s.startChat), findsNothing);

    // 最近 3 条真实对话：按更新时间新 → 旧（c2, c3, c1）；c4 无消息不出现。
    expect(find.byKey(const ValueKey('home-recent-c2')), findsOneWidget);
    expect(find.byKey(const ValueKey('home-recent-c3')), findsOneWidget);
    expect(find.byKey(const ValueKey('home-recent-c1')), findsOneWidget);
    expect(find.byKey(const ValueKey('home-recent-c4')), findsNothing);
    expect(find.text('劳动合同试用期多久？'), findsOneWidget);
    expect(find.text('社保断缴有影响吗？'), findsOneWidget);
    expect(find.text('最早的问题'), findsOneWidget);
    final c2Top = tester.getTopLeft(find.byKey(const ValueKey('home-recent-c2'))).dy;
    final c3Top = tester.getTopLeft(find.byKey(const ValueKey('home-recent-c3'))).dy;
    final c1Top = tester.getTopLeft(find.byKey(const ValueKey('home-recent-c1'))).dy;
    expect(c2Top, lessThan(c3Top));
    expect(c3Top, lessThan(c1Top));
    // 更新时间真实标签（今天 HH:mm）。
    expect(find.textContaining(s.todayLabel), findsWidgets);

    // 标注真实计数（人话版）：还没答 1 · 已回答 1（纯高亮不计），点进标注清单。
    expect(find.byKey(const ValueKey('home-annotation-summary')), findsOneWidget);
    expect(find.text(s.homeAnnotationCounts(1, 1)), findsOneWidget);
    await tester.ensureVisible(
      find.byKey(const ValueKey('home-annotation-summary')),
    );
    await tester.tap(find.byKey(const ValueKey('home-annotation-summary')));
    await tester.pumpAndSettle();
    expect(find.byType(AnnotationListPage), findsOneWidget);

    // 回首页，点最近对话进入对应对话。
    await tester.tap(
      find.descendant(
        of: find.byType(AppBottomNavigation),
        matching: find.text('首页'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('home-recent-c2')));
    await tester.pumpAndSettle();
    expect(find.byType(ChatPage), findsOneWidget);
    // 顶栏对话题目（取首问）+ 用户气泡各一处。
    expect(find.text('劳动合同试用期多久？'), findsWidgets);
    expect(find.text('试用期最长六个月。'), findsOneWidget);
  });

  testWidgets('首页空态：一句引导 + 示例问题（不编造），无标注计数大块；点示例问题开始提问', (
    tester,
  ) async {
    final runtime = FakeAgentRuntime(
      replies: [const FakeReply.text('预设问题的回答')],
    );
    await tester.pumpWidget(
      DayGetApp(
        storage: DayGetStorage(
          chatMessages: MemoryEntityStore(const JsonCodec()),
          aiConsent: await _consented(),
        ),
        agentRuntime: runtime,
      ),
    );
    await tester.pumpAndSettle();
    final s = DayGetStrings.chinese;
    expect(find.text(s.homeEmptyGuide), findsOneWidget);
    expect(find.byKey(const ValueKey('home-annotation-summary')), findsNothing);
    expect(find.byKey(const ValueKey('home-new-chat')), findsOneWidget);
    for (var i = 0; i < s.emptyChatPresets.length; i++) {
      expect(find.byKey(ValueKey('home-example-$i')), findsOneWidget);
    }
    // 示例问题来自真实预设文案。
    expect(find.text(s.emptyChatPresets.first), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('home-example-0')));
    await tester.pumpAndSettle();
    expect(find.byType(ChatPage), findsOneWidget);
    expect(runtime.inputs, [s.emptyChatPresets.first]);
    // 首问同时成为用户气泡与顶栏对话题目。
    expect(find.text(s.emptyChatPresets.first), findsWidgets);
    expect(find.text('预设问题的回答'), findsOneWidget);
  });
}
