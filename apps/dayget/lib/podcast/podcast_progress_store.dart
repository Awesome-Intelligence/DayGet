import 'dart:convert';

import 'package:kit/kit.dart'
    show StorageBackend, TtsProgress, TtsProgressStore;

/// 朗读进度的 app 层落盘实现（批 2 接好，批 3 播放页直接用）。
///
/// 模型 / 校验 / 回退逻辑全部用底座 `TtsProgress` / `TtsProgressResolver`，
/// 这里只负责把一个 docId → [TtsProgress] 的映射存进 [StorageBackend]
/// （单文件 JSON：`{version:1, items:{docId:{...}}}`）。
///
/// 宽容读取：文件缺失、坏 JSON、坏条目一律当作没有进度（返回 `null`），
/// 绝不让一次写入损坏把播放页拦住；连续写通过 Future 链串行化，避免丢更新。
class StorageTtsProgressStore implements TtsProgressStore {
  StorageTtsProgressStore(this._backend);

  final StorageBackend _backend;
  Future<void> _queue = Future<void>.value();

  static const int _version = 1;

  Future<Map<String, TtsProgress>> _readAll() async {
    try {
      final raw = await _backend.read();
      if (raw == null || raw.trim().isEmpty) return <String, TtsProgress>{};
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return <String, TtsProgress>{};
      final items = decoded['items'];
      if (items is! Map) return <String, TtsProgress>{};
      final out = <String, TtsProgress>{};
      for (final entry in items.entries) {
        final key = entry.key;
        if (key is! String || key.isEmpty) continue;
        final progress = TtsProgress.fromJson(entry.value);
        if (progress != null && progress.docId == key) out[key] = progress;
      }
      return out;
    } catch (_) {
      return <String, TtsProgress>{};
    }
  }

  Future<void> _writeAll(Map<String, TtsProgress> all) async {
    final payload = <String, Object?>{
      'version': _version,
      'items': <String, Object?>{
        for (final entry in all.entries) entry.key: entry.value.toJson(),
      },
    };
    await _backend.write(jsonEncode(payload));
  }

  @override
  Future<TtsProgress?> load(String docId) async {
    await _queue;
    final all = await _readAll();
    return all[docId];
  }

  @override
  Future<void> save(TtsProgress progress) {
    _queue = _queue.then((_) async {
      try {
        final all = await _readAll();
        all[progress.docId] = progress;
        await _writeAll(all);
      } catch (_) {
        // 落盘失败不拦播放；下次进度更新再试。
      }
    });
    return _queue;
  }

  @override
  Future<void> clear(String docId) {
    _queue = _queue.then((_) async {
      try {
        final all = await _readAll();
        if (all.remove(docId) != null) await _writeAll(all);
      } catch (_) {
        // 清除失败不拦播放。
      }
    });
    return _queue;
  }
}
