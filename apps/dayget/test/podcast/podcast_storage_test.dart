import 'dart:convert';
import 'dart:io';

import 'package:dayget/podcast/podcast_format.dart';
import 'package:dayget/podcast/podcast_library_controller.dart';
import 'package:dayget/podcast/podcast_progress_store.dart';
import 'package:dayget/podcast/podcast_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart'
    show
        MemoryStorageBackend,
        PodcastDepth,
        PodcastDurationTier,
        PodcastEpisode,
        PodcastSentence,
        PodcastStatus,
        TtsDocument,
        TtsProgress,
        TtsProgressResolver,
        TtsResumeReason;

PodcastEpisode episode({
  required String id,
  required String topic,
  String? title,
  PodcastDurationTier tier = PodcastDurationTier.five,
  PodcastDepth depth = PodcastDepth.intro,
  required DateTime createdAt,
  List<String> sentences = const ['第一句。', '第二句。'],
}) => PodcastEpisode(
  id: id,
  topic: topic,
  title: title,
  durationTier: tier,
  depth: depth,
  createdAt: createdAt,
  status: PodcastStatus.ready,
  sentences: [
    for (var i = 0; i < sentences.length; i++)
      PodcastSentence(
        text: sentences[i],
        estimatedDurationMs: 1000 + i,
        paragraphIndex: i ~/ 2,
      ),
  ],
);

void main() {
  group('文件版播客库', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('dayget-podcast-test-');
    });

    tearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    test('原子写入 + 读取按创建时间倒序 + 占用空间按落盘字节实算 + 无残留 .tmp', () async {
      final store = FilePodcastLibraryStore('${tempDir.path}/podcasts');
      final old = episode(
        id: 'ep-old',
        topic: '旧主题',
        title: '旧标题',
        createdAt: DateTime.utc(2027, 1, 1, 8),
      );
      final fresh = episode(
        id: 'ep-new',
        topic: '新主题',
        title: '新标题',
        tier: PodcastDurationTier.ten,
        depth: PodcastDepth.advanced,
        createdAt: DateTime.utc(2027, 1, 2, 9),
      );
      await store.save(old);
      await store.save(fresh);

      final snapshot = await store.loadAll();
      expect(snapshot.episodes.map((e) => e.id).toList(), ['ep-new', 'ep-old']);
      expect(snapshot.episodes.first.title, '新标题');
      expect(snapshot.episodes.first.durationTier, PodcastDurationTier.ten);
      expect(snapshot.episodes.first.depth, PodcastDepth.advanced);
      expect(snapshot.episodes.last.sentences.length, 2);

      // 占用空间 = 磁盘上真实文件字节数之和。
      final dir = Directory('${tempDir.path}/podcasts');
      final files = dir
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.json'))
          .toList();
      expect(files.length, 2);
      final realBytes = files.fold<int>(0, (sum, f) => sum + f.lengthSync());
      expect(snapshot.totalBytes, realBytes);
      // 没有 .tmp 残留。
      expect(
        dir.listSync().where((e) => e.path.endsWith('.tmp')),
        isEmpty,
      );
    });

    test('坏文件 / 坏条目降级跳过不崩溃，仍计入占用空间；删除同步减少', () async {
      final store = FilePodcastLibraryStore('${tempDir.path}/podcasts');
      final good = episode(
        id: 'good',
        topic: '好条目',
        createdAt: DateTime.utc(2027, 1, 2),
      );
      await store.save(good);
      final dir = Directory('${tempDir.path}/podcasts');
      final broken = File('${dir.path}/broken.json')
        ..writeAsStringSync('{not json');
      final badEntry = File('${dir.path}/bad-entry.json')
        ..writeAsStringSync(jsonEncode({'id': 'x'}));
      final tempLeft = File('${dir.path}/half.json.tmp')
        ..writeAsStringSync('{"id":"half"}');

      final snapshot = await store.loadAll();
      expect(snapshot.episodes.map((e) => e.id).toList(), ['good']);
      // 两个坏 .json 仍占空间；.tmp 不算进库占用。
      expect(
        snapshot.totalBytes,
        goodFileSize(dir, 'good') +
            broken.lengthSync() +
            badEntry.lengthSync(),
      );
      expect(tempLeft.existsSync(), isTrue);

      await store.delete('good');
      final afterDelete = await store.loadAll();
      expect(afterDelete.episodes, isEmpty);
      expect(
        afterDelete.totalBytes,
        broken.lengthSync() + badEntry.lengthSync(),
      );
      // 删除不存在的 id 不抛错。
      await store.delete('missing');
    });

    test('同 id 覆盖写（原子替换）不会读到半截内容', () async {
      final store = FilePodcastLibraryStore('${tempDir.path}/podcasts');
      final first = episode(
        id: 'same',
        topic: '第一版',
        createdAt: DateTime.utc(2027, 1, 1),
      );
      final second = episode(
        id: 'same',
        topic: '第二版',
        createdAt: DateTime.utc(2027, 1, 1),
        sentences: const ['只有一句。'],
      );
      await store.save(first);
      await store.save(second);
      final snapshot = await store.loadAll();
      expect(snapshot.episodes.length, 1);
      expect(snapshot.episodes.single.topic, '第二版');
      expect(snapshot.episodes.single.sentences.length, 1);
    });

    test('目录不存在时返回空库', () async {
      final store = FilePodcastLibraryStore('${tempDir.path}/nothing');
      final snapshot = await store.loadAll();
      expect(snapshot.episodes, isEmpty);
      expect(snapshot.totalBytes, 0);
    });
  });

  group('内存版播客库', () {
    test('CRUD 往返 + 占用字节按 UTF-8 编码长度实算 + 倒序', () async {
      final store = MemoryPodcastLibraryStore();
      final a = episode(
        id: 'a',
        topic: '主题甲',
        createdAt: DateTime.utc(2027, 1, 1),
      );
      final b = episode(
        id: 'b',
        topic: '主题乙',
        title: '标题乙',
        createdAt: DateTime.utc(2027, 1, 2),
      );
      await store.save(a);
      await store.save(b);
      final snapshot = await store.loadAll();
      expect(snapshot.episodes.map((e) => e.id).toList(), ['b', 'a']);
      expect(
        snapshot.totalBytes,
        utf8.encode(jsonEncode(b.toJson())).length +
            utf8.encode(jsonEncode(a.toJson())).length,
      );
      await store.delete('b');
      final after = await store.loadAll();
      expect(after.episodes.map((e) => e.id).toList(), ['a']);
      expect(after.totalBytes, utf8.encode(jsonEncode(a.toJson())).length);
    });
  });

  group('播客库控制器', () {
    test('加载、添加、删除后列表与占用空间同步；删除顺手清进度', () async {
      final store = MemoryPodcastLibraryStore();
      final progress = StorageTtsProgressStore(MemoryStorageBackend());
      final controller = PodcastLibraryController(
        store: store,
        progressStore: progress,
      );
      await controller.load();
      expect(controller.loaded, isTrue);
      expect(controller.episodes, isEmpty);

      final ep = episode(
        id: 'ep1',
        topic: '控制器主题',
        createdAt: DateTime.utc(2027, 1, 2),
      );
      final doc = ep.toTtsDocument();
      final saved = TtsProgress.capture(doc, sentenceIndex: 1);
      await progress.save(saved);
      expect(await progress.load('ep1'), isNotNull);

      await controller.addEpisode(ep);
      expect(controller.episodes.map((e) => e.id), ['ep1']);
      expect(controller.totalBytes, greaterThan(0));
      expect(controller.episodeById('ep1')?.topic, '控制器主题');

      await controller.deleteEpisode('ep1');
      expect(controller.episodes, isEmpty);
      expect(controller.totalBytes, 0);
      expect(await progress.load('ep1'), isNull);
    });

    test('存储抛错时降级不崩溃：加载为空库，写入仍留内存可见', () async {
      final controller = PodcastLibraryController(store: _ThrowingStore());
      await controller.load();
      expect(controller.loaded, isTrue);
      expect(controller.episodes, isEmpty);

      final ep = episode(
        id: 'ep-x',
        topic: '内存兜底',
        createdAt: DateTime.utc(2027, 1, 2),
      );
      final ok = await controller.addEpisode(ep);
      expect(ok, isFalse);
      expect(controller.episodes.map((e) => e.id), ['ep-x']);
    });
  });

  group('进度 store 落盘往返', () {
    test('内存后端：save/load/clear 往返，多 docId 隔离', () async {
      final backend = MemoryStorageBackend();
      final store = StorageTtsProgressStore(backend);
      final docA = episode(
        id: 'a',
        topic: '主题A',
        createdAt: DateTime.utc(2027, 1, 2),
        sentences: const ['一。', '二。', '三。'],
      ).toTtsDocument();
      final docB = episode(
        id: 'b',
        topic: '主题B',
        createdAt: DateTime.utc(2027, 1, 2),
        sentences: const ['甲。', '乙。'],
      ).toTtsDocument();
      final pa = TtsProgress.capture(
        docA,
        sentenceIndex: 2,
        now: DateTime.utc(2027, 1, 2, 10),
      );
      final pb = TtsProgress.capture(
        docB,
        sentenceIndex: 1,
        now: DateTime.utc(2027, 1, 2, 11),
      );
      await store.save(pa);
      await store.save(pb);
      expect(await store.load('a'), pa);
      expect(await store.load('b'), pb);
      expect(await store.load('nope'), isNull);

      await store.clear('a');
      expect(await store.load('a'), isNull);
      expect(await store.load('b'), pb);
    });

    test('文件后端原子写往返 + 坏 JSON 降级为空进度', () async {
      final tempDir = await Directory.systemTemp.createTemp('dayget-tts-');
      addTearDown(() async {
        if (await tempDir.exists()) await tempDir.delete(recursive: true);
      });
      final path = '${tempDir.path}/podcast-progress.json';
      final store = StorageTtsProgressStore(AtomicFileStorageBackend(path));
      final doc = episode(
        id: 'ep',
        topic: '主题',
        createdAt: DateTime.utc(2027, 1, 2),
        sentences: const ['第一句。', '第二句。'],
      ).toTtsDocument();
      final progress = TtsProgress.capture(
        doc,
        sentenceIndex: 1,
        now: DateTime.utc(2027, 1, 2, 12),
      );
      await store.save(progress);
      expect(File(path).existsSync(), isTrue);
      expect(File('$path.tmp').existsSync(), isFalse);

      // 新实例从磁盘读回，走底座校验/回退逻辑能精确续播到第 1 句。
      final reloaded = StorageTtsProgressStore(AtomicFileStorageBackend(path));
      final loaded = await reloaded.load('ep');
      expect(loaded, progress);
      final target = TtsProgressResolver.resolve(
        progress: loaded,
        document: doc,
      );
      expect(target.sentenceIndex, 1);
      expect(target.reason, TtsResumeReason.exactMatch);

      // 写坏文件：load 返回 null 不抛错，后续 save 仍可恢复正常。
      File(path).writeAsStringSync('{broken');
      expect(await reloaded.load('ep'), isNull);
      await reloaded.save(progress);
      expect(await reloaded.load('ep'), progress);

      // clear 后文件里不再有该记录。
      await reloaded.clear('ep');
      expect(await reloaded.load('ep'), isNull);
    });

    test('哈希不匹配回退到段落起点（底座 TtsProgressResolver 逻辑）', () async {
      final store = StorageTtsProgressStore(MemoryStorageBackend());
      final ep = episode(
        id: 'ep-hash',
        topic: '主题',
        createdAt: DateTime.utc(2027, 1, 2),
        sentences: const ['一。', '二。', '三。', '四。'],
      );
      final doc = ep.toTtsDocument();
      final progress = TtsProgress.capture(doc, sentenceIndex: 3);
      await store.save(progress);
      final loaded = await store.load('ep-hash');
      // 用改过文稿的文档（哈希不同）解析：应回退到第 3 句所在段（paragraphIndex=1 → 第 2 句）。
      final changed = TtsDocument(
        id: doc.id,
        title: doc.title,
        sourceText: doc.sourceText,
        sentences: doc.sentences,
        contentHash: 'different',
      );
      final target = TtsProgressResolver.resolve(
        progress: loaded,
        document: changed,
      );
      expect(target.sentenceIndex, 2);
      expect(target.reason, TtsResumeReason.hashMismatchParagraph);
    });
  });

  group('格式化与字数口径', () {
    test('formatByteSize', () {
      expect(formatByteSize(0), '0 B');
      expect(formatByteSize(512), '512 B');
      expect(formatByteSize(1024), '1 KB');
      expect(formatByteSize(1536), '1.5 KB');
      expect(formatByteSize(1024 * 1024), '1 MB');
      expect(formatByteSize(1024 * 1024 * 1024), '1 GB');
    });

    test('formatExpectedDuration', () {
      expect(formatExpectedDuration(0), '0:00');
      expect(formatExpectedDuration(59000), '0:59');
      expect(formatExpectedDuration(300000), '5:00');
      expect(formatExpectedDuration(298400), '4:58');
      expect(formatExpectedDuration(3661000), '1:01:01');
    });

    test('episodeCharCount 去空白计数', () {
      expect(episodeCharCount(['你好 世界。', '第二句\n']), 8);
    });
  });
}

int goodFileSize(Directory dir, String id) {
  final file = File('${dir.path}/$id.json');
  return file.lengthSync();
}

class _ThrowingStore implements PodcastLibraryStore {
  @override
  Future<PodcastLibrarySnapshot> loadAll() async => throw const FileSystemException('boom');

  @override
  Future<void> save(PodcastEpisode episode) async =>
      throw const FileSystemException('boom');

  @override
  Future<void> delete(String episodeId) async =>
      throw const FileSystemException('boom');
}
