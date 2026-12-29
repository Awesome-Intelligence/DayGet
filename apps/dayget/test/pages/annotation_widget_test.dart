import 'package:dayget/app.dart';
import 'package:dayget/chat/annotation.dart';
import 'package:dayget/chat/block_parser.dart';
import 'package:dayget/chat/conversation_message.dart';
import 'package:dayget/chat/conversation_repository.dart';
import 'package:dayget/chat/dayget_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart'
    show JsonCodec, MemoryEntityStore, MemoryStorageBackend;
import 'package:kit_agent/kit_agent.dart';
import 'package:material_ui/material_ui.dart';

const String _answerText = '光合作用是植物利用光能合成有机物的过程。\n\n呼吸作用释放能量。';

Future<MemoryEntityStore> seedStore() async {
  final store = MemoryEntityStore(const JsonCodec());
  final blocks = BlockParser.parse(_answerText, messageId: 'm1');
  final block0 = blocks[0].plainText;
  final a1 = Annotation.create(
    id: 'a1',
    messageId: 'm1',
    blockId: blocks[0].id,
    blockText: block0,
    start: 0,
    end: 4,
    question: '什么是光合作用？',
  ).withAnswer('ans1');
  final a2 = Annotation.create(
    id: 'a2',
    messageId: 'm1',
    blockId: blocks[0].id,
    blockText: block0,
    start: block0.indexOf('光能'),
    end: block0.indexOf('光能') + 2,
    question: '光能是什么？',
  );
  final pure = Annotation.create(
    id: 'a3',
    messageId: 'm1',
    blockId: blocks[1].id,
    blockText: blocks[1].plainText,
    start: 0,
    end: 4,
  );
  const orphan = Annotation(
    id: 'a4',
    messageId: 'm1',
    blockId: 'old-block',
    start: 0,
    end: 4,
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
      blocks: blocks,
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

void main() {
  testWidgets('注入标注后渲染高亮与①②③徽章，点徽章看问题/答案', (tester) async {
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

    // 高亮区间与渲染共用 plainText 坐标。
    final highlighted = highlightedTexts(tester);
    expect(highlighted, contains('光合作用'));
    expect(highlighted, contains('光能'));
    expect(highlighted, contains('呼吸作用'));

    // ①②③ 徽章按块顺序/起点编号；纯高亮 a3 也占序号。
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
    expect(find.text('光合作用是…'), findsOneWidget);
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
    expect(find.text('新答案二'), findsOneWidget);
    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('annotation-badge-a1')));
    await tester.pumpAndSettle();
    expect(find.text('新答案一'), findsOneWidget);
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
    final blocks = BlockParser.parse('只有一段可以高亮的回答。', messageId: 'm2');
    await ConversationRepository(store).save(
      ConversationMessage(
        id: 'm2',
        seq: 1,
        role: MessageRole.assistant,
        text: '只有一段可以高亮的回答。',
        blocks: blocks,
        annotations: [
          Annotation.create(
            id: 'p1',
            messageId: 'm2',
            blockId: blocks.single.id,
            blockText: blocks.single.plainText,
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
}
