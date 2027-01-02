import 'package:dayget/chat/annotation.dart';
import 'package:dayget/chat/answer_document.dart';
import 'package:dayget/chat/conversation_message.dart';
import 'package:dayget/i18n/dayget_strings.dart';
import 'package:dayget/chat/conversation_repository.dart';
import 'package:dayget/widgets/annotatable_text.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart' show JsonCodec, MemoryEntityStore;
import 'package:kit/kit_ui.dart' show Header;
import 'package:kit_agent/kit_agent.dart';
import 'package:material_ui/material_ui.dart';

import 'annotation_test_support.dart';

void main() {
  testWidgets('整段连续文本渲染：明确标注样式、无编号、单行入口、展开不并存、orphan', (tester) async {
    final store = await seedStore();
    await pumpSeeded(tester, store: store);

    // 回答是整段连续文本：一个 SelectableText，不按块拆分。
    expect(find.byType(SelectableText), findsOneWidget);
    final selectable = tester.widget<SelectableText>(
      find.byType(SelectableText),
    );
    expect(
      selectable.textSpan!.toPlainText(includeSemanticsLabels: false),
      answerPlain,
      reason: '段落/列表排版在连续文本里保留（项目符号保留在正文）',
    );

    // 明确标注样式：浅品牌色底 + 下划线（不是系统灰底选区）。
    final highlighted = highlightedSpans(tester);
    expect(highlightedTexts(tester), containsAll(['光合作用', '光能', '呼吸作用']));
    for (final span in highlighted) {
      expect(span.style?.decoration, TextDecoration.underline);
      expect(span.style?.decorationColor, isNotNull);
    }

    // 去重：批问条目不挂「问」chip（问题行本身就是问题，只出现一次）；
    // 纯高亮没有问题行，保留「高亮」标记；仍不出现①②编号。
    expect(find.text('①'), findsNothing);
    expect(find.text('②'), findsNothing);
    expect(find.text('问'), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('annotation-badge-a1')),
        matching: find.text('什么是光合作用？'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('annotation-badge-a3')),
        matching: find.text('高亮'),
      ),
      findsOneWidget,
    );
    // 入口是纵向单行清单（按原文顺序）。
    final a1Top = tester
        .getTopLeft(find.byKey(const ValueKey('annotation-badge-a1')))
        .dy;
    final a2Top = tester
        .getTopLeft(find.byKey(const ValueKey('annotation-badge-a2')))
        .dy;
    final a3Top = tester
        .getTopLeft(find.byKey(const ValueKey('annotation-badge-a3')))
        .dy;
    expect(a1Top, lessThan(a2Top));
    expect(a2Top, lessThan(a3Top));

    // 点入口：问题/答案就近展开在回答文本下方；对应单行入口收起，不并存。
    await tester.tap(find.byKey(const ValueKey('annotation-badge-a1')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('annotation-expansion-a1')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('annotation-badge-a1')), findsNothing);
    expect(find.byKey(const ValueKey('annotation-badge-a2')), findsOneWidget);
    expect(find.text('「光合作用」'), findsWidgets);
    expect(find.text('什么是光合作用？'), findsWidgets);
    expect(find.text('光合作用是…'), findsWidgets);
    final expansionTop = tester
        .getTopLeft(find.byKey(const ValueKey('annotation-expansion-a1')))
        .dy;
    final textBottom = tester.getBottomLeft(find.byType(SelectableText)).dy;
    expect(expansionTop, greaterThanOrEqualTo(textBottom - 1));
    expect(find.text('标注详情'), findsNothing, reason: '不再弹旧详情弹窗');
    expect(find.byKey(const ValueKey('delete-annotation-a1')), findsNothing);

    // 点高亮文本展开的卡片同样只留大卡片。
    await tester.tap(find.byKey(const ValueKey('annotation-badge-a3')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('annotation-expansion-a3')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('annotation-badge-a3')), findsNothing);
    expect(find.byKey(const ValueKey('annotation-badge-a1')), findsOneWidget);
    // 纯高亮展开卡片用用户语言的「还没问过」+ 半句上下文，不再出现系统腔。
    expect(find.text('还没问过'), findsOneWidget);
    expect(find.textContaining('纯高亮'), findsNothing);

    // 未定位标注收进专区，详情就地展示。
    expect(find.text('找不到原文的标注（1）'), findsOneWidget);
    expect(find.text('「已经删掉的句子」'), findsOneWidget);
    expect(find.text('问题：还有吗？'), findsOneWidget);
    expect(find.text('原文已变化，无法定位'), findsWidgets);
  });

  testWidgets('高亮-回答联动：点回答/入口原文高亮加粗；点原文高亮展开对应回答', (tester) async {
    final store = await seedStore();
    await pumpSeeded(tester, store: store);

    // 初始所有高亮都是细下划线（已标注态，不像超链接）。
    final normalThickness = AnnotatableText.annotationUnderlineThickness;
    final focusedThickness = AnnotatableText.focusedUnderlineThickness;
    expect(normalThickness, lessThan(1.0));
    expect(
      spanForText(tester, '光能')?.style?.decorationThickness,
      normalThickness,
    );
    final normalAlpha = spanForText(tester, '光能')!.style!.backgroundColor!.a;

    // 点入口 a2 → 展开回答卡片并聚焦原文「光能」（加深 + 闪烁，其余变淡）。
    await tester.tap(find.byKey(const ValueKey('annotation-badge-a2')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('annotation-expansion-a2')),
      findsOneWidget,
    );
    expect(
      spanForText(tester, '光能')?.style?.decorationThickness,
      focusedThickness,
    );
    expect(
      spanForText(tester, '光合作用')?.style?.decorationThickness,
      normalThickness,
    );
    final focusedAlpha = spanForText(tester, '光能')!.style!.backgroundColor!.a;
    final dimAlpha = spanForText(tester, '光合作用')!.style!.backgroundColor!.a;
    expect(focusedAlpha, greaterThan(normalAlpha));
    expect(dimAlpha, lessThan(normalAlpha));

    // 点回答卡片正文 → 再次定位原文高亮（保持/恢复）。
    await tester.tap(find.byKey(const ValueKey('annotation-expansion-a2')));
    await tester.pumpAndSettle();
    expect(
      spanForText(tester, '光能')?.style?.decorationThickness,
      focusedThickness,
    );

    // 点原文高亮「光合作用」→ 展开对应回答 a1 并切换聚焦。
    final editable = tester.state<EditableTextState>(
      find.descendant(
        of: find.byType(SelectableText),
        matching: find.byType(EditableText),
      ),
    );
    final caret = editable.renderEditable
        .getLocalRectForCaret(const TextPosition(offset: 1))
        .center;
    final topLeft = tester.getTopLeft(find.byType(SelectableText));
    await tester.tapAt(topLeft + caret);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('annotation-expansion-a1')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('annotation-expansion-a2')), findsNothing);
    expect(find.text('什么是光合作用？'), findsWidgets);
    expect(
      spanForText(tester, '光合作用')?.style?.decorationThickness,
      focusedThickness,
    );
    expect(
      spanForText(tester, '光能')?.style?.decorationThickness,
      normalThickness,
    );
  });

  testWidgets('删除收进小菜单/长按 + 二次确认，删除后高亮消失', (tester) async {
    final store = await seedStore();
    await pumpSeeded(tester, store: store);

    await tester.tap(find.byKey(const ValueKey('annotation-badge-a2')));
    await tester.pumpAndSettle();
    await deleteViaMenu(tester, 'a2');
    expect(find.byKey(const ValueKey('annotation-expansion-a2')), findsNothing);
    expect(find.byKey(const ValueKey('annotation-badge-a2')), findsNothing);
    expect(highlightedTexts(tester), isNot(contains('光能')));

    // 单行入口长按也能删（a3）。
    await tester.longPress(find.byKey(const ValueKey('annotation-badge-a3')));
    await tester.pumpAndSettle();
    expect(find.text('删除这条标注？'), findsOneWidget);
    await tester.tap(find.text('删除').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('annotation-badge-a3')), findsNothing);
    expect(highlightedTexts(tester), isNot(contains('呼吸作用')));
  });

  testWidgets('重叠标注：两条高亮都渲染、入口都在、展开只留对应大卡片', (tester) async {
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
    await pumpSeeded(tester, store: store);
    expect(find.byType(SelectableText), findsOneWidget);
    expect(find.byKey(const ValueKey('annotation-badge-o1')), findsOneWidget);
    expect(find.byKey(const ValueKey('annotation-badge-o2')), findsOneWidget);
    // 批问入口在：文案「一起问这N个」（N=当前待问数），无计数 chip、无「批问」生词。
    expect(find.byKey(const ValueKey('batch-ask-m2')), findsOneWidget);
    expect(find.text(DayGetStrings.chinese.batchAskTogether(2)), findsOneWidget);
    expect(find.textContaining('批问'), findsNothing);
    expect(highlightedTexts(tester).join(), contains('光合作用'));
    expect(highlightedTexts(tester).join(), contains('利用'));

    await tester.tap(find.byKey(const ValueKey('annotation-badge-o2')));
    await tester.pumpAndSettle();
    expect(find.text('问题二'), findsWidgets);
    expect(
      find.byKey(const ValueKey('annotation-expansion-o2')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('annotation-badge-o2')), findsNothing);
    expect(find.byKey(const ValueKey('annotation-badge-o1')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('annotation-badge-o1')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('annotation-expansion-o1')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('annotation-expansion-o2')), findsNothing);
  });

  testWidgets('批问：提示词要求解释不复述，答案回填并就近展开', (tester) async {
    final store = await seedStore();
    final runtime = FakeAgentRuntime(
      replies: [
        const FakeReply.text(
          '```json\n[{"annotationId":"a1","answer":"新答案一"},{"annotationId":"a2","answer":"新答案二"}]\n```',
          chunkSize: 10,
        ),
      ],
    );
    await pumpSeeded(tester, store: store, runtime: runtime);

    expect(find.byKey(const ValueKey('batch-ask-m1')), findsOneWidget);
    expect(find.text(DayGetStrings.chinese.batchAskTogether(2)), findsOneWidget);
    expect(find.textContaining('批问'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('batch-ask-m1')));
    await tester.pumpAndSettle();

    expect(runtime.inputs.length, 1, reason: '一次批问只发一个请求');
    final prompt = runtime.inputs.single;
    expect(prompt, contains('annotationId=a1'));
    expect(prompt, contains('annotationId=a2'));
    expect(prompt, contains('问题：什么是光合作用？'));
    expect(prompt, contains('问题：光能是什么？'));
    expect(prompt, contains('不要复述或改写原文句子'));
    expect(prompt, contains('补充原文没有的信息'));
    expect(prompt, isNot(contains('a3')), reason: '纯高亮不进批问');
    expect(prompt, isNot(contains('a4')), reason: 'orphan 不进批问');
    expect(find.text('已回填 2 条'), findsOneWidget);

    // 点入口 a2：答案就近展开在划线（回答文本）下方。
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

    // 状态统一为小字标签：展开的 a1 已读，折叠的 a2 已读（刚展开看过），a3 纯高亮 → 还没问过；
    // 不再用无图例的对勾。
    expect(find.byIcon(Icons.check_circle), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('annotation-expansion-a1')),
        matching: find.text('已读'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('annotation-badge-a2')),
        matching: find.text('已读'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('annotation-badge-a3')),
        matching: find.text('还没问过'),
      ),
      findsOneWidget,
    );
    // 纯高亮折叠行已带半句前后文（不必展开）。
    final foldedContext = find.descendant(
      of: find.byKey(const ValueKey('annotation-badge-a3')),
      matching: find.byKey(const ValueKey('annotation-context-a3')),
    );
    expect(foldedContext, findsOneWidget);
    // 状态标签带 Semantics（不只靠颜色/形状）。
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('annotation-badge-a3')),
        matching: find.byWidgetPredicate(
          (widget) => widget is Semantics && widget.properties.label == '还没问过',
        ),
      ),
      findsOneWidget,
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
    await pumpSeeded(tester, store: store);
    expect(find.byKey(const ValueKey('annotation-badge-p1')), findsOneWidget);
    expect(find.byKey(const ValueKey('batch-ask-m2')), findsNothing);
  });

  testWidgets('划选选词 → 自动弹提问框（不吸附整句）；按钮主次与禁用提示；标注', (tester) async {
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
    await pumpSeeded(tester, store: store);

    final topLeft = tester.getTopLeft(find.byType(SelectableText));
    await tester.longPressAt(topLeft + const Offset(30, 14));
    await tester.pumpAndSettle();
    final editable = tester.state<EditableTextState>(
      find.descendant(
        of: find.byType(SelectableText),
        matching: find.byType(EditableText),
      ),
    );
    final selection = editable.textEditingValue.selection;
    final selected = text.substring(selection.start, selection.end);
    expect(selected, isNotEmpty);
    expect(selected.length, lessThan(text.length));
    await tester.tap(find.byKey(const ValueKey('selection-menu-ask')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('annotation-composer')), findsOneWidget);
    expect(find.text('标注提问'), findsWidgets);
    expect(find.byKey(const ValueKey('composer-quote')), findsOneWidget);
    expect(find.text('重新划选'), findsOneWidget);
    expect(find.text('仅高亮'), findsOneWidget);
    // 引用严格等于用户所选词，不吸附整句。
    final quoteText = tester.widget<Text>(
      find.descendant(
        of: find.byKey(const ValueKey('composer-quote')),
        matching: find.byType(Text),
      ),
    );
    expect(quoteText.data, '「$selected」');
    expect(quoteText.data, isNot('「$text」'));
    // 提问框升起后待确认范围是选区态：强底色、无下划线（与已标注细下划线区分）。
    final pendingSpan = spanForText(tester, selected);
    expect(pendingSpan, isNotNull);
    expect(pendingSpan!.style?.decoration, isNot(TextDecoration.underline));
    expect(pendingSpan.style?.backgroundColor, isNotNull);
    // 未写问题时主按钮禁用并给提示文案。
    expect(find.byKey(const ValueKey('composer-ask-hint')), findsOneWidget);
    expect(find.text('写下问题后点标注'), findsOneWidget);

    await tester.enterText(find.byType(TextField).last, '这句话什么意思？');
    await tester.pump();
    expect(find.byKey(const ValueKey('composer-ask-hint')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('composer-ask')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('annotation-composer')), findsNothing);
    expect(find.text('这句话什么意思？'), findsWidgets);
    // 批问入口文案「一起问这N个」（此处待问 1 个），无「批问」生词/计数 chip。
    expect(find.byKey(const ValueKey('batch-ask-m4')), findsOneWidget);
    expect(find.text(DayGetStrings.chinese.batchAskTogether(1)), findsOneWidget);
    expect(find.textContaining('批问'), findsNothing);
    // 落库的标注范围严格等于所选词，不扩大成整句。
    expect(highlightedTexts(tester), contains(selected));
    expect(highlightedTexts(tester).join(), isNot(contains(text)));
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
    await pumpSeeded(tester, store: store);

    await longPressAnswerText(tester);
    expect(find.byKey(const ValueKey('annotation-composer')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('composer-highlight')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('annotation-composer')), findsNothing);
    expect(highlightedTexts(tester), isNotEmpty);
    expect(find.text('高亮'), findsOneWidget, reason: '新增纯高亮标记');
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
    await pumpSeeded(tester, store: store);

    await longPressAnswerText(tester);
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
    await pumpSeeded(tester, store: store);

    await longPressAnswerText(tester);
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

  testWidgets('高亮三态：聚焦时加深并闪烁，其余高亮变淡', (tester) async {
    final store = await seedStore();
    await pumpSeeded(tester, store: store);
    final normalAlpha = spanForText(tester, '光合作用')!.style!.backgroundColor!.a;
    await tester.tap(find.byKey(const ValueKey('annotation-badge-a2')));
    await tester.pump();
    // 闪烁动画进行到中点：聚焦高亮比稳定态更亮。
    await tester.pump(const Duration(milliseconds: 350));
    final peakAlpha = spanForText(tester, '光能')!.style!.backgroundColor!.a;
    final dimAlpha = spanForText(tester, '光合作用')!.style!.backgroundColor!.a;
    expect(dimAlpha, lessThan(normalAlpha));
    await tester.pumpAndSettle();
    final settledAlpha = spanForText(tester, '光能')!.style!.backgroundColor!.a;
    expect(peakAlpha, greaterThan(settledAlpha));
    expect(settledAlpha, greaterThan(normalAlpha));
  });

  testWidgets('就近展开按原文顺序原地展开 + 收起 + 继续问这句追问', (tester) async {
    final store = await seedStore();
    final runtime = FakeAgentRuntime(
      replies: [const FakeReply.text('追问收到的回复')],
    );
    await pumpSeeded(tester, store: store, runtime: runtime);

    await tester.tap(find.byKey(const ValueKey('annotation-badge-a2')));
    await tester.pumpAndSettle();
    final a1Top = tester
        .getTopLeft(find.byKey(const ValueKey('annotation-badge-a1')))
        .dy;
    final expansionTop = tester
        .getTopLeft(find.byKey(const ValueKey('annotation-expansion-a2')))
        .dy;
    final a3Top = tester
        .getTopLeft(find.byKey(const ValueKey('annotation-badge-a3')))
        .dy;
    expect(a1Top, lessThan(expansionTop), reason: 'a1 仍在展开卡片上方');
    expect(expansionTop, lessThan(a3Top), reason: 'a3 仍在展开卡片下方（原地展开）');

    // 收起暗示：卡片底部有「收起」按钮，点它折叠。
    expect(
      find.byKey(const ValueKey('annotation-collapse-a2')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('annotation-collapse-a2')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('annotation-expansion-a2')), findsNothing);
    expect(find.byKey(const ValueKey('annotation-badge-a2')), findsOneWidget);

    // 再展开，点「继续问这句」→ 追问浮层 → 发送带引用句的提问。
    await tester.tap(find.byKey(const ValueKey('annotation-badge-a2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('annotation-continue-ask-a2')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('follow-up-composer')), findsOneWidget);
    expect(find.byKey(const ValueKey('follow-up-quote')), findsOneWidget);
    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey('follow-up-question')),
        matching: find.byType(TextField),
      ),
      '为什么是光能？',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('follow-up-send')));
    await tester.pumpAndSettle();
    expect(runtime.inputs.length, 1);
    expect(runtime.inputs.single, contains('关于「光能」'));
    expect(runtime.inputs.single, contains('为什么是光能？'));
    expect(find.text('追问收到的回复'), findsOneWidget);
  });

  testWidgets('批问回答展示分层：先结论后依据 + 仅供参考轻提示', (tester) async {
    final store = await seedStore();
    final runtime = FakeAgentRuntime(
      replies: [
        const FakeReply.text(
          '```json\n'
          '[{"annotationId":"a1","answer":"可以直接解约。\\n因为漏水等问题可随时解约。"},'
          '{"annotationId":"a2","answer":"光能是光子携带的能量。"}]\n'
          '```',
        ),
      ],
    );
    await pumpSeeded(tester, store: store, runtime: runtime);
    await tester.tap(find.byKey(const ValueKey('batch-ask-m1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('annotation-badge-a1')));
    await tester.pumpAndSettle();
    expect(find.text('可以直接解约。'), findsOneWidget);
    expect(find.text('依据'), findsOneWidget);
    expect(find.text('因为漏水等问题可随时解约。'), findsOneWidget);
    expect(find.text('仅供参考，不构成专业意见'), findsOneWidget);
  });

  testWidgets('顶栏：侧栏入口 + 模型名，无新建对话钮；导入移到输入框附件；旧标注清单图标已移除', (tester) async {
    final store = await seedStore();
    await pumpSeeded(tester, store: store);
    expect(find.byKey(const ValueKey('composer-attach-button')), findsOneWidget);
    expect(find.byTooltip('导入文件'), findsOneWidget);
    // 导入不再是顶栏文字按钮；顶栏只有侧栏入口 + 标题 + 模型名（新建入口只留
    // 首页主按钮 + 侧栏新建，对话页头不重复放）。
    expect(find.text('导入'), findsNothing);
    expect(find.byTooltip('标注清单'), findsNothing);
    expect(find.byKey(const ValueKey('open-annotation-list')), findsNothing);
    expect(find.byTooltip('侧边栏'), findsOneWidget);
    expect(find.byTooltip('返回'), findsNothing);
    expect(
      find.byKey(const ValueKey('chat-new-conversation-button')),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byType(Header),
        matching: find.byTooltip('新建对话'),
      ),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('chat-model-switcher')), findsOneWidget);

    await longPressAnswerText(tester);
    expect(find.byKey(const ValueKey('annotation-composer')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('composer-cancel')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('composer-attach-button')), findsOneWidget);
  });

}
