/// 播客库与详情页的数字格式化（纯函数，方便单测）。
library;

/// 字节数格式化：B / KB / MB / GB，最多一位小数（去掉多余的 `.0`）。
String formatByteSize(int bytes) {
  if (bytes <= 0) return '0 B';
  if (bytes < 1024) return '$bytes B';
  String trim(double value, int digits) {
    final fixed = value.toStringAsFixed(digits);
    if (!fixed.contains('.')) return fixed;
    return fixed.replaceFirst(RegExp(r'\.?0+$'), '');
  }

  final kb = bytes / 1024;
  if (kb < 1024) return '${trim(kb, 1)} KB';
  final mb = kb / 1024;
  if (mb < 1024) return '${trim(mb, 1)} MB';
  final gb = mb / 1024;
  return '${trim(gb, 2)} GB';
}

/// 预计时长（毫秒 → `m:ss`，一小时以上 `h:mm:ss`）。
String formatExpectedDuration(int milliseconds) {
  if (milliseconds <= 0) return '0:00';
  final totalSeconds = (milliseconds / 1000).round();
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;
  String two(int v) => v.toString().padLeft(2, '0');
  if (hours > 0) return '$hours:${two(minutes)}:${two(seconds)}';
  return '$minutes:${two(seconds)}';
}

/// 正文字数：逐句去掉空白后的 UTF-16 码元数（与底座语速估算同口径）。
int episodeCharCount(Iterable<String> sentences) {
  var total = 0;
  for (final sentence in sentences) {
    total += sentence.replaceAll(RegExp(r'\s+'), '').length;
  }
  return total;
}
