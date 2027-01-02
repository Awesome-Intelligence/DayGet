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
import 'conversation_topic.dart';
import 'detached_annotation.dart';
import 'document_import.dart';
import '../i18n/dayget_strings.dart';
import 'conversation_repository.dart';
import 'conversation_title.dart';
import 'dayget_skill.dart';

part 'conversation_controller_actions.dart';
part 'conversation_controller_annotations.dart';
part 'conversation_controller_conversations.dart';
part 'conversation_controller_external.dart';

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
    this.pinned = false,
  });
  final String id;
  final String title;
  final DateTime updatedAt;

  /// 置顶（侧栏 / 首页「继续学习」排序优先）。
  final bool pinned;

  ConversationMeta copyWith({
    String? title,
    DateTime? updatedAt,
    bool? pinned,
  }) => ConversationMeta(
    id: id,
    title: title ?? this.title,
    updatedAt: updatedAt ?? this.updatedAt,
    pinned: pinned ?? this.pinned,
  );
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
    this._conversationsStore,
    SkillDefinition? skill,
    String Function()? idGenerator,
    DayGetStrings? strings,
  }) : _repository = ConversationRepository(store),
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

  /// 外部文档消息（播客文稿等，conversationId 以 kExternalConversationPrefix
  /// 开头）：复用标注/批问管线但不进对话列表 / 标注清单 / 模型上下文。
  final Map<String, ConversationMessage> _external =
      <String, ConversationMessage>{};

  /// 待发送附件（选好文件、尚未发送成功）：只在输入区 chip 可见，不进消息
  /// 列表、不落盘；发送成功后才由 [_commitPendingDocument] 落成消息里的卡片。
  ConversationMessage? _pendingDocument;

  /// 被截断回答上的标注快照（跨对话，标注清单看全部）。
  final List<DetachedAnnotation> _detached = <DetachedAnnotation>[];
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

  /// 是否已有任何标注（含被截断回答上的标注快照）。
  bool get hasAnyAnnotation =>
      _detached.isNotEmpty ||
      allMessages.any((m) => m.annotations.isNotEmpty);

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
    _anchorExternalAnnotations();
    try {
      final detached = await _repository.loadDetached();
      _detached
        ..clear()
        ..addAll(detached);
    } catch (_) {
      // 标注快照读坏不影响消息加载。
    }
    _loaded = true;
    _notify();
  }

  void _groupConversations(List<ConversationMessage> history) {
    _messages.clear();
    _otherConversations.clear();
    _external.clear();
    for (final m in history) {
      if (m.seq >= _nextSeq) _nextSeq = m.seq + 1;
      if (m.conversationId.startsWith(kExternalConversationPrefix)) {
        _external[m.id] = m;
      } else if (m.conversationId == _currentConversationId) {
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

  /// 自动生成对话题目：取首条非空用户提问，去空白 / 压换行后保留完整标题
  /// （防爆上限 [conversationTitleMaxGraphemes] = 100 grapheme cluster，超限按
  /// grapheme 截断 + 「…」，不拆代理对 / 组合字符）；不再按 20 字定长砍死，
  /// 展示层按实际宽度单行省略。存量已截断标题不回填、不迁移。
  String _titleFor(List<ConversationMessage> messages) {
    for (final m in messages) {
      if (m.role == MessageRole.user && m.text.trim().isNotEmpty) {
        return questionDerivedTitle(m.text);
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
    var pinnedIds = <String>{};
    try {
      final raw = await _conversationsStore?.read();
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is Map && item['id'] is String && item['title'] is String) {
              titles[item['id'] as String] = item['title'] as String;
              if (item['pinned'] == true) pinnedIds.add(item['id'] as String);
            }
          }
        }
      }
    } catch (_) {
      titles = {};
      pinnedIds = {};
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
            pinned: pinnedIds.contains(entry.key),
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
    _conversations.sort((a, b) {
      if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
      return b.updatedAt.compareTo(a.updatedAt);
    });
  }

  Future<void> _saveConversationMeta() async {
    try {
      await _conversationsStore?.write(
        jsonEncode([
          for (final c in _conversations)
            {
              'id': c.id,
              'title': c.title,
              'updatedAt': c.updatedAt.toIso8601String(),
              'pinned': c.pinned,
            },
        ]),
      );
    } catch (_) {}
  }

  /// 新建对话并切换过去（旧对话消息保留隔离）。
  void newConversation() {
    if (busy) return;
    _pendingDocument = null;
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
    _pendingDocument = null;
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
    _pendingDocument = null;
    _messages.clear();
    _otherConversations.clear();
    _external.clear();
    _detached.clear();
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
    _touchConversation(_currentConversationId);
    _notify();
  }

  /// 记一份待发送附件（只在输入区 chip 显示，对话区不提前出文件卡片）。
  /// 再次导入会替换上一份尚未发送的附件；返回待发送消息对象。
  /// 空内容不导入（由 [DocumentImporter] 先校验）。
  ConversationMessage addDocument(ImportedDocument document) {
    final message = ConversationMessage(
      id: _nextId(),
      seq: _nextSeq++,
      role: MessageRole.document,
      text: document.content,
      attachmentName: document.name,
      attachmentFormat: document.format,
      // 只存截断提示；格式与字数在展示时按正文统一计算（同一文件同一数字）。
      attachmentNote: document.notice,
      createdAt: DateTime.now(),
      conversationId: _currentConversationId,
    );
    _pendingDocument = message;
    _notify();
    return message;
  }

  /// 待发送附件（会随下一问一起发送）；没有返回 null。
  /// 旧数据里带 `documentActive` 的文档消息只作为已发送卡片展示，
  /// 不再回到待发送态（状态机：待发送 → 发送成功才落成消息卡片）。
  ConversationMessage? activeDocument() => _pendingDocument;

  /// 移除待发送附件（输入区 chip 上的 ×）：之后的提问不再附带文档。
  /// 附件尚未发送过，对话区不留任何卡片。
  void removeActiveDocument() {
    if (_pendingDocument == null) return;
    _pendingDocument = null;
    _notify();
  }

  /// 发送成功后把待发送附件落成消息里的文件卡片：按导入时取的 seq 插到提问
  /// 前面（与实时顺序、重启读回顺序一致）并落盘；输入区 chip 随即消失。
  void _commitPendingDocument() {
    final pending = _pendingDocument;
    if (pending == null) return;
    _pendingDocument = null;
    var index = _messages.indexWhere((m) => m.seq > pending.seq);
    if (index < 0) index = _messages.length;
    _messages.insert(index, pending);
    unawaited(_safeSave(pending));
  }

  /// 把已完成的历史消息转成模型可见的多轮上下文（旧 → 新）：
  /// 只收用户与已完成助手正文，System/Error/导入文档消息不是模型说过的话；
  /// 交给 kit-agent `normalizeAgentHistory` 清洗（首条须用户、同角色合并）。
  List<AgentTurn> _modelHistory() => _modelHistoryUpTo(_messages.length);

  /// 取 `_messages[0..end)` 的模型可见上下文（重生成/编辑重答时不含当前提问）。
  List<AgentTurn> _modelHistoryUpTo(int end) {
    final turns = <AgentTurn>[];
    final limit = end.clamp(0, _messages.length);
    for (var i = 0; i < limit; i++) {
      final message = _messages[i];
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

  /// 参考资料拼进本轮请求（同时把此前完成的多轮对话作为 `history` 传给
  /// kit-agent，追问能接上上文）；界面上的用户消息仍只保存问题本身。
  /// [document] 为 null 时不带资料。
  String _promptWithDocument(String input, ConversationMessage? document) {
    if (document == null) return input;
    final name = document.attachmentName ?? _strings.importDocumentLabel;
    // i18n:allow: AI 请求提示词模板（发给模型的中文上下文，非界面展示）
    return '以下是用户导入的参考资料（文件名：$name）：\n'
        // i18n:allow: AI 请求提示词模板（发给模型的中文上下文，非界面展示）
        '<<<文档开始>>>\n${document.text}\n<<<文档结束>>>\n\n'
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
          final failedId = _messages[i].id;
          _messages.removeAt(i);
          unawaited(_repository.deleteByIds([failedId]));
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
    // i18n:allow: 错误分类关键词（匹配服务商原始错误文本，非界面文案）
    if (has(['429', 'rate limit', 'rate_limit', 'quota', 'too many requests', '额度', '太频繁'])) {
      return _strings.aiErrorRateLimit;
    }
    // i18n:allow: 错误分类关键词（匹配服务商原始错误文本，非界面文案）
    if (has(['socket', 'timeout', 'timed out', 'connection', 'network', 'dns', 'handshake', '网络', '超时', '断开'])) {
      return _strings.aiErrorNetwork;
    }
    if (has(['500', '502', '503', '504', 'server error', 'overloaded', 'unavailable'])) {
      return _strings.aiErrorServer;
    }
    return _strings.aiErrorGeneric;
  }

  Future<void> _send(String input, {bool reuseLastUserMessage = false}) async {
    final doc = activeDocument();
    // 附件待发送时允许空文字直接发送：用默认问题（请总结这份资料）作为用户问题。
    final text = input.trim().isEmpty && doc != null
        ? _strings.documentDefaultQuestion
        : input.trim();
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
        referenceDocumentId: doc?.id,
        createdAt: DateTime.now(),
        conversationId: _currentConversationId,
      );
      _messages.add(user);
      final index = _conversations.indexWhere(
        (c) => c.id == _currentConversationId,
      );
      final defaultTitle =
          index < 0 ||
          _conversations[index].title == _strings.newConversationTitle ||
          _conversations[index].title == _strings.legacyConversationTitle;
      _touchConversation(
        _currentConversationId,
        title: defaultTitle ? _titleFor([user]) : null,
      );
      _notify();
      unawaited(_safeSave(user));
    }
    await _streamAssistant(
      prompt: _promptWithDocument(text, doc),
      history: history,
      commitPendingDocument: true,
    );
  }

  /// 在消息列表末尾追加一条占位助手消息并流式接收回复
  /// （发送 / 重试 / 重新生成 / 编辑重答共用同一套落盘与停止语义）。
  ///
  /// [commitPendingDocument] 为 true 且本轮发送成功时，把待发送附件落成
  /// 消息里的文件卡片（重新生成 / 编辑只在引用的正是待发送附件时才置 true）。
  /// 调用前须已置 `_busy = true`、`_stopRequested = false`；本函数结束时复位。
  Future<void> _streamAssistant({
    required String prompt,
    required List<AgentTurn> history,
    bool commitPendingDocument = false,
  }) async {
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
    var sentOk = false;
    final done = Completer<void>();
    _activeSub = _session.send(prompt, history: history).listen(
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
        sentOk = true;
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
        sentOk = true;
      }
    }
    // 只有本轮真的发送成功才把待发送附件落成消息卡片并清 chip；失败/空回复/
    // 取消保留待发送状态（对话区不出卡片），重试或下一问仍能带上这份参考资料。
    if (sentOk && commitPendingDocument) _commitPendingDocument();
    _busy = false;
    _touchConversation(_currentConversationId);
    _releaseRetiredSessions();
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
    for (final session in _retiredSessions) {
      session.dispose();
    }
    _retiredSessions.clear();
    super.dispose();
  }
}
