import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:kit/kit.dart' show PodcastEpisode, TtsProgressStore;

import 'podcast_storage.dart';

/// 播客库控制器：列表（按创建时间倒序）/ 总占用空间 / 读、增、删。
///
/// 存储读写异常一律降级（日志 + 空库/保留内存结果），不把异常抛给界面。
class PodcastLibraryController extends ChangeNotifier {
  PodcastLibraryController({
    required this.store,
    this.progressStore,
  });

  final PodcastLibraryStore store;

  /// 朗读进度存储（批 3 续播用；删除节目时顺手清掉该节目进度）。
  final TtsProgressStore? progressStore;
  final List<PodcastEpisode> _episodes = <PodcastEpisode>[];
  int _totalBytes = 0;
  bool _loading = false;
  bool _loaded = false;
  bool _disposed = false;
  Future<void>? _loadingFuture;

  List<PodcastEpisode> get episodes =>
      List<PodcastEpisode>.unmodifiable(_episodes);

  /// 播客库总占用空间（按落盘字节实算，内存降级按编码后 UTF-8 字节数）。
  int get totalBytes => _totalBytes;

  bool get loading => _loading;
  bool get loaded => _loaded;

  PodcastEpisode? episodeById(String id) {
    for (final episode in _episodes) {
      if (episode.id == id) return episode;
    }
    return null;
  }

  /// 首次加载；重复调用复用同一个 Future（幂等）。
  Future<void> load() => _loadingFuture ??= _reload().whenComplete(() {
    _loadingFuture = null;
  });

  /// 强制重读（增删后刷新列表与占用空间）。
  Future<void> reload() => _reload();

  Future<void> _reload() async {
    if (_disposed) return;
    _loading = true;
    _notify();
    try {
      final snapshot = await store.loadAll();
      if (_disposed) return;
      _episodes
        ..clear()
        ..addAll(snapshot.episodes);
      _totalBytes = snapshot.totalBytes;
      _loaded = true;
    } catch (error) {
      debugPrint('[dayget-podcast] library load failed: $error');
      _loaded = true;
    } finally {
      _loading = false;
      _notify();
    }
  }

  /// 生成成功后落库：写入成功返回 true；写失败时仍把节目留在本次会话内存里。
  Future<bool> addEpisode(PodcastEpisode episode) async {
    try {
      await store.save(episode);
    } catch (error) {
      debugPrint('[dayget-podcast] library save failed: $error');
      _upsertInMemory(episode);
      _notify();
      return false;
    }
    await _reload();
    return true;
  }

  /// 删除一期节目；不存在也不报错。删除后列表与占用空间同步刷新。
  Future<void> deleteEpisode(String episodeId) async {
    try {
      await store.delete(episodeId);
    } catch (error) {
      debugPrint('[dayget-podcast] library delete failed: $error');
    }
    try {
      await progressStore?.clear(episodeId);
    } catch (error) {
      debugPrint('[dayget-podcast] progress clear failed: $error');
    }
    await _reload();
  }

  void _upsertInMemory(PodcastEpisode episode) {
    _episodes.removeWhere((e) => e.id == episode.id);
    _episodes.add(episode);
    _episodes.sort(compareEpisodesNewestFirst);
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
