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

const String answerText =
    '光合作用是植物利用光能合成有机物的过程。\n\n'
    '- 呼吸作用释放能量\n'
    '- **叶绿体**是场所';
const String answerPlain =
    '光合作用是植物利用光能合成有机物的过程。\n'
    '• 呼吸作用释放能量\n'
    '• 叶绿体是场所';

Future<MemoryEntityStore> seedStore({DateTime? createdAt}) async {
  final store = MemoryEntityStore(const JsonCodec());
  final document = AnswerDocument.parse(answerText, messageId: 'm1');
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
      text: answerText,
      document: document,
      annotations: [a1, a2, pure, orphan],
      answers: const [AnnotationAnswer(id: 'ans1', text: '光合作用是…')],
      createdAt: createdAt,
    ),
  );
  return store;
}

Future<MemoryStorageBackend> consented() async {
  final backend = MemoryStorageBackend();
  await backend.write('{"aiConsentGiven.anthropic":true}');
  return backend;
}

/// 所有带背景色的 span（高亮/待确认/定位强调）。
List<TextSpan> highlightedSpans(WidgetTester tester) {
  final out = <TextSpan>[];
  for (final selectable in tester.widgetList<SelectableText>(
    find.byType(SelectableText),
  )) {
    final span = selectable.textSpan;
    if (span is! TextSpan) continue;
    void walk(InlineSpan node) {
      if (node is TextSpan) {
        if (node.style?.backgroundColor != null && node.text != null) {
          out.add(node);
        }
        for (final child in node.children ?? const <InlineSpan>[]) {
          walk(child);
        }
      }
    }

    walk(span);
  }
  return out;
}

List<String> highlightedTexts(WidgetTester tester) => [
  for (final span in highlightedSpans(tester)) span.text!,
];

TextSpan? spanForText(WidgetTester tester, String text) {
  for (final span in highlightedSpans(tester)) {
    if (span.text == text) return span;
  }
  return null;
}

/// 长按回答文本靠前的位置（词内）触发选区；松手出现底部横排选区菜单。
///
/// 默认点「标注提问」进提问框；[openComposer]=false 时停在菜单态（供选区/菜单专项测试）。
Future<void> longPressAnswerText(
  WidgetTester tester, {
  bool openComposer = true,
}) async {
  final topLeft = tester.getTopLeft(find.byType(SelectableText));
  await tester.longPressAt(topLeft + const Offset(30, 14));
  await tester.pumpAndSettle();
  expect(
    find.byKey(const ValueKey('selection-menu-ask')),
    findsOneWidget,
    reason: '松手后选区上方应出现横排选区菜单',
  );
  if (openComposer) {
    await tester.tap(find.byKey(const ValueKey('selection-menu-ask')));
    await tester.pumpAndSettle();
  }
}

Future<void> pumpSeeded(
  WidgetTester tester, {
  required MemoryEntityStore store,
  AgentRuntime? runtime,
}) async {
  await tester.pumpWidget(
    DayGetApp(
      initialRoute: 'chat',
      storage: DayGetStorage(chatMessages: store, aiConsent: await consented()),
      agentRuntime: runtime ?? FakeAgentRuntime(),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> deleteViaMenu(WidgetTester tester, String id) async {
  await tester.tap(find.byKey(ValueKey('annotation-menu-$id')));
  await tester.pumpAndSettle();
  await tester.tap(find.text('删除').last);
  await tester.pumpAndSettle();
  expect(find.text('删除这条标注？'), findsOneWidget);
  await tester.tap(find.text('删除').last);
  await tester.pumpAndSettle();
}

Future<void> openList(WidgetTester tester) async {
  // 顶栏不再放标注清单图标：走底部导航「标注清单」直达。
  await tester.tap(find.text('标注清单').last);
  await tester.pumpAndSettle();
  expect(find.byType(AnnotationListPage), findsOneWidget);
}
