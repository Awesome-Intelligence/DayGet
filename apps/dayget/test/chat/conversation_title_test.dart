import 'dart:convert';

import 'package:dayget/chat/conversation_controller.dart';
import 'package:dayget/chat/conversation_message.dart';
import 'package:dayget/chat/conversation_repository.dart';
import 'package:dayget/chat/conversation_title.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart' show MemoryEntityStore, MemoryStorageBackend;
import 'package:kit_agent/kit_agent.dart';

import 'conversation_test_support.dart';

ConversationController _controller(
  EntityStorePowered store,
  MemoryStorageBackend conversations,
  AgentRuntime runtime,
) {
  var counter = 0;
  return ConversationController(
    runtime: runtime,
    store: store.store,
    conversationsStore: conversations,
    idGenerator: () => 'id-${counter++}',
  );
}

String _rep(String s, int n) => List.filled(n, s).join();

/// 是否存在落单的 UTF-16 代理项（截断拆了代理对就会出现）。
bool _hasLoneSurrogate(String s) {
  final u = s.codeUnits;
  for (var i = 0; i < u.length; i++) {
    final c = u[i];
    if (c >= 0xD800 && c <= 0xDBFF) {
      if (i + 1 >= u.length || u[i + 1] < 0xDC00 || u[i + 1] > 0xDFFF) {
        return true;
      }
      i++;
    } else if (c >= 0xDC00 && c <= 0xDFFF) {
      return true;
    }
  }
  return false;
}

void main() {
  group('questionDerivedTitle：标题源头不再定长砍死', () {
    test('短标题原样；去首尾空白并压连续空白（换行/多空格）', () {
      expect(questionDerivedTitle('光合作用是什么？'), '光合作用是什么？');
      expect(
        questionDerivedTitle('  这是老对话的第一条提问\n带换行   多空格 '),
        '这是老对话的第一条提问 带换行 多空格',
      );
    });

    test('中英混排 + emoji 的 60+ 字符标题完整保留（旧 20/24 字截断不再发生）', () {
      const long =
          '请帮我梳理 Photosynthesis 光合作用的 light reaction 光反应与暗反应的区别、发生部位，以及 🌱🧪 实验中需要注意的三个关键点？';
      expect(long.length, greaterThan(24));
      expect(questionDerivedTitle(long), long);
      expect(conversationTitleMaxGraphemes, 100);
    });

    test('恰好 100 grapheme 原样；101 个 → 前 100 + 单省略号', () {
      final exact = _rep('字', conversationTitleMaxGraphemes);
      expect(questionDerivedTitle(exact), exact);
      final over = _rep('字', conversationTitleMaxGraphemes + 1);
      final title = questionDerivedTitle(over);
      expect(title, '${_rep('字', conversationTitleMaxGraphemes)}…');
      expect(title.characters.length, conversationTitleMaxGraphemes + 1);
    });

    test('超限截断不拆代理对：emoji 落在边界上仍完整', () {
      // 98 个 a + 3 个 😀（每个 1 grapheme / 2 code units）→ 取 100 grapheme。
      final input = '${_rep('a', 98)}😀😀😀';
      final title = questionDerivedTitle(input);
      expect(title, '${_rep('a', 98)}😀😀…');
      expect(_hasLoneSurrogate(title), isFalse);

      // 100 个 a + 1 个 😀：第 101 个 grapheme 是 emoji，被整颗舍弃，不出现半个代理对。
      final input2 = '${_rep('a', 100)}😀';
      final title2 = questionDerivedTitle(input2);
      expect(title2, '${_rep('a', 100)}…');
      expect(_hasLoneSurrogate(title2), isFalse);
    });

    test('超限截断不拆组合字符：e + 组合重音（é）整颗保留', () {
      final combining = 'é'; // é 分解形式：1 grapheme / 2 code units
      final input = _rep(combining, 101);
      final title = questionDerivedTitle(input);
      expect(title, '${_rep(combining, 100)}…');
      // 前 100 个 grapheme = 200 个 code unit，重音没有被留在省略号后。
      expect(title.substring(0, title.length - 1).length, 200);
    });

    test('超限截断不拆 ZWJ emoji 序列（家庭 👨‍👩‍👧‍👦 整颗保留）', () {
      const family = '👨‍👩‍👧‍👦';
      final input = '${_rep('a', 99)}${_rep(family, 3)}';
      final title = questionDerivedTitle(input);
      expect(title, '${_rep('a', 99)}$family…');
      expect(_hasLoneSurrogate(title), isFalse);
      expect(family.allMatches(title).length, 1);
    });
  });

  group('ConversationController：新对话起按完整标题存盘，存量不回填', () {
    test('长标题（中英混排 + emoji）发送后完整存盘、重启后恢复', () async {
      const question =
          '请帮我梳理 Photosynthesis 光合作用的 light reaction 光反应与暗反应的区别、发生部位以及 🌱 实验注意点？';
      final store = newStore();
      final meta = MemoryStorageBackend();
      final controller = _controller(
        EntityStorePowered(store),
        meta,
        FakeAgentRuntime(replies: [const FakeReply.text('回答。')]),
      );
      await controller.load();
      await controller.send(question);
      expect(controller.currentConversationTitle, question);
      expect(controller.historyConversations.single.title, question);
      // 落盘 JSON 里就是完整标题。
      final raw = await meta.read();
      expect(raw, isNotNull);
      final decoded = jsonDecode(raw!) as List;
      expect((decoded.single as Map)['title'], question);

      final restarted = _controller(
        EntityStorePowered(store),
        meta,
        FakeAgentRuntime(),
      );
      await restarted.load();
      expect(restarted.historyConversations.single.title, question);
      expect(restarted.currentConversationTitle, question);
      controller.dispose();
      restarted.dispose();
    });

    test('超过 100 grapheme 的提问：存盘为前 100 + 「…」，不拆 emoji', () async {
      final question = '${_rep('a', 98)}😀😀😀';
      final store = newStore();
      final meta = MemoryStorageBackend();
      final controller = _controller(
        EntityStorePowered(store),
        meta,
        FakeAgentRuntime(replies: [const FakeReply.text('回答。')]),
      );
      await controller.load();
      await controller.send(question);
      final expected = '${_rep('a', 98)}😀😀…';
      expect(controller.historyConversations.single.title, expected);
      expect(_hasLoneSurrogate(expected), isFalse);
      controller.dispose();
    });

    test('老对话只有占位名：取首条提问也走新口径（不再 24 runes 砍断）', () async {
      const question = '光合作用发生在叶绿体的哪个部位以及需要哪些条件才能进行？还有哪些影响因素？';
      expect(question.runes.length, greaterThan(24));
      final store = newStore();
      // 用 controller 的落盘格式直接写一条消息。
      await _saveUser(store, question, conversationId: 'legacy');
      final meta = MemoryStorageBackend();
      await meta.write(
        '[{"id":"legacy","title":"历史对话","updatedAt":"","pinned":false}]',
      );
      final controller = _controller(
        EntityStorePowered(store),
        meta,
        FakeAgentRuntime(),
      );
      await controller.load();
      expect(controller.currentConversationTitle, question);
      controller.dispose();
    });

    test('存量已截断标题不回填、不迁移（老对话维持原样）', () async {
      final store = newStore();
      final meta = MemoryStorageBackend();
      const oldTruncated = '光合作用发生在叶绿体的哪个部位以及需要哪'; // 旧 20 字截断
      await meta.write(
        jsonEncode([
          {
            'id': 'old',
            'title': oldTruncated,
            'updatedAt': '',
            'pinned': false,
          },
        ]),
      );
      await _saveUser(
        store,
        '光合作用发生在叶绿体的哪个部位以及需要哪些条件才能进行？',
        conversationId: 'old',
      );
      final controller = _controller(
        EntityStorePowered(store),
        meta,
        FakeAgentRuntime(),
      );
      await controller.load();
      expect(controller.historyConversations.single.title, oldTruncated);
      final raw = await meta.read();
      expect(raw, contains(oldTruncated));
      controller.dispose();
    });

    test('用户重命名不被首问派生冲掉：改首问后重命名保留，重进仍在', () async {
      final store = newStore();
      final meta = MemoryStorageBackend();
      final controller = _controller(
        EntityStorePowered(store),
        meta,
        FakeAgentRuntime(
          replies: [const FakeReply.text('回答一。'), const FakeReply.text('回答二。')],
        ),
      );
      await controller.load();
      await controller.send('光合作用是什么？');
      final id = controller.currentConversationId;
      controller.renameConversation(id, '我的生物笔记');
      expect(controller.currentConversationTitle, '我的生物笔记');
      final ok = await controller.editQuestion(
        controller.messages.first.id,
        '光合作用发生在叶绿体的哪个部位以及需要哪些条件？',
      );
      expect(ok, isTrue);
      expect(controller.currentConversationTitle, '我的生物笔记');
      expect(controller.historyConversations.single.title, '我的生物笔记');

      final restarted = _controller(
        EntityStorePowered(store),
        meta,
        FakeAgentRuntime(),
      );
      await restarted.load();
      expect(restarted.historyConversations.single.title, '我的生物笔记');
      controller.dispose();
      restarted.dispose();
    });
  });
}

Future<void> _saveUser(
  MemoryEntityStore store,
  String text, {
  String? conversationId,
}) {
  return ConversationRepository(store).save(
    ConversationMessage(
      id: 'u1',
      seq: 1,
      role: MessageRole.user,
      text: text,
      conversationId:
          conversationId ?? ConversationMessage.legacyConversationId,
      createdAt: DateTime(2026, 12, 30),
    ),
  );
}
