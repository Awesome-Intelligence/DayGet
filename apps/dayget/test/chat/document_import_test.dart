import 'dart:convert';

import 'package:dayget/chat/document_import.dart';
import 'package:flutter_test/flutter_test.dart';

List<int> bytesOf(String text) => utf8.encode(text);

void main() {
  test('txt：UTF-8 解码、统一换行并去首尾空白', () {
    final outcome = DocumentImporter.importBytes(
      name: 'notes.TXT',
      bytes: bytesOf('  第一行\r\n第二行\r第三行  \n'),
    );
    expect(outcome.ok, isTrue);
    final doc = outcome.document!;
    expect(doc.name, 'notes.TXT');
    expect(doc.format, 'txt');
    expect(doc.content, '第一行\n第二行\n第三行');
    expect(doc.truncated, isFalse);
    expect(doc.notice, isNull);
    expect(doc.originalLength, DocumentImporter.charCount(doc.content));
    expect(doc.originalLength, 9, reason: '3 行共 9 个字（不含 2 个换行符）');
  });

  test('md：复用底座 MarkdownPlainText 去标记成可读文本', () {
    final outcome = DocumentImporter.importBytes(
      name: 'study.md',
      bytes: bytesOf('# 学习笔记\n\n- **重点** [链接](https://x)\n\n```dart\nfinal a = 1;\n```'),
    );
    expect(outcome.ok, isTrue);
    final doc = outcome.document!;
    expect(doc.format, 'md');
    expect(doc.content, contains('学习笔记'));
    expect(doc.content, contains('重点 链接'));
    expect(doc.content, isNot(contains('**')));
    expect(doc.content, isNot(contains('# ')));
    expect(doc.content, isNot(contains('https://x')));
    expect(doc.content, contains('final a = 1;'));
  });

  test('.markdown 归一为 md 格式', () {
    final outcome = DocumentImporter.importBytes(
      name: 'README.markdown',
      bytes: bytesOf('hello'),
    );
    expect(outcome.ok, isTrue);
    expect(outcome.document!.format, 'md');
  });

  test('PDF 明确提示不支持（不假装成功）', () {
    final outcome = DocumentImporter.importBytes(
      name: 'paper.pdf',
      bytes: bytesOf('%PDF-1.7 ...'),
    );
    expect(outcome.ok, isFalse);
    expect(outcome.document, isNull);
    expect(outcome.error, contains('暂不支持导入 PDF 文件'));
    expect(outcome.error, contains('仅支持 txt / md'));
  });

  test('其他格式 / 无扩展名明确提示不支持', () {
    final exe = DocumentImporter.importBytes(
      name: 'app.exe',
      bytes: bytesOf('MZ'),
    );
    expect(exe.ok, isFalse);
    expect(exe.error, contains('不支持的文件格式：.exe'));

    final noExt = DocumentImporter.importBytes(
      name: 'README',
      bytes: bytesOf('text'),
    );
    expect(noExt.ok, isFalse);
    expect(noExt.error, contains('缺少扩展名'));
  });

  test('空文件与纯空白文件提示内容为空', () {
    final empty = DocumentImporter.importBytes(name: 'a.txt', bytes: const []);
    expect(empty.ok, isFalse);
    expect(empty.error, contains('文件内容为空'));

    final blank = DocumentImporter.importBytes(
      name: 'a.txt',
      bytes: bytesOf('  \n\t\r\n'),
    );
    expect(blank.ok, isFalse);
    expect(blank.error, contains('文件内容为空'));
  });

  test('非 UTF-8 字节明确提示读取失败', () {
    final outcome = DocumentImporter.importBytes(
      name: 'bad.txt',
      bytes: const [0xFF, 0xFE, 0xFD, 0x80],
    );
    expect(outcome.ok, isFalse);
    expect(outcome.error, contains('UTF-8'));
  });

  test('超过 5 MB 直接拒绝并提示', () {
    final outcome = DocumentImporter.importBytes(
      name: 'big.txt',
      bytes: List<int>.filled(DocumentImporter.maxBytes + 1, 0x61),
    );
    expect(outcome.ok, isFalse);
    expect(outcome.error, contains('文件过大'));
  });

  test('超过 12000 字截取并附截断提示', () {
    final text = '字' * 13000;
    final outcome = DocumentImporter.importBytes(
      name: 'long.txt',
      bytes: bytesOf(text),
    );
    expect(outcome.ok, isTrue);
    final doc = outcome.document!;
    expect(doc.truncated, isTrue);
    expect(doc.content.length, DocumentImporter.maxChars);
    expect(doc.originalLength, 13000);
    expect(doc.notice, contains('已截取前 12000 字'));
    expect(doc.notice, contains('13000'));
  });

  test('截断不把代理对（emoji）切一半', () {
    final text = '${'a' * (DocumentImporter.maxChars - 1)}😀${'b' * 100}';
    final outcome = DocumentImporter.importBytes(
      name: 'emoji.txt',
      bytes: bytesOf(text),
    );
    final doc = outcome.document!;
    expect(doc.truncated, isTrue);
    // 按字数口径截到 12000 字：11999 个 a + 完整 emoji（算 1 个字，占 2 码元）。
    expect(DocumentImporter.charCount(doc.content), DocumentImporter.maxChars);
    expect(doc.content.endsWith('😀'), isTrue);
    // 末尾是完整字符（不留下孤立高代理码元）。
    final last = doc.content.codeUnitAt(doc.content.length - 1);
    expect(last >= 0xD800 && last <= 0xDBFF, isFalse);
    expect(doc.notice, contains('已截取前 12000 字'));
    expect(doc.notice, contains('12100'));
  });

  test('字数口径 charCount：不含换行符，emoji / 代理对算 1 个字', () {
    expect(DocumentImporter.charCount('abc'), 3);
    expect(DocumentImporter.charCount('第一行\n第二行'), 6);
    expect(DocumentImporter.charCount('a\r\nb\rc'), 3);
    expect(DocumentImporter.charCount('😀a'), 2);
    expect(DocumentImporter.charCount(''), 0);
    // 截断提示与卡片/ chip 共用同一口径：含换行的长文按非换行字数计。
    final outcome = DocumentImporter.importBytes(
      name: 'lines.txt',
      bytes: bytesOf('${'字' * 11999}\n${'字' * 10}'),
    );
    final doc = outcome.document!;
    expect(doc.truncated, isTrue);
    expect(DocumentImporter.charCount(doc.content), 12000);
    expect(doc.originalLength, 12009);
    expect(doc.notice, contains('已截取前 12000 字'));
    expect(doc.notice, contains('原文共 12009 字'));
  });

  test('extensionOf 大小写与边界', () {
    expect(DocumentImporter.extensionOf('A.MD'), 'md');
    expect(DocumentImporter.extensionOf('a.tar.gz'), 'gz');
    expect(DocumentImporter.extensionOf('noext'), isNull);
    expect(DocumentImporter.extensionOf('trailing.'), isNull);
  });
}
