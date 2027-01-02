import 'dart:convert';
import 'dart:io';

import 'package:kit/kit.dart'
    show PodcastEpisode, PodcastScriptCodec, StorageBackend;

/// 播客库一次读取的结果：按创建时间倒序的节目 + 按落盘字节实算的总占用。
class PodcastLibrarySnapshot {
  const PodcastLibrarySnapshot({
    required this.episodes,
    required this.totalBytes,
  });

  final List<PodcastEpisode> episodes;
  final int totalBytes;
}

/// 播客库存储契约：一期节目一个文件（或一份内存记录），存
/// `PodcastEpisode.toJson()` 全量；坏文件 / 坏条目降级跳过，不抛错不崩溃。
abstract interface class PodcastLibraryStore {
  /// 读出全部可解析节目与当前占用字节数；不抛异常（读坏按空/跳过处理）。
  Future<PodcastLibrarySnapshot> loadAll();

  /// 原子写入一期节目（覆盖同 id）。
  Future<void> save(PodcastEpisode episode);

  /// 删除一期节目（不存在也算成功）。
  Future<void> delete(String episodeId);
}

/// 按创建时间倒序（同一时刻按 id 兜底，保证列表顺序稳定）。
int compareEpisodesNewestFirst(PodcastEpisode a, PodcastEpisode b) {
  final byTime = b.createdAt.compareTo(a.createdAt);
  if (byTime != 0) return byTime;
  return b.id.compareTo(a.id);
}

/// 文件版播客库：`<dir>/<encodeComponent(id)>.json`，一期一个文件。
///
/// 写入走「先写 `<name>.json.tmp`（flush）→ rename 覆盖」的原子替换；
/// 读时只认 `.json`（忽略 `.tmp` 等半成品），单个坏文件跳过仍计入占用字节。
class FilePodcastLibraryStore implements PodcastLibraryStore {
  FilePodcastLibraryStore(this.directoryPath);

  final String directoryPath;

  Directory get _dir => Directory(directoryPath);

  String _fileNameFor(String id) => '${Uri.encodeComponent(id)}.json';

  File _fileFor(String id) =>
      File('${_dir.path}${Platform.pathSeparator}${_fileNameFor(id)}');

  @override
  Future<PodcastLibrarySnapshot> loadAll() async {
    try {
      final dir = _dir;
      if (!await dir.exists()) {
        return const PodcastLibrarySnapshot(episodes: [], totalBytes: 0);
      }
      final episodes = <PodcastEpisode>[];
      var totalBytes = 0;
      await for (final entity in dir.list()) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.last;
        if (!name.endsWith('.json')) continue;
        try {
          totalBytes += await entity.length();
          final raw = await entity.readAsString();
          final episode = PodcastEpisode.fromJson(jsonDecode(raw));
          if (episode != null) episodes.add(episode);
        } catch (_) {
          // 坏文件 / 坏条目：跳过这一条，不影响其余节目与总占用。
        }
      }
      episodes.sort(compareEpisodesNewestFirst);
      return PodcastLibrarySnapshot(
        episodes: List<PodcastEpisode>.unmodifiable(episodes),
        totalBytes: totalBytes,
      );
    } catch (_) {
      return const PodcastLibrarySnapshot(episodes: [], totalBytes: 0);
    }
  }

  @override
  Future<void> save(PodcastEpisode episode) async {
    final dir = _dir;
    if (!await dir.exists()) await dir.create(recursive: true);
    final target = _fileFor(episode.id);
    final encoded = jsonEncode(PodcastScriptCodec.encode(episode));
    final temp = File('${target.path}.tmp');
    await temp.writeAsString(encoded, flush: true);
    try {
      await temp.rename(target.path);
    } catch (_) {
      // 某些平台 rename 不能覆盖已存在文件：先删旧文件再换入。
      if (await target.exists()) await target.delete();
      await temp.rename(target.path);
    }
  }

  @override
  Future<void> delete(String episodeId) async {
    final file = _fileFor(episodeId);
    if (await file.exists()) await file.delete();
  }
}

/// 内存版播客库：测试 / 拿不到私有目录时的降级。
///
/// 占用空间按每条 JSON 编码后的 UTF-8 字节数实算（与文件版落盘字节同口径）。
class MemoryPodcastLibraryStore implements PodcastLibraryStore {
  final Map<String, String> _encoded = <String, String>{};

  @override
  Future<PodcastLibrarySnapshot> loadAll() async {
    final episodes = <PodcastEpisode>[];
    var totalBytes = 0;
    for (final raw in _encoded.values) {
      try {
        totalBytes += utf8.encode(raw).length;
        final episode = PodcastEpisode.fromJson(jsonDecode(raw));
        if (episode != null) episodes.add(episode);
      } catch (_) {
        // 坏条目跳过。
      }
    }
    episodes.sort(compareEpisodesNewestFirst);
    return PodcastLibrarySnapshot(
      episodes: List<PodcastEpisode>.unmodifiable(episodes),
      totalBytes: totalBytes,
    );
  }

  @override
  Future<void> save(PodcastEpisode episode) async {
    _encoded[episode.id] = jsonEncode(PodcastScriptCodec.encode(episode));
  }

  @override
  Future<void> delete(String episodeId) async {
    _encoded.remove(episodeId);
  }
}

/// 原子写单文件后端：先写 `<path>.tmp`（flush）再 rename 覆盖。
///
/// 底座 `FileStorageBackend` 直接覆盖写；播客进度这类「写一半断电会坏」的
/// 小状态文件在 app 层用这一层保证原子替换。
class AtomicFileStorageBackend implements StorageBackend {
  AtomicFileStorageBackend(this.path);

  final String path;

  @override
  Future<String?> read() async {
    final file = File(path);
    return await file.exists() ? await file.readAsString() : null;
  }

  @override
  Future<void> write(String? content) async {
    final file = File(path);
    if (content == null) {
      if (await file.exists()) await file.delete();
      return;
    }
    await file.parent.create(recursive: true);
    final temp = File('$path.tmp');
    await temp.writeAsString(content, flush: true);
    try {
      await temp.rename(path);
    } catch (_) {
      if (await file.exists()) await file.delete();
      await temp.rename(path);
    }
  }
}
