import 'package:dayget/chat/answer_document.dart';
import 'package:dayget/chat/conversation_message.dart';
import 'package:dayget/chat/conversation_repository.dart';
import 'package:flutter/services.dart' show MethodCall, SystemChannels;
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart' show JsonCodec, MemoryEntityStore;
import 'package:kit/kit_ui.dart' show KitSelectionMenu;
import 'package:material_ui/material_ui.dart';

import 'annotation_test_support.dart';

const String _text = '光合作用是植物利用光能合成有机物的过程。';

Future<MemoryEntityStore> _seed(WidgetTester tester, String id) async {
  final store = MemoryEntityStore(const JsonCodec());
  final document = AnswerDocument.parse(_text, messageId: id);
  await ConversationRepository(store).save(
    ConversationMessage(
      id: id,
      seq: 1,
      role: MessageRole.assistant,
      text: _text,
      document: document,
    ),
  );
  return store;
}

void main() {
  testWidgets('选区调整/松手不触发标注或提问框：选区与横排菜单保持', (tester) async {
    await pumpSeeded(tester, store: await _seed(tester, 's1'));

    await longPressAnswerText(tester, openComposer: false);
    // 松手停稳 500ms 后仍不自动弹提问框、不落标注。
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('annotation-composer')), findsNothing);
    // 仍处于选区态：系统选区有效（未折叠），菜单仍可见。
    final editable = tester.state<EditableTextState>(
      find.descendant(
        of: find.byType(SelectableText),
        matching: find.byType(EditableText),
      ),
    );
    expect(editable.textEditingValue.selection.isCollapsed, isFalse);
    expect(find.byKey(const ValueKey('selection-menu-ask')), findsOneWidget);
    expect(find.byKey(const ValueKey('selection-menu-highlight')), findsOneWidget);
    expect(find.byKey(const ValueKey('selection-menu-copy')), findsOneWidget);
    // 三项横排：同一行从左到右。
    final ask = tester.getRect(find.byKey(const ValueKey('selection-menu-ask')));
    final hl = tester.getRect(
      find.byKey(const ValueKey('selection-menu-highlight')),
    );
    final copy = tester.getRect(
      find.byKey(const ValueKey('selection-menu-copy')),
    );
    expect(hl.left, greaterThanOrEqualTo(ask.right - 0.5));
    expect(copy.left, greaterThanOrEqualTo(hl.left));
    expect((ask.top - copy.top).abs(), lessThan(1));
    expect(find.byType(KitSelectionMenu), findsOneWidget);
  });

  testWidgets('菜单出现时机：长按前无菜单，松手后出现；点「标注提问」才进提问框', (tester) async {
    await pumpSeeded(tester, store: await _seed(tester, 's2'));
    expect(find.byType(KitSelectionMenu), findsNothing);
    expect(find.byKey(const ValueKey('annotation-composer')), findsNothing);

    final topLeft = tester.getTopLeft(find.byType(SelectableText));
    await tester.longPressAt(topLeft + const Offset(30, 14));
    await tester.pumpAndSettle();
    expect(find.byType(KitSelectionMenu), findsOneWidget);
    final editable = tester.state<EditableTextState>(
      find.descendant(
        of: find.byType(SelectableText),
        matching: find.byType(EditableText),
      ),
    );
    final selection = editable.textEditingValue.selection;
    final selected = _text.substring(selection.start, selection.end);
    // 长按选中的是词，不是整句：用来验证点菜单后不吸附扩大。
    expect(selected, isNotEmpty);
    expect(selected.length, lessThan(_text.length));

    await tester.tap(find.byKey(const ValueKey('selection-menu-ask')));
    await tester.pumpAndSettle();
    expect(find.byType(KitSelectionMenu), findsNothing);
    expect(find.byKey(const ValueKey('annotation-composer')), findsOneWidget);
    // 引用严格等于实际选区，不吸附成整句。
    expect(find.text('「$selected」'), findsOneWidget);
    expect(find.text('「$_text」'), findsNothing);
  });

  testWidgets('选词点「标注提问」：待确认选区/引用只含所选词，不吸附整句', (tester) async {
    await pumpSeeded(tester, store: await _seed(tester, 's6'));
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
    final selected = _text.substring(selection.start, selection.end);
    expect(selected.length, lessThan(_text.length));

    await tester.tap(find.byKey(const ValueKey('selection-menu-ask')));
    await tester.pumpAndSettle();
    // 提问卡引用只含所选词。
    expect(find.text('「$selected」'), findsOneWidget);
    // 正文待确认选区高亮只覆盖所选词，不扩大到整句。
    final pending = highlightedTexts(tester).where((t) => t.isNotEmpty).toList();
    expect(pending, contains(selected));
    expect(pending.join(), isNot(contains(_text)));
  });

  testWidgets('选词点「高亮」：落库标注只含所选词，不吸附整句', (tester) async {
    final store = await _seed(tester, 's7');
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
    final selected = _text.substring(selection.start, selection.end);
    expect(selected.length, lessThan(_text.length));

    await tester.tap(find.byKey(const ValueKey('selection-menu-highlight')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('annotation-composer')), findsNothing);
    final spans = highlightedTexts(tester).where((t) => t.isNotEmpty).toList();
    expect(spans.join(), selected);
    expect(spans.join(), isNot(contains(_text)));
    // 落库标注范围同样严格等于所选词（列表/高亮/引用一致）。
    final saved = await ConversationRepository(store).loadAll();
    final quotes = [
      for (final message in saved)
        for (final annotation in message.annotations) annotation.quote,
    ];
    expect(quotes, [selected]);
  });

  testWidgets('菜单高亮动作：直接落纯高亮标注，不弹提问框', (tester) async {
    await pumpSeeded(tester, store: await _seed(tester, 's3'));
    await longPressAnswerText(tester, openComposer: false);
    await tester.tap(find.byKey(const ValueKey('selection-menu-highlight')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('annotation-composer')), findsNothing);
    expect(
      find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('annotation-expansion-m-'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('菜单复制动作：写入剪贴板，不弹提问框、不落标注', (tester) async {
    await pumpSeeded(tester, store: await _seed(tester, 's4'));
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          calls.add(call);
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null),
    );

    await longPressAnswerText(tester, openComposer: false);
    await tester.tap(find.byKey(const ValueKey('selection-menu-copy')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('annotation-composer')), findsNothing);
    final copied = calls
        .where((c) => c.method == 'Clipboard.setData')
        .map((c) => (c.arguments as Map)['text'] as String?)
        .whereType<String>()
        .toList();
    expect(copied, isNotEmpty);
    expect(copied.first, isNotEmpty);
    // 复制后无任何新标注。
    for (final prefix in ['annotation-expansion-', 'annotation-badge-']) {
      expect(
        find.byWidgetPredicate(
          (w) =>
              w.key is ValueKey<String> &&
              (w.key! as ValueKey<String>).value.startsWith(prefix),
        ),
        findsNothing,
      );
    }
  });

  testWidgets('取消路径：点空白收起选区与菜单，不弹提问框、不落标注', (tester) async {
    await pumpSeeded(tester, store: await _seed(tester, 's5'));
    await longPressAnswerText(tester, openComposer: false);
    expect(find.byType(KitSelectionMenu), findsOneWidget);

    final bottom = tester.getBottomLeft(find.byType(SelectableText));
    await tester.tapAt(bottom + const Offset(40, 60));
    await tester.pumpAndSettle();
    expect(find.byType(KitSelectionMenu), findsNothing);
    expect(find.byKey(const ValueKey('annotation-composer')), findsNothing);
    final editable = tester.state<EditableTextState>(
      find.descendant(
        of: find.byType(SelectableText),
        matching: find.byType(EditableText),
      ),
    );
    expect(editable.textEditingValue.selection.isCollapsed, isTrue);
  });
}
