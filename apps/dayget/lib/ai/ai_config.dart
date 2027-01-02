import 'package:kit_agent/kit_agent.dart'
    show ModelProvider, ProviderPreset, defaultModelId, providerCatalog, providerPresetById;

/// DayGet 的 AI 配置：服务商以底座目录预设为单位（国际三家 + 国内五家 +
/// 自定义端点），协议/baseUrl/模型目录/控制台域名全部来自目录，不再本地硬编码。
///
/// 旧版配置只有 provider 字段：其 id 与目录预设 id 一致（anthropic/openai/
/// gemini），读回时自动对上预设，key 槽位与同意记录沿用同一 id，不丢。
class AiConfig {
  const AiConfig({
    this.presetId = 'anthropic',
    this.model = defaultModelId,
    this.baseUrl = '',
  });

  /// 目录预设 id（key 分槽与同意隔离都按它）。
  final String presetId;
  final String model;

  /// 自定义端点的 baseUrl（仅 custom-endpoint 预设使用；其余预设用目录端点）。
  final String baseUrl;

  ProviderPreset get preset =>
      providerPresetById(presetId) ?? providerCatalog.first;

  ModelProvider get provider => preset.protocol;

  String get providerLabel => preset.label;

  /// 实际生效端点：自定义端点用用户填的，其余用目录官方端点。
  String get effectiveBaseUrl =>
      preset.isCustomEndpoint ? baseUrl.trim() : preset.baseUrl;

  bool get isComplete =>
      model.trim().isNotEmpty &&
      (!preset.isCustomEndpoint || baseUrl.trim().isNotEmpty);

  AiConfig copyWith({String? presetId, String? model, String? baseUrl}) =>
      AiConfig(
        presetId: presetId ?? this.presetId,
        model: model ?? this.model,
        baseUrl: baseUrl ?? this.baseUrl,
      );

  Map<String, Object?> toJson() => {
    'preset': presetId,
    'provider': provider.id,
    'model': model,
    'baseUrl': baseUrl,
  };

  /// 读坏 / 未知预设回退默认（Anthropic），不崩。
  factory AiConfig.fromJson(Object? json) {
    if (json is! Map) return const AiConfig();
    var presetId = 'anthropic';
    final rawPreset = json['preset'];
    final rawProvider = json['provider'];
    if (rawPreset is String && providerPresetById(rawPreset) != null) {
      presetId = rawPreset;
    } else if (rawProvider is String &&
        providerPresetById(rawProvider) != null) {
      // 旧版只有 provider：id 与预设 id 一致时直接对上。
      presetId = rawProvider;
    }
    final preset = providerPresetById(presetId)!;
    final rawModel = json['model'];
    var model = rawModel is String ? rawModel.trim() : '';
    if (model.isEmpty) model = preset.defaultModel;
    final rawBaseUrl = json['baseUrl'];
    return AiConfig(
      presetId: presetId,
      model: model,
      baseUrl: rawBaseUrl is String ? rawBaseUrl.trim() : '',
    );
  }

  @override
  bool operator ==(Object other) =>
      other is AiConfig &&
      other.presetId == presetId &&
      other.model == model &&
      other.baseUrl == baseUrl;

  @override
  int get hashCode => Object.hash(presetId, model, baseUrl);

  @override
  String toString() => 'AiConfig($presetId, $model)';
}

/// 顶栏模型短名（**完整显示，不截断、不加省略号**）：
///
/// 1. 优先用已有配置里的显示名 [displayName]（底座模型目录的 `displayName`，
///    如 `GPT-5 mini` / `Claude Sonnet 5.5` / `MiniMax M4 高速版`），原样完整显示；
/// 2. 没有显示名（自定义 / 手填模型 id）时从 id 派生可读短名：
///    - 去掉服务商前缀：最后一个 `/` 及之前的路径段（`deepseek/deepseek-chat`
///      → `deepseek-chat`、`openrouter/anthropic/claude` → `claude`）；
///    - 去掉冗余后缀：末尾的日期戳（`-20250929` / `-2024-07-18` / `-04-17`）与
///      发布通道标记（`-latest` / `-preview` / `-experimental` / `-exp` /
///      `-beta` / `-alpha` / `-stable`），剥空则保留原段；
///    - 仍超过 [maxChars] 个码点时，先按 `-`/`_` 分段丢弃开头不含数字的
///      厂商/品牌段（`claude-sonnet-4-5` → `sonnet-4-5`，`MiniMax-M4-Highspeed`
///      → `M4-Highspeed`）；还超再丢末尾分段（`llama-3.3-70b-instruct-turbo`
///      → `3.3-70b-instruct`）。单段超长（无分隔符）不硬砍，原样返回。
///
/// 完整模型 id 仍保留在切换菜单项与无障碍标签里，不丢信息。
String shortModelLabel(
  String model, {
  String? displayName,
  int maxChars = 16,
}) {
  final trimmed = model.trim();
  if (trimmed.isEmpty) return '';
  final configured = displayName?.trim() ?? '';
  if (configured.isNotEmpty) return configured;
  var label = trimmed;
  final slash = label.lastIndexOf('/');
  if (slash >= 0 && slash < label.length - 1) {
    label = label.substring(slash + 1);
  }
  label = _stripModelSuffixes(label);
  // 超长时按分段收短：先丢开头的品牌/厂商段（不含数字的段），再丢末尾段。
  // 保底至少留一段能区分模型的正文。
  while (label.runes.length > maxChars) {
    final match = RegExp(r'^([^\-_]+)[\-_](.+)$').firstMatch(label);
    if (match == null) break;
    final head = match.group(1)!;
    if (RegExp(r'\d').hasMatch(head)) break;
    label = match.group(2)!;
  }
  while (label.runes.length > maxChars) {
    final match = RegExp(r'^(.+)[\-_]([^\-_]+)$').firstMatch(label);
    if (match == null) break;
    label = match.group(1)!;
  }
  return label;
}

final RegExp _modelDateSuffix = RegExp(
  r'[-_](\d{8}|\d{4}-\d{2}-\d{2}|\d{2}-\d{2})$',
);
final RegExp _modelMarkerSuffix = RegExp(
  r'[-_](latest|preview|experimental|exp|beta|alpha|stable)$',
  caseSensitive: false,
);
final RegExp _modelColonTagSuffix = RegExp(
  r':(latest|preview|experimental|exp|beta|alpha|stable|free)$',
  caseSensitive: false,
);

/// 反复剥掉末尾的日期戳、发布通道标记与 `:tag` 冗余标签；不会把整段剥空。
String _stripModelSuffixes(String label) {
  var current = label;
  while (true) {
    final next = current
        .replaceFirst(_modelDateSuffix, '')
        .replaceFirst(_modelMarkerSuffix, '')
        .replaceFirst(_modelColonTagSuffix, '');
    if (next == current || next.isEmpty) return current;
    current = next;
  }
}
