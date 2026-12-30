/// 批问回答的展示分层：先用一句人话结论，再给依据（没有依据就只留结论）。
///
/// Juno 第三轮：回答先一句人话结论再依据，降低长文密度。纯 Dart、无 Flutter
/// 依赖，方便单测；解析失败（空文本）不抛异常。
class AnswerDigest {
  const AnswerDigest({required this.conclusion, this.basis});

  /// 第一句结论（一句话人话结论）。
  final String conclusion;

  /// 结论之后的依据/例子；没有为 null。
  final String? basis;

  bool get hasBasis => basis != null && basis!.trim().isNotEmpty;

  /// 原文（结论 + 依据）完整拼接，便于测试/无障碍。
  String get fullText => hasBasis ? '$conclusion\n$basis' : conclusion;
}

abstract final class AnswerDigester {
  /// 把一段回答拆成「结论 / 依据」。
  ///
  /// 拆分顺序：
  /// 1. 首个换行：第一行非空且后面还有内容 → 第一行是结论、其余是依据；
  /// 2. 首个句末标点（。！？!?，以及后面跟空白/行尾的英文句点）：之前是结论；
  /// 3. 都没有 → 整段就是结论。
  ///
  /// 结论若带「结论：」「Conclusion:」前缀、依据若带「依据：」「理由：」
  /// 「Basis:」前缀，会去掉标签（展示层自己用标签分层）。
  static AnswerDigest split(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return const AnswerDigest(conclusion: '');
    final newline = trimmed.indexOf('\n');
    if (newline > 0) {
      final first = _cleanConclusion(trimmed.substring(0, newline).trim());
      final rest = _cleanBasis(trimmed.substring(newline + 1).trim());
      if (first.isNotEmpty && rest.isNotEmpty) {
        return AnswerDigest(conclusion: first, basis: rest);
      }
    }
    for (var i = 0; i < trimmed.length; i++) {
      final ch = trimmed[i];
      final isCjkStop = '。！？!?'.contains(ch);
      final isAsciiDot =
          ch == '.' && (i + 1 >= trimmed.length || _isSpace(trimmed[i + 1]));
      if (!isCjkStop && !isAsciiDot) continue;
      var end = i + 1;
      // 连续句末标点 / 收尾引号一起归进结论。
      while (end < trimmed.length && '。！？!?.”"」』\')）'.contains(trimmed[end])) {
        end++;
      }
      final first = _cleanConclusion(trimmed.substring(0, end).trim());
      final rest = _cleanBasis(trimmed.substring(end).trim());
      if (first.isNotEmpty && rest.isNotEmpty) {
        return AnswerDigest(conclusion: first, basis: rest);
      }
    }
    return AnswerDigest(conclusion: _cleanConclusion(trimmed));
  }

  static bool _isSpace(String ch) => ch.trim().isEmpty;

  static final RegExp _conclusionPrefix = RegExp(
    // i18n:allow: 回答文本格式标签（解析模型输出用，非界面文案）
    r'^(?:结论|回答结论|一句话结论|结论先行|Conclusion|Summary)\s*[:：]\s*',
    caseSensitive: false,
  );

  static final RegExp _basisPrefix = RegExp(
    // i18n:allow: 回答文本格式标签（解析模型输出用，非界面文案）
    r'^(?:依据|理由|原因|解释|说明|例子|Basis|Reason|Why|Explanation|Example)\s*[:：]\s*',
    caseSensitive: false,
  );

  static String _cleanConclusion(String value) {
    final stripped = value.replaceFirst(_conclusionPrefix, '').trim();
    return _stripBullet(stripped);
  }

  static String _cleanBasis(String value) {
    final stripped = value.replaceFirst(_basisPrefix, '').trim();
    return _stripBullet(stripped);
  }

  static String _stripBullet(String value) {
    final stripped = value.replaceFirst(RegExp(r'^[-•*·]\s+'), '').trim();
    return stripped;
  }
}
