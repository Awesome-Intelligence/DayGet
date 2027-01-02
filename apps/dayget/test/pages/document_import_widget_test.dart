import 'dart:convert';
import 'dart:typed_data';

import 'package:dayget/app.dart';
import 'package:dayget/chat/dayget_storage.dart';
import 'package:dayget/chat/document_import.dart';
import 'package:dayget/chat/document_picker.dart';
import 'package:dayget/widgets/chat_bubbles.dart' show DocumentMessageCard;
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart'
    show JsonCodec, MemoryEntityStore, MemoryStorageBackend;
import 'package:kit_agent/kit_agent.dart';
import 'package:material_ui/material_ui.dart';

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
  required DocumentPicker picker,
  required AgentRuntime runtime,
  MemoryEntityStore? store,
}) async {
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

Future<void> _sendText(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.pump();
  await tester.tap(find.byTooltip('发送'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('导入 txt：待发送只在输入区留 chip（对话区无卡片）→ 发送后卡片进消息、chip 消失', (
    tester,
  ) async {
    final picker = _FakePicker([
      _doc('notes.txt', '光合作用是植物利用光能合成有机物的过程。'),
    ]);
    final runtime = FakeAgentRuntime(
      replies: [const FakeReply.text('根据文档，光合作用在叶绿体进行。')],
    );
    await _pumpChat(tester, picker: picker, runtime: runtime);

    await tester.tap(find.byKey(const ValueKey('composer-attach-button')));
    await tester.pumpAndSettle();
    expect(picker.calls, 1);

    // 待发送态：输入区只有 chip（文件名 · 字数），对话区不提前出现文件卡片。
    expect(find.byKey(const ValueKey('active-reference-chip')), findsOneWidget);
    expect(find.text('notes.txt · 20 字'), findsOneWidget);
    expect(find.byType(DocumentMessageCard), findsNothing);
    expect(find.text('notes.txt'), findsNothing);
    expect(find.text('txt · 20 字'), findsNothing);

    // 继续提问：界面只显示问题本身，请求里带文档上下文。
    await _sendText(tester, '光合作用是什么？');

    expect(runtime.inputs.length, 1);
    final prompt = runtime.inputs.single;
    expect(prompt, contains('notes.txt'));
    expect(prompt, contains('<<<文档开始>>>'));
    expect(prompt, contains('光合作用是植物利用光能合成有机物的过程。'));
    expect(prompt, contains('用户问题：光合作用是什么？'));
    // 发送成功：待发送 chip 无残留，附件以文件卡片形式出现在消息里
    // （文件名 + 格式/字数 + 预览，字数与待发送 chip 同一口径同数）。
    expect(find.byKey(const ValueKey('active-reference-chip')), findsNothing);
    expect(find.text('notes.txt · 20 字'), findsNothing);
    expect(find.byType(DocumentMessageCard), findsOneWidget);
    expect(find.text('notes.txt'), findsOneWidget);
    expect(find.text('txt · 20 字'), findsOneWidget);
    expect(find.textContaining('光合作用是植物利用光能'), findsOneWidget);
    // 首问同时成为用户气泡与顶栏对话题目。
    expect(find.text('光合作用是什么？'), findsWidgets);
    expect(find.text('根据文档，光合作用在叶绿体进行。'), findsOneWidget);
  });

  testWidgets('导入 md：待发送不出卡片；发送后卡片去标记展示，点卡片看全文', (tester) async {
    final picker = _FakePicker([
      _doc('study.md', '# 学习笔记\n\n- **重点**内容'),
    ]);
    await _pumpChat(tester, picker: picker, runtime: FakeAgentRuntime());
    await tester.tap(find.byKey(const ValueKey('composer-attach-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('active-reference-chip')), findsOneWidget);
    // 字数口径：不含换行符（4 字「学习笔记」+ 4 字「重点内容」= 8 字）。
    expect(find.text('study.md · 8 字'), findsOneWidget);
    expect(find.byType(DocumentMessageCard), findsNothing);
    expect(find.text('study.md'), findsNothing);

    await _sendText(tester, '帮我看看这份笔记');
    expect(find.byKey(const ValueKey('active-reference-chip')), findsNothing);
    expect(find.byType(DocumentMessageCard), findsOneWidget);
    expect(find.text('study.md'), findsOneWidget);
    expect(find.text('md · 8 字'), findsOneWidget);

    await tester.tap(find.text('study.md'));
    await tester.pumpAndSettle();
    expect(find.textContaining('学习笔记'), findsWidgets);
    expect(find.textContaining('重点内容'), findsWidgets);
    expect(find.textContaining('**'), findsNothing);
    // 文档全文页关闭入口恰一个：页头返回钮；页底旧的「关闭」按钮已删。
    expect(find.text('关闭'), findsNothing);
    expect(find.byTooltip('返回'), findsOneWidget);
    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('返回'), findsNothing);
  });

  testWidgets('附件状态机：发送后待发送 chip 消失、卡片保留；两处字数始终一致（含换行）', (
    tester,
  ) async {
    const content =
        '租赁合同：租期一年，\n提前退租违约金不超过一个月租金；\n房屋漏水等影响居住安全时，租客可随时解约。';
    final expected = DocumentImporter.charCount(content);
    final picker = _FakePicker([_doc('lease.txt', content)]);
    final runtime = FakeAgentRuntime(
      replies: [const FakeReply.text('这份资料讲了租期与提前退租的约定。')],
    );
    await _pumpChat(tester, picker: picker, runtime: runtime);
    await tester.tap(find.byKey(const ValueKey('composer-attach-button')));
    await tester.pumpAndSettle();

    // 待发送态：只留输入区 chip；对话区没有文件卡片，也没有卡片副标题。
    expect(find.byKey(const ValueKey('active-reference-chip')), findsOneWidget);
    expect(find.text('lease.txt · $expected 字'), findsOneWidget);
    expect(find.byType(DocumentMessageCard), findsNothing);
    expect(find.text('txt · $expected 字'), findsNothing);

    // 发送：成功后 chip 消失，已发送卡片才出现在消息里且字数不变；消息里只留问题本身。
    await _sendText(tester, '请总结这份资料');

    expect(find.byKey(const ValueKey('active-reference-chip')), findsNothing);
    expect(find.text('lease.txt · $expected 字'), findsNothing);
    expect(find.byType(DocumentMessageCard), findsOneWidget);
    expect(find.text('txt · $expected 字'), findsOneWidget);
    expect(find.text('这份资料讲了租期与提前退租的约定。'), findsOneWidget);
    expect(runtime.inputs.single, contains('<<<文档开始>>>'));
    expect(runtime.inputs.single, contains('用户问题：请总结这份资料'));
  });

  testWidgets('发送失败：待发送 chip 保留、对话区仍无卡片；重试成功后才出卡片并清 chip', (
    tester,
  ) async {
    final picker = _FakePicker([_doc('notes.txt', '资料正文')]);
    final runtime = FakeAgentRuntime(
      replies: [
        const FakeReply.failure('network timeout'),
        const FakeReply.text('重试成功的回答'),
      ],
    );
    await _pumpChat(tester, picker: picker, runtime: runtime);
    await tester.tap(find.byKey(const ValueKey('composer-attach-button')));
    await tester.pumpAndSettle();

    await _sendText(tester, '请总结');
    // 失败：错误提示出现；附件仍处于待发送态（chip 在），未发送成功不出文件卡片。
    expect(find.text('网络连接失败，请检查网络后重试'), findsOneWidget);
    expect(find.byKey(const ValueKey('active-reference-chip')), findsOneWidget);
    expect(find.byType(DocumentMessageCard), findsNothing);

    // 点错误消息上的「重新生成」重试成功：附件才落成消息卡片、chip 消失。
    await tester.tap(find.byTooltip('重新生成'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('active-reference-chip')), findsNothing);
    expect(find.byType(DocumentMessageCard), findsOneWidget);
    expect(find.text('notes.txt'), findsOneWidget);
    expect(find.text('重试成功的回答'), findsOneWidget);
    expect(runtime.inputs.length, 2);
    expect(runtime.inputs.last, contains('<<<文档开始>>>'));
  });

  testWidgets('待发送 chip 可移除：移除后提问不带文档，对话区始终无卡片', (tester) async {
    final picker = _FakePicker([_doc('notes.txt', '临时资料内容')]);
    final runtime = FakeAgentRuntime(
      replies: [const FakeReply.text('好的')],
    );
    await _pumpChat(tester, picker: picker, runtime: runtime);
    await tester.tap(find.byKey(const ValueKey('composer-attach-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('active-reference-chip')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('active-reference-delete')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('active-reference-chip')), findsNothing);
    expect(find.byType(DocumentMessageCard), findsNothing);

    await _sendText(tester, '普通提问');
    expect(runtime.inputs.single, '普通提问');
    expect(find.byType(DocumentMessageCard), findsNothing);
  });

  testWidgets('导入 PDF：明确提示不支持，不出现文档卡片', (tester) async {
    final picker = _FakePicker([
      PickedDocument(
        name: 'paper.pdf',
        bytes: Uint8List.fromList(utf8.encode('%PDF-1.7')),
      ),
    ]);
    await _pumpChat(tester, picker: picker, runtime: FakeAgentRuntime());
    await tester.tap(find.byKey(const ValueKey('composer-attach-button')));
    await tester.pumpAndSettle();
    expect(find.textContaining('暂不支持导入 PDF 文件'), findsOneWidget);
    expect(find.text('paper.pdf'), findsNothing);
    expect(find.byKey(const ValueKey('document-card-')), findsNothing);
    expect(find.byKey(const ValueKey('active-reference-chip')), findsNothing);
  });

  testWidgets('取消选择不产生任何消息；选择器不可用明确提示', (tester) async {
    final picker = _FakePicker([
      null,
      const DocumentPickerUnavailable(),
    ]);
    await _pumpChat(tester, picker: picker, runtime: FakeAgentRuntime());

    await tester.tap(find.byKey(const ValueKey('composer-attach-button')));
    await tester.pumpAndSettle();
    expect(find.text('新对话'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('composer-attach-button')));
    await tester.pumpAndSettle();
    expect(find.text('当前环境不支持选择文件'), findsOneWidget);
  });

  testWidgets('超长文件：发送前只留 chip，发送后卡片显示截断提示', (tester) async {
    final picker = _FakePicker([
      _doc('long.txt', '字' * 13000),
    ]);
    await _pumpChat(tester, picker: picker, runtime: FakeAgentRuntime());
    await tester.tap(find.byKey(const ValueKey('composer-attach-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('active-reference-chip')), findsOneWidget);
    expect(find.byType(DocumentMessageCard), findsNothing);
    expect(find.textContaining('已截取前 12000 字'), findsNothing);

    await _sendText(tester, '总结一下');
    expect(find.byType(DocumentMessageCard), findsOneWidget);
    expect(find.textContaining('已截取前 12000 字'), findsOneWidget);
    expect(find.textContaining('原文共 13000 字'), findsOneWidget);
  });
}
