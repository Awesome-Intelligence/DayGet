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

import '../podcast/podcast_storage.dart';

/// DayGet 的持久化 —— 全部复用底座存储层（`kit` 的 `EntityStore` / `StorageBackend`）：
///
/// - `chatMessages`：对话消息 +（后续）标注，`FileEntityStore` + `JsonCodec`，
///   落在 app 私有目录 `messages/` 下，每条消息一个 JSON 文件；
/// - `aiConsent`：AI 同意 / 开关记录（`AIConsentGate` 读写），单文件；
/// - `aiConfig`：AI 服务商 / 模型（非敏感配置，单文件 JSON；API Key 走
///   `AiKeyStore` 平台安全存储，不落这里）。
///
/// 平台差异只在这一处：移动端/桌面用 `path_provider` 给私有目录 + 文件实现；
/// 拿不到目录（或测试注入）时退化成内存实现。
class DayGetStorage {
  const DayGetStorage({
    required this.chatMessages,
    required this.aiConsent,
    this.aiConfig,
    this.conversations,
    this.podcastLibrary,
    this.podcastProgress,
    this.persistent = true,
  });

  final EntityStore chatMessages;
  final StorageBackend aiConsent;

  /// AI 服务商 / 模型配置；null 时入口退化为内存实现。
  final StorageBackend? aiConfig;

  /// 对话列表元数据（conversations.json）；null 时入口退化为内存实现。
  final StorageBackend? conversations;

  /// 播客库（`podcasts/<id>.json`，原子写）；null 时入口退化为内存实现。
  final PodcastLibraryStore? podcastLibrary;

  /// 播客朗读进度（`podcast-progress.json`，原子写）；null 时退化为内存实现。
  final StorageBackend? podcastProgress;

  /// 是否落盘持久化；false = 内存降级（重启即丢），设置页须明示。
  final bool persistent;

  /// 内存实现：测试 / 拿不到私有目录时的降级。
  factory DayGetStorage.memory() => DayGetStorage(
        chatMessages: MemoryEntityStore(const JsonCodec()),
        aiConsent: MemoryStorageBackend(),
        aiConfig: MemoryStorageBackend(),
        conversations: MemoryStorageBackend(),
        podcastLibrary: MemoryPodcastLibraryStore(),
        podcastProgress: MemoryStorageBackend(),
        persistent: false,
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
      aiConfig: FileStorageBackend(path('ai-config.json')),
      conversations: FileStorageBackend(path('conversations.json')),
      podcastLibrary: FilePodcastLibraryStore(
        '$base${Platform.pathSeparator}podcasts',
      ),
      podcastProgress: AtomicFileStorageBackend(path('podcast-progress.json')),
    );
  } catch (_) {
    // 拿不到私有目录（权限/平台限制）：退化成内存实现，app 照常可用。
    return DayGetStorage.memory();
  }
}
