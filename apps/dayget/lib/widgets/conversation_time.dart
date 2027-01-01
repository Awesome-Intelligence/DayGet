import '../i18n/dayget_strings.dart';

/// 对话「更新时间」短标签：今天 HH:mm / 昨天 HH:mm / YYYY-MM-DD。
///
/// 首页「继续学习」最近对话与侧栏历史列表共用；时间来自真实消息时间戳
/// （epoch 0 的占位返回空串，不显示假时间）。
String conversationTimeLabel(
  DateTime time,
  DayGetStrings s, {
  DateTime? now,
}) {
  if (time.millisecondsSinceEpoch <= 0) return '';
  final ref = now ?? DateTime.now();
  final today = DateTime(ref.year, ref.month, ref.day);
  final day = DateTime(time.year, time.month, time.day);
  final diff = today.difference(day).inDays;
  String two(int value) => value.toString().padLeft(2, '0');
  final clock = '${two(time.hour)}:${two(time.minute)}';
  if (diff == 0) return '${s.todayLabel} $clock';
  if (diff == 1) return '${s.yesterdayLabel} $clock';
  return '${time.year.toString().padLeft(4, '0')}-${two(time.month)}-${two(time.day)}';
}
