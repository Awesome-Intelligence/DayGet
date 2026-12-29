import 'dart:math' as math;

import 'annotation.dart';
import 'content_block.dart';

/// 标注锚定级联：
///
/// 1. `blockId` 精确：块存在且 `[start, end)` 处的文本等于 `quote` → 保持/恢复
///    `active`（原偏移）；
/// 2. 块内（及跨块）`quote + prefix/suffix` 消歧重找：收集所有 quote 出现位置，
///    按前后文匹配长度打分；最高分**唯一** → 重锚并更新偏移/上下文为 `active`；
///    并列最高分（歧义）→ `orphan`（宁可不定位也不错锚）；
/// 3. 找不到 quote 或块为空 → `orphan`（保留原字段，收进「未定位标注」）。
abstract final class AnnotationAnchor {
  static Annotation anchor({
    required Annotation annotation,
    required List<ContentBlock> blocks,
  }) {
    if (blocks.isEmpty || annotation.quote.isEmpty) {
      return annotation.copyWith(state: AnnotationState.orphan);
    }

    // 1. blockId 精确。
    final exactBlock =
        blocks.where((b) => b.id == annotation.blockId).firstOrNull;
    if (exactBlock != null &&
        annotation.start >= 0 &&
        annotation.end > annotation.start &&
        annotation.end <= exactBlock.plainText.length &&
        exactBlock.plainText.substring(annotation.start, annotation.end) ==
            annotation.quote) {
      return annotation.copyWith(state: AnnotationState.active);
    }

    // 2. quote + prefix/suffix 消歧重找。
    final candidates = <_Candidate>[];
    for (final block in blocks) {
      final text = block.plainText;
      var from = 0;
      while (from <= text.length - annotation.quote.length) {
        final index = text.indexOf(annotation.quote, from);
        if (index < 0) break;
        candidates.add(
          _Candidate(
            block: block,
            start: index,
            end: index + annotation.quote.length,
            score: _score(text, index, annotation),
          ),
        );
        from = index + 1;
      }
    }
    if (candidates.isEmpty) {
      return annotation.copyWith(state: AnnotationState.orphan);
    }
    candidates.sort((a, b) => b.score.compareTo(a.score));
    final best = candidates.first;
    if (candidates.length > 1 && candidates[1].score == best.score) {
      // 同分歧义：不错锚。
      return annotation.copyWith(state: AnnotationState.orphan);
    }
    final text = best.block.plainText;
    return annotation.copyWith(
      blockId: best.block.id,
      start: best.start,
      end: best.end,
      prefix: text.substring(
        math.max(0, best.start - annotationContextLimit),
        best.start,
      ),
      suffix: text.substring(
        best.end,
        math.min(text.length, best.end + annotationContextLimit),
      ),
      state: AnnotationState.active,
    );
  }

  /// 对消息全部标注跑一遍级联。
  static List<Annotation> anchorAll(
    List<Annotation> annotations,
    List<ContentBlock> blocks,
  ) {
    return [
      for (final annotation in annotations)
        anchor(annotation: annotation, blocks: blocks),
    ];
  }

  /// 前后文匹配长度：prefix 从末尾往前比、suffix 从开头往后比，各最多 32。
  static int _score(String text, int start, Annotation annotation) {
    var score = 0;
    final prefixLen = math.min(
      annotation.prefix.length,
      math.min(annotationContextLimit, start),
    );
    for (var k = 1; k <= prefixLen; k++) {
      if (text.codeUnitAt(start - k) ==
          annotation.prefix.codeUnitAt(annotation.prefix.length - k)) {
        score++;
      } else {
        break;
      }
    }
    final end = start + annotation.quote.length;
    final suffixLen = math.min(
      annotation.suffix.length,
      math.min(annotationContextLimit, text.length - end),
    );
    for (var k = 0; k < suffixLen; k++) {
      if (text.codeUnitAt(end + k) == annotation.suffix.codeUnitAt(k)) {
        score++;
      } else {
        break;
      }
    }
    return score;
  }
}

class _Candidate {
  const _Candidate({
    required this.block,
    required this.start,
    required this.end,
    required this.score,
  });

  final ContentBlock block;
  final int start;
  final int end;
  final int score;
}
