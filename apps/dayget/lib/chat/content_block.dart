/// AI 回答结构化后的块类型。
///
/// V1 表格降级为纯文本块（仍可标注），代码块按纯文本展示/标注。
enum BlockType { heading, paragraph, listItem, code, table }

/// 行内样式类型（只影响渲染，不改变 `plainText` 坐标）。
enum InlineStyle { bold, italic, code, strikethrough, link }

/// `plainText` 坐标系里的行内样式区间 `[start, end)`。
class InlineStyleRange {
  const InlineStyleRange({
    required this.start,
    required this.end,
    required this.style,
  });

  final int start;
  final int end;
  final InlineStyle style;

  Map<String, Object?> toJson() => {
        'start': start,
        'end': end,
        'style': style.name,
      };

  static InlineStyleRange? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final start = raw['start'];
    final end = raw['end'];
    final styleName = raw['style'];
    if (start is! int || end is! int) return null;
    final style =
        InlineStyle.values.where((s) => s.name == styleName).firstOrNull;
    if (style == null || start < 0 || end <= start) return null;
    return InlineStyleRange(start: start, end: end, style: style);
  }
}

/// 回答里的一个内容块：`id` 作为标注锚定的一级键，渲染与标注共用
/// [plainText] 坐标系。
class ContentBlock {
  const ContentBlock({
    required this.id,
    required this.type,
    required this.plainText,
    this.inlineStyles = const <InlineStyleRange>[],
    this.marker,
  });

  final String id;
  final BlockType type;
  final String plainText;
  final List<InlineStyleRange> inlineStyles;

  /// 列表项前缀（`• ` 或 `1. `）；旧块模型数据里没有，缺失时按 `• ` 补。
  final String? marker;

  Map<String, Object?> toJson() => {
        'id': id,
        'type': type.name,
        'plainText': plainText,
        'inlineStyles': [for (final s in inlineStyles) s.toJson()],
        if (marker != null) 'marker': marker,
      };

  static ContentBlock? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final typeName = raw['type'];
    final plainText = raw['plainText'];
    if (id is! String || plainText is! String) return null;
    final type =
        BlockType.values.where((t) => t.name == typeName).firstOrNull ??
            BlockType.paragraph;
    final rawStyles = raw['inlineStyles'];
    final styles = <InlineStyleRange>[];
    if (rawStyles is List) {
      for (final item in rawStyles) {
        final parsed = InlineStyleRange.fromJson(item);
        if (parsed != null &&
            parsed.start >= 0 &&
            parsed.end <= plainText.length) {
          styles.add(parsed);
        }
      }
    }
    final marker = raw['marker'];
    return ContentBlock(
      id: id,
      type: type,
      plainText: plainText,
      inlineStyles: List.unmodifiable(styles),
      marker: marker is String && marker.isNotEmpty ? marker : null,
    );
  }
}
