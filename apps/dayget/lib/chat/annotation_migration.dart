import 'dart:math' as math;

import 'annotation.dart';
import 'annotation_anchor.dart';
import 'answer_document.dart';

/// 旧块模型标注（带 `blockId`、偏移相对单块 `plainText`）→ 连续文本范围标注。
///
/// 不丢已有标注：能定位的迁移为 `active` 的整段文本偏移；原文已变化/歧义/块
/// 不存在则保留 quote/问题/答案并标 `orphan`，收进「未定位标注」。
abstract final class AnnotationMigration {
  static Annotation? fromLegacyJson(
    Object? raw, {
    required AnswerDocument document,
  }) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final messageId = raw['messageId'];
    final blockId = raw['blockId'];
    final start = raw['start'];
    final end = raw['end'];
    final quote = raw['quote'];
    if (id is! String ||
        messageId is! String ||
        blockId is! String ||
        start is! int ||
        end is! int ||
        quote is! String) {
      return null;
    }
    final prefixRaw = raw['prefix'];
    final suffixRaw = raw['suffix'];
    final prefix = prefixRaw is String
        ? _tail(prefixRaw, annotationContextLimit)
        : '';
    final suffix = suffixRaw is String
        ? suffixRaw.substring(
            0,
            math.min(suffixRaw.length, annotationContextLimit),
          )
        : '';
    final questionRaw = raw['question'];
    final question = questionRaw is String && questionRaw.trim().isNotEmpty
        ? questionRaw
        : null;
    final answerId = raw['answerId'] is String ? raw['answerId'] as String : null;

    // 1. 旧块 id 映射到连续文档中的块（块正文起点已跳过项目符号）。
    final text = document.plainText;
    final block = document.blocks.where((b) => b.id == blockId).firstOrNull;
    if (block != null && text.isNotEmpty) {
      final docStart = block.start + start;
      final docEnd = block.start + end;
      if (docStart >= block.start &&
          docEnd <= block.end &&
          docEnd > docStart &&
          docEnd <= text.length &&
          text.substring(docStart, docEnd) == quote) {
        return Annotation(
          id: id,
          messageId: messageId,
          start: docStart,
          end: docEnd,
          quote: quote,
          prefix: text.substring(
            math.max(0, docStart - annotationContextLimit),
            docStart,
          ),
          suffix: text.substring(
            docEnd,
            math.min(text.length, docEnd + annotationContextLimit),
          ),
          question: question,
          answerId: answerId,
          state: AnnotationState.active,
        );
      }
    }

    // 2. 块不存在 / 偏移漂移 / 原文变了：用 quote + 上下文在整段文本里
    //    按锚定级联重找（start=-1 跳过偏移精确分支）。
    final candidate = Annotation(
      id: id,
      messageId: messageId,
      start: -1,
      end: -1,
      quote: quote,
      prefix: prefix,
      suffix: suffix,
      question: question,
      answerId: answerId,
    );
    final anchored = AnnotationAnchor.anchor(
      annotation: candidate,
      text: text,
    );
    if (anchored.isActive) {
      return anchored;
    }

    // 3. 失配：保留旧 quote/问题/答案，标 orphan（不静默丢）。
    return Annotation(
      id: id,
      messageId: messageId,
      start: -1,
      end: -1,
      quote: quote,
      prefix: prefix,
      suffix: suffix,
      question: question,
      answerId: answerId,
      state: AnnotationState.orphan,
    );
  }

  static String _tail(String value, int max) =>
      value.length <= max ? value : value.substring(value.length - max);
}
