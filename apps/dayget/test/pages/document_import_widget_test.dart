import 'dart:convert';
import 'dart:typed_data';

import 'package:dayget/app.dart';
import 'package:dayget/chat/dayget_storage.dart';
import 'package:dayget/chat/document_import.dart';
import 'package:dayget/chat/document_picker.dart';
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

void main() {
  testWidgets('导入 txt → 文档上下文卡片 → 提问时带文档内容送模型', (tester) async {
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

    // 文档卡片呈现：文件名 + 格式/字数 + 预览。
    expect(find.text('notes.txt'), findsOneWidget);
    // 卡片副标题（notes.txt · 20 字）与格式芯片（txt · 20 字）都展示格式/字数。
    expect(find.text('txt · 20 字'), findsOneWidget);
    expect(find.text('notes.txt · 20 字'), findsOneWidget);
    expect(find.textContaining('光合作用是植物利用光能'), findsWidgets);

    // 继续提问：界面只显示问题本身，请求里带文档上下文。
    await tester.enterText(find.byType(TextField), '光合作用是什么？');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    expect(runtime.inputs.length, 1);
    final prompt = runtime.inputs.single;
    expect(prompt, contains('notes.txt'));
    expect(prompt, contains('<<<文档开始>>>'));
    expect(prompt, contains('光合作用是植物利用光能合成有机物的过程。'));
    expect(prompt, contains('用户问题：光合作用是什么？'));
    expect(find.text('光合作用是什么？'), findsOneWidget);
    expect(find.text('根据文档，光合作用在叶绿体进行。'), findsOneWidget);
  });

  testWidgets('导入 md：去标记展示，点卡片看全文', (tester) async {
    final picker = _FakePicker([
      _doc('study.md', '# 学习笔记\n\n- **重点**内容'),
    ]);
    await _pumpChat(
      tester,
      picker: picker,
      runtime: FakeAgentRuntime(),
    );
    await tester.tap(find.byKey(const ValueKey('composer-attach-button')));
    await tester.pumpAndSettle();
    expect(find.text('study.md'), findsOneWidget);
    expect(find.text('md · 10 字'), findsOneWidget);
    expect(find.text('study.md · 10 字'), findsOneWidget);

    await tester.tap(find.text('study.md'));
    await tester.pumpAndSettle();
    expect(find.textContaining('学习笔记'), findsWidgets);
    expect(find.textContaining('重点内容'), findsWidgets);
    expect(find.textContaining('**'), findsNothing);
    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();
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
  });

  testWidgets('取消选择不产生任何消息；选择器不可用明确提示', (tester) async {
    final picker = _FakePicker([
      null,
      const DocumentPickerUnavailable(),
    ]);
    await _pumpChat(tester, picker: picker, runtime: FakeAgentRuntime());

    await tester.tap(find.byKey(const ValueKey('composer-attach-button')));
    await tester.pumpAndSettle();
    expect(find.text('划线提问'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('composer-attach-button')));
    await tester.pumpAndSettle();
    expect(find.text('当前环境不支持选择文件'), findsOneWidget);
  });

  testWidgets('超长文件导入后卡片显示截断提示', (tester) async {
    final picker = _FakePicker([
      _doc('long.txt', '字' * 13000),
    ]);
    await _pumpChat(tester, picker: picker, runtime: FakeAgentRuntime());
    await tester.tap(find.byKey(const ValueKey('composer-attach-button')));
    await tester.pumpAndSettle();
    expect(find.textContaining('已截取前 12000 字'), findsOneWidget);
    expect(find.textContaining('原文共 13000 字'), findsOneWidget);
  });
}
