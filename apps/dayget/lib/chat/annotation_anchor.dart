import 'dart:math' as math;

import 'annotation.dart';

/// 标注锚定级联（基于整段回答文本的字符范围）：
///
/// 1. 偏移 + quote 校验：`[start, end)` 处的文本等于 `quote` → 保持/恢复
///    `active`（原偏移）；
/// 2. 全文 `quote + prefix/suffix` 消歧重找：收集所有 quote 出现位置，
///    按前后文匹配长度打分；最高分**唯一** → 重锚并更新偏移/上下文为 `active`；
///    并列最高分（歧义）→ `orphan`（宁可不定位也不错锚）；
/// 3. 找不到 quote 或文本为空 → `orphan`（保留原字段，收进「未定位标注」）。
abstract final class AnnotationAnchor {
  static Annotation anchor({
    required Annotation annotation,
    required String text,
  }) {
    if (text.isEmpty || annotation.quote.isEmpty) {
      return annotation.copyWith(state: AnnotationState.orphan);
    }

    // 1. 偏移 + quote 校验。
    if (annotation.start >= 0 &&
        annotation.end > annotation.start &&
        annotation.end <= text.length &&
        text.substring(annotation.start, annotation.end) == annotation.quote) {
      return annotation.copyWith(state: AnnotationState.active);
    }

    // 2. quote + prefix/suffix 消歧重找。
    final candidates = <_Candidate>[];
    var from = 0;
    while (from <= text.length - annotation.quote.length) {
      final index = text.indexOf(annotation.quote, from);
      if (index < 0) break;
      candidates.add(
        _Candidate(
          start: index,
          end: index + annotation.quote.length,
          score: _score(text, index, annotation),
        ),
      );
      from = index + 1;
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
    return annotation.copyWith(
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
    String text,
  ) {
    return [
      for (final annotation in annotations)
        anchor(annotation: annotation, text: text),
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
    required this.start,
    required this.end,
    required this.score,
  });

  final int start;
  final int end;
  final int score;
}
