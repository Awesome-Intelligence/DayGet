import 'dart:math' as math;

/// 标注状态：`active` 已锚定在原文上；`orphan` 失配（原文变化/歧义），
/// 收进「未定位标注」，不静默丢、不错锚。
enum AnnotationState { active, orphan }

/// 上下文窗口上限：`prefix` / `suffix` 各最多 32 个 UTF-16 码元。
const int annotationContextLimit = 32;

/// 标注锚定格式版本：新格式是基于整段回答文本的字符范围
/// （`start`/`end` + `quote` 校验）；旧块模型（带 `blockId`、无版本号）
/// 由 `AnnotationMigration` 迁移读取。
const int annotationAnchorVersion = 2;

/// 一段文本范围（`[start, end)` 字符偏移），用于提问框引用与待确认高亮。
class AnnotationRange {
  const AnnotationRange(this.start, this.end);

  final int start;
  final int end;

  bool get isValid => start >= 0 && end > start;

  @override
  bool operator ==(Object other) =>
      other is AnnotationRange && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);

  @override
  String toString() => 'AnnotationRange($start, $end)';
}

/// 标注对应的 AI 答案（批问回填）。
class AnnotationAnswer {
  const AnnotationAnswer({required this.id, required this.text});

  final String id;
  final String text;

  Map<String, Object?> toJson() => {'id': id, 'text': text};

  static AnnotationAnswer? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final text = raw['text'];
    if (id is! String || text is! String) return null;
    return AnnotationAnswer(id: id, text: text);
  }
}

/// 用户对 AI 回答一段连续文本范围的标注。
///
/// `start`/`end` 是整段回答 `plainText` 的 UTF-16 偏移（与 Flutter
/// `TextSelection` 一致）；`quote` 是原文校验；`prefix`/`suffix` 是选区前后
/// 各 ≤32 码元的上下文，用于原文变化后消歧重找。
class Annotation {
  const Annotation({
    required this.id,
    required this.messageId,
    required this.start,
    required this.end,
    required this.quote,
    required this.prefix,
    required this.suffix,
    this.question,
    this.answerId,
    this.state = AnnotationState.active,
  });

  final String id;
  final String messageId;
  final int start;
  final int end;
  final String quote;
  final String prefix;
  final String suffix;

  /// 用户问题；null/空 = 纯高亮（不进批问）。
  final String? question;

  /// 回填答案的 id（对应消息 `answers` 里的 [AnnotationAnswer.id]）。
  final String? answerId;

  final AnnotationState state;

  bool get hasQuestion => question != null && question!.trim().isNotEmpty;
  bool get isActive => state == AnnotationState.active;

  /// 从选区创建标注：自动截取 quote 与 ≤32 的 prefix/suffix。
  static Annotation create({
    required String id,
    required String messageId,
    required String documentText,
    required int start,
    required int end,
    String? question,
  }) {
    final len = documentText.length;
    final s = start.clamp(0, len);
    final e = end.clamp(0, len);
    if (e <= s) {
      throw ArgumentError('标注选区为空：start=$start end=$end');
    }
    final normalizedQuestion = question?.trim();
    return Annotation(
      id: id,
      messageId: messageId,
      start: s,
      end: e,
      quote: documentText.substring(s, e),
      prefix: documentText.substring(math.max(0, s - annotationContextLimit), s),
      suffix: documentText.substring(
        e,
        math.min(len, e + annotationContextLimit),
      ),
      question: (normalizedQuestion == null || normalizedQuestion.isEmpty)
          ? null
          : normalizedQuestion,
      state: AnnotationState.active,
    );
  }

  Annotation copyWith({
    int? start,
    int? end,
    String? quote,
    String? prefix,
    String? suffix,
    String? question,
    String? answerId,
    AnnotationState? state,
  }) {
    return Annotation(
      id: id,
      messageId: messageId,
      start: start ?? this.start,
      end: end ?? this.end,
      quote: quote ?? this.quote,
      prefix: prefix ?? this.prefix,
      suffix: suffix ?? this.suffix,
      question: question ?? this.question,
      answerId: answerId ?? this.answerId,
      state: state ?? this.state,
    );
  }

  /// 回填答案 id（保留其余字段）。
  Annotation withAnswer(String newAnswerId) => Annotation(
        id: id,
        messageId: messageId,
        start: start,
        end: end,
        quote: quote,
        prefix: prefix,
        suffix: suffix,
        question: question,
        answerId: newAnswerId,
        state: state,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'messageId': messageId,
        'anchorVersion': annotationAnchorVersion,
        'start': start,
        'end': end,
        'quote': quote,
        'prefix': prefix,
        'suffix': suffix,
        'question': question,
        'answerId': answerId,
        'state': state.name,
      };

  /// 解析新格式（范围锚定）标注；旧块模型条目返回 null，由
  /// `AnnotationMigration.fromLegacyJson` 迁移。
  static Annotation? fromJson(Object? raw) {
    if (raw is! Map) return null;
    if (raw['blockId'] is String &&
        raw['anchorVersion'] != annotationAnchorVersion) {
      return null;
    }
    final id = raw['id'];
    final messageId = raw['messageId'];
    final start = raw['start'];
    final end = raw['end'];
    final quote = raw['quote'];
    if (id is! String ||
        messageId is! String ||
        start is! int ||
        end is! int ||
        quote is! String) {
      return null;
    }
    final prefix = raw['prefix'];
    final suffix = raw['suffix'];
    final question = raw['question'];
    final answerId = raw['answerId'];
    final stateName = raw['state'];
    final state = AnnotationState.values
            .where((s) => s.name == stateName)
            .firstOrNull ??
        AnnotationState.active;
    return Annotation(
      id: id,
      messageId: messageId,
      start: start,
      end: end,
      quote: quote,
      prefix: prefix is String
          ? _tail(prefix, annotationContextLimit)
          : '',
      suffix: suffix is String
          ? suffix.substring(0, math.min(suffix.length, annotationContextLimit))
          : '',
      question: question is String && question.trim().isNotEmpty
          ? question
          : null,
      answerId: answerId is String ? answerId : null,
      state: state,
    );
  }

  static String _tail(String value, int max) =>
      value.length <= max ? value : value.substring(value.length - max);
}

/// ①②③… 序号徽章：1–20 用 ①..⑳，21–35 用 ㉑..㉟，36–50 用 ㊱..㊿，
/// 之后退回 `(n)`。
String circledNumber(int number) {
  if (number >= 1 && number <= 20) {
    return String.fromCharCode(0x2460 + number - 1);
  }
  if (number >= 21 && number <= 35) {
    return String.fromCharCode(0x3251 + number - 21);
  }
  if (number >= 36 && number <= 50) {
    return String.fromCharCode(0x32B1 + number - 36);
  }
  return '($number)';
}
