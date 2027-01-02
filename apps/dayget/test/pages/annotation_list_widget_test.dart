import 'package:dayget/chat/annotation.dart';
import 'package:dayget/chat/answer_document.dart';
import 'package:dayget/chat/conversation_message.dart';
import 'package:dayget/chat/conversation_repository.dart';
import 'package:dayget/pages/annotation_list_page.dart';
import 'package:dayget/pages/chat_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart' show JsonCodec, MemoryEntityStore;
import 'package:kit/kit_ui.dart' show KitFilterChip, StatsCard;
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
    // 去重：批问条目不挂「问」chip，同一问题只出现一次（问题行）；
    // 纯高亮无问题行，保留「高亮」标记；不出现①②编号。
    expect(find.text('①'), findsNothing);
    expect(find.text('问'), findsNothing);
    expect(find.text('什么是光合作用？'), findsOneWidget);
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
    expect(answerText.style?.fontWeight, FontWeight.w600);
    expect(find.byKey(const ValueKey('answer-disclaimer')), findsOneWidget);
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

    // 展开没回答的 a2：显示「还没回答」+ 重试按钮。
    await tester.tap(find.byKey(const ValueKey('annotation-list-item-a2')));
    await tester.pumpAndSettle();
    expect(find.text('还没回答'), findsOneWidget);
    expect(find.byKey(const ValueKey('list-retry-a2')), findsOneWidget);

    // 点重试 → 先进入生成中状态（请求未完成）。
    await tester.tap(find.byKey(const ValueKey('list-retry-a2')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));
    expect(find.byKey(const ValueKey('list-generating-a2')), findsOneWidget);
    expect(find.text('生成中…'), findsOneWidget);

    // 等流式完成（fake 分块有 200ms 定时延迟，需要推进时钟）：答案回填显示。
    await tester.pump(const Duration(milliseconds: 250));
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
    // 左滑后先弹底座 DeleteConfirmDialog 二次确认，确认才删除。
    expect(find.text('删除这条标注？'), findsOneWidget);
    await tester.tap(find.text('删除').last);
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
    // 原始错误不外露：批问失败文案使用分类后的网络错误说明。
    expect(find.textContaining('一起回答失败：网络连接失败，请检查网络后重试'), findsOneWidget);
    expect(find.byKey(const ValueKey('list-retry-a2')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('list-retry-a2')));
    await tester.pumpAndSettle();
    expect(runtime.inputs.length, 2);
    expect(find.text('失败后重试答案二'), findsOneWidget);
    expect(find.textContaining('一起回答失败'), findsNothing);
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
  testWidgets('标注清单：分组标题用对话主题，无主题才回退对话 #seq', (tester) async {
    final store = MemoryEntityStore(const JsonCodec());
    final now = DateTime.now();
    const text = '回答正文。';
    final doc = AnswerDocument.parse(text, messageId: 'm10');
    final ann = Annotation.create(
      id: 'm10-a',
      messageId: 'm10',
      documentText: doc.plainText,
      start: 0,
      end: 2,
      question: '问题？',
    );
    await ConversationRepository(store).save(
      ConversationMessage(
        id: 'u10',
        seq: 1,
        role: MessageRole.user,
        text: '劳动合同试用期怎么算？',
        createdAt: now,
      ),
    );
    await ConversationRepository(store).save(
      ConversationMessage(
        id: 'm10',
        seq: 2,
        role: MessageRole.assistant,
        text: text,
        document: doc,
        annotations: [ann],
        createdAt: now,
      ),
    );
    await pumpSeeded(tester, store: store);
    await openList(tester);
    expect(find.text('今天 · 劳动合同试用期怎么算？'), findsOneWidget);
    expect(find.text('今天 · 对话 #2'), findsNothing);
  });

  testWidgets('标注清单：统一小字状态标签（未读/还没答/还没问过），展开后变已读', (tester) async {
    final store = await seedStore();
    await pumpSeeded(tester, store: store);
    await openList(tester);
    expect(
      find.byKey(const ValueKey('list-status-unread-a1')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('list-status-unanswered-a2')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('list-status-highlightOnly-a3')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('list-status-unanswered-a4')),
      findsOneWidget,
    );
    expect(find.text('未读'), findsOneWidget);
    // 状态小字标签按行定位（底部复习小结 StatsCard 也有同名统计标题）。
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('annotation-list-item-a2')),
        matching: find.text('还没答'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('annotation-list-item-a4')),
        matching: find.text('还没答'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('annotation-list-item-a3')),
        matching: find.text('还没问过'),
      ),
      findsOneWidget,
    );
    // 旧版常驻圆点体系仍是移除状态；build 6 未读弱化为浅灰小字 + 6pt 小圆点。
    expect(find.byKey(const ValueKey('list-dot-unread-a1')), findsNothing);
    expect(find.byKey(const ValueKey('list-dot-unanswered-a2')), findsNothing);
    final unreadDot = find.byKey(const ValueKey('status-unread-dot'));
    expect(unreadDot, findsOneWidget, reason: '未读带小圆点');
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('list-status-unread-a1')),
        matching: unreadDot,
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('list-status-read-a1')),
        matching: unreadDot,
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('list-status-read-a1')),
        matching: find.text('已读'),
      ),
      findsNothing,
      reason: 'a1 此时仍未读，还没有已读标签',
    );

    await tester.tap(find.byKey(const ValueKey('annotation-list-item-a1')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('list-status-unread-a1')),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('list-status-read-a1')), findsOneWidget);
    expect(find.byKey(const ValueKey('status-unread-dot')), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('list-status-read-a1')),
        matching: find.text('已读'),
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('list-status-unanswered-a2')),
      findsOneWidget,
    );
  });

  testWidgets('标注清单：首次删除轻提示 + 只有左滑删除（二次确认，长按无菜单）', (tester) async {
    final store = await seedStore();
    await pumpSeeded(tester, store: store);
    await openList(tester);
    expect(find.byKey(const ValueKey('list-delete-hint')), findsOneWidget);
    expect(find.text('左滑标注可删除'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('list-delete-hint-dismiss')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('list-delete-hint')), findsNothing);

    // 长按不再弹自造删除/取消 sheet，也不弹确认框（删除只有左滑 + 确认）。
    await tester.longPress(
      find.byKey(const ValueKey('annotation-list-item-a2')),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('list-longpress-delete-a2')), findsNothing);
    expect(find.byKey(const ValueKey('list-longpress-cancel-a2')), findsNothing);
    expect(find.text('删除这条标注？'), findsNothing);
    expect(find.byKey(const ValueKey('annotation-list-item-a2')), findsOneWidget);

    // 左滑 → 二次确认：取消弹回保留。
    await tester.drag(
      find.byKey(const ValueKey('list-dismiss-a2')),
      const Offset(-600, 0),
    );
    await tester.pumpAndSettle();
    expect(find.text('删除这条标注？'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('annotation-list-item-a2')), findsOneWidget);

    // 再左滑 → 确认删除。
    await tester.drag(
      find.byKey(const ValueKey('list-dismiss-a2')),
      const Offset(-600, 0),
    );
    await tester.pumpAndSettle();
    expect(find.text('删除这条标注？'), findsOneWidget);
    await tester.tap(find.text('删除').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('annotation-list-item-a2')), findsNothing);
  });

  testWidgets('标注清单：复习小结统计 + 只看还没答筛选', (tester) async {
    final store = await seedStore();
    await pumpSeeded(tester, store: store);
    await openList(tester);
    final listScrollable = find
        .descendant(
          of: find.byType(AnnotationListPage),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('list-review-summary')),
      100,
      scrollable: listScrollable,
    );
    await tester.pumpAndSettle();
    expect(find.text('复习小结'), findsOneWidget);
    // 汇总卡接线底座 StatsCard：全部 / 已回答 / 还没答 / 还没问过 4 条真实统计。
    final stats = tester.widget<StatsCard>(
      find.byKey(const ValueKey('list-review-stats')),
    );
    expect(
      [for (final item in stats.stats) '${item.title}=${item.value}'],
      ['全部=4', '已回答=1', '还没答=2', '还没问过=1'],
    );

    await tester.ensureVisible(
      find.byKey(const ValueKey('list-review-filter')),
    );
    await tester.pumpAndSettle();
    // 「只看还没答」是可点筛选样式（KitFilterChip）：未选中 → 选中态可区分。
    expect(
      tester
          .widget<KitFilterChip>(
            find.byKey(const ValueKey('list-review-filter')),
          )
          .isSelected,
      isFalse,
    );
    await tester.tap(find.byKey(const ValueKey('list-review-filter')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<KitFilterChip>(
            find.byKey(const ValueKey('list-review-filter')),
          )
          .isSelected,
      isTrue,
    );
    expect(
      find.byKey(const ValueKey('annotation-list-item-a2')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('annotation-list-item-a4')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('annotation-list-item-a1')), findsNothing);
    expect(find.byKey(const ValueKey('annotation-list-item-a3')), findsNothing);

    await tester.ensureVisible(
      find.byKey(const ValueKey('list-review-filter')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('list-review-filter')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('annotation-list-item-a1')),
      findsOneWidget,
    );
  });

  testWidgets('标注清单：纯高亮折叠态即带半句前后文，展开后全文上下文与定位/收起分开', (tester) async {
    final store = await seedStore();
    await pumpSeeded(tester, store: store);
    await openList(tester);
    // 折叠态（未点开）就可见半句前后文。
    expect(find.byKey(const ValueKey('annotation-context-a3')), findsOneWidget);
    final folded = tester.widget<Text>(
      find.byKey(const ValueKey('annotation-context-a3')),
    );
    final foldedPlain = folded.textSpan!.toPlainText(
      includeSemanticsLabels: false,
    );
    expect(foldedPlain, contains('释放能量'));
    expect(foldedPlain, contains('呼吸作用'));

    await tester.tap(find.byKey(const ValueKey('annotation-list-item-a3')));
    await tester.pumpAndSettle();
    final contextWidget = tester.widget<Text>(
      find.byKey(const ValueKey('annotation-context-a3')),
    );
    final plain = contextWidget.textSpan!.toPlainText(
      includeSemanticsLabels: false,
    );
    expect(plain, contains('光合作用是植物利用光能合成有机物的过程。'));
    expect(plain, contains('释放能量'));
    expect(find.byKey(const ValueKey('list-jump-a3')), findsOneWidget);
    expect(find.byKey(const ValueKey('list-collapse-a3')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('list-collapse-a3')));
    await tester.pumpAndSettle();
    // 收起后回到折叠行：上下文仍在，展开区动作消失。
    expect(find.byKey(const ValueKey('annotation-context-a3')), findsOneWidget);
    expect(find.byKey(const ValueKey('list-jump-a3')), findsNothing);
  });

  testWidgets('标注清单：回答展示分层（结论/依据/仅供参考）', (tester) async {
    final store = MemoryEntityStore(const JsonCodec());
    const text = '光合作用是植物合成有机物的过程。';
    final doc = AnswerDocument.parse(text, messageId: 'm30');
    final ann = Annotation.create(
      id: 'm30-a',
      messageId: 'm30',
      documentText: doc.plainText,
      start: 0,
      end: 4,
      question: '是什么？',
    ).withAnswer('ans30');
    await ConversationRepository(store).save(
      ConversationMessage(
        id: 'm30',
        seq: 1,
        role: MessageRole.assistant,
        text: text,
        document: doc,
        annotations: [ann],
        answers: const [AnnotationAnswer(id: 'ans30', text: '结论一句话。依据在这里。')],
      ),
    );
    await pumpSeeded(tester, store: store);
    await openList(tester);
    await tester.tap(find.byKey(const ValueKey('annotation-list-item-m30-a')));
    await tester.pumpAndSettle();
    expect(find.text('结论一句话。'), findsOneWidget);
    expect(find.text('依据'), findsOneWidget);
    expect(find.text('依据在这里。'), findsOneWidget);
    expect(find.byKey(const ValueKey('answer-disclaimer')), findsOneWidget);
  });
}
