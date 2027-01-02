import 'package:dayget/chat/answer_document.dart';
import 'package:dayget/chat/conversation_message.dart';
import 'package:dayget/chat/conversation_repository.dart';
import 'package:dayget/i18n/dayget_strings.dart';
import 'package:dayget/widgets/annotation_composer.dart';
import 'package:dayget/widgets/annotatable_text.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart' show JsonCodec, MemoryEntityStore;
import 'package:material_ui/material_ui.dart';

import 'annotation_test_support.dart';

void main() {
  testWidgets('提问框快捷问法芯片：点一下直接带问法提交', (tester) async {
    final store = MemoryEntityStore(const JsonCodec());
    const text = '光合作用是植物利用光能合成有机物的过程。';
    final document = AnswerDocument.parse(text, messageId: 'm8');
    await ConversationRepository(store).save(
      ConversationMessage(
        id: 'm8',
        seq: 1,
        role: MessageRole.assistant,
        text: text,
        document: document,
      ),
    );
    await pumpSeeded(tester, store: store);
    await longPressAnswerText(tester);

    for (final label in DayGetStrings.chinese.composerQuickQuestions) {
      expect(find.text(label), findsOneWidget, reason: '快捷问法芯片：$label');
    }
    await tester.tap(find.byKey(const ValueKey('composer-quick-0')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('annotation-composer')), findsNothing);
    expect(find.text('解释一下'), findsWidgets);
    // 批问入口接线底座 BatchQuestionBar：文案「一起问这N个」（N=当前待问数），
    // 不再用生词「批问」或计数 chip。
    expect(find.byKey(const ValueKey('batch-ask-m8')), findsOneWidget);
    expect(
      find.text(DayGetStrings.chinese.batchAskTogether(1)),
      findsOneWidget,
    );
    expect(find.textContaining('批问'), findsNothing);
  });

  testWidgets('键盘弹起：引用原句与「标注」按钮仍在键盘上方可见', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    tester.view.viewInsets = const FakeViewPadding(bottom: 336 * 3);
    addTearDown(tester.view.reset);
    final store = MemoryEntityStore(const JsonCodec());
    const text = '光合作用是植物利用光能合成有机物的过程。';
    final document = AnswerDocument.parse(text, messageId: 'm9');
    await ConversationRepository(store).save(
      ConversationMessage(
        id: 'm9',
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
    await tester.tap(find.byKey(const ValueKey('selection-menu-ask')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('annotation-composer')), findsOneWidget);
    // 键盘高 336pt：浮层整体在键盘上方，引用句与标注按钮可见。
    const keyboardTop = 844.0 - 336.0;
    final quoteRect = tester.getRect(
      find.byKey(const ValueKey('composer-quote')),
    );
    final askRect = tester.getRect(find.byKey(const ValueKey('composer-ask')));
    expect(quoteRect.top, greaterThanOrEqualTo(0));
    expect(quoteRect.bottom, lessThanOrEqualTo(keyboardTop + 1));
    expect(askRect.top, greaterThanOrEqualTo(quoteRect.top));
    expect(askRect.bottom, lessThanOrEqualTo(keyboardTop + 1));
    expect(find.text('「$selected」'), findsOneWidget);
    // 键盘态芯片与标注按钮同时可见。
    for (var i = 0; i < DayGetStrings.chinese.composerQuickQuestions.length; i++) {
      final chip = find.byKey(ValueKey('composer-quick-$i'));
      expect(chip, findsOneWidget);
      expect(tester.getRect(chip).bottom, lessThanOrEqualTo(keyboardTop + 1));
    }
  });
  testWidgets('提问框升起 + 键盘态：划选句滚到可见区居中，输入框一行半高度，芯片与标注同屏可见', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    tester.view.viewInsets = const FakeViewPadding(bottom: 336 * 3);
    addTearDown(tester.view.reset);
    final store = MemoryEntityStore(const JsonCodec());
    final lines = [for (var i = 1; i <= 30; i++) '第$i句讲光合作用。'];
    final text = lines.join('\n');
    final document = AnswerDocument.parse(text, messageId: 'm20');
    await ConversationRepository(store).save(
      ConversationMessage(
        id: 'm20',
        seq: 1,
        role: MessageRole.assistant,
        text: text,
        document: document,
      ),
    );
    await pumpSeeded(tester, store: store);
    // 选第 12 句附近（初始在提问框+键盘将占据的区域，需要被滚上来）。
    final editable = tester.state<EditableTextState>(
      find.descendant(
        of: find.byType(SelectableText),
        matching: find.byType(EditableText),
      ),
    );
    final targetOffset = document.plainText.indexOf('第12句') + 3;
    final targetRect = editable.renderEditable.getLocalRectForCaret(
      TextPosition(offset: targetOffset),
    );
    final globalTarget = editable.renderEditable.localToGlobal(
      targetRect.center,
    );
    await tester.longPressAt(globalTarget);
    await tester.pumpAndSettle();
    // 松手出横排选区菜单 → 点「标注提问」才进提问框（拖动/松手不自动弹）。
    expect(find.byKey(const ValueKey('annotation-composer')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('selection-menu-ask')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('annotation-composer')), findsOneWidget);

    // 输入框缩回一行半高度（不是两行，也不是单行）。
    final fieldHeight = tester
        .getSize(find.byKey(const ValueKey('composer-question')))
        .height;
    expect(fieldHeight, annotationComposerQuestionHeight);
    expect(fieldHeight, lessThan(76));
    // 键盘态快捷芯片仍可见，且位于输入框上方一行、与「标注」按钮同屏不被键盘遮挡。
    const keyboardTop = 844.0 - 336.0;
    for (var i = 0; i < DayGetStrings.chinese.composerQuickQuestions.length; i++) {
      final chip = find.byKey(ValueKey('composer-quick-$i'));
      expect(chip, findsOneWidget, reason: '键盘态快捷问法芯片 $i 应可见');
      final chipRect = tester.getRect(chip);
      expect(chipRect.bottom, lessThanOrEqualTo(keyboardTop + 1));
      expect(
        chipRect.bottom,
        lessThanOrEqualTo(
          tester.getRect(find.byKey(const ValueKey('composer-question'))).top +
              1,
        ),
        reason: '芯片在输入框上方',
      );
    }
    final askRect = tester.getRect(find.byKey(const ValueKey('composer-ask')));
    final fieldRect = tester.getRect(
      find.byKey(const ValueKey('composer-question')),
    );
    expect(askRect.top, greaterThanOrEqualTo(fieldRect.bottom - 1));
    expect(askRect.bottom, lessThanOrEqualTo(keyboardTop + 1));

    // 待确认范围（吸附后的完整句）中心滚到了可见区，且整体在提问框上沿之上。
    final annotatable = tester.widget<AnnotatableText>(
      find.byType(AnnotatableText),
    );
    final pending = annotatable.pendingRange;
    expect(pending, isNotNull);
    final editable2 = tester.state<EditableTextState>(
      find.descendant(
        of: find.byType(SelectableText),
        matching: find.byType(EditableText),
      ),
    );
    final startRect = editable2.renderEditable.getLocalRectForCaret(
      TextPosition(offset: pending!.start),
    );
    final endRect = editable2.renderEditable.getLocalRectForCaret(
      TextPosition(offset: pending.end),
    );
    final startGlobal = editable2.renderEditable.localToGlobal(
      startRect.center,
    );
    final endGlobal = editable2.renderEditable.localToGlobal(endRect.center);
    final sheetTop = tester
        .getTopLeft(
          find
              .ancestor(
                of: find.byKey(const ValueKey('composer-quote')),
                matching: find.byType(Material),
              )
              .first,
        )
        .dy;
    expect(startGlobal.dy - 12, greaterThanOrEqualTo(0));
    expect(endGlobal.dy + 12, lessThanOrEqualTo(sheetTop));

    // 页面滚动已经上推（长文本被滚到可见区）。
    final scrollView = tester.widget<SingleChildScrollView>(
      find
          .ancestor(
            of: find.byType(SelectableText),
            matching: find.byType(SingleChildScrollView),
          )
          .first,
    );
    expect(scrollView.controller!.offset, greaterThan(40));
  });

  test('引用截断：只在完整分句标点处截断，无标点不截词中间', () {
    const long =
        '租房合同常约定租期届满前三十天未书面提出不续租的，自动续期一年；提前退租违约金一般不超过一个月租金。';
    final cut = truncateQuoteAtClause(long, maxChars: 30);
    expect(cut, isNotNull);
    expect(cut!.endsWith('…'), isTrue);
    final body = cut.substring(0, cut.length - 1);
    expect(long.startsWith(body), isTrue);
    expect('。！？；，、：.!?;,:'.contains(body[body.length - 1]), isTrue,
        reason: '截断点必须是分句标点');
    // 短引用原样返回 null（无需截断）。
    expect(truncateQuoteAtClause('光合作用。', maxChars: 30), isNull);
    // 长引用但没有任何分句标点：不截在词中间，返回 null 显示全文。
    const noPunct = '这是一段完全没有标点符号但长度超过上限的引用文本用来验证不会在词中间截断';
    expect(truncateQuoteAtClause(noPunct, maxChars: 16), isNull);
  });

  testWidgets('提问框：长引用在分句边界截断，点一下展开完整引用', (tester) async {
    final store = MemoryEntityStore(const JsonCodec());
    const text = '光合作用是植物利用光能合成有机物的过程，它把光能转成化学能，储存在有机物里，供植物生长和动物使用。';
    final document = AnswerDocument.parse(text, messageId: 'm30');
    await ConversationRepository(store).save(
      ConversationMessage(
        id: 'm30',
        seq: 1,
        role: MessageRole.assistant,
        text: text,
        document: document,
      ),
    );
    await pumpSeeded(tester, store: store);
    // 直接选中整句（长按只选词、不再吸附），验证长引用的截断 UI。
    final editable = tester.state<EditableTextState>(
      find.descendant(
        of: find.byType(SelectableText),
        matching: find.byType(EditableText),
      ),
    );
    editable.userUpdateTextEditingValue(
      TextEditingValue(
        text: text,
        selection: TextSelection(baseOffset: 0, extentOffset: text.length),
      ),
      SelectionChangedCause.longPress,
    );
    await tester.pump();
    editable.showToolbar();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('selection-menu-ask')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('annotation-composer')), findsOneWidget);
    final quoteText = tester.widget<Text>(
      find.descendant(
        of: find.byKey(const ValueKey('composer-quote')),
        matching: find.byType(Text),
      ),
    );
    final shown = quoteText.data!;
    expect(shown.endsWith('…」'), isTrue, reason: '长引用按分句边界截断加省略号');
    final body = shown.substring(1, shown.length - 2);
    expect(
      '。！？；，、：.!?;,:'.contains(body[body.length - 1]),
      isTrue,
      reason: '截断点落在标点处，不截在词中间',
    );
    // 点引用框展开完整引用。
    await tester.tap(find.byKey(const ValueKey('composer-quote')));
    await tester.pumpAndSettle();
    final expanded = tester.widget<Text>(
      find.descendant(
        of: find.byKey(const ValueKey('composer-quote')),
        matching: find.byType(Text),
      ),
    );
    expect(expanded.data, '「$text」');
  });
}
