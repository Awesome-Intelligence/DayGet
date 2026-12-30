import 'annotation.dart';

/// 划选吸附：把用户拖出来的任意选区校准到「完整句子 / 分句 / 词语」边界。
///
/// 为什么需要：手指拖选很容易断在半句（例如「它含」），引用给 AI 的原文
/// 不完整、批问回答也会跑偏。规则按优先级级联，尽量扩成完整语义单元，
/// 但单句过长（> [maxQuoteLength]）时退回分句 / 词语边界，避免把整段
/// 塞进引用；用户仍可用提问框的「重新划选」兜底纠正。
///
/// 纯 Dart，无 UI 依赖，便于单测。
abstract final class SelectionSnapper {
  /// 吸附后引用长度上限（UTF-16 码元）；超过则降级到下一种边界。
  static const int maxQuoteLength = 120;

  static const Set<String> _sentenceEnders = {'。', '！', '？', '!', '?', '…'};
  static const Set<String> _clauseEnders = {'，', ',', '；', ';', '：', ':', '、'};
  static const Set<String> _closingQuotes = {'」', '』', '”', '"', '）', ')', '】'};

  /// 返回校准后的范围；空选区或越界输入原样返回（钳制到文本长度）。
  static AnnotationRange snap(String text, AnnotationRange range) {
    final len = text.length;
    if (len == 0) return range;
    var start = range.start.clamp(0, len);
    var end = range.end.clamp(0, len);
    if (end <= start) return range;

    while (start < end && _isSpace(text.codeUnitAt(start))) {
      start++;
    }
    while (end > start && _isSpace(text.codeUnitAt(end - 1))) {
      end--;
    }
    if (end <= start) return AnnotationRange(range.start, range.end);

    final sentence = _expand(text, start, end, sentence: true);
    if (sentence.end - sentence.start <= maxQuoteLength) return sentence;

    final clause = _expand(text, start, end, sentence: false);
    if (clause.end - clause.start <= maxQuoteLength) return clause;

    return _expandWordBoundary(text, start, end);
  }

  static AnnotationRange _expand(
    String text,
    int start,
    int end, {
    required bool sentence,
  }) {
    var s = start;
    if (!_isBoundaryBefore(text, s, sentence: sentence)) {
      while (s > 0) {
        s--;
        if (text.codeUnitAt(s) == 0x0A) {
          // 新行本身是边界，选区从下一行开始。
          s++;
          break;
        }
        if (_isEnderAt(text, s, sentence: sentence)) {
          s++;
          break;
        }
      }
    }
    while (s < end && _isSpace(text.codeUnitAt(s))) {
      s++;
    }

    var e = end;
    if (!_isBoundaryAfter(text, e, sentence: sentence)) {
      while (e < text.length) {
        final c = text.codeUnitAt(e);
        if (c == 0x0A) break; // 换行不包含进引用
        if (_isEnderAt(text, e, sentence: sentence)) {
          // 句末标点算进引用；分句标点（逗号/分号）只当边界不带走。
          final char = text[e];
          final sentencePunct = _sentenceEnders.contains(char) || char == '.';
          if (sentence || sentencePunct) {
            e++;
            while (e < text.length && _isClosing(text[e])) {
              e++;
            }
          }
          break;
        }
        e++;
      }
    }
    while (e > s && _isSpace(text.codeUnitAt(e - 1))) {
      e--;
    }
    return AnnotationRange(s, e);
  }

  /// 选区起点前一个字符已是句子/分句边界（或换行）时不需要再往前扩。
  static bool _isBoundaryBefore(
    String text,
    int start, {
    required bool sentence,
  }) {
    if (start <= 0) return true;
    var i = start - 1;
    while (i >= 0 &&
        _isSpace(text.codeUnitAt(i)) &&
        text.codeUnitAt(i) != 0x0A) {
      i--;
    }
    if (i < 0) return true;
    if (text.codeUnitAt(i) == 0x0A) return true;
    return _isEnderAt(text, i, sentence: sentence);
  }

  /// 选区终点前一个字符已是边界（或下一个字符是换行/结尾）时不需要再往后扩。
  static bool _isBoundaryAfter(String text, int end, {required bool sentence}) {
    if (end >= text.length) return true;
    if (text.codeUnitAt(end) == 0x0A) return true;
    final prev = end - 1;
    if (prev >= 0 && prev < text.length) {
      if (_isEnderAt(text, prev, sentence: sentence)) return true;
      // 句末右引号/括号已包含在选区内也视为到边界。
      if (_isClosing(text[prev]) && prev - 1 >= 0) {
        return _isEnderAt(text, prev - 1, sentence: sentence);
      }
    }
    return false;
  }

  /// `index` 处是否是句末/分句标点（英文句点要排除小数/缩写内部）。
  static bool _isEnderAt(String text, int index, {required bool sentence}) {
    final c = text[index];
    if (_sentenceEnders.contains(c)) return true;
    if (c == '.') {
      final next = index + 1;
      if (next >= text.length) return true;
      final after = text[next];
      return _isSpace(after.codeUnitAt(0)) ||
          after == '\n' ||
          _closingQuotes.contains(after);
    }
    if (!sentence) return _clauseEnders.contains(c);
    return false;
  }

  /// 词语边界兜底：只在拉丁字母/数字串上向外补全整词；CJK 无空格分词，
  /// 不再继续扩（避免扩成整段长句），直接返回去空白后的原选区。
  static AnnotationRange _expandWordBoundary(String text, int start, int end) {
    var s = start;
    var e = end;
    while (s > 0 &&
        _isWordChar(text.codeUnitAt(s - 1)) &&
        _isWordChar(text.codeUnitAt(s))) {
      s--;
    }
    while (e < text.length &&
        e > 0 &&
        _isWordChar(text.codeUnitAt(e - 1)) &&
        _isWordChar(text.codeUnitAt(e))) {
      e++;
    }
    while (s < e && _isSpace(text.codeUnitAt(s))) {
      s++;
    }
    while (e > s && _isSpace(text.codeUnitAt(e - 1))) {
      e--;
    }
    return AnnotationRange(s, e);
  }

  static bool _isSpace(int c) =>
      c == 0x20 || c == 0x09 || c == 0x0D || c == 0x0A || c == 0x3000;

  static bool _isClosing(String c) => _closingQuotes.contains(c);

  static bool _isWordChar(int c) =>
      (c >= 0x30 && c <= 0x39) ||
      (c >= 0x41 && c <= 0x5A) ||
      (c >= 0x61 && c <= 0x7A) ||
      c == 0x5F;
}
