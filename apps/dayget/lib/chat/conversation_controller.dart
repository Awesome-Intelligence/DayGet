import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:kit/kit.dart' show EntityStore, StorageBackend;
import 'package:kit_agent/kit_agent.dart';

import 'annotation.dart';
import 'annotation_anchor.dart';
import 'answer_document.dart';
import 'batch_question.dart';
import 'conversation_message.dart';
import 'document_import.dart';
import '../i18n/dayget_strings.dart';
import 'conversation_repository.dart';
import 'dayget_skill.dart';

/// 一次批问的结果（UI 据此提示回填/缺失/失败）。
class BatchAskOutcome {
  const BatchAskOutcome({
    required this.ok,
    this.answered = 0,
    this.missing = 0,
    this.ignoredExtra = 0,
    this.error,
  });

  final bool ok;
  final int answered;
  final int missing;
  final int ignoredExtra;
  final String? error;
}

/// 一条对话的元数据（列表展示用；消息本身按 conversationId 隔离）。
class ConversationMeta {
  const ConversationMeta({
    required this.id,
    required this.title,
    required this.updatedAt,
  });
  final String id;
  final String title;
  final DateTime updatedAt;
}

/// 对话控制器：持有消息列表、驱动 kit-agent 运行时流式事件、把终态消息
/// 落到 [ConversationRepository]（底座 `EntityStore`）。
///
/// 事件映射（与 kit-agent `ChatLog` 同口径）：
/// - `AgentEventText` 是增量块，追加到当前助手气泡；
/// - `AgentEventResult` 只标记整轮完成（不重复追加），完成时用
///   [AIOutputCleaner.clean] 清洗并结构化出内容块；
/// - `AgentEventError` / 流抛错 → 丢弃未完成的半截助手气泡，落一条 Error 消息，
///   让用户看到明确原因而不是半截回复。
///
/// 标注：只在已完成的助手消息上创建；批问复用同一个会话发一次请求，
/// 失败保留标注与问题、明确提示、不自动重试。
class ConversationController extends ChangeNotifier {
  ConversationController({
    required AgentRuntime runtime,
    required EntityStore store,
    StorageBackend? conversationsStore,
    SkillDefinition? skill,
    String Function()? idGenerator,
    DayGetStrings? strings,
  }) : _repository = ConversationRepository(store),
       _conversationsStore = conversationsStore,
       _skill = skill ?? dayGetChatSkill,
       _strings = strings ?? DayGetStrings.chinese {
    _session = runtime.session(_skill);
    _nextId = idGenerator ?? _defaultIdGenerator;
  }

  final ConversationRepository _repository;
  final StorageBackend? _conversationsStore;
  SkillDefinition _skill;
  late AgentSession _session;
  final List<AgentSession> _retiredSessions = <AgentSession>[];
  late String Function() _nextId;
  DayGetStrings _strings;

  /// 控制器产生的系统提示（错误 / 批问结果）所用文案；入口随界面语言更新。
  set strings(DayGetStrings value) => _strings = value;

  /// 当前对话的消息（界面与模型上下文只看它，天然隔离）。
  final List<ConversationMessage> _messages = <ConversationMessage>[];

  /// 其它对话的消息（切换时与 [_messages] 互换；标注清单看全部）。
  final Map<String, List<ConversationMessage>> _otherConversations = {};
  final List<ConversationMeta> _conversations = [];
  String _currentConversationId = ConversationMessage.legacyConversationId;

  String get currentConversationId => _currentConversationId;
  List<ConversationMeta> get conversations =>
      List<ConversationMeta>.unmodifiable(_conversations);

  /// 全部对话的消息（标注清单用）。
  List<ConversationMessage> get allMessages => [
    ..._messages,
    for (final list in _otherConversations.values) ...list,
  ];
  Future<void>? _loading;
  bool _loaded = false;
  bool _loadFailed = false;
  bool _disposed = false;
  int _nextSeq = 1;
  bool _busy = false;
  StreamSubscription<AgentEvent>? _activeSub;
  bool _stopRequested = false;
  String? _batchBusyMessageId;
  final Map<String, String> _batchError = <String, String>{};
  final Map<String, String> _batchInfo = <String, String>{};

  /// 配置变更后换用新的运行时 / skill 模型（不重启 app 生效）。
  /// 保留已有消息；正在进行的本轮结束后再释放旧会话。
  void rebind({required AgentRuntime runtime, SkillDefinition? skill}) {
    if (_disposed) return;
    final old = _session;
    if (skill != null) _skill = skill;
    _session = runtime.session(_skill);
    if (busy) {
      _retiredSessions.add(old);
    } else {
      old.dispose();
    }
    _notify();
  }

  void _releaseRetiredSessions() {
    if (busy || _retiredSessions.isEmpty) return;
    final retired = List<AgentSession>.from(_retiredSessions);
    _retiredSessions.clear();
    for (final session in retired) {
      session.dispose();
    }
  }

  /// 完整消息列表（只读视图）。
  List<ConversationMessage> get messages =>
      List<ConversationMessage>.unmodifiable(_messages);

  /// 是否正在对话流式回复或批问（此时输入框/批问禁用）。
  bool get busy => _busy || _batchBusyMessageId != null;

  /// 正在批问的消息 id；没有批问返回 null。
  String? get batchBusyMessageId => _batchBusyMessageId;

  /// 某条消息上次批问失败的提示；无失败返回 null。
  String? batchErrorFor(String messageId) => _batchError[messageId];

  /// 某条消息上次批问的回填摘要（含缺条/多余条数）；无返回 null。
  String? batchInfoFor(String messageId) => _batchInfo[messageId];

  /// 是否已有任何标注（顶栏「标注清单」入口等有标注后才出现）。
  bool get hasAnyAnnotation => allMessages.any((m) => m.annotations.isNotEmpty);

  /// 历史是否已从存储恢复完成。
  bool get loaded => _loaded;

  /// 历史读取失败（存储损坏等）：界面须提示，原文件未被覆盖。
  bool get loadFailed => _loadFailed;

  static int _idCounter = 0;

  static String _defaultIdGenerator() =>
      'm-${DateTime.now().microsecondsSinceEpoch}-${_idCounter++}';

  /// 启动时恢复历史（幂等；只在第一次调用时读盘）。
  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    try {
      final history = await _repository.loadAll();
      _groupConversations(history);
      await _loadConversationMeta(history);
      for (var i = 0; i < _messages.length; i++) {
        final m = _messages[i];
        if (m.seq >= _nextSeq) _nextSeq = m.seq + 1;
        if (m.annotations.isNotEmpty) {
          final anchored = AnnotationAnchor.anchorAll(
            m.annotations,
            m.document.plainText,
          );
          if (!_sameAnchors(m.annotations, anchored)) {
            final updated = m.copyWith(annotations: anchored);
            _messages[i] = updated;
            unawaited(_safeSave(updated));
          }
        }
      }
    } catch (_) {
      // 存储读坏：不覆盖原文件，对话照常可用，但必须让用户看见（界面横幅）。
      _loadFailed = true;
    }
    _loaded = true;
    _notify();
  }

  void _groupConversations(List<ConversationMessage> history) {
    _messages.clear();
    _otherConversations.clear();
    for (final m in history) {
      if (m.seq >= _nextSeq) _nextSeq = m.seq + 1;
      if (m.conversationId == _currentConversationId) {
        _messages.add(m);
      } else {
        (_otherConversations[m.conversationId] ??= []).add(m);
      }
    }
    // 当前对话为空但有其它对话时，切到最近有消息的一条。
    if (_messages.isEmpty && _otherConversations.isNotEmpty) {
      final firstId = _otherConversations.keys.first;
      _currentConversationId = firstId;
      _messages.addAll(_otherConversations.remove(firstId)!);
    }
  }

  String _titleFor(List<ConversationMessage> messages) {
    for (final m in messages) {
      if (m.role == MessageRole.user && m.text.trim().isNotEmpty) {
        final text = m.text.trim();
        return text.length <= 20 ? text : text.substring(0, 20);
      }
    }
    return _strings.legacyConversationTitle;
  }

  Future<void> _loadConversationMeta(List<ConversationMessage> history) async {
    final byId = <String, List<ConversationMessage>>{
      _currentConversationId: _messages,
      ..._otherConversations,
    };
    var titles = <String, String>{};
    try {
      final raw = await _conversationsStore?.read();
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is Map && item['id'] is String && item['title'] is String) {
              titles[item['id'] as String] = item['title'] as String;
            }
          }
        }
      }
    } catch (_) {
      titles = {};
    }
    _conversations
      ..clear()
      ..addAll([
        for (final entry in byId.entries)
          ConversationMeta(
            id: entry.key,
            title: titles[entry.key] ?? _titleFor(entry.value),
            updatedAt: entry.value.isEmpty
                ? DateTime.fromMillisecondsSinceEpoch(0)
                : (entry.value.last.createdAt ??
                      DateTime.fromMillisecondsSinceEpoch(0)),
          ),
      ]);
    if (_conversations.isEmpty) {
      _conversations.add(
        ConversationMeta(
          id: _currentConversationId,
          title: _strings.newConversationTitle,
          updatedAt: DateTime.now(),
        ),
      );
    }
    _conversations.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
  }

  Future<void> _saveConversationMeta() async {
    try {
      await _conversationsStore?.write(
        jsonEncode([
          for (final c in _conversations)
            {'id': c.id, 'title': c.title, 'updatedAt': c.updatedAt.toIso8601String()},
        ]),
      );
    } catch (_) {}
  }

  /// 新建对话并切换过去（旧对话消息保留隔离）。
  void newConversation() {
    if (busy) return;
    _otherConversations[_currentConversationId] = List.of(_messages);
    _messages.clear();
    _currentConversationId = 'c-${DateTime.now().microsecondsSinceEpoch}';
    _conversations.insert(
      0,
      ConversationMeta(
        id: _currentConversationId,
        title: _strings.newConversationTitle,
        updatedAt: DateTime.now(),
      ),
    );
    unawaited(_saveConversationMeta());
    _notify();
  }

  void switchConversation(String id) {
    if (busy || id == _currentConversationId) return;
    _otherConversations[_currentConversationId] = List.of(_messages);
    _messages
      ..clear()
      ..addAll(_otherConversations.remove(id) ?? const []);
    _currentConversationId = id;
    _notify();
  }

  /// 删除全部本地对话数据（消息+标注+列表）；AI 配置与 key 不动。
  Future<void> deleteAllData() async {
    await _repository.deleteAll();
    _messages.clear();
    _otherConversations.clear();
    _currentConversationId = ConversationMessage.legacyConversationId;
    _conversations
      ..clear()
      ..add(
        ConversationMeta(
          id: _currentConversationId,
          title: _strings.newConversationTitle,
          updatedAt: DateTime.now(),
        ),
      );
    await _saveConversationMeta();
    _notify();
  }

  static bool _sameAnchors(List<Annotation> a, List<Annotation> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].start != b[i].start ||
          a[i].end != b[i].end ||
          a[i].prefix != b[i].prefix ||
          a[i].suffix != b[i].suffix ||
          a[i].state != b[i].state) {
        return false;
      }
    }
    return true;
  }

  /// 记一条系统提示（例如 AI 不可用原因），并落盘（Kit ChatLog 同口径）。
  void addSystemMessage(String text) {
    if (_disposed) return;
    final message = ConversationMessage(
      id: _nextId(),
      seq: _nextSeq++,
      role: MessageRole.system,
      text: text,
      createdAt: DateTime.now(),
      conversationId: _currentConversationId,
    );
    _messages.add(message);
    unawaited(_safeSave(message));
    _notify();
  }

  /// 记一条导入文档消息（作为对话上下文，可继续提问），并落盘。
  /// 返回落盘的消息；空内容不导入（由 [DocumentImporter] 先校验）。
  ConversationMessage addDocument(ImportedDocument document) {
    // 新导入的文档成为当前参考资料，旧的自动退出（状态落盘，重启一致）。
    for (var i = 0; i < _messages.length; i++) {
      final m = _messages[i];
      if (m.role == MessageRole.document && m.documentActive) {
        final updated = m.copyWith(documentActive: false);
        _messages[i] = updated;
        unawaited(_safeSave(updated));
      }
    }
    final message = ConversationMessage(
      id: _nextId(),
      seq: _nextSeq++,
      role: MessageRole.document,
      text: document.content,
      attachmentName: document.name,
      attachmentNote:
          document.notice ??
          '${document.format} · ${_strings.charCount(document.content.length)}',
      createdAt: DateTime.now(),
      conversationId: _currentConversationId,
      documentActive: true,
    );
    _messages.add(message);
    unawaited(_safeSave(message));
    _notify();
    return message;
  }

  /// 当前参考资料（会随提问一起发送的导入文档）；没有返回 null。
  /// 旧数据多份文档都标 active 时取最新一份。
  ConversationMessage? activeDocument() {
    for (var i = _messages.length - 1; i >= 0; i--) {
      final m = _messages[i];
      if (m.role == MessageRole.document && m.documentActive) return m;
    }
    return null;
  }

  /// 移除当前参考资料：之后的提问不再附带文档，状态落盘。
  /// 文档消息本身保留在对话里，只是不再作为上下文发送。
  void removeActiveDocument() {
    var changed = false;
    for (var i = 0; i < _messages.length; i++) {
      final m = _messages[i];
      if (m.role == MessageRole.document && m.documentActive) {
        final updated = m.copyWith(documentActive: false);
        _messages[i] = updated;
        unawaited(_safeSave(updated));
        changed = true;
      }
    }
    if (changed) _notify();
  }

  /// 把已完成的历史消息转成模型可见的多轮上下文（旧 → 新）：
  /// 只收用户与已完成助手正文，System/Error/导入文档消息不是模型说过的话；
  /// 交给 kit-agent `normalizeAgentHistory` 清洗（首条须用户、同角色合并）。
  List<AgentTurn> _modelHistory() {
    final turns = <AgentTurn>[];
    for (final message in _messages) {
      if (message.role == MessageRole.user) {
        if (message.text.trim().isNotEmpty) {
          turns.add(AgentTurn.user(message.text));
        }
      } else if (message.role == MessageRole.assistant &&
          message.complete &&
          message.text.trim().isNotEmpty) {
        turns.add(AgentTurn.assistant(message.text));
      }
    }
    final normalized = normalizeAgentHistory(turns);
    // 上下文预算：只发最近 40 条；参考资料与当前问题在历史之外拼装，不会被截掉。
    return normalized.length <= 40
        ? normalized
        : normalized.sublist(normalized.length - 40);
  }

  /// 当前参考资料拼进本轮请求（同时把此前完成的
  /// 多轮对话作为 `history` 传给 kit-agent，追问能接上上文）；
  /// 界面上的用户消息仍只保存问题本身。
  String _withDocumentContext(String input) {
    final doc = activeDocument();
    if (doc == null) return input;
    final name = doc.attachmentName ?? _strings.importDocumentLabel;
    // i18n:allow: AI 请求提示词模板（发给模型的中文上下文，非界面展示）
    return '以下是用户导入的参考资料（文件名：$name）：\n'
        // i18n:allow: AI 请求提示词模板（发给模型的中文上下文，非界面展示）
        '<<<文档开始>>>\n${doc.text}\n<<<文档结束>>>\n\n'
        // i18n:allow: AI 请求提示词模板（发给模型的中文上下文，非界面展示）
        '用户问题：$input';
  }

  /// 发送一条用户消息并流式接收回复；返回时整轮已完成（成功或已落错误消息）。
  Future<void> send(String input) => _send(input);

  /// 重试最近一次失败的提问：移除错误消息后重发原问题，不重复落用户消息。
  Future<void> retryLastFailed() async {
    if (busy || _disposed) return;
    await load();
    for (var i = _messages.length - 1; i >= 0; i--) {
      if (_messages[i].role != MessageRole.error) continue;
      // 错误消息之前最近的用户消息就是要重发的问题。
      for (var j = i - 1; j >= 0; j--) {
        if (_messages[j].role == MessageRole.user) {
          final question = _messages[j].text;
          _messages.removeAt(i);
          _notify();
          await _send(question, reuseLastUserMessage: true);
          return;
        }
      }
      return;
    }
  }

  /// 停止正在生成的回复：取消流订阅，已生成的部分保留为完成消息；
  /// 还没有任何内容时落一条「已取消」系统提示。
  void stopGenerating() {
    if (!_busy) return;
    _stopRequested = true;
    unawaited(_activeSub?.cancel());
  }

  /// 原始错误 → 用户能懂的分类文案（原始信息不直达界面）。
  String _userErrorMessage(String raw) {
    // i18n:allow: 错误分类关键词（匹配服务商原始错误文本，非界面文案）
    final lower = raw.toLowerCase();
    bool has(List<String> keys) => keys.any(lower.contains);
    // i18n:allow: 错误分类关键词（匹配原始错误文本，非界面文案）
    if (has(['401', '403', 'unauthorized', 'invalid api key', 'api key', 'authentication', 'permission', '鉴权', '无权限'])) {
      return _strings.aiErrorAuth;
    }
    // i18n:allow: 错误分类关键词（匹配原始错误文本，非界面文案）
    if (has(['429', 'rate limit', 'rate_limit', 'quota', 'too many requests', '额度', '太频繁'])) {
      return _strings.aiErrorRateLimit;
    }
    // i18n:allow: 错误分类关键词（匹配原始错误文本，非界面文案）
    if (has(['socket', 'timeout', 'timed out', 'connection', 'network', 'dns', 'handshake', '网络', '超时', '断开'])) {
      return _strings.aiErrorNetwork;
    }
    if (has(['500', '502', '503', '504', 'server error', 'overloaded', 'unavailable'])) {
      return _strings.aiErrorServer;
    }
    return _strings.aiErrorGeneric;
  }

  Future<void> _send(String input, {bool reuseLastUserMessage = false}) async {
    final text = input.trim();
    if (text.isEmpty || busy || _disposed) return;
    await load();
    if (_disposed) return;

    _busy = true;
    _stopRequested = false;
    // 发送前取历史：本轮输入还不算历史（旧 → 新，交给 kit-agent 的 history）。
    // 重试时原问题已在历史里，剔除最后一条同文用户消息避免重复喂给模型。
    var history = _modelHistory();
    if (reuseLastUserMessage && history.isNotEmpty) {
      history = history.sublist(0, history.length - 1);
    }
    if (!reuseLastUserMessage) {
      final user = ConversationMessage(
        id: _nextId(),
        seq: _nextSeq++,
        role: MessageRole.user,
        text: text,
        createdAt: DateTime.now(),
      conversationId: _currentConversationId,
      );
      _messages.add(user);
      _notify();
      unawaited(_safeSave(user));
    }

    var assistant = ConversationMessage(
      id: _nextId(),
      seq: _nextSeq++,
      role: MessageRole.assistant,
      text: '',
      complete: false,
      createdAt: DateTime.now(),
      conversationId: _currentConversationId,
    );
    _messages.add(assistant);
    _notify();

    String? errorMessage;
    var resultText = '';
    final done = Completer<void>();
    _activeSub = _session
        .send(_withDocumentContext(text), history: history)
        .listen(
          (event) {
            if (_disposed || _stopRequested) return;
            switch (event) {
              case AgentEventText(:final text):
                assistant = assistant.copyWith(text: assistant.text + text);
                _replace(assistant);
                _notify();
              case AgentEventResult(:final text):
                resultText = text;
              case AgentEventError(:final message):
                errorMessage = message;
                unawaited(_activeSub?.cancel());
                if (!done.isCompleted) done.complete();
              case AgentEventToolUse() ||
                  AgentEventToolDone() ||
                  AgentEventToolFailed():
                // V1 对话 skill 不挂工具；即使运行时吐工具事件也不影响正文。
                break;
            }
          },
          onError: (Object e) {
            errorMessage = e.toString();
            if (!done.isCompleted) done.complete();
          },
          onDone: () {
            if (!done.isCompleted) done.complete();
          },
          cancelOnError: true,
        );
    // 停止生成时订阅被取消，onDone 不再触发，用轮询兜底唤醒等待者。
    unawaited(() async {
      while (!done.isCompleted) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        if (_stopRequested && !done.isCompleted) done.complete();
      }
    }());
    await done.future;
    _activeSub = null;

    if (_disposed) {
      _busy = false;
      return;
    }

    if (_stopRequested) {
      if (assistant.text.trim().isEmpty) {
        _messages.remove(assistant);
        addSystemMessage(_strings.cancelled);
      } else {
        // 已生成的部分保留为完成消息，可继续划线提问。
        final cleaned = AIOutputCleaner.clean(assistant.text);
        assistant = assistant.copyWith(
          text: cleaned,
          complete: true,
          document: AnswerDocument.parse(cleaned, messageId: assistant.id),
        );
        _replace(assistant);
        unawaited(_safeSave(assistant));
      }
    } else if (errorMessage != null) {
      // 丢弃半截助手气泡（不落盘），落一条分类后的 Error 消息（可重试）。
      _messages.remove(assistant);
      final error = ConversationMessage(
        id: _nextId(),
        seq: assistant.seq,
        role: MessageRole.error,
        text: _userErrorMessage(errorMessage!),
        createdAt: DateTime.now(),
      conversationId: _currentConversationId,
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
          text: _strings.aiEmptyReply,
          createdAt: DateTime.now(),
      conversationId: _currentConversationId,
        );
        _messages.add(error);
        unawaited(_safeSave(error));
      } else {
        assistant = assistant.copyWith(
          text: cleaned,
          complete: true,
          document: AnswerDocument.parse(cleaned, messageId: assistant.id),
        );
        _replace(assistant);
        unawaited(_safeSave(assistant));
      }
    }
    _busy = false;
    _releaseRetiredSessions();
    _notify();
  }

  /// 已锚定的标注按显示序号排序（整段文本起点 → 终点 → id）。
  List<Annotation> orderedActive(ConversationMessage message) {
    final active = message.annotations.where((a) => a.isActive).toList();
    active.sort((a, b) {
      final byStart = a.start.compareTo(b.start);
      if (byStart != 0) return byStart;
      final byEnd = a.end.compareTo(b.end);
      return byEnd != 0 ? byEnd : a.id.compareTo(b.id);
    });
    return active;
  }

  /// 失配（orphan）的标注，收进「未定位标注」。
  List<Annotation> orphanAnnotations(ConversationMessage message) =>
      message.annotations.where((a) => !a.isActive).toList();

  /// 这条标注的答案是否已读（标注清单「未读」小圆点用）。
  bool isAnswerRead(String messageId, String annotationId) {
    final message = _messages.where((m) => m.id == messageId).firstOrNull;
    return message != null && message.readAnnotationIds.contains(annotationId);
  }

  /// 标记某条标注的答案已读（展开/聚焦看到答案时调用）；无答案/不存在忽略。
  void markAnswerRead({
    required String messageId,
    required String annotationId,
  }) {
    final index = _messages.indexWhere((m) => m.id == messageId);
    if (index < 0) return;
    final message = _messages[index];
    final annotation = message.annotations
        .where((a) => a.id == annotationId)
        .firstOrNull;
    if (annotation == null || message.answerFor(annotation) == null) return;
    if (message.readAnnotationIds.contains(annotationId)) return;
    final updated = message.copyWith(
      readAnnotationIds: Set<String>.unmodifiable({
        ...message.readAnnotationIds,
        annotationId,
      }),
    );
    _messages[index] = updated;
    unawaited(_safeSave(updated));
    _notify();
  }

  /// 在一段已完成的助手回答的整段文本上创建标注（任意字符范围，可跨段/重叠）。
  /// 返回新标注；消息/选区无效返回 null。
  Annotation? addAnnotation({
    required String messageId,
    required int start,
    required int end,
    String? question,
  }) {
    final index = _messages.indexWhere((m) => m.id == messageId);
    if (index < 0) return null;
    final message = _messages[index];
    if (message.role != MessageRole.assistant || !message.complete) {
      return null;
    }
    final text = message.document.plainText;
    if (text.isEmpty || start < 0 || end > text.length || end <= start) {
      return null;
    }

    final annotation = Annotation.create(
      id: _nextId(),
      messageId: messageId,
      documentText: text,
      start: start,
      end: end,
      question: question,
    );
    final updated = message.copyWith(
      annotations: List<Annotation>.unmodifiable([
        ...message.annotations,
        annotation,
      ]),
    );
    _messages[index] = updated;
    unawaited(_safeSave(updated));
    _notify();
    return annotation;
  }

  /// 删除一条标注（已有高亮可点开看问题与回答、可删除）。
  /// 连带清掉它已回填的答案记录；找不到标注返回 false。
  bool removeAnnotation({
    required String messageId,
    required String annotationId,
  }) {
    final index = _messages.indexWhere((m) => m.id == messageId);
    if (index < 0) return false;
    final message = _messages[index];
    final target = message.annotations
        .where((a) => a.id == annotationId)
        .firstOrNull;
    if (target == null) return false;
    final remaining = message.annotations
        .where((a) => a.id != annotationId)
        .toList(growable: false);
    final answerId = target.answerId;
    final answers = answerId == null
        ? message.answers
        : message.answers
              .where((a) => a.id != answerId)
              .toList(growable: false);
    final updated = message.copyWith(
      annotations: List<Annotation>.unmodifiable(remaining),
      answers: List<AnnotationAnswer>.unmodifiable(answers),
    );
    _messages[index] = updated;
    unawaited(_safeSave(updated));
    _notify();
    return true;
  }

  /// 对同一条回答内全部「active 且有非空问题」的标注一键批问：
  /// 一次请求、按序号作答；答案回填对应标注并随消息落盘。
  /// 失败/解析失败保留标注与问题、明确提示、不自动重试。
  Future<BatchAskOutcome> askBatch(String messageId) async {
    if (busy || _disposed) {
      return BatchAskOutcome(ok: false, error: _strings.busyRetry);
    }
    final index = _messages.indexWhere((m) => m.id == messageId);
    if (index < 0) {
      return BatchAskOutcome(ok: false, error: _strings.messageNotFound);
    }
    final message = _messages[index];
    if (!message.annotatable) {
      return BatchAskOutcome(ok: false, error: _strings.messageNotAnnotatable);
    }
    final ordered = BatchQuestion.candidates(orderedActive(message));
    if (ordered.isEmpty) {
      return BatchAskOutcome(ok: false, error: _strings.noAnnotationsToAsk);
    }

    _batchBusyMessageId = messageId;
    _batchError.remove(messageId);
    _batchInfo.remove(messageId);
    _notify();

    final prompt = BatchQuestion.buildPrompt(
      answerText: message.document.plainText,
      annotations: ordered,
    );
    // 批问是同一会话里的追问，带上此前的多轮上下文；失败不静默重试。
    final history = _modelHistory();
    var accumulated = '';
    var resultText = '';
    String? errorMessage;
    try {
      await for (final event in _session.send(prompt, history: history)) {
        if (_disposed) break;
        switch (event) {
          case AgentEventText(:final text):
            accumulated += text;
          case AgentEventResult(:final text):
            resultText = text;
          case AgentEventError(:final message):
            errorMessage = message;
          case AgentEventToolUse() ||
              AgentEventToolDone() ||
              AgentEventToolFailed():
            break;
        }
        if (errorMessage != null) break;
      }
    } catch (e) {
      errorMessage = e.toString();
    }

    if (_disposed) {
      _batchBusyMessageId = null;
      _releaseRetiredSessions();
      return BatchAskOutcome(ok: false, error: _strings.cancelled);
    }

    if (errorMessage != null) {
      final failure = _strings.batchFailed(_userErrorMessage(errorMessage));
      _batchError[messageId] = failure;
      _batchBusyMessageId = null;
      _releaseRetiredSessions();
      _notify();
      return BatchAskOutcome(ok: false, error: failure);
    }

    final response = accumulated.trim().isEmpty ? resultText : accumulated;
    final parsed = BatchQuestion.parse(response, ordered);
    if (parsed.answersByAnnotationId.isEmpty) {
      final failure = _strings.batchParseFailed;
      _batchError[messageId] = failure;
      _batchBusyMessageId = null;
      _releaseRetiredSessions();
      _notify();
      return BatchAskOutcome(ok: false, error: failure);
    }

    // 回填：答案记录 + 标注 answerId，一起写回消息并落盘。
    final answers = List<AnnotationAnswer>.from(message.answers);
    final updatedAnnotations = List<Annotation>.from(message.annotations);
    for (final annotation in ordered) {
      final answer = parsed.answersByAnnotationId[annotation.id];
      if (answer == null) continue;
      final answerId = _nextId();
      answers.add(AnnotationAnswer(id: answerId, text: answer));
      final at = updatedAnnotations.indexWhere((a) => a.id == annotation.id);
      if (at >= 0) {
        updatedAnnotations[at] = updatedAnnotations[at].withAnswer(answerId);
      }
    }
    final updated = message.copyWith(
      annotations: List<Annotation>.unmodifiable(updatedAnnotations),
      answers: List<AnnotationAnswer>.unmodifiable(answers),
    );
    _messages[index] = updated;
    unawaited(_safeSave(updated));

    final missing = parsed.missingIds.length;
    final extra = parsed.ignoredExtra;
    _batchInfo[messageId] = _strings.batchInfo(
      parsed.answersByAnnotationId.length,
      missing,
      extra,
    );
    _batchBusyMessageId = null;
    _releaseRetiredSessions();
    _notify();
    return BatchAskOutcome(
      ok: true,
      answered: parsed.answersByAnnotationId.length,
      missing: missing,
      ignoredExtra: extra,
    );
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
    for (final session in _retiredSessions) {
      session.dispose();
    }
    _retiredSessions.clear();
    super.dispose();
  }
}
