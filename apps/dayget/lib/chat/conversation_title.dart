import 'package:flutter/widgets.dart';

/// 对话标题（由首条提问自动生成）的防爆上限：按 grapheme cluster 计 100 个。
///
/// 取值理由：足够容纳常见的一两句中文/英文提问（约 60–100 字）不被源头砍死，
/// 又避免把整段超长文本塞进标题（落盘 JSON、列表行、搜索匹配都要扫）。
/// 展示层（侧栏行 / 首页继续学习行 / 对话页头）一律 `maxLines: 1` +
/// `TextOverflow.ellipsis` 按实际可用宽度截断，所以 100 只是兜底上限，不是
/// 展示长度。截断按 grapheme cluster（Flutter `characters`）切，不拆代理对、
/// 不拆组合字符与 ZWJ emoji；超限截断后补单个省略号「…」。
const int conversationTitleMaxGraphemes = 100;

/// 从一条用户提问提炼对话标题（自动生成口径，非用户重命名）。
///
/// - 去掉首尾空白，连续空白（换行 / Tab / 多空格）压成单个空格；
/// - grapheme cluster 数 ≤ [maxGraphemes]（默认 100）原样保留**完整标题**，
///   不再按 20/24 字定长砍死；
/// - 超限时取前 [maxGraphemes] 个 grapheme cluster，去掉尾部空白后补「…」。
String questionDerivedTitle(
  String text, {
  int maxGraphemes = conversationTitleMaxGraphemes,
}) {
  final normalized = text.trim().replaceAll(RegExp(r'\s+'), ' ');
  final chars = normalized.characters;
  if (chars.length <= maxGraphemes) return normalized;
  final head = chars.take(maxGraphemes).toString().trimRight();
  return '${head.isEmpty ? chars.take(maxGraphemes).toString() : head}…';
}
