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
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart'
    show JsonCodec, MemoryEntityStore, MemoryStorageBackend;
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
  String model = 'gpt-5',
  MemoryEntityStore? store,
}) async {
  final aiConfig = MemoryStorageBackend();
  await aiConfig.write(
    jsonEncode({
      'preset': 'openai',
      'provider': 'openai',
      'model': model,
      'baseUrl': '',
    }),
  );
  final consent = MemoryStorageBackend();
  await consent.write('{"aiConsentGiven.openai":true}');
  return DayGetStorage(
    chatMessages: store ?? MemoryEntityStore(const JsonCodec()),
    aiConsent: consent,
    aiConfig: aiConfig,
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

    // 顶栏显示当前模型名，点开是当前服务商的模型目录（当前项勾选）。
    final switcher = find.byKey(const ValueKey('chat-model-switcher'));
    expect(switcher, findsOneWidget);
    expect(
      find.descendant(of: switcher, matching: find.text('gpt-5')),
      findsOneWidget,
    );
    await tester.tap(switcher);
    await tester.pumpAndSettle();
    expect(find.text('gpt-5-mini'), findsOneWidget);
    expect(find.text('gpt-4.1'), findsOneWidget);

    await tester.tap(find.text('gpt-5-mini'));
    await tester.pumpAndSettle();

    // 仍在对话页（不进设置），顶栏标签更新为新模型。
    expect(find.byType(SettingsPage), findsNothing);
    expect(find.byType(ChatPage), findsOneWidget);
    expect(
      find.descendant(of: switcher, matching: find.text('gpt-5-mini')),
      findsOneWidget,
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
    expect(find.text('划线提问'), findsOneWidget);
  });

  testWidgets('对话页顶栏新建对话图标：清空当前屏开新对话', (tester) async {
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

    // 顶栏新建对话图标（iOS 26 玻璃圆钮的 tooltip 为「新建对话」）。
    await tester.tap(find.byTooltip('新建对话'));
    await tester.pumpAndSettle();
    expect(find.text('记住的回复内容'), findsNothing);
    expect(find.text('划线提问'), findsOneWidget, reason: '新对话回到第一屏');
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
