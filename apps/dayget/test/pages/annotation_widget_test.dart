import 'package:dayget/app.dart';
import 'package:dayget/chat/annotation.dart';
import 'package:dayget/chat/answer_document.dart';
import 'package:dayget/chat/conversation_message.dart';
import 'package:dayget/chat/conversation_repository.dart';
import 'package:dayget/chat/dayget_storage.dart';
import 'package:dayget/pages/annotation_list_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart'
    show JsonCodec, MemoryEntityStore, MemoryStorageBackend;
import 'package:kit_agent/kit_agent.dart';
import 'package:material_ui/material_ui.dart';

const String _answerText =
    '光合作用是植物利用光能合成有机物的过程。\n\n'
    '- 呼吸作用释放能量\n'
    '- **叶绿体**是场所';
const String _answerPlain =
    '光合作用是植物利用光能合成有机物的过程。\n'
    '• 呼吸作用释放能量\n'
    '• 叶绿体是场所';

Future<MemoryEntityStore> seedStore() async {
  final store = MemoryEntityStore(const JsonCodec());
  final document = AnswerDocument.parse(_answerText, messageId: 'm1');
  final a1 = Annotation.create(
    id: 'a1',
    messageId: 'm1',
    documentText: document.plainText,
    start: 0,
    end: 4,
    question: '什么是光合作用？',
  ).withAnswer('ans1');
  final lightIndex = document.plainText.indexOf('光能');
  final a2 = Annotation.create(
    id: 'a2',
    messageId: 'm1',
    documentText: document.plainText,
    start: lightIndex,
    end: lightIndex + 2,
    question: '光能是什么？',
  );
  final breathIndex = document.plainText.indexOf('呼吸作用');
  final pure = Annotation.create(
    id: 'a3',
    messageId: 'm1',
    documentText: document.plainText,
    start: breathIndex,
    end: breathIndex + 4,
  );
  const orphan = Annotation(
    id: 'a4',
    messageId: 'm1',
    start: -1,
    end: -1,
    quote: '已经删掉的句子',
    prefix: '',
    suffix: '',
    question: '还有吗？',
    state: AnnotationState.orphan,
  );
  await ConversationRepository(store).save(
    ConversationMessage(
      id: 'm1',
      seq: 1,
      role: MessageRole.assistant,
      text: _answerText,
      document: document,
      annotations: [a1, a2, pure, orphan],
      answers: const [
        AnnotationAnswer(id: 'ans1', text: '光合作用是…'),
      ],
    ),
  );
  return store;
}

Future<MemoryStorageBackend> consented() async {
  final backend = MemoryStorageBackend();
  await backend.write('{"aiConsentGiven":true}');
  return backend;
}

List<String> highlightedTexts(WidgetTester tester) {
  final out = <String>[];
  for (final selectable in tester.widgetList<SelectableText>(
    find.byType(SelectableText),
  )) {
    final span = selectable.textSpan;
    if (span is! TextSpan) continue;
    for (final child in span.children ?? const <InlineSpan>[]) {
      if (child is TextSpan &&
          child.style?.backgroundColor != null &&
          child.text != null) {
        out.add(child.text!);
      }
    }
  }
  return out;
}

/// 长按回答文本靠前的位置（词内）触发选区；停顿后自动弹提问框。
Future<void> _longPressAnswerText(WidgetTester tester) async {
  final topLeft = tester.getTopLeft(find.byType(SelectableText));
  await tester.longPressAt(topLeft + const Offset(30, 14));
  // 选区停稳定时器（450ms）触发后自动弹提问框，再等浮层动画完成。
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pumpAndSettle();
}

Future<void> _pumpSeeded(
  WidgetTester tester, {
  required MemoryEntityStore store,
  AgentRuntime? runtime,
}) async {
  await tester.pumpWidget(
    DayGetApp(
      initialRoute: 'chat',
      storage: DayGetStorage(
        chatMessages: store,
        aiConsent: await consented(),
      ),
      agentRuntime: runtime ?? FakeAgentRuntime(),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('整段连续文本渲染：单 SelectableText、高亮与①②③徽章、就近展开、orphan', (
    tester,
  ) async {
    final store = await seedStore();
    await _pumpSeeded(tester, store: store);

    // 回答是整段连续文本：一个 SelectableText，不按块拆分。
    expect(find.byType(SelectableText), findsOneWidget);
    final selectable = tester.widget<SelectableText>(
      find.byType(SelectableText),
    );
    expect(
      selectable.textSpan!.toPlainText(includeSemanticsLabels: false),
      _answerPlain,
      reason: '段落/列表排版在连续文本里保留（项目符号保留在正文）',
    );

    // 高亮区间与整段文本共用字符偏移坐标系。
    final highlighted = highlightedTexts(tester);
    expect(highlighted, contains('光合作用'));
    expect(highlighted, contains('光能'));
    expect(highlighted, contains('呼吸作用'));

    // ①②③ 徽章按整段文本起点编号；纯高亮 a3 也占序号。
    expect(find.byKey(const ValueKey('annotation-badge-a1')), findsOneWidget);
    expect(find.byKey(const ValueKey('annotation-badge-a2')), findsOneWidget);
    expect(find.byKey(const ValueKey('annotation-badge-a3')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('annotation-badge-a1')),
        matching: find.text('①'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('annotation-badge-a2')),
        matching: find.text('②'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('annotation-badge-a3')),
        matching: find.text('③'),
      ),
      findsOneWidget,
    );

    // 点徽章：问题/答案就近展开在回答文本下方（不弹窗、不跳底部）。
    await tester.tap(find.byKey(const ValueKey('annotation-badge-a1')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('annotation-expansion-a1')),
      findsOneWidget,
    );
    expect(find.text('「光合作用」'), findsWidgets);
    expect(find.text('什么是光合作用？'), findsWidgets);
    expect(find.text('光合作用是…'), findsWidgets);
    final expansionTop = tester
        .getTopLeft(find.byKey(const ValueKey('annotation-expansion-a1')))
        .dy;
    final textBottom = tester.getBottomLeft(find.byType(SelectableText)).dy;
    expect(expansionTop, greaterThanOrEqualTo(textBottom - 1));
    expect(find.text('标注详情'), findsNothing, reason: '不再弹旧详情弹窗');

    // 纯高亮点开提示不参与批问。
    await tester.tap(find.byKey(const ValueKey('annotation-badge-a3')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('annotation-expansion-a3')),
      findsOneWidget,
    );
    expect(find.text('纯高亮（没有问题，不参与批问）'), findsOneWidget);

    // 未定位标注收进专区，详情就地展示。
    expect(find.text('未定位标注（1）'), findsOneWidget);
    expect(find.text('「已经删掉的句子」'), findsOneWidget);
    expect(find.text('问题：还有吗？'), findsOneWidget);
    expect(find.text('原文已变化，无法定位'), findsWidgets);
  });

  testWidgets('已有高亮可展开看问题/答案、可删除，删除后徽章重新编号', (tester) async {
    final store = await seedStore();
    await _pumpSeeded(tester, store: store);

    // 点徽章展开 a2 → 删除。
    await tester.tap(find.byKey(const ValueKey('annotation-badge-a2')));
    await tester.pumpAndSettle();
    expect(find.text('光能是什么？'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('delete-annotation-a2')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('annotation-expansion-a2')),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('annotation-badge-a2')), findsNothing);
    expect(highlightedTexts(tester), isNot(contains('光能')));
    // a3 重新编号为 ②。
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('annotation-badge-a3')),
        matching: find.text('②'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('重叠标注：两条高亮都渲染、徽章都出现、可分别展开', (tester) async {
    final store = MemoryEntityStore(const JsonCodec());
    const text = '光合作用是植物利用光能的过程。';
    final document = AnswerDocument.parse(text, messageId: 'm2');
    final a1 = Annotation.create(
      id: 'o1',
      messageId: 'm2',
      documentText: document.plainText,
      start: 0,
      end: 6,
      question: '问题一',
    );
    final a2 = Annotation.create(
      id: 'o2',
      messageId: 'm2',
      documentText: document.plainText,
      start: 4,
      end: 10,
      question: '问题二',
    );
    await ConversationRepository(store).save(
      ConversationMessage(
        id: 'm2',
        seq: 1,
        role: MessageRole.assistant,
        text: text,
        document: document,
        annotations: [a1, a2],
      ),
    );
    await _pumpSeeded(tester, store: store);
    expect(find.byType(SelectableText), findsOneWidget);
    expect(find.byKey(const ValueKey('annotation-badge-o1')), findsOneWidget);
    expect(find.byKey(const ValueKey('annotation-badge-o2')), findsOneWidget);
    expect(find.text('批问 2 条'), findsOneWidget);
    // 重叠区段仍被高亮（非重叠区段各自高亮），不会因为重叠而丢样式。
    final highlighted = highlightedTexts(tester);
    expect(highlighted.join(), contains('光合作用'));
    expect(highlighted.join(), contains('利用'));

    await tester.tap(find.byKey(const ValueKey('annotation-badge-o2')));
    await tester.pumpAndSettle();
    expect(find.text('问题二'), findsWidgets);
    expect(
      find.byKey(const ValueKey('annotation-expansion-o2')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('annotation-badge-o1')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('annotation-expansion-o1')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('annotation-expansion-o2')),
      findsNothing,
    );
  });

  testWidgets('批问：一键只发有问题的 active 标注，答案回填并就近展开', (tester) async {
    final store = await seedStore();
    final runtime = FakeAgentRuntime(
      replies: [
        const FakeReply.text(
          '```json\n[{"annotationId":"a1","answer":"新答案一"},'
          '{"annotationId":"a2","answer":"新答案二"}]\n```',
          chunkSize: 10,
        ),
      ],
    );
    await _pumpSeeded(tester, store: store, runtime: runtime);

    expect(find.text('批问 2 条'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('batch-ask-m1')));
    await tester.pumpAndSettle();

    expect(runtime.inputs.length, 1, reason: '一次批问只发一个请求');
    final prompt = runtime.inputs.single;
    expect(prompt, contains('annotationId=a1'));
    expect(prompt, contains('annotationId=a2'));
    expect(prompt, contains('问题：什么是光合作用？'));
    expect(prompt, contains('问题：光能是什么？'));
    expect(prompt, isNot(contains('a3')), reason: '纯高亮不进批问');
    expect(prompt, isNot(contains('a4')), reason: 'orphan 不进批问');
    expect(find.text('已回填 2 条'), findsOneWidget);

    // 点高亮对应徽章：答案就近展开在划线（回答文本）下方。
    await tester.tap(find.byKey(const ValueKey('annotation-badge-a2')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('annotation-expansion-a2')),
      findsOneWidget,
    );
    expect(find.text('新答案二'), findsWidgets);
    final expansionTop = tester
        .getTopLeft(find.byKey(const ValueKey('annotation-expansion-a2')))
        .dy;
    final textBottom = tester.getBottomLeft(find.byType(SelectableText)).dy;
    expect(expansionTop, greaterThanOrEqualTo(textBottom - 1));

    await tester.tap(find.byKey(const ValueKey('annotation-badge-a1')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('annotation-expansion-a1')),
      findsOneWidget,
    );
    expect(find.text('新答案一'), findsWidgets);

    // 纯高亮没有被回填（无勾选标记）。
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('annotation-badge-a3')),
        matching: find.byIcon(Icons.check_circle),
      ),
      findsNothing,
    );
  });

  testWidgets('只有纯高亮时不出现批问按钮', (tester) async {
    final store = MemoryEntityStore(const JsonCodec());
    const text = '只有一段可以高亮的回答。';
    final document = AnswerDocument.parse(text, messageId: 'm2');
    await ConversationRepository(store).save(
      ConversationMessage(
        id: 'm2',
        seq: 1,
        role: MessageRole.assistant,
        text: text,
        document: document,
        annotations: [
          Annotation.create(
            id: 'p1',
            messageId: 'm2',
            documentText: document.plainText,
            start: 0,
            end: 2,
          ),
        ],
      ),
    );
    await _pumpSeeded(tester, store: store);
    expect(find.byKey(const ValueKey('annotation-badge-p1')), findsOneWidget);
    expect(find.byKey(const ValueKey('batch-ask-m2')), findsNothing);
  });

  testWidgets('划完选词 → 自动弹提问框（带引用句、原文不遮、待确认高亮）→ 标注', (
    tester,
  ) async {
    final store = MemoryEntityStore(const JsonCodec());
    const text = '光合作用是植物利用光能合成有机物的过程。';
    final document = AnswerDocument.parse(text, messageId: 'm4');
    await ConversationRepository(store).save(
      ConversationMessage(
        id: 'm4',
        seq: 1,
        role: MessageRole.assistant,
        text: text,
        document: document,
      ),
    );
    await _pumpSeeded(tester, store: store);

    await _longPressAnswerText(tester);

    // 不再多一层菜单点击：停顿后提问框直接弹出。
    expect(find.byKey(const ValueKey('annotation-composer')), findsOneWidget);
    expect(find.text('标注提问'), findsWidgets);
    expect(find.byKey(const ValueKey('composer-quote')), findsOneWidget);
    expect(find.text('重新划选'), findsOneWidget);
    expect(find.text('仅高亮'), findsOneWidget);
    // 原文仍在屏幕上，待确认引用范围保持高亮可见。
    expect(find.byType(SelectableText), findsOneWidget);
    expect(highlightedTexts(tester), isNotEmpty);
    // 引用句默认带上划的那句。
    final quoteText = tester.widget<Text>(
      find.descendant(
        of: find.byKey(const ValueKey('composer-quote')),
        matching: find.byType(Text),
      ),
    );
    expect(quoteText.data, startsWith('「'));
    expect(quoteText.data, endsWith('」'));
    expect(
      text.contains(quoteText.data!.substring(1, quoteText.data!.length - 1)),
      isTrue,
    );

    await tester.enterText(find.byType(TextField).last, '这句话什么意思？');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('composer-ask')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('annotation-composer')), findsNothing);
    expect(find.text('这句话什么意思？'), findsWidgets);
    expect(find.text('批问 1 条'), findsOneWidget);
  });

  testWidgets('提问框点「仅高亮」直接建纯高亮（不挡主路径的备用入口）', (tester) async {
    final store = MemoryEntityStore(const JsonCodec());
    const text = '光合作用是植物利用光能合成有机物的过程。';
    final document = AnswerDocument.parse(text, messageId: 'm6');
    await ConversationRepository(store).save(
      ConversationMessage(
        id: 'm6',
        seq: 1,
        role: MessageRole.assistant,
        text: text,
        document: document,
      ),
    );
    await _pumpSeeded(tester, store: store);

    await _longPressAnswerText(tester);
    expect(find.byKey(const ValueKey('annotation-composer')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('composer-highlight')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('annotation-composer')), findsNothing);
    expect(highlightedTexts(tester), isNotEmpty);
    expect(find.text('高亮'), findsOneWidget, reason: '新增纯高亮徽章');
    expect(find.byKey(const ValueKey('batch-ask-m6')), findsNothing);
  });

  testWidgets('提问框点「重新划选」：关闭浮层并提示重新划选，选区清空', (tester) async {
    final store = MemoryEntityStore(const JsonCodec());
    const text = '光合作用是植物利用光能合成有机物的过程。';
    final document = AnswerDocument.parse(text, messageId: 'm7');
    await ConversationRepository(store).save(
      ConversationMessage(
        id: 'm7',
        seq: 1,
        role: MessageRole.assistant,
        text: text,
        document: document,
      ),
    );
    await _pumpSeeded(tester, store: store);

    await _longPressAnswerText(tester);
    await tester.tap(find.byKey(const ValueKey('composer-reselect')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('annotation-composer')), findsNothing);
    expect(find.text('请在原文上重新划选要引用的句子'), findsOneWidget);
    final editable = tester.state<EditableTextState>(
      find.descendant(
        of: find.byType(SelectableText),
        matching: find.byType(EditableText),
      ),
    );
    final selection = editable.textEditingValue.selection;
    expect(
      !selection.isValid || selection.isCollapsed,
      isTrue,
      reason: '选区已清空，可重新拖选',
    );
  });

  testWidgets('提问框点「取消」：关闭浮层、选区折叠、不新增标注', (tester) async {
    final store = MemoryEntityStore(const JsonCodec());
    const text = '光合作用是植物利用光能合成有机物的过程。';
    final document = AnswerDocument.parse(text, messageId: 'm5');
    await ConversationRepository(store).save(
      ConversationMessage(
        id: 'm5',
        seq: 1,
        role: MessageRole.assistant,
        text: text,
        document: document,
      ),
    );
    await _pumpSeeded(tester, store: store);

    await _longPressAnswerText(tester);
    expect(find.byKey(const ValueKey('annotation-composer')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('composer-cancel')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('annotation-composer')), findsNothing);
    final editable = tester.state<EditableTextState>(
      find.descendant(
        of: find.byType(SelectableText),
        matching: find.byType(EditableText),
      ),
    );
    final selection = editable.textEditingValue.selection;
    expect(
      !selection.isValid || selection.isCollapsed,
      isTrue,
      reason: '选区被取消',
    );
    expect(find.text('高亮'), findsNothing);
  });

  testWidgets('点高亮文本就近展开/收起标注详情（问题/答案）', (tester) async {
    final store = await seedStore();
    await _pumpSeeded(tester, store: store);

    final editable = tester.state<EditableTextState>(
      find.descendant(
        of: find.byType(SelectableText),
        matching: find.byType(EditableText),
      ),
    );
    final caret = editable.renderEditable
        .getLocalRectForCaret(
          TextPosition(offset: _answerPlain.indexOf('光能') + 1),
        )
        .center;
    final topLeft = tester.getTopLeft(find.byType(SelectableText));
    await tester.tapAt(topLeft + caret);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('annotation-expansion-a2')),
      findsOneWidget,
    );
    expect(find.text('光能是什么？'), findsWidgets);

    // 再点一次收起。
    await tester.tapAt(topLeft + caret);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('annotation-expansion-a2')),
      findsNothing,
    );
  });

  testWidgets('标注清单：只看标注复习（引用+问题+回答），点条目跳回原文并展开', (tester) async {
    final store = await seedStore();
    await _pumpSeeded(tester, store: store);

    await tester.tap(find.byTooltip('标注清单'));
    await tester.pumpAndSettle();
    expect(find.byType(AnnotationListPage), findsOneWidget);
    expect(find.byKey(const ValueKey('annotation-list-item-a1')), findsOneWidget);
    expect(find.byKey(const ValueKey('annotation-list-item-a2')), findsOneWidget);
    expect(find.byKey(const ValueKey('annotation-list-item-a3')), findsOneWidget);
    expect(find.byKey(const ValueKey('annotation-list-item-a4')), findsOneWidget);
    expect(find.text('问题：什么是光合作用？'), findsOneWidget);
    expect(find.text('回答：光合作用是…'), findsOneWidget);
    expect(find.text('问题：光能是什么？'), findsOneWidget);
    expect(find.text('还没有回答'), findsWidgets);
    expect(find.text('纯高亮（没有问题）'), findsOneWidget);
    expect(find.text('原文已变化，无法定位'), findsOneWidget);

    // 未定位（orphan）不能跳转：点了仍留在清单页。
    await tester.tap(find.byKey(const ValueKey('annotation-list-item-a4')));
    await tester.pumpAndSettle();
    expect(find.byType(AnnotationListPage), findsOneWidget);

    // 点 a2 → 回到对话原文位置并展开该标注。
    await tester.tap(find.byKey(const ValueKey('annotation-list-item-a2')));
    await tester.pumpAndSettle();
    expect(find.byType(AnnotationListPage), findsNothing);
    expect(find.byType(SelectableText), findsOneWidget);
    expect(
      find.byKey(const ValueKey('annotation-expansion-a2')),
      findsOneWidget,
    );
    expect(find.text('光能是什么？'), findsWidgets);
  });
}
