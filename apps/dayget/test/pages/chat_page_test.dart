import 'package:dayget/app.dart';
import 'package:dayget/chat/dayget_storage.dart';
import 'package:dayget/i18n/dayget_strings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart'
    show JsonCodec, MemoryEntityStore, MemoryStorageBackend;
import 'package:kit/kit_ui.dart' show Ios26TextMarks, KitTheme;
import 'package:kit_agent/kit_agent.dart';
import 'package:material_ui/material_ui.dart';

/// 写入已同意的 consent 记录，省去每个测试都点同意弹窗。
Future<void> seedConsented(MemoryStorageBackend backend) async {
  await backend.write('{"aiConsentGiven.anthropic":true}');
}

Future<void> sendText(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.pump();
  await tester.tap(find.byTooltip('发送'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('点击首页「新建对话」进入对话页', (tester) async {
    await tester.pumpWidget(const DayGetApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('home-new-chat')));
    await tester.pumpAndSettle();
    expect(find.text('新对话'), findsOneWidget, reason: '空对话顶栏显示「新对话」占位标题');
    expect(find.text('AI 对话'), findsNothing, reason: '去掉重复的 AI 对话标题');
  });

  testWidgets('未配置 key：明确降级提示，不崩溃、不假装回复', (tester) async {
    final storage = DayGetStorage.memory();
    await tester.pumpWidget(DayGetApp(initialRoute: 'chat', storage: storage));
    await tester.pumpAndSettle();

    expect(find.text(DayGetStrings.chinese.aiSetupSteps), findsOneWidget);
    await sendText(tester, '你好');
    // 顶栏引导三步配置 + 对话里一条系统消息给出同一原因。
    expect(find.text('AI 尚未配置，请先填写 API Key'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    final entities = await storage.chatMessages.loadAll('messages');
    expect(entities.length, 1);
    expect(entities.single.fields['role'], 'system');
  });

  testWidgets('同意门：拒绝则提示且不调模型；同意后流式回复', (tester) async {
    final consentBackend = MemoryStorageBackend();
    final storage = DayGetStorage(
      chatMessages: MemoryEntityStore(const JsonCodec()),
      aiConsent: consentBackend,
    );
    final runtime = FakeAgentRuntime(
      replies: [const FakeReply.text('这是流式回复内容', chunkSize: 2)],
    );
    await tester.pumpWidget(
      DayGetApp(initialRoute: 'chat', storage: storage, agentRuntime: runtime),
    );
    await tester.pumpAndSettle();

    // 首次发送弹同意框 → 拒绝。
    await tester.enterText(find.byType(TextField), '第一个问题');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();
    expect(find.text('使用 AI 前请确认'), findsOneWidget);
    await tester.tap(find.text('拒绝'));
    await tester.pumpAndSettle();
    // 对话页引导条 + 本次拒绝对话里落的系统消息，两处同一原因。
    expect(find.text('需要同意后才能使用 AI 功能'), findsWidgets);
    expect(runtime.inputs, isEmpty);

    // 再发一次 → 同意 → 走流式回复。
    await tester.enterText(find.byType(TextField), '第二个问题');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('同意'));
    await tester.pumpAndSettle();
    expect(runtime.inputs, ['第二个问题']);
    expect(find.text('这是流式回复内容'), findsOneWidget);
    // 用户气泡 + 顶栏对话题目各一处（题目取首问）。
    expect(find.text('第二个问题'), findsWidgets);
  });

  testWidgets('对话历史落盘，重启重进可恢复', (tester) async {
    final consentBackend = MemoryStorageBackend();
    await seedConsented(consentBackend);
    final store = MemoryEntityStore(const JsonCodec());
    final storage = DayGetStorage(
      chatMessages: store,
      aiConsent: consentBackend,
    );

    await tester.pumpWidget(
      DayGetApp(
        initialRoute: 'chat',
        storage: storage,
        agentRuntime: FakeAgentRuntime(
          replies: [const FakeReply.text('记住的回复')],
        ),
      ),
    );
    await tester.pumpAndSettle();
    await sendText(tester, '记住的问题');
    expect(find.text('记住的回复'), findsOneWidget);

    // 同一份存储重新挂载（模拟重启）。
    await tester.pumpWidget(
      DayGetApp(
        initialRoute: 'chat',
        storage: storage,
        agentRuntime: FakeAgentRuntime(),
      ),
    );
    await tester.pumpAndSettle();
    // 顶栏对话题目（取首问）+ 用户气泡各一处。
    expect(find.text('记住的问题'), findsWidgets);
    expect(find.text('记住的回复'), findsOneWidget);
  });

  testWidgets('第一屏空状态：学习副标题 + 可动手示例（高亮句/批问/简短回答/提示）', (tester) async {
    await tester.pumpWidget(const DayGetApp(initialRoute: 'chat'));
    await tester.pumpAndSettle();

    // 空对话顶栏显示「新对话」占位标题（对话题目在首问后接替），不再用「AI 对话」。
    expect(find.text('新对话'), findsOneWidget);
    expect(find.text('AI 对话'), findsNothing);
    expect(find.text('开始和 AI 对话吧'), findsNothing);
    expect(find.text('在 AI 的回答上划一句，追问看不懂的地方'), findsOneWidget);
    // 小尺寸「划线就能问」示例条：高亮划线 + 冒出的小气泡，明示示例、不可点。
    final demoStrip = find.byKey(const ValueKey('ask-demo-strip'));
    expect(demoStrip, findsOneWidget);
    expect(
      find.descendant(
        of: demoStrip,
        matching: find.text(DayGetStrings.chinese.demoStripLabel),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: demoStrip,
        matching: find.byKey(const ValueKey('ask-demo-bubble')),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: demoStrip,
        matching: find.text(DayGetStrings.chinese.demoStripQuestion),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: demoStrip, matching: find.byType(InkWell)),
      findsNothing,
      reason: '纯展示示例，不能长得像按钮',
    );
    expect(
      find.descendant(of: demoStrip, matching: find.byType(GestureDetector)),
      findsNothing,
    );
    // 示例句里被问的短语必须有可见高亮 span：与真实标注同一套样式
    // （底座 Ios26TextMarks：高亮底色 + 细下划线），不是裸文本。
    final stripRichText = tester
        .widgetList<Text>(
          find.descendant(of: demoStrip, matching: find.byType(Text)),
        )
        .firstWhere((text) => text.textSpan != null);
    final stripHighlighted = <TextSpan>[];
    void collectStrip(InlineSpan span) {
      if (span is TextSpan) {
        if (span.style?.backgroundColor != null && span.text != null) {
          stripHighlighted.add(span);
        }
        for (final child in span.children ?? const <InlineSpan>[]) {
          collectStrip(child);
        }
      }
    }

    collectStrip(stripRichText.textSpan!);
    expect(stripHighlighted, hasLength(1), reason: '示例句只高亮被问的那一个短语');
    expect(
      stripHighlighted.single.text,
      DayGetStrings.chinese.demoStripHighlight,
    );
    expect(
      stripHighlighted.single.style?.decoration,
      TextDecoration.underline,
      reason: '示例高亮与真实标注一样带下划线',
    );
    final marks = KitTheme.of(tester.element(demoStrip)).ios26TextMarks;
    expect(
      stripHighlighted.single.style?.backgroundColor,
      marks.annotatedFill,
      reason: '高亮底色复用真实标注 token',
    );
    expect(stripHighlighted.single.style?.decorationColor, marks.annotatedUnderline);
    expect(
      stripHighlighted.single.style?.decorationThickness,
      Ios26TextMarks.annotatedUnderlineWidth,
      reason: '下划线粗细复用真实标注 token',
    );
    // 四语言示例句都要能匹配到被高亮短语（否之 indexOf 落空就整句无高亮）。
    for (final strings in [
      DayGetStrings.chinese,
      DayGetStrings.traditionalChinese,
      DayGetStrings.english,
      DayGetStrings.japanese,
    ]) {
      expect(strings.demoStripHighlight, isNotEmpty);
      expect(
        strings.demoStripText.indexOf(strings.demoStripHighlight),
        greaterThanOrEqualTo(0),
        reason: '${strings.runtimeType} 示例高亮短语必须出现在示例句中',
      );
    }
    expect(tester.getSize(demoStrip).height, lessThan(140), reason: '小尺寸，不占大块');
    expect(find.byKey(const ValueKey('example-answer')), findsOneWidget);
    expect(find.text('示例回答'), findsOneWidget);
    expect(find.text('试试划一下上面高亮这句'), findsOneWidget);
    expect(find.text(DayGetStrings.chinese.exampleQuestion), findsOneWidget);
    expect(find.text(DayGetStrings.chinese.exampleAnswerShort), findsOneWidget);
    // 示例句已划线高亮：明确标注样式（浅底 + 下划线），不是系统灰底选区。
    expect(find.byType(SelectableText), findsOneWidget);
    final exampleSpan = tester
        .widget<SelectableText>(find.byType(SelectableText))
        .textSpan!;
    final highlighted = <TextSpan>[];
    void collect(InlineSpan span) {
      if (span is TextSpan) {
        if (span.style?.backgroundColor != null && span.text != null) {
          highlighted.add(span);
        }
        for (final child in span.children ?? const <InlineSpan>[]) {
          collect(child);
        }
      }
    }

    collect(exampleSpan);
    expect(highlighted, isNotEmpty);
    expect(
      highlighted.any(
        (span) => span.style?.decoration == TextDecoration.underline,
      ),
      isTrue,
      reason: '高亮必须带明确下划线',
    );
    // 示例句去掉了与高亮叠加的加粗。
    expect(
      highlighted.any((span) => span.style?.fontWeight == FontWeight.w700),
      isFalse,
      reason: '高亮与加粗分工清楚：示例高亮句不再加粗',
    );
    // 成人学习向现成问题 chip：2-3 个，点一下开始。
    for (var i = 0; i < DayGetStrings.chinese.emptyChatPresets.length; i++) {
      expect(find.byKey(ValueKey('preset-chip-$i')), findsOneWidget);
    }
    // 导入入口移到输入框附件按钮；旧顶栏「导入」文字按钮已移除。
    expect(find.byKey(const ValueKey('composer-attach-button')), findsOneWidget);
    expect(find.byTooltip('导入文件'), findsOneWidget);
    expect(find.text('导入'), findsNothing);
    expect(find.byKey(const ValueKey('open-annotation-list')), findsNothing);
    expect(find.textContaining('导入 txt'), findsNothing);
    // 顶栏：侧栏入口（对话历史）+ 新建对话图标 + 当前模型名；无返回。
    expect(find.byTooltip('侧边栏'), findsOneWidget);
    expect(find.byTooltip('返回'), findsNothing);
    expect(find.byTooltip('新建对话'), findsOneWidget);
    expect(find.byKey(const ValueKey('chat-model-switcher')), findsOneWidget);
    // 输入框占位改成引导式文案。
    expect(find.text('问点什么，或者划一句试试'), findsOneWidget);
    // 现成问题 chip：保留一个轻 chip（社保/纯知识类）平衡情绪，不与示例重复。
    expect(DayGetStrings.chinese.emptyChatPresets, [
      '劳动合同试用期？',
      '社保断缴有影响吗？',
      '天空为什么是蓝的？',
    ]);
    // 示例回答默认露两行，点回答任意处展开/收起（不再放展开按钮），带轻量可点暗示。
    final answerText = tester.widget<Text>(
      find.byKey(const ValueKey('example-answer-text')),
    );
    expect(answerText.maxLines, 2);
    expect(find.text('仅供参考，不构成专业意见'), findsOneWidget);
    await tester.ensureVisible(
      find.byKey(const ValueKey('example-answer-toggle')),
    );
    await tester.pumpAndSettle();
    expect(find.text('展开'), findsOneWidget);
    expect(
      tester.widget(find.byKey(const ValueKey('example-answer-toggle'))),
      isA<GestureDetector>(),
      reason: '展开不是按钮，点回答任意处即可',
    );
    await tester.tap(find.byKey(const ValueKey('example-answer-text')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('example-answer-text')))
          .maxLines,
      isNull,
    );
    expect(find.text('收起'), findsOneWidget);
    // 点任意处收起。
    await tester.tap(find.byKey(const ValueKey('example-answer-text')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('example-answer-text')))
          .maxLines,
      2,
    );
  });

  testWidgets('示例上划一句 → 弹出提问框（带引用句）→ 提问发给 AI', (tester) async {
    final consentBackend = MemoryStorageBackend();
    await seedConsented(consentBackend);
    final runtime = FakeAgentRuntime(
      replies: [const FakeReply.text('叶绿体是光合作用的场所。')],
    );
    await tester.pumpWidget(
      DayGetApp(
        initialRoute: 'chat',
        storage: DayGetStorage(
          chatMessages: MemoryEntityStore(const JsonCodec()),
          aiConsent: consentBackend,
        ),
        agentRuntime: runtime,
      ),
    );
    await tester.pumpAndSettle();

    // 在示例回答文字上长按选中一句话。
    final text = tester.getTopLeft(
      find.descendant(
        of: find.byKey(const ValueKey('example-answer')),
        matching: find.byType(SelectableText),
      ),
    );
    await tester.longPressAt(text + const Offset(30, 14));
    await tester.pumpAndSettle();
    // 松手出现底部横排选区菜单，点「标注提问」进提问框。
    expect(find.byKey(const ValueKey('selection-menu-ask')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('selection-menu-ask')));
    await tester.pumpAndSettle();

    // 点菜单「标注提问」才弹提问框，引用句可见，原文仍在。
    expect(find.byKey(const ValueKey('annotation-composer')), findsOneWidget);
    expect(find.byKey(const ValueKey('composer-quote')), findsOneWidget);
    expect(find.text('重新划选'), findsOneWidget);
    expect(find.text('标注'), findsOneWidget);
    expect(find.text('仅高亮'), findsNothing, reason: '示例区不落库纯高亮');
    expect(find.byType(SelectableText), findsOneWidget, reason: '原文仍可见');

    await tester.enterText(find.byType(TextField).last, '这句话为什么重要？');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('composer-ask')));
    await tester.pumpAndSettle();

    expect(runtime.inputs.length, 1);
    final prompt = runtime.inputs.single;
    expect(prompt, contains('关于「'));
    expect(prompt, contains('这句话为什么重要？'));
    expect(find.text('叶绿体是光合作用的场所。'), findsOneWidget);
    expect(find.byKey(const ValueKey('example-answer')), findsNothing);
  });

  testWidgets('多轮对话：第二轮请求带上此前完成的问答历史', (tester) async {
    final consentBackend = MemoryStorageBackend();
    await seedConsented(consentBackend);
    final runtime = FakeAgentRuntime(
      replies: [const FakeReply.text('第一轮回答'), const FakeReply.text('第二轮回答')],
    );
    await tester.pumpWidget(
      DayGetApp(
        initialRoute: 'chat',
        storage: DayGetStorage(
          chatMessages: MemoryEntityStore(const JsonCodec()),
          aiConsent: consentBackend,
        ),
        agentRuntime: runtime,
      ),
    );
    await tester.pumpAndSettle();

    await sendText(tester, '第一轮问题');
    await sendText(tester, '第二轮问题');

    expect(runtime.inputs, ['第一轮问题', '第二轮问题']);
    expect(runtime.sentHistories[0], isEmpty);
    expect(runtime.sentHistories[1], const [
      AgentTurn.user('第一轮问题'),
      AgentTurn.assistant('第一轮回答'),
    ]);
  });

  testWidgets('第一屏现成问题 chip：点一下直接发问（成人学习向）', (tester) async {
    final consentBackend = MemoryStorageBackend();
    await seedConsented(consentBackend);
    final runtime = FakeAgentRuntime(
      replies: [const FakeReply.text('复利按本金加已有利息计息。')],
    );
    await tester.pumpWidget(
      DayGetApp(
        initialRoute: 'chat',
        storage: DayGetStorage(
          chatMessages: MemoryEntityStore(const JsonCodec()),
          aiConsent: consentBackend,
        ),
        agentRuntime: runtime,
      ),
    );
    await tester.pumpAndSettle();

    final preset = DayGetStrings.chinese.emptyChatPresets.first;
    await tester.ensureVisible(find.byKey(const ValueKey('preset-chip-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('preset-chip-0')));
    await tester.pumpAndSettle();

    expect(runtime.inputs, [preset]);
    // 预设问题成为首问：用户气泡 + 顶栏题目各一处。
    expect(find.text(preset), findsWidgets);
    expect(find.text('复利按本金加已有利息计息。'), findsOneWidget);
  });

  testWidgets('运行时出错：显示错误提示，不显示半截助手回复', (tester) async {
    final consentBackend = MemoryStorageBackend();
    await seedConsented(consentBackend);
    await tester.pumpWidget(
      DayGetApp(
        initialRoute: 'chat',
        storage: DayGetStorage(
          chatMessages: MemoryEntityStore(const JsonCodec()),
          aiConsent: consentBackend,
        ),
        agentRuntime: FakeAgentRuntime(
          replies: [const FakeReply.failure('网络断开，请稍后重试')],
        ),
      ),
    );
    await tester.pumpAndSettle();
    await sendText(tester, '你好');
    // 原始错误不外露：统一归为网络错误文案。
    expect(find.text('网络连接失败，请检查网络后重试'), findsOneWidget);
  });
}
