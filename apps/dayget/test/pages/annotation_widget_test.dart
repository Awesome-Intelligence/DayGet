import 'package:dayget/app.dart';
import 'package:dayget/chat/annotation.dart';
import 'package:dayget/chat/answer_document.dart';
import 'package:dayget/chat/conversation_message.dart';
import 'package:dayget/chat/conversation_repository.dart';
import 'package:dayget/chat/dayget_storage.dart';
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


/// 长按回答文本靠前的位置（词内）触发选区与上下文菜单。
Future<void> _longPressAnswerText(WidgetTester tester) async {
  final topLeft = tester.getTopLeft(find.byType(SelectableText));
  await tester.longPressAt(topLeft + const Offset(30, 14));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('整段连续文本渲染：单 SelectableText、高亮与①②③徽章、详情、orphan', (
    tester,
  ) async {
    final store = await seedStore();
    final runtime = FakeAgentRuntime();
    await tester.pumpWidget(
      DayGetApp(
        initialRoute: 'chat',
        storage: DayGetStorage(
          chatMessages: store,
          aiConsent: await consented(),
        ),
        agentRuntime: runtime,
      ),
    );
    await tester.pumpAndSettle();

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

    // 点徽章看问题/答案。
    await tester.tap(find.byKey(const ValueKey('annotation-badge-a1')));
    await tester.pumpAndSettle();
    expect(find.text('标注详情'), findsOneWidget);
    expect(find.text('「光合作用」'), findsWidgets);
    expect(find.text('什么是光合作用？'), findsWidgets);
    expect(find.text('光合作用是…'), findsWidgets);
    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();
    expect(find.text('标注详情'), findsNothing);

    // 纯高亮点开提示不参与批问。
    await tester.tap(find.byKey(const ValueKey('annotation-badge-a3')));
    await tester.pumpAndSettle();
    expect(find.text('纯高亮（没有问题，不参与批问）'), findsOneWidget);
    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();

    // 未定位标注收进专区，展示 quote/问题，点开提示原文已变化。
    expect(find.text('未定位标注（1）'), findsOneWidget);
    expect(find.text('「已经删掉的句子」'), findsOneWidget);
    expect(find.text('问题：还有吗？'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('orphan-annotation-a4')));
    await tester.pumpAndSettle();
    expect(find.text('原文已变化，无法定位到原文'), findsOneWidget);
    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();
  });

  testWidgets('已有高亮可点开看问题/答案、可删除，删除后徽章重新编号', (tester) async {
    final store = await seedStore();
    await tester.pumpWidget(
      DayGetApp(
        initialRoute: 'chat',
        storage: DayGetStorage(
          chatMessages: store,
          aiConsent: await consented(),
        ),
        agentRuntime: FakeAgentRuntime(),
      ),
    );
    await tester.pumpAndSettle();

    // 点徽章打开 a2 → 删除。
    await tester.tap(find.byKey(const ValueKey('annotation-badge-a2')));
    await tester.pumpAndSettle();
    expect(find.text('光能是什么？'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('delete-annotation-a2')));
    await tester.pumpAndSettle();
    expect(find.text('标注详情'), findsNothing);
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

  testWidgets('重叠标注：两条高亮都渲染、徽章都出现、可分别打开', (tester) async {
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
    await tester.pumpWidget(
      DayGetApp(
        initialRoute: 'chat',
        storage: DayGetStorage(
          chatMessages: store,
          aiConsent: await consented(),
        ),
        agentRuntime: FakeAgentRuntime(),
      ),
    );
    await tester.pumpAndSettle();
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
    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();
  });

  testWidgets('批问：一键只发有问题的 active 标注，答案按序号回填并呈现', (tester) async {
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
    await tester.pumpWidget(
      DayGetApp(
        initialRoute: 'chat',
        storage: DayGetStorage(
          chatMessages: store,
          aiConsent: await consented(),
        ),
        agentRuntime: runtime,
      ),
    );
    await tester.pumpAndSettle();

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

    // 答案按 annotationId 回填到对应标注，点徽章可见新答案。
    await tester.tap(find.byKey(const ValueKey('annotation-badge-a2')));
    await tester.pumpAndSettle();
    expect(find.text('新答案二'), findsWidgets);
    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('annotation-badge-a1')));
    await tester.pumpAndSettle();
    expect(find.text('新答案一'), findsWidgets);
    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();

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
    await tester.pumpWidget(
      DayGetApp(
        initialRoute: 'chat',
        storage: DayGetStorage(
          chatMessages: store,
          aiConsent: await consented(),
        ),
        agentRuntime: FakeAgentRuntime(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('annotation-badge-p1')), findsOneWidget);
    expect(find.byKey(const ValueKey('batch-ask-m2')), findsNothing);
  });

  testWidgets('长按选中文本 → 菜单出现「标注提问」「高亮」；点高亮直接建纯高亮', (
    tester,
  ) async {
    final store = MemoryEntityStore(const JsonCodec());
    const text = '光合作用是植物利用光能合成有机物的过程。';
    final document = AnswerDocument.parse(text, messageId: 'm3');
    await ConversationRepository(store).save(
      ConversationMessage(
        id: 'm3',
        seq: 1,
        role: MessageRole.assistant,
        text: text,
        document: document,
      ),
    );
    await tester.pumpWidget(
      DayGetApp(
        initialRoute: 'chat',
        storage: DayGetStorage(
          chatMessages: store,
          aiConsent: await consented(),
        ),
        agentRuntime: FakeAgentRuntime(),
      ),
    );
    await tester.pumpAndSettle();

    await _longPressAnswerText(tester);
    await tester.pumpAndSettle();
    expect(find.text('标注提问'), findsOneWidget);
    expect(find.text('高亮'), findsOneWidget);

    await tester.tap(find.text('高亮'));
    await tester.pumpAndSettle();
    expect(find.text('标注提问'), findsNothing, reason: '菜单收起');
    expect(highlightedTexts(tester), isNotEmpty);
    expect(find.text('高亮'), findsOneWidget, reason: '新增纯高亮徽章');
    expect(find.byKey(const ValueKey('batch-ask-m3')), findsNothing);
  });

  testWidgets('长按选中 → 标注提问弹窗输入问题并创建标注', (tester) async {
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
    await tester.pumpWidget(
      DayGetApp(
        initialRoute: 'chat',
        storage: DayGetStorage(
          chatMessages: store,
          aiConsent: await consented(),
        ),
        agentRuntime: FakeAgentRuntime(),
      ),
    );
    await tester.pumpAndSettle();

    await _longPressAnswerText(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('标注提问'));
    await tester.pumpAndSettle();
    expect(find.text('标注'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, '这句话什么意思？');
    await tester.tap(find.text('标注'));
    await tester.pumpAndSettle();
    expect(find.text('这句话什么意思？'), findsOneWidget);
    expect(find.text('批问 1 条'), findsOneWidget);
  });

  testWidgets('点空白取消选区：菜单收起、选区折叠', (tester) async {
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
    await tester.pumpWidget(
      DayGetApp(
        initialRoute: 'chat',
        storage: DayGetStorage(
          chatMessages: store,
          aiConsent: await consented(),
        ),
        agentRuntime: FakeAgentRuntime(),
      ),
    );
    await tester.pumpAndSettle();

    await _longPressAnswerText(tester);
    await tester.pumpAndSettle();
    expect(find.text('高亮'), findsOneWidget);

    // 点回答气泡内文本外空白（左上内边距处）。
    final bubble = tester.getRect(find.byType(SelectableText));
    await tester.tapAt(bubble.topLeft + const Offset(0, -4));
    await tester.pumpAndSettle();
    expect(find.text('高亮'), findsNothing, reason: '菜单收起');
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
  });

  testWidgets('点高亮文本打开标注详情（问题/答案）', (tester) async {
    final store = await seedStore();
    await tester.pumpWidget(
      DayGetApp(
        initialRoute: 'chat',
        storage: DayGetStorage(
          chatMessages: store,
          aiConsent: await consented(),
        ),
        agentRuntime: FakeAgentRuntime(),
      ),
    );
    await tester.pumpAndSettle();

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
    expect(find.text('标注详情'), findsOneWidget);
    expect(find.text('光能是什么？'), findsWidgets);
    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();
    expect(find.text('标注详情'), findsNothing);
  });
}
