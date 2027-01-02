import 'dart:convert';
import 'dart:typed_data';

import 'package:dayget/app.dart';
import 'package:dayget/chat/dayget_storage.dart';
import 'package:dayget/chat/document_import.dart';
import 'package:dayget/chat/document_picker.dart';
import 'package:dayget/i18n/dayget_strings.dart';
import 'package:dayget/pages/annotation_list_page.dart';
import 'package:dayget/pages/chat_page.dart';
import 'package:dayget/pages/home_page.dart';
import 'package:dayget/widgets/chat_bubbles.dart' show DocumentMessageCard;
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart'
    show JsonCodec, MemoryEntityStore, MemoryStorageBackend;
import 'package:kit/kit_ui.dart'
    show
        AppBottomNavigation,
        ComposerField,
        FilledIconButton,
        LiquidGlass;
import 'package:kit_agent/kit_agent.dart';
import 'package:material_ui/material_ui.dart';

import '../chat/conversation_test_support.dart';
import 'annotation_test_support.dart' show seedStore, pumpSeeded;

class _FakePicker implements DocumentPicker {
  _FakePicker(this.results);

  final List<Object?> results;
  int calls = 0;

  @override
  Future<PickedDocument?> pick() async {
    final result = results[calls++];
    if (result is Exception) throw result;
    return result as PickedDocument?;
  }
}

PickedDocument _doc(String name, String text) =>
    PickedDocument(name: name, bytes: Uint8List.fromList(utf8.encode(text)));

Future<MemoryStorageBackend> _consented() async {
  final backend = MemoryStorageBackend();
  await backend.write('{"aiConsentGiven.anthropic":true}');
  return backend;
}

Future<void> _pumpChat(
  WidgetTester tester, {
  required AgentRuntime runtime,
  DocumentPicker? picker,
  MemoryEntityStore? store,
}) async {
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    DayGetApp(
      initialRoute: 'chat',
      storage: DayGetStorage(
        chatMessages: store ?? MemoryEntityStore(const JsonCodec()),
        aiConsent: await _consented(),
      ),
      agentRuntime: runtime,
      documentPicker: picker,
    ),
  );
  await tester.pumpAndSettle();
}

Finder _inComposer(Finder finder) =>
    find.descendant(of: find.byType(ComposerField), matching: finder);

Finder _bottomTab(String label) => find.descendant(
  of: find.byType(AppBottomNavigation),
  matching: find.text(label),
);

void main() {
  group('输入区发送/停止按钮：只有一个且在框内', () {
    testWidgets('空输入且无待发送附件：发送/停止入口隐藏，框外无 FilledIconButton', (
      tester,
    ) async {
      await _pumpChat(tester, runtime: FakeAgentRuntime());

      expect(find.byType(ComposerField), findsOneWidget);
      expect(find.byKey(const ValueKey('composer-send-button')), findsNothing);
      expect(
        find.byKey(const ValueKey('stop-generating-button')),
        findsNothing,
      );
      expect(_inComposer(find.byTooltip('发送')), findsNothing);
      expect(find.byTooltip('发送'), findsNothing);
      expect(
        find.byType(FilledIconButton),
        findsNothing,
        reason: '框外不再有独立发送/停止圆钮',
      );
    });

    testWidgets('有文字：恰好一个发送钮且位于输入框内，框外无钮，输入框宽度回收', (
      tester,
    ) async {
      await _pumpChat(tester, runtime: FakeAgentRuntime());

      await tester.enterText(find.byType(TextField), '你好');
      await tester.pump();

      final send = find.byKey(const ValueKey('composer-send-button'));
      expect(send, findsOneWidget);
      expect(_inComposer(send), findsOneWidget, reason: '发送钮在输入框内');
      expect(find.byTooltip('发送'), findsOneWidget);
      expect(find.byTooltip('停止生成'), findsNothing);
      expect(
        find.byKey(const ValueKey('stop-generating-button')),
        findsNothing,
      );
      expect(find.byType(FilledIconButton), findsNothing);

      final composerRect = tester.getRect(find.byType(ComposerField));
      final sendRect = tester.getRect(send);
      expect(sendRect.center.dx, lessThan(composerRect.right));
      expect(sendRect.center.dx, greaterThan(composerRect.left));
      // 输入框占满屏宽减 16pt 边距（框外 8pt 间距 + 44pt 按钮位已回收）。
      expect(composerRect.left, closeTo(16, 0.5));
      expect(composerRect.right, closeTo(390 - 16, 0.5));
    });

    testWidgets('附件待发送 + 文字为空：框内发送钮可发，发默认问题并带附件', (tester) async {
      final picker = _FakePicker([
        _doc('notes.txt', '光合作用是植物利用光能合成有机物的过程。'),
      ]);
      final runtime = FakeAgentRuntime(
        replies: [const FakeReply.text('已总结。')],
      );
      await _pumpChat(tester, runtime: runtime, picker: picker);

      await tester.tap(find.byKey(const ValueKey('composer-attach-button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('active-reference-chip')), findsOneWidget);

      // 文字为空：仍显示框内发送钮（附件待发送可发），且只有一个入口。
      final send = find.byKey(const ValueKey('composer-send-button'));
      expect(send, findsOneWidget);
      expect(_inComposer(send), findsOneWidget);
      expect(find.byType(FilledIconButton), findsNothing);

      await tester.tap(send);
      await tester.pumpAndSettle();

      expect(runtime.inputs.length, 1);
      final prompt = runtime.inputs.single;
      final defaultQuestion = DayGetStrings.chinese.documentDefaultQuestion;
      expect(prompt, contains('notes.txt'));
      expect(prompt, contains('<<<文档开始>>>'));
      expect(prompt, contains('光合作用是植物利用光能合成有机物的过程。'));
      expect(prompt, contains(defaultQuestion));
      // 用户气泡正文即默认问题；回复到达；chip 清掉、附件落卡。
      expect(find.text(defaultQuestion), findsWidgets);
      expect(find.text('已总结。'), findsOneWidget);
      expect(find.byKey(const ValueKey('active-reference-chip')), findsNothing);
      expect(find.byType(DocumentMessageCard), findsOneWidget);
      // 发送后输入清空：入口回到隐藏态。
      expect(find.byKey(const ValueKey('composer-send-button')), findsNothing);
    });

    testWidgets('流式生成中：框内同一位置切停止钮（与发送钮同位），点击停止，框外无钮', (
      tester,
    ) async {
      final gated = GatedRuntime();
      await _pumpChat(tester, runtime: gated);

      await tester.enterText(find.byType(TextField), '流式问题');
      await tester.pump();
      final send = find.byKey(const ValueKey('composer-send-button'));
      expect(send, findsOneWidget);
      final sendRect = tester.getRect(send);

      await tester.tap(send);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));

      final stop = find.byKey(const ValueKey('stop-generating-button'));
      expect(find.byType(FilledIconButton), findsNothing);
      expect(find.byKey(const ValueKey('composer-send-button')), findsNothing);
      expect(find.byTooltip('发送'), findsNothing);
      expect(stop, findsOneWidget);
      expect(_inComposer(stop), findsOneWidget, reason: '停止钮在同一个输入框内');
      expect(find.byTooltip('停止生成'), findsOneWidget);

      final stopRect = tester.getRect(stop);
      expect(stopRect.left, closeTo(sendRect.left, 0.5), reason: '与发送钮同一位置');
      expect(stopRect.top, closeTo(sendRect.top, 0.5));
      expect(stopRect.size, sendRect.size);

      gated.events.add(const AgentEventText('半截回答'));
      await tester.pump();
      await tester.tap(stop);
      await tester.pumpAndSettle();

      expect(stop, findsNothing, reason: '停止后生成态结束');
      expect(find.byType(FilledIconButton), findsNothing);
      // 已生成部分保留。
      expect(find.textContaining('半截回答'), findsWidgets);
    });
  });

  group('悬浮胶囊底栏（DayGet 外壳接线）', () {
    testWidgets('胶囊悬浮在内容之上：边距/圆角/选中态/内容透出可滚动/输入框在胶囊上方', (
      tester,
    ) async {
      const safeBottom = 34.0;
      const screenW = 390.0;
      const screenH = 844.0;
      tester.view.physicalSize = const Size(screenW * 3, screenH * 3);
      tester.view.devicePixelRatio = 3;
      tester.view.viewPadding = const FakeViewPadding(bottom: safeBottom * 3);
      tester.view.padding = const FakeViewPadding(bottom: safeBottom * 3);
      addTearDown(tester.view.reset);

      final store = await seedStore();
      await pumpSeeded(tester, store: store);
      await tester.tap(_bottomTab('标注清单'));
      await tester.pumpAndSettle();
      expect(find.byType(AnnotationListPage), findsOneWidget);

      final bar = find.byType(AppBottomNavigation);
      final capsule = find
          .descendant(of: bar, matching: find.byType(LiquidGlass))
          .first;
      final capsuleRect = tester.getRect(capsule);
      // 胶囊形圆角 + Liquid Glass 半透明模糊，脱离屏幕左右边缘 20、底距 34+8=42。
      expect(capsuleRect.left, closeTo(20, 0.5));
      expect(screenW - capsuleRect.right, closeTo(20, 0.5));
      expect(screenH - capsuleRect.bottom, closeTo(42, 0.5));
      expect(capsuleRect.height, greaterThanOrEqualTo(64));
      final glass = tester.widget<LiquidGlass>(capsule);
      expect(
        glass.borderRadius.topLeft.x,
        greaterThanOrEqualTo(capsuleRect.height / 2),
      );
      expect(glass.blurSigma, isNotNull);
      expect(glass.tintOpacity, lessThan(0.5));
      expect(
        find.descendant(of: capsule, matching: find.byType(BackdropFilter)),
        findsOneWidget,
      );

      // 选中态：当前 tab（标注清单）有选中泡与被标记 selected 的语义节点。
      expect(
        find.byKey(const ValueKey('kit_bottom_nav_indicator')),
        findsOneWidget,
      );
      final selected = tester
          .widgetList<Semantics>(find.byType(Semantics))
          .where(
            (s) =>
                s.properties.label == '标注清单' && s.properties.selected == true,
          )
          .toList();
      expect(selected, isNotEmpty);

      // 内容铺到胶囊下方（滚动视图底 = 屏幕底），不是被底栏截断。
      final scrollView = find
          .descendant(
            of: find.byType(AnnotationListPage),
            matching: find.byType(CustomScrollView),
          )
          .first;
      expect(tester.getRect(scrollView).bottom, closeTo(screenH, 0.5));

      // 滚到底：复习小结完整停在胶囊上方，不被永久遮挡。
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
      final summaryRect = tester.getRect(
        find.byKey(const ValueKey('list-review-summary')),
      );
      expect(summaryRect.bottom, lessThanOrEqualTo(capsuleRect.top));

      // 对话页：输入框（含框内发送入口）在胶囊上方留距，不被胶囊遮挡。
      await tester.tap(_bottomTab('对话'));
      await tester.pumpAndSettle();
      expect(find.byType(ChatPage), findsOneWidget);
      final composerRect = tester.getRect(find.byType(ComposerField));
      expect(composerRect.bottom, lessThanOrEqualTo(capsuleRect.top - 4));
      expect(composerRect.top, greaterThanOrEqualTo(0));

      // 首页：列表底部留白 = 原有 24 + 胶囊占用高度（64 + 42 = 106），
      // 列表视口仍铺到屏幕底（内容可滚到胶囊下方）。
      await tester.tap(_bottomTab('首页'));
      await tester.pumpAndSettle();
      expect(find.byType(HomePage), findsOneWidget);
      final homeList = tester.widget<ListView>(
        find
            .descendant(
              of: find.byType(HomePage),
              matching: find.byType(ListView),
            )
            .first,
      );
      expect(homeList.padding, isNotNull);
      expect(
        (homeList.padding! as EdgeInsets).bottom,
        closeTo(24 + 64 + 42, 0.5),
      );
      expect(
        tester
            .getRect(
              find
                  .descendant(
                    of: find.byType(HomePage),
                    matching: find.byType(ListView),
                  )
                  .first,
            )
            .bottom,
        closeTo(screenH, 0.5),
      );
    });
  });
}
