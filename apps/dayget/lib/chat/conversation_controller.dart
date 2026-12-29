import 'dart:async';

import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:kit/kit.dart' show EntityStore;
import 'package:kit_agent/kit_agent.dart';

import 'conversation_message.dart';
import 'conversation_repository.dart';
import 'dayget_skill.dart';

/// 对话控制器：持有消息列表、驱动 kit-agent 运行时流式事件、把终态消息
/// 落到 [ConversationRepository]（底座 `EntityStore`）。
///
/// 事件映射（与 kit-agent `ChatLog` 同口径）：
/// - `AgentEventText` 是增量块，追加到当前助手气泡；
/// - `AgentEventResult` 只标记整轮完成（不重复追加），完成时用
///   [AIOutputCleaner.clean] 清洗并结构化（checkpoint 2 起生成块）；
/// - `AgentEventError` / 流抛错 → 丢弃未完成的半截助手气泡，落一条 Error 消息，
///   让用户看到明确原因而不是半截回复。
class ConversationController extends ChangeNotifier {
  ConversationController({
    required AgentRuntime runtime,
    required EntityStore store,
    SkillDefinition? skill,
    String Function()? idGenerator,
  })  : _repository = ConversationRepository(store),
        _skill = skill ?? dayGetChatSkill {
    _session = runtime.session(_skill);
    _nextId = idGenerator ?? _defaultIdGenerator;
  }

  final ConversationRepository _repository;
  final SkillDefinition _skill;
  late final AgentSession _session;
  late String Function() _nextId;

  final List<ConversationMessage> _messages = <ConversationMessage>[];
  Future<void>? _loading;
  bool _loaded = false;
  bool _disposed = false;
  int _nextSeq = 1;

  /// 完整消息列表（只读视图）。
  List<ConversationMessage> get messages =>
      List<ConversationMessage>.unmodifiable(_messages);

  /// 是否正在流式回复（此时输入框禁用）。
  bool get busy => _busy;
  bool _busy = false;

  /// 历史是否已从存储恢复完成。
  bool get loaded => _loaded;

  static int _idCounter = 0;

  static String _defaultIdGenerator() =>
      'm-${DateTime.now().microsecondsSinceEpoch}-${_idCounter++}';

  /// 启动时恢复历史（幂等；只在第一次调用时读盘）。
  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    try {
      final history = await _repository.loadAll();
      _messages
        ..clear()
        ..addAll(history);
      for (final m in history) {
        if (m.seq >= _nextSeq) _nextSeq = m.seq + 1;
      }
    } catch (_) {
      // 存储读坏了当没有历史：对话照常可用。
    }
    _loaded = true;
    _notify();
  }

  /// 记一条系统提示（例如 AI 不可用原因），并落盘（Kit ChatLog 同口径）。
  void addSystemMessage(String text) {
    if (_disposed) return;
    final message = ConversationMessage(
      id: _nextId(),
      seq: _nextSeq++,
      role: MessageRole.system,
      text: text,
    );
    _messages.add(message);
    unawaited(_safeSave(message));
    _notify();
  }

  /// 发送一条用户消息并流式接收回复；返回时整轮已完成（成功或已落错误消息）。
  Future<void> send(String input) async {
    final text = input.trim();
    if (text.isEmpty || _busy || _disposed) return;
    await load();
    if (_disposed) return;

    _busy = true;
    final user = ConversationMessage(
      id: _nextId(),
      seq: _nextSeq++,
      role: MessageRole.user,
      text: text,
    );
    _messages.add(user);
    _notify();
    unawaited(_safeSave(user));

    var assistant = ConversationMessage(
      id: _nextId(),
      seq: _nextSeq++,
      role: MessageRole.assistant,
      text: '',
      complete: false,
    );
    _messages.add(assistant);
    _notify();

    String? errorMessage;
    var resultText = '';
    try {
      await for (final event in _session.send(text)) {
        if (_disposed) break;
        switch (event) {
          case AgentEventText(:final text):
            assistant = assistant.copyWith(text: assistant.text + text);
            _replace(assistant);
            _notify();
          case AgentEventResult(:final text):
            resultText = text;
          case AgentEventError(:final message):
            errorMessage = message;
          case AgentEventToolUse() ||
                AgentEventToolDone() ||
                AgentEventToolFailed():
            // V1 对话 skill 不挂工具；即使运行时吐工具事件也不影响正文。
            break;
        }
        if (errorMessage != null) break;
      }
    } catch (e) {
      errorMessage = e.toString();
    }

    if (_disposed) {
      _busy = false;
      return;
    }

    if (errorMessage != null) {
      // 丢弃半截助手气泡（不落盘），落一条 Error 终态消息说明原因。
      _messages.remove(assistant);
      final error = ConversationMessage(
        id: _nextId(),
        seq: assistant.seq,
        role: MessageRole.error,
        text: errorMessage,
      );
      _messages.add(error);
      unawaited(_safeSave(error));
    } else {
      final accumulated = assistant.text;
      final raw = accumulated.trim().isEmpty ? resultText : accumulated;
      final cleaned = AIOutputCleaner.clean(raw);
      if (cleaned.trim().isEmpty) {
        _messages.remove(assistant);
        final error = ConversationMessage(
          id: _nextId(),
          seq: assistant.seq,
          role: MessageRole.error,
          text: 'AI 没有返回内容，请重试',
        );
        _messages.add(error);
        unawaited(_safeSave(error));
      } else {
        assistant = assistant.copyWith(text: cleaned, complete: true);
        _replace(assistant);
        unawaited(_safeSave(assistant));
      }
    }
    _busy = false;
    _notify();
  }

  void _replace(ConversationMessage message) {
    final index = _messages.indexWhere((m) => m.id == message.id);
    if (index >= 0) _messages[index] = message;
  }

  Future<void> _safeSave(ConversationMessage message) async {
    try {
      await _repository.save(message);
    } catch (_) {
      // 落盘失败不拦对话；下次变化再试。
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _session.dispose();
    super.dispose();
  }
}
