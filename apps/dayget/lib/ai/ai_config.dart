import 'package:kit_agent/kit_agent.dart' show ModelProvider, defaultModelId;

/// DayGet 设置页可选的服务商：只用底座 `createAgentRuntime` 里「一份 API Key +
/// 默认端点」就能跑通的那几个（Anthropic / OpenAI / Gemini）。
///
/// Bedrock 需要 region + accessKeyId + secretAccessKey 三项额外凭据，
/// OpenAI 兼容端点需要显式 baseUrl —— 两者底座公开接口支持，但 DayGet 设置页
/// 暂未暴露这些输入框（已登记底座诉求 / 后续可加），不造假选项。
const List<ModelProvider> supportedAiProviders = [
  ModelProvider.anthropic,
  ModelProvider.openAi,
  ModelProvider.gemini,
];

/// 服务商显示名（品牌名，不随语言翻译）。
const Map<ModelProvider, String> aiProviderLabels = {
  ModelProvider.anthropic: 'Anthropic',
  ModelProvider.openAi: 'OpenAI',
  ModelProvider.gemini: 'Google Gemini',
};

/// Anthropic 的常用模型预设：底座 `defaultModelId` 打头，其余为同一模型族的
/// 可选档位；底座的 `SkillDefinition.model` 接受任意模型名，所以还保留
/// 「自定义…」入口让用户填其它模型 ID。
const List<String> anthropicModelOptions = [
  defaultModelId,
  'claude-sonnet-5-5',
  'claude-haiku-5-5',
  'claude-fable-5-2',
];

/// 每个服务商切换时的默认模型：底座给了默认值就用它（Anthropic），
/// 没给默认值的（OpenAI / Gemini）留空让用户显式选择，不猜。
String defaultAiModelFor(ModelProvider provider) =>
    provider == ModelProvider.anthropic ? (provider.defaultModel ?? defaultModelId) : '';

/// 非敏感 AI 配置（服务商 + 模型）：落 `ai-config.json`（普通文件，不含密钥）。
class AiConfig {
  const AiConfig({
    this.provider = ModelProvider.anthropic,
    this.model = defaultModelId,
  });

  final ModelProvider provider;
  final String model;

  AiConfig copyWith({ModelProvider? provider, String? model}) => AiConfig(
    provider: provider ?? this.provider,
    model: model ?? this.model,
  );

  Map<String, Object?> toJson() => {
    'provider': provider.id,
    'model': model,
  };

  /// 读坏 / 未知服务商回退默认（Anthropic + 底座默认模型），不崩。
  factory AiConfig.fromJson(Object? json) {
    if (json is! Map) return const AiConfig();
    var provider = ModelProvider.anthropic;
    final rawProvider = json['provider'];
    if (rawProvider is String && rawProvider.trim().isNotEmpty) {
      try {
        provider = ModelProvider.fromId(rawProvider);
      } catch (_) {
        provider = ModelProvider.anthropic;
      }
    }
    if (!supportedAiProviders.contains(provider)) {
      provider = ModelProvider.anthropic;
    }
    final rawModel = json['model'];
    var model = rawModel is String ? rawModel.trim() : '';
    if (model.isEmpty && provider == ModelProvider.anthropic) {
      model = defaultAiModelFor(provider);
    }
    return AiConfig(provider: provider, model: model);
  }

  @override
  bool operator ==(Object other) =>
      other is AiConfig && other.provider == provider && other.model == model;

  @override
  int get hashCode => Object.hash(provider, model);

  @override
  String toString() => 'AiConfig(${provider.id}, $model)';
}
