import 'dart:convert';

import 'package:dayget/chat/conversation_message.dart';
import 'package:dayget/chat/conversation_repository.dart';
import 'package:dayget/chat/document_import.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart' show StoredEntity;
import 'package:kit_agent/kit_agent.dart';

import 'conversation_test_support.dart';

/// 附件状态机与字数口径回归（Juno build 6 第 1 条）：
/// 发送成功清待发送、失败保留待发送；旧数据 attachmentNote 迁移。
void main() {
  test('待发送附件只存在输入区：不进消息列表也不落盘；发送失败保留待发送，成功后才落成消息卡片', () async {
    final store = newStore();
    final runtime = FakeAgentRuntime(
      replies: [
        const FakeReply.failure('network timeout'),
        const FakeReply.text('第二次成功回答'),
      ],
    );
    final controller = controllerOn(EntityStorePowered(store), runtime: runtime);
    final outcome = DocumentImporter.importBytes(
      name: 'notes.txt',
      bytes: utf8.encode('第一行\n第二行'),
    );
    final docMsg = controller.addDocument(outcome.document!);
    expect(controller.activeDocument()?.id, docMsg.id);
    // 选好附件尚未发送：对话区没有文件卡片（文档消息不在消息列表里）。
    expect(controller.messages, isEmpty);
    await Future<void>.delayed(Duration.zero);
    expect(await store.loadAll('messages'), isEmpty);

    // 第一次发送失败：错误消息落地，附件仍是待发送（chip 不清），仍不出文件卡片。
    await controller.send('请总结');
    expect(controller.messages.any((m) => m.role == MessageRole.error), isTrue);
    expect(controller.messages.any((m) => m.role == MessageRole.document), isFalse);
    expect(controller.activeDocument()?.id, docMsg.id);
    expect(runtime.inputs.single, contains('<<<文档开始>>>'));

    // 重试成功：附件才落成消息里的文件卡片（插在提问前）、chip 清空。
    await controller.retryLastFailed();
    expect(controller.activeDocument(), isNull);
    expect(controller.messages.first.role, MessageRole.document);
    expect(controller.messages.first.id, docMsg.id);
    expect(controller.messages.first.documentActive, isFalse);
    expect(
      controller.messages.where((m) => m.role == MessageRole.document),
      hasLength(1),
    );
    expect(
      controller.messages.indexWhere((m) => m.role == MessageRole.document),
      lessThan(
        controller.messages.indexWhere((m) => m.role == MessageRole.user),
      ),
    );
    expect(runtime.inputs.last, contains('<<<文档开始>>>'));
    controller.dispose();
  });

  test('移除待发送附件 / 切换或新建对话丢弃待发送状态：不产生文件卡片，不带文档发送', () async {
    final store = newStore();
    final runtime = FakeAgentRuntime(
      replies: [
        const FakeReply.text('回答一'),
        const FakeReply.text('回答二'),
        const FakeReply.text('回答三'),
      ],
    );
    final controller = controllerOn(EntityStorePowered(store), runtime: runtime);
    final first = DocumentImporter.importBytes(
      name: 'a.txt',
      bytes: utf8.encode('第一份资料'),
    );
    final second = DocumentImporter.importBytes(
      name: 'b.txt',
      bytes: utf8.encode('第二份资料'),
    );
    // 再次导入替换上一份未发送附件（不会同时挂两个 chip 或留卡片）。
    controller.addDocument(first.document!);
    final replaced = controller.addDocument(second.document!);
    expect(controller.activeDocument()?.id, replaced.id);
    expect(controller.messages, isEmpty);

    // 移除待发送附件（chip 上的 ×）：之后提问不带文档，对话区无卡片。
    controller.removeActiveDocument();
    expect(controller.activeDocument(), isNull);
    await controller.send('普通提问');
    expect(runtime.inputs.single, '普通提问');
    expect(controller.messages.any((m) => m.role == MessageRole.document), isFalse);

    // 新建对话丢弃待发送状态，不跨对话泄漏；旧对话也没落文件卡片。
    controller.addDocument(second.document!);
    expect(controller.activeDocument(), isNotNull);
    controller.newConversation();
    expect(controller.activeDocument(), isNull);
    await controller.send('新对话提问');
    expect(runtime.inputs.last, '新对话提问');
    expect(controller.messages.any((m) => m.role == MessageRole.document), isFalse);
    controller.dispose();
  });

  test('旧数据 attachmentNote（txt · N 字）解码：拆出格式、丢弃旧字数缓存', () {
    final legacy = ConversationRepository.decode(
      const StoredEntity(
        id: 'd1',
        body: '第一行\n第二行',
        fields: <String, dynamic>{
          'seq': 1,
          'role': 'document',
          'attachmentName': 'notes.txt',
          'attachmentNote': 'txt · 51 字',
          'documentActive': false,
        },
      ),
    );
    expect(legacy, isNotNull);
    expect(legacy!.attachmentFormat, 'txt');
    expect(legacy.attachmentNote, isNull);
    expect(DocumentImporter.charCount(legacy.text), 6);
    // 截断提示类 note 不是旧格式行，原样保留。
    final truncated = ConversationRepository.decode(
      const StoredEntity(
        id: 'd2',
        body: '正文',
        fields: <String, dynamic>{
          'seq': 2,
          'role': 'document',
          'attachmentName': 'long.txt',
          'attachmentNote': '内容较长，已截取前 12000 字（原文共 13000 字）',
        },
      ),
    );
    expect(truncated!.attachmentFormat, isNull);
    expect(truncated.attachmentNote, contains('已截取前 12000 字'));
  });
}
