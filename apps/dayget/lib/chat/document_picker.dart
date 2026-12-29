import 'package:flutter/services.dart';

import 'document_import.dart';

/// 文件选择平台抽象：选文件 → 返回文件名 + 原始字节；取消返回 null。
///
/// 平台能力归 app 层（底座不碰平台通道）：iOS 走 `UIDocumentPickerViewController`，
/// Android 走 SAF `ACTION_OPEN_DOCUMENT`，两端都在各自 Runner 里注册
/// `dayget/document` 通道。测试/截图注入假实现。
abstract class DocumentPicker {
  Future<PickedDocument?> pick();
}

/// MethodChannel 实现（`dayget/document` 的 `pickDocument`）。
class MethodChannelDocumentPicker implements DocumentPicker {
  const MethodChannelDocumentPicker();

  static const MethodChannel channel = MethodChannel('dayget/document');

  @override
  Future<PickedDocument?> pick() async {
    try {
      final raw = await channel.invokeMethod<Object?>('pickDocument');
      if (raw is! Map) return null;
      final name = raw['name'];
      final bytes = raw['bytes'];
      if (name is! String) return null;
      final data = switch (bytes) {
        Uint8List b => b,
        List<int> b => Uint8List.fromList(b),
        _ => null,
      };
      if (data == null) return null;
      return PickedDocument(name: name, bytes: data);
    } on MissingPluginException {
      throw const DocumentPickerUnavailable();
    }
  }
}

/// 当前平台没接通选择器（非移动端 / 原生未注册）。
class DocumentPickerUnavailable implements Exception {
  const DocumentPickerUnavailable();

  @override
  String toString() => 'DocumentPickerUnavailable';
}
