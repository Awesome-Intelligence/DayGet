import 'dart:convert';
import 'dart:typed_data';

import 'package:dayget/ai/ai_key_store.dart';
import 'package:dayget/app.dart';
import 'package:dayget/chat/answer_document.dart';
import 'package:dayget/chat/conversation_message.dart';
import 'package:dayget/chat/conversation_repository.dart';
import 'package:dayget/chat/dayget_storage.dart';
import 'package:dayget/chat/document_import.dart';
import 'package:dayget/chat/document_picker.dart';
import 'package:dayget/pages/chat_page.dart';
import 'package:dayget/pages/settings_page.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart'
    show JsonCodec, MemoryEntityStore, MemoryStorageBackend;
import 'package:kit/kit_ui.dart' show Header;
import 'package:kit_agent/kit_agent.dart';
import 'package:material_ui/material_ui.dart';

class _RecordingSession implements AgentSession {
  _RecordingSession(this.runtime);

  final _RecordingRuntime runtime;

  @override
  Stream<AgentEvent> send(String input, {List<AgentTurn>? history}) async* {
    runtime.inputs.add(input);
    yield const AgentEventResult('好的');
  }

  @override
  void dispose() {}
}

class _RecordingRuntime implements AgentRuntime {
  final List<String?> skillModels = [];
  final List<String> inputs = [];

  @override
  AgentSession session(SkillDefinition skill, {ToolApprover? approver}) {
    skillModels.add(skill.model);
    return _RecordingSession(this);
  }
}

Future<DayGetStorage> _storage({
  String preset = 'openai',
  String model = 'gpt-5',
  MemoryEntityStore? store,
  MemoryStorageBackend? conversations,
}) async {
  final aiConfig = MemoryStorageBackend();
  await aiConfig.write(
    jsonEncode({
      'preset': preset,
      'provider': preset,
      'model': model,
      'baseUrl': '',
    }),
  );
  final consent = MemoryStorageBackend();
  await consent.write(jsonEncode({'aiConsentGiven.$preset': true}));
  return DayGetStorage(
    chatMessages: store ?? MemoryEntityStore(const JsonCodec()),
    aiConsent: consent,
    aiConfig: aiConfig,
    conversations: conversations,
  );
}

void main() {
  testWidgets('对话页顶栏：点当前模型名快速切换已配置模型（不进设置），保存并重建 runtime', (
    tester,
  ) async {
    final created = <_RecordingRuntime>[];
    final runtime = _RecordingRuntime();
    created.add(runtime);
    final storage = await _storage(model: 'gpt-5');
    await tester.pumpWidget(
      DayGetApp(
        initialRoute: 'chat',
        storage: storage,
        aiKeyStore: MemoryAiKeyStore(initialKeys: {'openai': 'sk-test-key'}),
        runtimeBuilder: (config, apiKey) {
          final r = _RecordingRuntime();
          created.add(r);
          return r;
        },
      ),
    );
    await tester.pumpAndSettle();

    // 已同意 + 已配置：不应出现不可用横幅。
    expect(find.text('需要同意后才能使用 AI 功能'), findsNothing);

    // 顶栏显示当前模型短名（目录显示名，完整不截断），点开是当前服务商的
    // 完整模型目录（菜单用全名，当前项勾选）。
    final switcher = find.byKey(const ValueKey('chat-model-switcher'));
    expect(switcher, findsOneWidget);
    expect(
      find.descendant(of: switcher, matching: find.text('GPT-5')),
      findsOneWidget,
    );
    await tester.tap(switcher);
    await tester.pumpAndSettle();
    expect(find.text('gpt-5-mini'), findsOneWidget);
    expect(find.text('gpt-4.1'), findsOneWidget);

    await tester.tap(find.text('gpt-5-mini'));
    await tester.pumpAndSettle();

    // 仍在对话页（不进设置），顶栏标签更新为新模型的显示名（无省略号）。
    expect(find.byType(SettingsPage), findsNothing);
    expect(find.byType(ChatPage), findsOneWidget);
    expect(
      find.descendant(of: switcher, matching: find.text('GPT-5 mini')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: switcher, matching: find.textContaining('…')),
      findsNothing,
    );
    // 配置落盘 + runtime 按新模型重建。
    final saved = jsonDecode((await storage.aiConfig!.read())!) as Map;
    expect(saved['model'], 'gpt-5-mini');
    expect(created.last.skillModels.last, 'gpt-5-mini');
  });

  testWidgets('回归：持久化非默认服务商的同意门按该服务商槽位生效（不误报未同意）', (
    tester,
  ) async {
    // 旧 bug：_consentProviderId 惰性初始化，在 aiConfig.load 读出 openai 后才首次
    // 读取，导致跳过同意门切换、一直沿用默认服务商的同意槽位而误报未同意。
    final storage = await _storage(model: 'gpt-5-mini');
    await tester.pumpWidget(
      DayGetApp(
        initialRoute: 'chat',
        storage: storage,
        aiKeyStore: MemoryAiKeyStore(initialKeys: {'openai': 'sk-test-key'}),
        runtimeBuilder: (config, apiKey) => _RecordingRuntime(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('需要同意后才能使用 AI 功能'), findsNothing);
    expect(find.text('新对话'), findsOneWidget);
  });

  testWidgets('对话页顶栏无新建对话钮；侧栏底部新建钮清空当前屏开新对话', (tester) async {
    final store = MemoryEntityStore(const JsonCodec());
    final document = AnswerDocument.parse('记住的回复内容', messageId: 'm1');
    await ConversationRepository(store).save(
      ConversationMessage(
        id: 'm1',
        seq: 1,
        role: MessageRole.assistant,
        text: '记住的回复内容',
        document: document,
        complete: true,
        createdAt: DateTime.now(),
      ),
    );
    final storage = await _storage(store: store);
    await tester.pumpWidget(
      DayGetApp(
        initialRoute: 'chat',
        storage: storage,
        aiKeyStore: MemoryAiKeyStore(initialKeys: {'openai': 'sk-test-key'}),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('记住的回复内容'), findsOneWidget);

    // 对话页头不再放新建对话钮（新建入口只留首页主按钮 + 侧栏新建，不同屏）。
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
    // 打开侧栏点底座底部新建圆钮 → 清空当前屏开新对话（并收起侧栏）。
    await tester.tap(find.byTooltip('侧边栏'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('kit_sidebar_bottom_new')));
    await tester.pumpAndSettle();
    expect(find.text('记住的回复内容'), findsNothing);
    expect(find.text('新对话'), findsOneWidget, reason: '新对话回到空状态占位标题');
  });

  testWidgets('顶栏标题：长题目单行省略、不挤压两侧按钮；无存盘题目时取首问', (tester) async {
    const longTitle = '光合作用发生在叶绿体的哪个部位以及需要哪些条件才能顺利进行？';
    final store = MemoryEntityStore(const JsonCodec());
    final repo = ConversationRepository(store);
    await repo.save(
      ConversationMessage(
        id: 'm1',
        seq: 1,
        role: MessageRole.user,
        text: '光合作用发生在哪里？',
        createdAt: DateTime.now(),
        conversationId: 'c1',
      ),
    );
    await repo.save(
      ConversationMessage(
        id: 'm2',
        seq: 2,
        role: MessageRole.assistant,
        text: '叶绿体是光合作用的场所。',
        document: AnswerDocument.parse('叶绿体是光合作用的场所。', messageId: 'm2'),
        complete: true,
        createdAt: DateTime.now(),
        conversationId: 'c1',
      ),
    );
    final conversations = MemoryStorageBackend();
    await conversations.write(
      jsonEncode([
        {
          'id': 'c1',
          'title': longTitle,
          'updatedAt': DateTime.now().toIso8601String(),
          'pinned': false,
        },
      ]),
    );
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      DayGetApp(
        initialRoute: 'chat',
        storage: await _storage(
          model: 'gpt-5',
          store: store,
          conversations: conversations,
        ),
        aiKeyStore: MemoryAiKeyStore(initialKeys: {'openai': 'sk-test-key'}),
      ),
    );
    await tester.pumpAndSettle();

    // 标题显示对话题目（用户重命名的长题目），单行省略号。
    final titleFinder = find.text(longTitle);
    expect(titleFinder, findsOneWidget);
    final titleText = tester.widget<Text>(titleFinder);
    expect(titleText.maxLines, 1);
    expect(titleText.overflow, TextOverflow.ellipsis);

    // 不重叠且留呼吸间距：侧栏按钮 |≥8pt| 标题 |≥8pt| 紧凑模型选择（全部在屏内）。
    final sidebar = tester.getRect(find.byTooltip('侧边栏'));
    final title = tester.getRect(titleFinder);
    final switcher = tester.getRect(
      find.byKey(const ValueKey('chat-model-switcher')),
    );
    expect(
      title.left - sidebar.right,
      greaterThanOrEqualTo(8.0 - 0.01),
      reason: '标题与侧栏按钮至少留 8pt',
    );
    expect(
      switcher.left - title.right,
      greaterThanOrEqualTo(8.0 - 0.01),
      reason: '标题与模型切换至少留 8pt',
    );
    expect(switcher.right, lessThanOrEqualTo(390));

    // 没有存盘题目（新控制器读消息自动取首问）：首问成为标题。
    final store2 = MemoryEntityStore(const JsonCodec());
    final repo2 = ConversationRepository(store2);
    await repo2.save(
      ConversationMessage(
        id: 'u1',
        seq: 1,
        role: MessageRole.user,
        text: '合同试用期多久？',
        createdAt: DateTime.now(),
      ),
    );
    await tester.pumpWidget(
      DayGetApp(
        key: UniqueKey(),
        initialRoute: 'chat',
        storage: await _storage(model: 'gpt-5', store: store2),
        aiKeyStore: MemoryAiKeyStore(initialKeys: {'openai': 'sk-test-key'}),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('合同试用期多久？'), findsWidgets);
  });

  testWidgets('顶栏模型选择：短名完整显示无省略号（派生短名/显示名两条路），热区 ≥44pt，点开仍是完整模型目录', (
    tester,
  ) async {
    const longModel = 'claude-sonnet-4-5-20250929';
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      DayGetApp(
        initialRoute: 'chat',
        storage: await _storage(preset: 'anthropic', model: longModel),
        aiKeyStore: MemoryAiKeyStore(initialKeys: {'anthropic': 'sk-test-key'}),
      ),
    );
    await tester.pumpAndSettle();

    final switcher = find.byKey(const ValueKey('chat-model-switcher'));
    expect(switcher, findsOneWidget);
    // 自定义长 id（不在底座模型目录）：派生短名 sonnet-4-5，完整显示、无省略号。
    final derived = find.descendant(
      of: switcher,
      matching: find.text('sonnet-4-5'),
    );
    expect(derived, findsOneWidget);
    expect(
      find.descendant(of: switcher, matching: find.textContaining('…')),
      findsNothing,
      reason: '顶栏模型短名不再用省略号截断',
    );
    final derivedParagraph = tester.renderObject<RenderParagraph>(derived);
    expect(
      derivedParagraph.didExceedMaxLines,
      isFalse,
      reason: '派生短名必须完整可见',
    );
    final size = tester.getSize(switcher);
    expect(size.height, greaterThanOrEqualTo(44), reason: '热区不小于 44pt');
    // 紧凑形态（12px 小字）比旧大字标签窄；测试字体是等宽方块，折算留余量。
    expect(size.width, lessThanOrEqualTo(170), reason: '紧凑形态不挤标题');
    final label = tester.widget<Text>(derived);
    expect(label.style?.fontSize, 12);

    // 点开仍是该服务商完整模型目录（列表用全名，能看清/区分）；当前模型完整名在菜单里。
    await tester.tap(switcher);
    await tester.pumpAndSettle();
    expect(find.text(longModel), findsOneWidget);
    expect(find.text('claude-opus-5-5'), findsOneWidget);
    await tester.tap(find.text('claude-opus-5-5'));
    await tester.pumpAndSettle();
    // 目录内模型优先用已有配置显示名（displayName），完整显示无省略号。
    final display = find.descendant(
      of: switcher,
      matching: find.text('Claude Opus 5.5'),
    );
    expect(display, findsOneWidget);
    expect(
      find.descendant(of: switcher, matching: find.textContaining('…')),
      findsNothing,
    );
    final displayParagraph = tester.renderObject<RenderParagraph>(display);
    expect(displayParagraph.didExceedMaxLines, isFalse);
  });

  testWidgets('顶栏最长显示名（Claude Sonnet 5.5）完整显示：不截断、不压标题（标题两侧 ≥8pt）、不重叠', (
    tester,
  ) async {
    const longTitle = '光合作用发生在叶绿体的哪个部位以及需要哪些条件才能顺利进行？';
    final store = MemoryEntityStore(const JsonCodec());
    final repo = ConversationRepository(store);
    await repo.save(
      ConversationMessage(
        id: 'm1',
        seq: 1,
        role: MessageRole.user,
        text: '光合作用发生在哪里？',
        createdAt: DateTime.now(),
        conversationId: 'c1',
      ),
    );
    await repo.save(
      ConversationMessage(
        id: 'm2',
        seq: 2,
        role: MessageRole.assistant,
        text: '叶绿体是光合作用的场所。',
        document: AnswerDocument.parse('叶绿体是光合作用的场所。', messageId: 'm2'),
        complete: true,
        createdAt: DateTime.now(),
        conversationId: 'c1',
      ),
    );
    final conversations = MemoryStorageBackend();
    await conversations.write(
      jsonEncode([
        {
          'id': 'c1',
          'title': longTitle,
          'updatedAt': DateTime.now().toIso8601String(),
          'pinned': false,
        },
      ]),
    );
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      DayGetApp(
        initialRoute: 'chat',
        storage: await _storage(
          preset: 'anthropic',
          model: 'claude-sonnet-5-5',
          store: store,
          conversations: conversations,
        ),
        aiKeyStore: MemoryAiKeyStore(initialKeys: {'anthropic': 'sk-test-key'}),
      ),
    );
    await tester.pumpAndSettle();

    final switcher = find.byKey(const ValueKey('chat-model-switcher'));
    final display = find.descendant(
      of: switcher,
      matching: find.text('Claude Sonnet 5.5'),
    );
    expect(display, findsOneWidget);
    expect(
      find.descendant(of: switcher, matching: find.textContaining('…')),
      findsNothing,
    );
    expect(tester.renderObject<RenderParagraph>(display).didExceedMaxLines, isFalse);

    final sidebar = tester.getRect(find.byTooltip('侧边栏'));
    final title = tester.getRect(find.text(longTitle));
    final sw = tester.getRect(switcher);
    expect(title.left - sidebar.right, greaterThanOrEqualTo(8.0 - 0.01));
    expect(sw.left - title.right, greaterThanOrEqualTo(8.0 - 0.01));
    expect(title.width, greaterThan(0), reason: '长显示名不把标题挤没');
    expect(sw.right, lessThanOrEqualTo(390));
  });

  testWidgets('输入框附件按钮：点一下就地唤起文件选择（复用现有导入逻辑）', (tester) async {
    var pickCalls = 0;
    final storage = await _storage();
    await tester.pumpWidget(
      DayGetApp(
        initialRoute: 'chat',
        storage: storage,
        aiKeyStore: MemoryAiKeyStore(initialKeys: {'openai': 'sk-test-key'}),
        documentPicker: _CountingPicker(() => pickCalls++),
      ),
    );
    await tester.pumpAndSettle();
    final attach = find.byKey(const ValueKey('composer-attach-button'));
    expect(attach, findsOneWidget);
    // 附件按钮在输入框左侧（同一行）。
    final attachCenter = tester.getCenter(attach);
    final composerCenter = tester.getCenter(find.byType(TextField));
    expect(attachCenter.dx, lessThan(composerCenter.dx));
    await tester.tap(attach);
    await tester.pumpAndSettle();
    expect(pickCalls, 1);
  });
}

class _CountingPicker implements DocumentPicker {
  _CountingPicker(this.onPick);

  final VoidCallback onPick;

  @override
  Future<PickedDocument?> pick() async {
    onPick();
    return PickedDocument(name: 'a.txt', bytes: Uint8List.fromList(utf8.encode('x')));
  }
}
