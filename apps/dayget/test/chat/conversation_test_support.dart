import 'dart:async';

import 'package:dayget/chat/conversation_controller.dart';
import 'package:kit/kit.dart' show JsonCodec, MemoryEntityStore;
import 'package:kit_agent/kit_agent.dart';

MemoryEntityStore newStore() => MemoryEntityStore(const JsonCodec());

ConversationController controllerOn(
  EntityStorePowered store, {
  required AgentRuntime runtime,
}) {
  var counter = 0;
  return ConversationController(
    runtime: runtime,
    store: store.store,
    idGenerator: () => 'id-${counter++}',
  );
}

/// 小包装避免 helper 参数名与 `kit` 的 `EntityStore` 冲突。
class EntityStorePowered {
  EntityStorePowered(this.store);
  final MemoryEntityStore store;
}

class GatedRuntime implements AgentRuntime {
  final StreamController<AgentEvent> events = StreamController<AgentEvent>();

  @override
  AgentSession session(SkillDefinition skill, {ToolApprover? approver}) =>
      _GatedSession(events);
}

class _GatedSession implements AgentSession {
  _GatedSession(this.events);
  final StreamController<AgentEvent> events;

  @override
  Stream<AgentEvent> send(String input, {List<AgentTurn>? history}) =>
      events.stream;

  @override
  void dispose() {}
}
