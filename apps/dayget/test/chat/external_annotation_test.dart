import 'dart:convert';

import 'package:dayget/chat/annotation.dart';
import 'package:dayget/chat/conversation_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart' show JsonCodec, MemoryEntityStore;
import 'package:kit_agent/kit_agent.dart';

/// 批问回包替身：按提示词里的 annotationId 逐条回答，并记录收到的历史。
class _CaptureRuntime implements AgentRuntime {
  final List<List<AgentTurn>?> histories = <List<AgentTurn>?>[];
  final List<String> inputs = <String>[];

  @override
  AgentSession session(SkillDefinition skill, {ToolApprover? approver}) =>
      _CaptureSession(this);
}

class _CaptureSession implements AgentSession {
  _CaptureSession(this._runtime);
  final _CaptureRuntime _runtime;

  @override
  Stream<AgentEvent> send(String input, {List<AgentTurn>? history}) async* {
    _runtime.inputs.add(input);
    _runtime.histories.add(history);
    final ids = RegExp(r'annotationId=([A-Za-z0-9_-]+)')
        .allMatches(input)
        .map((m) => m.group(1)!)
        .toList();
    final reply = jsonEncode([
      for (final id in ids) {'annotationId': id, 'answer': '复用管线的答案'},
    ]);
    yield AgentEventText(reply);
    yield AgentEventResult(reply);
  }

  @override
  void dispose() {}
}

const String _manuscript = '第一句文稿。\n第二句文稿。';

void main() {
  test('外部文档（播客文稿）复用标注/批问管线：不进对话列表/标注计数，标注与答案随仓库落盘', () async {
    final store = MemoryEntityStore(const JsonCodec());
    final runtime = _CaptureRuntime();
    final controller = ConversationController(runtime: runtime, store: store);
    await controller.load();

    final message = await controller.ensureExternalDocument(
      messageId: 'ext-podcast-ep1',
      conversationId: 'ext:podcast:ep1',
      text: _manuscript,
      createdAt: DateTime(2027, 1, 2),
    );
    expect(message.id, 'ext-podcast-ep1');
    expect(message.conversationId, 'ext:podcast:ep1');
    expect(message.document.plainText, _manuscript);
    expect(message.annotatable, isTrue);
    expect(controller.externalMessage('ext-podcast-ep1'), isNotNull);
    expect(controller.allMessages, isEmpty, reason: '外部文档不进对话消息视图/标注清单');
    expect(
      controller.conversations.any((c) => c.id.startsWith('ext:')),
      isFalse,
    );

    // 幂等：同文案再登记复用同一条，不重复建实体。
    final again = await controller.ensureExternalDocument(
      messageId: 'ext-podcast-ep1',
      conversationId: 'ext:podcast:ep1',
      text: _manuscript,
    );
    expect(again.annotations, isEmpty);
    expect(identical(again, message), isTrue);

    // 同一套 addAnnotation：高亮（无问题）与提问各一条。
    final highlight = controller.addAnnotation(
      messageId: message.id,
      start: 0,
      end: 4,
    )!;
    expect(highlight.hasQuestion, isFalse);
    final asked = controller.addAnnotation(
      messageId: message.id,
      start: 0,
      end: 4,
      question: '第一句是什么意思？',
    )!;
    expect(asked.quote, '第一句文');
    expect(controller.externalMessage(message.id)!.annotations, hasLength(2));
    expect(
      controller.hasAnyAnnotation,
      isFalse,
      reason: '播客文稿标注不计入对话标注清单/首页计数（见报告取舍）',
    );
    expect(controller.annotationQuestionCounts.pending, 0);

    // 同一套 askBatch：外部文档不带聊天多轮上下文，答案回填并写回外部消息。
    final outcome = await controller.askBatch(message.id);
    expect(outcome.ok, isTrue);
    expect(outcome.answered, 1);
    expect(
      runtime.histories.single ?? const <AgentTurn>[],
      isEmpty,
      reason: '外部文档批问不挂聊天历史',
    );
    final updated = controller.externalMessage(message.id)!;
    final answered = updated.annotations.firstWhere((a) => a.hasQuestion);
    expect(updated.answerFor(answered)!.text, '复用管线的答案');
    expect(controller.isAnswerRead(message.id, answered.id), isFalse);
    controller.markAnswerRead(messageId: message.id, annotationId: answered.id);
    expect(controller.isAnswerRead(message.id, answered.id), isTrue);

    // 重启：新控制器从同一仓库读回外部文档（原样连续文稿）、标注与答案仍在，
    // 仍不进对话列表/历史/标注计数。
    final reloadedController = ConversationController(
      runtime: _CaptureRuntime(),
      store: store,
    );
    await reloadedController.load();
    final reloaded = reloadedController.externalMessage(message.id)!;
    expect(reloaded.document.plainText, _manuscript);
    expect(reloaded.annotations, hasLength(2));
    final reloadedAnswered = reloaded.annotations.firstWhere(
      (a) => a.hasQuestion,
    );
    expect(reloaded.answerFor(reloadedAnswered)!.text, '复用管线的答案');
    expect(reloadedController.allMessages, isEmpty);
    expect(reloadedController.historyConversations, isEmpty);
    expect(reloadedController.hasAnyAnnotation, isFalse);

    // 文稿更新：重锚（前缀插入后 quote 仍在 → 新偏移 active；quote 消失 → orphan）。
    final shifted = await reloadedController.ensureExternalDocument(
      messageId: message.id,
      conversationId: 'ext:podcast:ep1',
      text: '新增前缀。\n$_manuscript',
    );
    expect(shifted.annotations.every((a) => a.isActive), isTrue);
    expect(shifted.annotations.first.start, 6, reason: '「新增前缀。\\n」占 6 个码元');
    final gone = await reloadedController.ensureExternalDocument(
      messageId: message.id,
      conversationId: 'ext:podcast:ep1',
      text: '完全换了一篇文稿。',
    );
    expect(gone.document.plainText, '完全换了一篇文稿。');
    expect(
      gone.annotations.every((a) => a.state == AnnotationState.orphan),
      isTrue,
    );

    // 删除标注：外部文档同一套 removeAnnotation。
    expect(
      reloadedController.removeAnnotation(
        messageId: message.id,
        annotationId: gone.annotations.first.id,
      ),
      isTrue,
    );
    expect(
      reloadedController.externalMessage(message.id)!.annotations,
      hasLength(1),
    );

    // 删除全部本地数据：外部文档一并清空，不复活。
    await reloadedController.deleteAllData();
    expect(reloadedController.externalMessage(message.id), isNull);
    final fresh = ConversationController(
      runtime: _CaptureRuntime(),
      store: store,
    );
    await fresh.load();
    expect(fresh.externalMessage(message.id), isNull);
  });
}
