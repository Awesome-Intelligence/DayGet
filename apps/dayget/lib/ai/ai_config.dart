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

/// 顶栏模型短名：去掉厂商前缀（最后一个 `/` 及之前的部分，如
/// `deepseek/deepseek-chat` → `deepseek-chat`）；超过 [maxChars] 个码点时
/// 截断并加省略号（界面 Text 还有一层 maxWidth + ellipsis 兜底）。
/// 完整模型名保留在菜单项与无障碍标签里，不丢信息。
String shortModelLabel(String model, {int maxChars = 10}) {
  var label = model.trim();
  final slash = label.lastIndexOf('/');
  if (slash >= 0 && slash < label.length - 1) {
    label = label.substring(slash + 1);
  }
  final runes = label.runes.toList();
  if (runes.length <= maxChars) return label;
  return '${String.fromCharCodes(runes.take(maxChars))}…';
}
