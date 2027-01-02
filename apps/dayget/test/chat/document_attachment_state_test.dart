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
  test('发送失败保留待发送附件（重试/下一问仍可带上资料），成功后才清', () async {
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

    // 第一次发送失败：错误消息落地，但附件仍是待发送（chip 不清）。
    await controller.send('请总结');
    expect(controller.messages.any((m) => m.role == MessageRole.error), isTrue);
    expect(controller.activeDocument()?.id, docMsg.id);
    expect(runtime.inputs.single, contains('<<<文档开始>>>'));

    // 重试成功：才清待发送状态；附件卡片保留。
    await controller.retryLastFailed();
    expect(controller.activeDocument(), isNull);
    expect(
      controller.messages.any(
        (m) => m.role == MessageRole.document && m.id == docMsg.id,
      ),
      isTrue,
    );
    expect(runtime.inputs.last, contains('<<<文档开始>>>'));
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
