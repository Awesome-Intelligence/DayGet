import 'package:dayget/chat/annotation.dart';
import 'package:dayget/chat/answer_document.dart';
import 'package:dayget/chat/conversation_message.dart';
import 'package:dayget/chat/conversation_repository.dart';
import 'package:dayget/pages/annotation_list_page.dart';
import 'package:dayget/pages/chat_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart' show JsonCodec, MemoryEntityStore;
import 'package:kit_agent/kit_agent.dart';
import 'package:material_ui/material_ui.dart';

import 'annotation_test_support.dart';

void main() {
  testWidgets('标注清单：默认折叠摘要、点开展开问题回答、定位原文跳回并展开', (tester) async {
    final store = await seedStore();
    await pumpSeeded(tester, store: store);

    await openList(tester);
    // 不再有「点此跳回原文位置」小字；按来源分组。
    expect(find.text('点此跳回原文位置'), findsNothing);
    expect(find.text('对话 #1'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('annotation-list-item-a1')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('annotation-list-item-a2')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('annotation-list-item-a3')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('annotation-list-item-a4')),
      findsOneWidget,
    );
    // 默认折叠：答案不在摘要行里露出。
    expect(find.text('光合作用是…'), findsNothing);
    expect(find.text('问题：什么是光合作用？'), findsNothing);
    expect(find.byKey(const ValueKey('list-jump-a1')), findsNothing);
    // 批问有「问」标记，纯高亮无编号（不出现①②）。
    expect(find.text('①'), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('annotation-list-item-a1')),
        matching: find.text('问'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('annotation-list-item-a3')),
        matching: find.text('高亮'),
      ),
      findsOneWidget,
    );

    // 点开 a1：展开引用 + 问题（醒目）+ 回答（弱一档）。
    await tester.tap(find.byKey(const ValueKey('annotation-list-item-a1')));
    await tester.pumpAndSettle();
    expect(find.text('光合作用是…'), findsOneWidget);
    expect(find.text('「光合作用」'), findsOneWidget);
    final questionText = tester.widget<Text>(find.text('什么是光合作用？'));
    expect(questionText.style?.fontWeight, FontWeight.w600);
    final answerText = tester.widget<Text>(find.text('光合作用是…'));
    expect(answerText.style?.color, isNot(questionText.style?.color));
    expect(find.byKey(const ValueKey('list-jump-a1')), findsOneWidget);

    // 点「定位原文」→ 回到对话原文并展开该标注。
    await tester.tap(find.byKey(const ValueKey('list-jump-a1')));
    await tester.pumpAndSettle();
    expect(find.byType(AnnotationListPage), findsNothing);
    expect(find.byType(ChatPage), findsOneWidget);
    expect(
      find.byKey(const ValueKey('annotation-expansion-a1')),
      findsOneWidget,
    );
    expect(find.text('什么是光合作用？'), findsWidgets);
  });

  testWidgets('标注清单：未定位标注展开提示无法定位、没有定位按钮', (tester) async {
    final store = await seedStore();
    await pumpSeeded(tester, store: store);
    await openList(tester);
    await tester.tap(find.byKey(const ValueKey('annotation-list-item-a4')));
    await tester.pumpAndSettle();
    expect(find.text('原文已变化，无法定位'), findsOneWidget);
    expect(find.byKey(const ValueKey('list-jump-a4')), findsNothing);
  });

  testWidgets('标注清单：还没回答给状态与重试按钮；生成中转圈态；左滑删除', (tester) async {
    final store = await seedStore();
    final replyJson =
        '[{"annotationId":"a1","answer":"重试答案一"},'
        '{"annotationId":"a2","answer":"重试答案二"}]';
    final runtime = FakeAgentRuntime(
      replies: [FakeReply.text(replyJson, chunkSize: 200)],
      chunkDelay: const Duration(milliseconds: 200),
    );
    await pumpSeeded(tester, store: store, runtime: runtime);
    await openList(tester);

    // 展开没回答的 a2：显示「还没有回答」+ 重试按钮。
    await tester.tap(find.byKey(const ValueKey('annotation-list-item-a2')));
    await tester.pumpAndSettle();
    expect(find.text('还没有回答'), findsOneWidget);
    expect(find.byKey(const ValueKey('list-retry-a2')), findsOneWidget);

    // 点重试 → 先进入生成中状态（请求未完成）。
    await tester.tap(find.byKey(const ValueKey('list-retry-a2')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));
    expect(find.byKey(const ValueKey('list-generating-a2')), findsOneWidget);
    expect(find.text('生成中…'), findsOneWidget);

    // 等流式完成：答案回填显示。
    await tester.pumpAndSettle();
    expect(runtime.inputs.length, 1);
    expect(find.text('重试答案二'), findsOneWidget);
    expect(find.byKey(const ValueKey('list-retry-a2')), findsNothing);

    // 左滑删除（收起状态的单行入口 a1）。
    await tester.ensureVisible(
      find.byKey(const ValueKey('annotation-list-item-a1')),
    );
    await tester.pumpAndSettle();
    await tester.drag(
      find.byKey(const ValueKey('list-dismiss-a1')),
      const Offset(-600, 0),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('annotation-list-item-a1')), findsNothing);
    expect(
      find.byKey(const ValueKey('annotation-list-item-a2')),
      findsOneWidget,
    );
  });

  testWidgets('标注清单：批问失败显示失败原因并可重试成功', (tester) async {
    final store = await seedStore();
    final runtime = FakeAgentRuntime(
      replies: [
        const FakeReply.failure('网络断开'),
        const FakeReply.text(
          '[{"annotationId":"a1","answer":"重试答案一"},'
          '{"annotationId":"a2","answer":"失败后重试答案二"}]',
        ),
      ],
    );
    await pumpSeeded(tester, store: store, runtime: runtime);
    await openList(tester);
    await tester.tap(find.byKey(const ValueKey('annotation-list-item-a2')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('list-retry-a2')));
    await tester.pumpAndSettle();
    expect(find.textContaining('批问失败：网络断开'), findsOneWidget);
    expect(find.byKey(const ValueKey('list-retry-a2')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('list-retry-a2')));
    await tester.pumpAndSettle();
    expect(runtime.inputs.length, 2);
    expect(find.text('失败后重试答案二'), findsOneWidget);
    expect(find.textContaining('批问失败'), findsNothing);
  });

  testWidgets('标注清单：按日期与对话来源分组', (tester) async {
    final store = MemoryEntityStore(const JsonCodec());
    Future<void> seedMessage(
      String id,
      int seq,
      DateTime createdAt,
      String q,
    ) async {
      const text = '分组测试回答。';
      final document = AnswerDocument.parse(text, messageId: id);
      final annotation = Annotation.create(
        id: '$id-a',
        messageId: id,
        documentText: document.plainText,
        start: 0,
        end: 2,
        question: q,
      );
      await ConversationRepository(store).save(
        ConversationMessage(
          id: id,
          seq: seq,
          role: MessageRole.assistant,
          text: text,
          document: document,
          annotations: [annotation],
          createdAt: createdAt,
        ),
      );
    }

    final now = DateTime.now();
    await seedMessage('g1', 1, now, '今天的问题');
    await seedMessage('g2', 2, now.subtract(const Duration(days: 1)), '昨天的问题');
    await pumpSeeded(tester, store: store);
    await openList(tester);
    expect(find.text('今天 · 对话 #1'), findsOneWidget);
    expect(find.text('昨天 · 对话 #2'), findsOneWidget);
  });
}
