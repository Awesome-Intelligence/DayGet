import 'dart:convert';
import 'dart:typed_data';

import 'package:kit/kit.dart' show MarkdownPlainText;

import '../i18n/dayget_strings.dart';

/// 一次选择的文件原始内容（平台选择器返回）。
class PickedDocument {
  const PickedDocument({required this.name, required this.bytes});

  /// 文件名（含扩展名，如 `notes.md`）。
  final String name;

  /// 原始字节；解码/校验在 [DocumentImporter] 里做，选择器不碰业务。
  final Uint8List bytes;
}

/// 导入成功后的文档（已解码、规范化、按策略截断）。
class ImportedDocument {
  const ImportedDocument({
    required this.name,
    required this.format,
    required this.content,
    required this.originalLength,
    required this.truncated,
    this.notice,
  });

  final String name;

  /// `txt` / `md`。
  final String format;

  /// 规范化后的正文（已按 [DocumentImporter.maxChars] 截断）。
  final String content;

  /// 截断前正文字符数（UTF-16 码元）。
  final int originalLength;

  final bool truncated;

  /// 截断提示；未截断为 null。
  final String? notice;
}

/// 导入结果：成功带 [document]，失败带用户可读 [error]（不抛异常、不假装成功）。
class DocumentImportOutcome {
  const DocumentImportOutcome.ok(this.document) : error = null;
  const DocumentImportOutcome.failed(this.error) : document = null;

  final ImportedDocument? document;
  final String? error;

  bool get ok => document != null;
}

/// 文件导入解析（纯 Dart，可单测）：
///
/// - 支持 `txt` / `md` / `markdown`：UTF-8 解码，统一换行；md 复用底座
///   `MarkdownPlainText.plain` 去标记成可读文本；其余格式（含 pdf）明确提示不支持；
/// - 大小策略：原始文件 > [maxBytes]（5 MB）直接拒绝并提示；正文 >
///   [maxChars]（12000 字）截取前 12000 字并附截断提示；
/// - 空文件 / 非 UTF-8 / 不支持格式全部返回明确错误，不崩溃。
abstract final class DocumentImporter {
  static const int maxChars = 12000;
  static const int maxBytes = 5 * 1024 * 1024;
  static const Set<String> supportedExtensions = {'txt', 'md', 'markdown'};

  static DocumentImportOutcome importBytes({
    required String name,
    required List<int> bytes,
    DayGetStrings strings = DayGetStrings.chinese,
  }) {
    final ext = extensionOf(name);
    if (ext == null || ext.isEmpty) {
      return DocumentImportOutcome.failed(strings.importNoExtension);
    }
    if (ext == 'pdf') {
      return DocumentImportOutcome.failed(strings.importPdfUnsupported);
    }
    if (!supportedExtensions.contains(ext)) {
      return DocumentImportOutcome.failed(strings.importUnsupportedFormat(ext));
    }
    if (bytes.length > maxBytes) {
      return DocumentImportOutcome.failed(strings.importTooLarge);
    }

    String decoded;
    try {
      decoded = utf8.decode(bytes);
    } catch (_) {
      return DocumentImportOutcome.failed(strings.importNotUtf8);
    }
    final normalized = decoded.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final text = ext == 'txt'
        ? normalized.trim()
        : MarkdownPlainText.plain(normalized).trim();
    if (text.isEmpty) {
      return DocumentImportOutcome.failed(strings.importEmpty);
    }

    final length = text.length;
    var content = text;
    var truncated = false;
    if (length > maxChars) {
      var cut = maxChars;
      // 不把代理对（emoji 等）从中间切断。
      final last = text.codeUnitAt(cut - 1);
      if (last >= 0xD800 && last <= 0xDBFF) cut -= 1;
      content = text.substring(0, cut);
      truncated = true;
    }
    return DocumentImportOutcome.ok(
      ImportedDocument(
        name: name,
        format: ext == 'markdown' ? 'md' : ext,
        content: content,
        originalLength: length,
        truncated: truncated,
        notice: truncated
            ? strings.importTruncatedNotice(content.length, length)
            : null,
      ),
    );
  }

  /// 小写扩展名；无扩展名返回 null。
  static String? extensionOf(String name) {
    final dot = name.lastIndexOf('.');
    if (dot < 0 || dot == name.length - 1) return null;
    return name.substring(dot + 1).toLowerCase();
  }
}
