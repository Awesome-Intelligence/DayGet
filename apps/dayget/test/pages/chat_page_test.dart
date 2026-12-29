import 'package:dayget/app.dart';
import 'package:dayget/chat/dayget_storage.dart';
import 'package:dayget/i18n/dayget_strings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart'
    show JsonCodec, MemoryEntityStore, MemoryStorageBackend;
import 'package:kit_agent/kit_agent.dart';
import 'package:material_ui/material_ui.dart';

/// 写入已同意的 consent 记录，省去每个测试都点同意弹窗。
Future<void> seedConsented(MemoryStorageBackend backend) async {
  await backend.write('{"aiConsentGiven":true}');
}

Future<void> sendText(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.pump();
  await tester.tap(find.byTooltip('发送'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('点击首页「开始对话」进入对话页', (tester) async {
    await tester.pumpWidget(const DayGetApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('开始对话'));
    await tester.pumpAndSettle();
    expect(find.text('AI 对话'), findsOneWidget);
    expect(find.text('开始和 AI 对话吧'), findsOneWidget);
  });

  testWidgets('未配置 key：明确降级提示，不崩溃、不假装回复', (tester) async {
    final storage = DayGetStorage.memory();
    await tester.pumpWidget(
      DayGetApp(initialRoute: 'chat', storage: storage),
    );
    await tester.pumpAndSettle();

    expect(find.text('AI 尚未配置，请先填写 API Key'), findsOneWidget);
    await sendText(tester, '你好');
    // 顶栏提示 + 对话里一条系统消息，都给出同一原因。
    expect(find.text('AI 尚未配置，请先填写 API Key'), findsWidgets);
    expect(find.byType(TextField), findsOneWidget);
    final entities =
        await storage.chatMessages.loadAll('messages');
    expect(entities.length, 1);
    expect(entities.single.fields['role'], 'system');
  });

  testWidgets('同意门：拒绝则提示且不调模型；同意后流式回复', (tester) async {
    final consentBackend = MemoryStorageBackend();
    final storage = DayGetStorage(
      chatMessages: MemoryEntityStore(const JsonCodec()),
      aiConsent: consentBackend,
    );
    final runtime = FakeAgentRuntime(
      replies: [const FakeReply.text('这是流式回复内容', chunkSize: 2)],
    );
    await tester.pumpWidget(
      DayGetApp(
        initialRoute: 'chat',
        storage: storage,
        agentRuntime: runtime,
      ),
    );
    await tester.pumpAndSettle();

    // 首次发送弹同意框 → 拒绝。
    await tester.enterText(find.byType(TextField), '第一个问题');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();
    expect(find.text('使用 AI 前请确认'), findsOneWidget);
    await tester.tap(find.text('拒绝'));
    await tester.pumpAndSettle();
    // 对话页引导条 + 本次拒绝对话里落的系统消息，两处同一原因。
    expect(find.text('需要同意后才能使用 AI 功能'), findsWidgets);
    expect(runtime.inputs, isEmpty);

    // 再发一次 → 同意 → 走流式回复。
    await tester.enterText(find.byType(TextField), '第二个问题');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('同意'));
    await tester.pumpAndSettle();
    expect(runtime.inputs, ['第二个问题']);
    expect(find.text('这是流式回复内容'), findsOneWidget);
    expect(find.text('第二个问题'), findsOneWidget);
  });

  testWidgets('对话历史落盘，重启重进可恢复', (tester) async {
    final consentBackend = MemoryStorageBackend();
    await seedConsented(consentBackend);
    final store = MemoryEntityStore(const JsonCodec());
    final storage = DayGetStorage(chatMessages: store, aiConsent: consentBackend);

    await tester.pumpWidget(
      DayGetApp(
        initialRoute: 'chat',
        storage: storage,
        agentRuntime: FakeAgentRuntime(
          replies: [const FakeReply.text('记住的回复')],
        ),
      ),
    );
    await tester.pumpAndSettle();
    await sendText(tester, '记住的问题');
    expect(find.text('记住的回复'), findsOneWidget);

    // 同一份存储重新挂载（模拟重启）。
    await tester.pumpWidget(
      DayGetApp(
        initialRoute: 'chat',
        storage: storage,
        agentRuntime: FakeAgentRuntime(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('记住的问题'), findsOneWidget);
    expect(find.text('记住的回复'), findsOneWidget);
  });

  testWidgets('第一屏空状态：学习副标题 + 可动手示例（高亮句/批问/简短回答/提示）', (
    tester,
  ) async {
    await tester.pumpWidget(const DayGetApp(initialRoute: 'chat'));
    await tester.pumpAndSettle();

    expect(find.text('开始和 AI 对话吧'), findsOneWidget);
    expect(find.text('划线提问，把 AI 回答学懂'), findsOneWidget);
    expect(find.byKey(const ValueKey('example-answer')), findsOneWidget);
    expect(find.text('示例回答'), findsOneWidget);
    expect(find.text('试试划一下这句话'), findsOneWidget);
    expect(find.text(DayGetStrings.chinese.exampleQuestion), findsOneWidget);
    expect(find.text(DayGetStrings.chinese.exampleAnswerShort), findsOneWidget);
    // 示例句已划线高亮。
    expect(find.byType(SelectableText), findsOneWidget);
    // 文件导入入口保留在顶栏，但第一屏文案不再主推导入。
    expect(find.byTooltip('导入文件'), findsOneWidget);
    expect(find.textContaining('导入 txt'), findsNothing);
  });

  testWidgets('示例上划一句 → 弹出提问框（带引用句）→ 提问发给 AI', (tester) async {
    final consentBackend = MemoryStorageBackend();
    await seedConsented(consentBackend);
    final runtime = FakeAgentRuntime(
      replies: [const FakeReply.text('叶绿体是光合作用的场所。')],
    );
    await tester.pumpWidget(
      DayGetApp(
        initialRoute: 'chat',
        storage: DayGetStorage(
          chatMessages: MemoryEntityStore(const JsonCodec()),
          aiConsent: consentBackend,
        ),
        agentRuntime: runtime,
      ),
    );
    await tester.pumpAndSettle();

    // 在示例回答文字上长按选中一句话。
    final text = tester.getTopLeft(
      find.descendant(
        of: find.byKey(const ValueKey('example-answer')),
        matching: find.byType(SelectableText),
      ),
    );
    await tester.longPressAt(text + const Offset(30, 14));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    // 直接弹提问框（不再多点一层菜单），引用句可见，原文仍在。
    expect(find.byKey(const ValueKey('annotation-composer')), findsOneWidget);
    expect(find.byKey(const ValueKey('composer-quote')), findsOneWidget);
    expect(find.text('重新划选'), findsOneWidget);
    expect(find.text('标注'), findsOneWidget);
    expect(find.text('仅高亮'), findsNothing, reason: '示例区不落库纯高亮');
    expect(find.byType(SelectableText), findsOneWidget, reason: '原文仍可见');

    await tester.enterText(find.byType(TextField).last, '这句话为什么重要？');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('composer-ask')));
    await tester.pumpAndSettle();

    expect(runtime.inputs.length, 1);
    final prompt = runtime.inputs.single;
    expect(prompt, contains('关于「'));
    expect(prompt, contains('这句话为什么重要？'));
    expect(find.text('叶绿体是光合作用的场所。'), findsOneWidget);
    expect(find.byKey(const ValueKey('example-answer')), findsNothing);
  });

  testWidgets('多轮对话：第二轮请求带上此前完成的问答历史', (tester) async {
    final consentBackend = MemoryStorageBackend();
    await seedConsented(consentBackend);
    final runtime = FakeAgentRuntime(
      replies: [
        const FakeReply.text('第一轮回答'),
        const FakeReply.text('第二轮回答'),
      ],
    );
    await tester.pumpWidget(
      DayGetApp(
        initialRoute: 'chat',
        storage: DayGetStorage(
          chatMessages: MemoryEntityStore(const JsonCodec()),
          aiConsent: consentBackend,
        ),
        agentRuntime: runtime,
      ),
    );
    await tester.pumpAndSettle();

    await sendText(tester, '第一轮问题');
    await sendText(tester, '第二轮问题');

    expect(runtime.inputs, ['第一轮问题', '第二轮问题']);
    expect(runtime.sentHistories[0], isEmpty);
    expect(runtime.sentHistories[1], const [
      AgentTurn.user('第一轮问题'),
      AgentTurn.assistant('第一轮回答'),
    ]);
  });

  testWidgets('运行时出错：显示错误提示，不显示半截助手回复', (tester) async {
    final consentBackend = MemoryStorageBackend();
    await seedConsented(consentBackend);
    await tester.pumpWidget(
      DayGetApp(
        initialRoute: 'chat',
        storage: DayGetStorage(
          chatMessages: MemoryEntityStore(const JsonCodec()),
          aiConsent: consentBackend,
        ),
        agentRuntime: FakeAgentRuntime(
          replies: [const FakeReply.failure('网络断开，请稍后重试')],
        ),
      ),
    );
    await tester.pumpAndSettle();
    await sendText(tester, '你好');
    expect(find.text('网络断开，请稍后重试'), findsOneWidget);
  });
}
