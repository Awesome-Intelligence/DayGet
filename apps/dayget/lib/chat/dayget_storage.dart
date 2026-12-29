import 'dart:io';

import 'package:kit/kit.dart'
    show
        EntityStore,
        JsonCodec,
        MemoryEntityStore,
        MemoryStorageBackend,
        StorageBackend;
import 'package:kit/kit_io.dart' show FileEntityStore, FileStorageBackend;
import 'package:path_provider/path_provider.dart';

/// DayGet 的持久化 —— 全部复用底座存储层（`kit` 的 `EntityStore` / `StorageBackend`）：
///
/// - `chatMessages`：对话消息 +（后续）标注，`FileEntityStore` + `JsonCodec`，
///   落在 app 私有目录 `messages/` 下，每条消息一个 JSON 文件；
/// - `aiConsent`：AI 同意 / 开关记录（`AIConsentGate` 读写），单文件。
///
/// 平台差异只在这一处：移动端/桌面用 `path_provider` 给私有目录 + 文件实现；
/// 拿不到目录（或测试注入）时退化成内存实现。
class DayGetStorage {
  const DayGetStorage({
    required this.chatMessages,
    required this.aiConsent,
  });

  final EntityStore chatMessages;
  final StorageBackend aiConsent;

  /// 内存实现：测试 / 拿不到私有目录时的降级。
  factory DayGetStorage.memory() => DayGetStorage(
        chatMessages: MemoryEntityStore(const JsonCodec()),
        aiConsent: MemoryStorageBackend(),
      );
}

/// 移动端 / 桌面：落到 app 私有目录。文件名/子目录固定，老数据可读回。
Future<DayGetStorage> createDayGetStorage() async {
  try {
    final dir = await getApplicationSupportDirectory();
    final base = dir.path;
    String path(String name) => '$base${Platform.pathSeparator}$name';
    return DayGetStorage(
      chatMessages: FileEntityStore(base, const JsonCodec()),
      aiConsent: FileStorageBackend(path('ai-consent.json')),
    );
  } catch (_) {
    // 拿不到私有目录（权限/平台限制）：退化成内存实现，app 照常可用。
    return DayGetStorage.memory();
  }
}
