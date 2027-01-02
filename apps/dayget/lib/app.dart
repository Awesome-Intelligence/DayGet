import 'dart:async';
import 'dart:io' show Platform;

import 'package:kit/kit.dart'
    show
        AppLanguage,
        AppSettings,
        MemoryStorageBackend,
        StorageBackend,
        ThemeStyle,
        TtsQueueEngine,
        TtsService;
import 'package:kit/kit_ui.dart'
    show
        KitAdaptiveShell,
        KitNavDestination,
        KitShell,
        KitShellNavigation,
        KitSidebarBottomBar,
        KitSidebarController,
        KitSidebarProfile,
        KitSidebarSearch,
        KitSidebarSearchController,
        ThemeOptions;
import 'package:kit_agent/kit_agent.dart'
    show
        AgentMode,
        AgentRuntime,
        AiAvailabilityController,
        AiConsentController,
        createAgentRuntime;
import 'package:material_ui/material_ui.dart';

import 'ai/ai_config.dart';
import 'ai/ai_config_controller.dart';
import 'ai/ai_connection_tester.dart';
import 'ai/ai_key_store.dart';
import 'chat/conversation_controller.dart';
import 'chat/dayget_skill.dart';
import 'chat/dayget_storage.dart';
import 'chat/document_picker.dart';
import 'i18n/dayget_strings.dart';
import 'pages/annotation_list_page.dart';
import 'pages/chat_page.dart';
import 'pages/home_page.dart';
import 'pages/podcast_library_page.dart';
import 'pages/settings_page.dart';
import 'podcast/podcast_generation_controller.dart';
import 'podcast/podcast_library_controller.dart';
import 'podcast/podcast_progress_store.dart';
import 'podcast/podcast_storage.dart';
import 'shell/dayget_shell_scope.dart';
import 'widgets/history_sidebar.dart';

/// 当前版本号：构建时用 `--dart-define=APP_VERSION=x.y.z` 注入（与 pubspec
/// version 同步，单一来源）；未注入时回退当前发布版本。
const String appVersion = String.fromEnvironment(
  'APP_VERSION',
  defaultValue: '1.0.0',
);

/// 截图/验收用的小钩子：默认落首页；
/// `--dart-define=INITIAL_ROUTE=settings` 启动直达设置页，
/// `--dart-define=INITIAL_ROUTE=chat` 启动直达对话页。正式版可按需移除。
const String appInitialRoute = String.fromEnvironment(
  'INITIAL_ROUTE',
  defaultValue: 'home',
);

/// 云端模型 key 可由构建期 `--dart-define=ANTHROPIC_API_KEY=...` 注入（仅在设置页
/// 未保存 key 时兜底）；用户填写的 key 存平台安全存储。不写进仓库、不打印；
/// 没有 key 时 AI 入口仍展示但按「未配置」降级。
const String _apiKeyFromEnvironment = String.fromEnvironment(
  'ANTHROPIC_API_KEY',
  defaultValue: '',
);

/// 黑白灰品牌强调色（对应原 Mono 主题的 primary）：浅色用近黑、深色用近白。
const Color dayGetAccentLight = Color(0xFF111111);
const Color dayGetAccentDark = Color(0xFFF5F5F5);

/// 入口声明的主题选项：DayGet 只用底座 iOS 26 主题（`ThemeStyle.ios26`），
/// 其余底座风格全部关闭；其他开关（深色模式、品牌页脚等）保持底座默认。
///
/// 品牌黑白灰通过底座 `ThemeOptions.accentColor` / `accentColorDark` 双色声明
/// 合法表达（浅色近黑 / 深色近白，由底座按生效深浅自动选择，下游不再监听亮度），
/// 不自定义 tokens —— 主题门禁（`scripts/checks/layer_guard.py` 规则 4）强制。
const ThemeOptions dayGetThemeOptions = ThemeOptions(
  themeStyles: {ThemeStyle.ios26},
  accentColor: dayGetAccentLight,
  accentColorDark: dayGetAccentDark,
);

/// 播客 prompt 的 languageTag：英文走英文模板，其余按中文模板（底座 prompt
/// 契约只有 zh/en 两套模板，日文界面当前沿用中文模板，见报告遗留）。
String podcastLanguageTag(AppLanguage language) => switch (language) {
  AppLanguage.english => 'en',
  AppLanguage.japanese => 'ja',
  AppLanguage.system ||
  AppLanguage.chinese ||
  AppLanguage.traditionalChinese => 'zh-Hans',
};

/// DayGet 根组件：持有 AppSettings、存储、AI 同意门与对话控制器，
/// 交给 [DayGetAppShell] 定主题/文案/语言。
class DayGetApp extends StatefulWidget {
  const DayGetApp({
    super.key,
    this.initialRoute = appInitialRoute,
    this.initialSettings = const AppSettings(language: AppLanguage.chinese),
    this.themeOptions = dayGetThemeOptions,
    this.initialSidebarOpen = false,
    this.initialHistoryQuery = '',
    this.storage,
    this.agentRuntime,
    this.documentPicker,
    this.aiKeyStore,
    this.connectionTester,
    this.runtimeBuilder,
    this.ttsService,
    this.podcastTtsEngineBuilder,
  });

  /// `'home'` / `'settings'` / `'chat'`（见 [appInitialRoute]）。
  final String initialRoute;

  /// 起始设置；测试可注入浅色/深色等。
  final AppSettings initialSettings;

  /// 入口主题选项；默认 [dayGetThemeOptions]（只用底座 iOS 26 + 品牌双色强调）。
  /// 验收 / 截图可传其它底座合法开关（如 `iosPalette: IosPalette.mono`）。
  final ThemeOptions themeOptions;

  /// 启动时侧边栏是否已展开（截图 / 验收用小钩子；默认收起）。
  final bool initialSidebarOpen;

  /// 侧栏搜索框初始查询词（截图 / 验收用小钩子；默认空）。
  final String initialHistoryQuery;

  /// 持久化；null 用内存实现（测试/拿不到目录时）。
  final DayGetStorage? storage;

  /// 测试注入的假/替身运行时；null 按 `--dart-define` 创建真实运行时。
  final AgentRuntime? agentRuntime;

  /// 文件选择器；null 用平台通道实现（测试/截图可注入假实现）。
  final DocumentPicker? documentPicker;

  /// API Key 安全存储；null 用平台原生通道（iOS Keychain / Android Keystore）。
  final AiKeyStore? aiKeyStore;

  /// 连接测试器；null 用真实 HTTP 最小请求实现（测试注入 fake）。
  final AiConnectionTester? connectionTester;

  /// 按 AI 配置造运行时的测试注入点；null 用底座 `createAgentRuntime`。
  final AgentRuntime Function(AiConfig config, String apiKey)? runtimeBuilder;

  /// 系统朗读服务测试注入点；null 用底座 `MethodChannelTtsService`。
  final TtsService? ttsService;

  /// 播客级队列引擎测试注入点；null 用底座 `MethodChannelTtsQueueEngine`。
  final TtsQueueEngine Function()? podcastTtsEngineBuilder;

  @override
  State<DayGetApp> createState() => _DayGetAppState();
}

class _DayGetAppState extends State<DayGetApp> {
  late final ValueNotifier<AppSettings> _settings = ValueNotifier(
    widget.initialSettings,
  );
  late final DayGetStorage _storage = widget.storage ?? DayGetStorage.memory();
  late final StorageBackend _aiConfigStore =
      _storage.aiConfig ?? MemoryStorageBackend();
  /// Windows / Linux 没有原生 `dayget/secure_store` 通道：降级为仅本次会话
  /// 内存保存（不落盘、不明文写文件），设置页明示该限制。macOS 已接
  /// Keychain 通道（MainFlutterWindow.swift），与 iOS 同口径分槽。
  bool get _desktopKeyStoreFallback =>
      widget.aiKeyStore == null && (Platform.isWindows || Platform.isLinux);
  late final bool _desktopKeyNotice = _desktopKeyStoreFallback;
  late final AiKeyStore _aiKeyStore =
      widget.aiKeyStore ??
      (_desktopKeyStoreFallback
          ? MemoryAiKeyStore()
          : const MethodChannelAiKeyStore());
  late final AiConnectionTester _connectionTester =
      widget.connectionTester ?? const HttpAiConnectionTester();
  late final AiConfigController _aiConfig = AiConfigController(
    configBackend: _aiConfigStore,
    keyStorage: _aiKeyStore,
    connectionTester: _connectionTester,
  );
  /// 同意按服务商隔离：换服务商 = 换数据接收方，必须重新征求同意。
  /// 旧版泛称同意（`aiConsentGiven`）不迁移，用户会看到点明接收方的新文案再确认一次。
  AiConsentController _newConsent(String presetId) =>
      AiConsentController(
        read: _storage.aiConsent.read,
        write: _storage.aiConsent.write,
        consentKey: 'aiConsentGiven.$presetId',
      );
  late AiConsentController _consent = _newConsent(_aiConfig.config.presetId);
  // 必须与 [_consent] 在同一时刻（initState 同步段）取当前服务商：若留成
  // late 惰性初始化，等到 `_aiConfig.load()` 读出非默认服务商后才首次读取，
  // 会把「新服务商」当成旧值而跳过同意门与可用性控制器切换（旧同意门仍是
  // 默认服务商的槽位，非默认服务商持久化配置会一直显示未同意）。
  late String _consentProviderId;
  late AgentRuntime _runtime;
  late AiAvailabilityController _availability;
  late final ConversationController _chat;
  late final PodcastLibraryController _podcastLibrary;
  late final StorageTtsProgressStore _podcastProgressStore;
  late final PodcastGenerationController _podcastGeneration;
  String? _appliedSignature;

  /// 生效 key：设置页保存的优先，构建期 dart-define 兜底。
  String get _effectiveKey => _aiConfig.hasKey
      ? _aiConfig.apiKeyForRuntime
      : _apiKeyFromEnvironment;

  /// 是否已配置：注入了替身运行时，或「有 key 且模型非空」。
  bool get _isConfigured =>
      widget.agentRuntime != null ||
      (_effectiveKey.isNotEmpty && _aiConfig.config.model.trim().isNotEmpty);

  AgentRuntime _buildRuntime(AiConfig config, String apiKey) {
    final builder = widget.runtimeBuilder;
    if (builder != null) return builder(config, apiKey);
    return createAgentRuntime(
      AgentMode.local,
      apiKey: apiKey,
      provider: config.provider,
      baseUrl: config.effectiveBaseUrl.isEmpty ? null : config.effectiveBaseUrl,
    );
  }

  String _signature(AiConfig config, String key) =>
      '${config.presetId}|${config.effectiveBaseUrl}|${config.model}|$key';

  @override
  void initState() {
    super.initState();
    _runtime =
        widget.agentRuntime ?? _buildRuntime(_aiConfig.config, _effectiveKey);
    _appliedSignature = _signature(_aiConfig.config, _effectiveKey);
    _chat = ConversationController(
      runtime: _runtime,
      store: _storage.chatMessages,
      conversationsStore: _storage.conversations,
      skill: dayGetChatSkillWithModel(_aiConfig.config.model),
    );
    _consentProviderId = _aiConfig.config.presetId;
    _availability = AiAvailabilityController(
      consent: _consent,
      configured: _isConfigured,
    );
    _podcastProgressStore = StorageTtsProgressStore(
      _storage.podcastProgress ?? MemoryStorageBackend(),
    );
    _podcastLibrary = PodcastLibraryController(
      store: _storage.podcastLibrary ?? MemoryPodcastLibraryStore(),
      progressStore: _podcastProgressStore,
    );
    _podcastGeneration = PodcastGenerationController(
      runtime: _runtime,
      library: _podcastLibrary,
      model: _aiConfig.config.model,
      isAvailable: () => _availability.current.isAvailable,
    );
    _settings.addListener(_syncChatStrings);
    _syncChatStrings();
    _aiConfig.addListener(_onAiConfigChanged);
    unawaited(_chat.load());
    unawaited(_consent.load());
    unawaited(_aiConfig.load());
  }

  /// 设置页改了服务商 / 模型 / API Key：更新可用性状态并重建对话 runtime
  /// （不重启 app 生效；注入的替身运行时只换 skill 模型）。
  void _onAiConfigChanged() {
    if (_aiConfig.config.presetId != _consentProviderId) {
      // 接收方变了：换一副按新服务商隔离的同意门与可用性控制器，
      // 未对新服务商同意前 AI 不可用（设置页/对话页会看到未同意状态）。
      final oldConsent = _consent;
      final oldAvailability = _availability;
      _consentProviderId = _aiConfig.config.presetId;
      _consent = _newConsent(_aiConfig.config.presetId);
      _availability = AiAvailabilityController(
        consent: _consent,
        configured: _isConfigured,
      );
      unawaited(_consent.load());
      if (mounted) setState(() {});
      oldAvailability.dispose();
      oldConsent.dispose();
    }
    _availability.update(configured: _isConfigured);
    final config = _aiConfig.config;
    final key = _effectiveKey;
    final signature = _signature(config, key);
    if (signature == _appliedSignature) return;
    _appliedSignature = signature;
    final skill = dayGetChatSkillWithModel(config.model);
    if (widget.agentRuntime != null) {
      _chat.rebind(runtime: widget.agentRuntime!, skill: skill);
      _podcastGeneration.rebind(
        runtime: widget.agentRuntime!,
        model: config.model,
      );
      return;
    }
    _runtime = _buildRuntime(config, key);
    _chat.rebind(runtime: _runtime, skill: skill);
    _podcastGeneration.rebind(runtime: _runtime, model: config.model);
  }

  /// 控制器里的系统提示（错误 / 批问结果）跟随当前界面语言。
  void _syncChatStrings() {
    _chat.strings = DayGetStrings.forLanguage(_settings.value.language);
  }

  @override
  void dispose() {
    _settings.removeListener(_syncChatStrings);
    _aiConfig.removeListener(_onAiConfigChanged);
    _chat.dispose();
    _podcastGeneration.dispose();
    _podcastLibrary.dispose();
    _aiConfig.dispose();
    _availability.dispose();
    _consent.dispose();
    _settings.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DayGetAppShell(
      title: 'DayGet',
      settings: _settings,
      themeOptions: widget.themeOptions,
      initialSidebarOpen: widget.initialSidebarOpen,
      initialHistoryQuery: widget.initialHistoryQuery,
      initialRoute: widget.initialRoute,
      chat: _chat,
      consent: _consent,
      availability: _availability,
      aiConfig: _aiConfig,
      documentPicker: widget.documentPicker,
      ttsService: widget.ttsService,
      podcastTtsEngineBuilder: widget.podcastTtsEngineBuilder,
      podcastLibrary: _podcastLibrary,
      podcastGeneration: _podcastGeneration,
      desktopKeyStorageNotice: _desktopKeyNotice,
      storageMemoryNotice: !_storage.persistent,
    );
  }
}

/// 应用外壳 —— 统一入口 [KitShell]：主题/文案/语言 + 导航层（侧边栏 / 底栏）
/// 一次声明，底座内部组装；只用 `ThemeOptions` 选底座 iOS 26 风格与强调色，
/// 不自己拼 tokens 或 ThemeData。app 自有文案经 `KitShell.appStrings` 注入。
///
/// 强调色深浅双色由 `ThemeOptions.accentColor` / `accentColorDark` 声明，
/// 底座按生效深浅自动选取；下游不再监听系统亮度或外观设置来手工换色。
class DayGetAppShell extends StatelessWidget {
  const DayGetAppShell({
    super.key,
    required this.title,
    required this.settings,
    this.themeOptions = dayGetThemeOptions,
    this.initialSidebarOpen = false,
    this.initialHistoryQuery = '',
    this.initialRoute = appInitialRoute,
    this.chat,
    this.consent,
    this.availability,
    this.aiConfig,
    this.documentPicker,
    this.ttsService,
    this.podcastTtsEngineBuilder,
    this.podcastLibrary,
    this.podcastGeneration,
    this.desktopKeyStorageNotice = false,
    this.storageMemoryNotice = false,
  });

  final String title;

  /// 设置状态挂在 MaterialApp 之上（换深浅/语言要重建整棵主题树）。
  final ValueNotifier<AppSettings> settings;
  final ThemeOptions themeOptions;
  final bool initialSidebarOpen;
  final String initialHistoryQuery;
  final String initialRoute;

  /// 对话页依赖（可空：仅外壳测试时可省略）。
  final ConversationController? chat;
  final AiConsentController? consent;
  final AiAvailabilityController? availability;

  /// 设置页 AI 配置控制器（可空：仅外壳测试时可省略）。
  final AiConfigController? aiConfig;
  final DocumentPicker? documentPicker;
  final TtsService? ttsService;

  /// 播客级队列引擎测试注入点；null 用平台通道引擎。
  final TtsQueueEngine Function()? podcastTtsEngineBuilder;

  /// 播客库与生成控制器（可空：仅外壳测试时可省略）。
  final PodcastLibraryController? podcastLibrary;
  final PodcastGenerationController? podcastGeneration;

  /// 桌面端安全存储未接入（key 仅内存暂存）时在设置页展示提示。
  final bool desktopKeyStorageNotice;
  final bool storageMemoryNotice;

  @override
  Widget build(BuildContext context) {
    return _DayGetShell(
      settings: settings,
      title: title,
      themeOptions: themeOptions,
      initialSidebarOpen: initialSidebarOpen,
      initialHistoryQuery: initialHistoryQuery,
      initialRoute: initialRoute,
      chat: chat,
      consent: consent,
      availability: availability,
      aiConfig: aiConfig,
      documentPicker: documentPicker,
      ttsService: ttsService,
      podcastTtsEngineBuilder: podcastTtsEngineBuilder,
      podcastLibrary: podcastLibrary,
      podcastGeneration: podcastGeneration,
      desktopKeyStorageNotice: desktopKeyStorageNotice,
      storageMemoryNotice: storageMemoryNotice,
    );
  }
}

/// 导航外壳：统一入口 [KitShell]（宽屏常驻侧边栏 / 手机默认推挤式侧边栏）。
/// 侧边栏分组按 DayGet 现有业务页面注入：学习（对话、标注清单）、应用（设置），
/// 首页为初始分区；「导入」是对话页里的既有流程，放在侧栏底部栏右侧圆钮，
/// 点击先收起侧栏再切到对话页唤起选择器。
class _DayGetShell extends StatefulWidget {
  const _DayGetShell({
    required this.settings,
    required this.title,
    required this.themeOptions,
    required this.initialSidebarOpen,
    required this.initialHistoryQuery,
    required this.initialRoute,
    this.chat,
    this.consent,
    this.availability,
    this.documentPicker,
    this.aiConfig,
    this.ttsService,
    this.podcastTtsEngineBuilder,
    this.podcastLibrary,
    this.podcastGeneration,
    required this.desktopKeyStorageNotice,
    required this.storageMemoryNotice,
  });

  final ValueNotifier<AppSettings> settings;
  final String title;
  final ThemeOptions themeOptions;
  final bool initialSidebarOpen;
  final String initialHistoryQuery;
  final String initialRoute;
  final ConversationController? chat;
  final AiConsentController? consent;
  final AiAvailabilityController? availability;
  final AiConfigController? aiConfig;
  final DocumentPicker? documentPicker;
  final TtsService? ttsService;
  final TtsQueueEngine Function()? podcastTtsEngineBuilder;
  final PodcastLibraryController? podcastLibrary;
  final PodcastGenerationController? podcastGeneration;
  final bool desktopKeyStorageNotice;
  final bool storageMemoryNotice;

  @override
  State<_DayGetShell> createState() => _DayGetShellState();
}

class _DayGetShellState extends State<_DayGetShell> {
  late final KitSidebarController _sidebarController = KitSidebarController(
    initiallyOpen: widget.initialSidebarOpen,
  );
  final GlobalKey<ChatPageState> _chatKey = GlobalKey<ChatPageState>();
  final List<DayGetSection> _history = <DayGetSection>[];
  late final KitSidebarSearchController _searchController =
      KitSidebarSearchController();
  late DayGetSection _section = _initialSection;
  bool _collapsed = false;

  /// 对话页是否处于提问编辑态：编辑期间隐藏底部 tab（同一时刻只有一个输入区）。
  bool _chatEditing = false;

  DayGetSection get _initialSection => switch (widget.initialRoute) {
    'settings' => DayGetSection.settings,
    'chat' => DayGetSection.chat,
    _ => DayGetSection.home,
  };

  @override
  void initState() {
    super.initState();
    if (widget.initialHistoryQuery.isNotEmpty) {
      _searchController.setQuery(widget.initialHistoryQuery);
    }
  }

  @override
  void dispose() {
    _sidebarController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _select(DayGetSection next, {bool recordHistory = true}) {
    if (next == _section) return;
    if (_section == DayGetSection.chat && next != DayGetSection.chat) {
      // 离开对话页：停止朗读并退出提问编辑态（只影响瞬时状态，不动数据）。
      _chatKey.currentState?.leaveChatTransientState();
    }
    if (recordHistory) _history.add(_section);
    setState(() => _section = next);
  }

  void _back() {
    if (_history.isNotEmpty) {
      final previous = _history.removeLast();
      setState(() => _section = previous);
      return;
    }
    if (_section != DayGetSection.home) {
      setState(() => _section = DayGetSection.home);
    }
  }

  bool get _canGoBack => _history.isNotEmpty || _section != DayGetSection.home;

  void _jumpToAnnotation(String messageId, String annotationId) {
    _chatKey.currentState?.stopSpeaking();
    _select(DayGetSection.chat, recordHistory: false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _chatKey.currentState?.jumpToAnnotation(messageId, annotationId);
    });
  }

  /// 打开指定对话（首页最近对话 / 侧栏历史）：切过去并到对话页。
  void _openConversation(String id) {
    final chat = widget.chat;
    if (chat == null) return;
    _chatKey.currentState?.leaveChatTransientState();
    chat.switchConversation(id);
    _select(DayGetSection.chat);
  }

  /// 新建对话并切到对话页；[question] 非空时新对话里直接发出该问题。
  void _startNewConversation(String? question) {
    final chat = widget.chat;
    if (chat == null) return;
    _chatKey.currentState?.leaveChatTransientState();
    if (!chat.busy) chat.newConversation();
    _select(DayGetSection.chat);
    if (question == null || question.trim().isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _chatKey.currentState?.askPreset(question);
    });
  }

  /// 首页「播客」入口：推入播客库页（库 → 生成 / 详情都是路由栈内页面，
  /// 不再新增底栏 tab 或侧栏项，避免与现有导航重复）。
  void _openPodcast(BuildContext context) {
    final library = widget.podcastLibrary;
    final generation = widget.podcastGeneration;
    final availability = widget.availability;
    final consent = widget.consent;
    if (library == null ||
        generation == null ||
        availability == null ||
        consent == null) {
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PodcastLibraryPage(
          library: library,
          generation: generation,
          availability: availability,
          consent: consent,
          aiProviderName: widget.aiConfig?.config.providerLabel ?? 'AI',
          languageTag: podcastLanguageTag(widget.settings.value.language),
          onOpenSettings: () => _select(DayGetSection.settings),
          chat: widget.chat,
          progressStore: library.progressStore,
          engineBuilder: widget.podcastTtsEngineBuilder,
        ),
      ),
    );
  }

  /// 页头侧边栏按钮：窄屏推开/收起推挤式侧栏；宽屏切换常驻侧栏折叠。
  void _onSidebarButton() {
    final isWide =
        MediaQuery.sizeOf(context).width >= KitAdaptiveShell.defaultBreakpoint;
    if (isWide) {
      setState(() => _collapsed = !_collapsed);
    } else {
      _sidebarController.toggle();
    }
  }

  @override
  Widget build(BuildContext context) {
    final chat = widget.chat;
    final chatReady =
        chat != null && widget.consent != null && widget.availability != null;
    return ValueListenableBuilder<AppSettings>(
      valueListenable: widget.settings,
      builder: (context, current, _) {
        final s = DayGetStrings.forLanguage(current.language);
        return KitShell(
          title: widget.title,
          settings: current,
          themeOptions: widget.themeOptions,
          appStrings: DayGetStrings.forLanguage,
          navigation: KitShellNavigation(
            sidebarController: _sidebarController,
            collapsed: _collapsed,
            onCollapsedChanged: (value) => setState(() => _collapsed = value),
            // 提问编辑态隐藏底部 tab（含 iOS 26 悬浮胶囊形态），取消/提交后恢复。
            showBottomNavigation: !_chatEditing,
            selectedIndex: _section.index,
            onDestinationSelected: (index) =>
                _select(DayGetSection.values[index]),
            destinations: [
              KitNavDestination(
                label: s.navHome,
                icon: Icons.home_outlined,
                selectedIcon: Icons.home,
              ),
              KitNavDestination(
                label: s.navChat,
                icon: Icons.chat_bubble_outline,
                selectedIcon: Icons.chat_bubble,
                group: s.navGroupLearn,
              ),
              KitNavDestination(
                label: s.navAnnotations,
                icon: Icons.bookmarks_outlined,
                selectedIcon: Icons.bookmarks,
                group: s.navGroupLearn,
              ),
              KitNavDestination(
                label: s.navSettings,
                icon: Icons.settings_outlined,
                selectedIcon: Icons.settings,
                group: s.navGroupApp,
                // 设置是侧栏专属目的地：不进窄屏底部 tab（底部只留首页/对话/标注清单）；
                // 侧栏入口只保留「应用」分组这一项，底部圆钮的设置槽位去掉避免重复。
                showInBottomNavigation: false,
              ),
            ],
            sidebarHeader: const KitSidebarProfile(title: 'DayGet'),
            // 侧栏改对话历史主体（自定义槽位）：首页/对话/标注清单导航行移除，
            // 底部 tab 继续负责三页导航；新建 / 搜索 / 设置统一走底座侧栏底部栏
            // （KitSidebarBottomBar：设置圆钮 + 搜索胶囊 + 新建圆钮）；导入文件只留
            // 对话页输入框附件钮，不在侧栏放第二个入口。
            bottomBar: chat == null
                ? null
                : KitSidebarBottomBar(
                    settingsTooltip: s.navSettings,
                    newTooltip: s.newChatAction,
                    onSettings: () => _select(DayGetSection.settings),
                    onNew: () => _startNewConversation(null),
                    search: KitSidebarSearch(
                      controller: _searchController,
                      builder: (context, query) =>
                          HistorySidebarSearchResults(
                            controller: chat,
                            query: query,
                            onOpenConversation: (id) {
                              if (MediaQuery.sizeOf(context).width <
                                  KitAdaptiveShell.defaultBreakpoint) {
                                _sidebarController.close();
                              }
                              _openConversation(id);
                            },
                          ),
                    ),
                  ),
            sidebarContentBuilder: chat == null
                ? null
                : (context, collapsed) => HistorySidebar(
                    controller: chat,
                    collapsed: collapsed,
                    onNewConversation: () => _startNewConversation(null),
                    onOpenConversation: _openConversation,
                    onOpenSettings: () => _select(DayGetSection.settings),
                  ),
            body: DayGetShellScope(
              onOpenSidebar: _onSidebarButton,
              onSelect: _select,
              onBack: _back,
              canGoBack: _canGoBack,
              onJumpToAnnotation: _jumpToAnnotation,
              onOpenConversation: _openConversation,
              onNewConversation: _startNewConversation,
              onOpenPodcast: _openPodcast,
              child: IndexedStack(
                index: _section.index,
                children: [
                  HomePage(controller: chat),
                  if (chatReady)
                    ChatPage(
                      key: _chatKey,
                      controller: chat,
                      consent: widget.consent!,
                      availability: widget.availability!,
                      documentPicker: widget.documentPicker,
                      aiProviderName:
                          widget.aiConfig?.config.providerLabel ?? 'AI',
                      aiConfig: widget.aiConfig,
                      ttsService: widget.ttsService,
                      onEditingChanged: (editing) {
                        if (mounted && _chatEditing != editing) {
                          setState(() => _chatEditing = editing);
                        }
                      },
                    )
                  else
                    const SizedBox.shrink(),
                  if (chat != null)
                    AnnotationListPage(controller: chat)
                  else
                    const SizedBox.shrink(),
                  SettingsPage(
                    settings: widget.settings,
                    onSettingsChanged: (next) => widget.settings.value = next,
                    aiConfig: widget.aiConfig,
                    consent: widget.consent,
                    availability: widget.availability,
                    desktopKeyStorageNotice: widget.desktopKeyStorageNotice,
                    storageMemoryNotice: widget.storageMemoryNotice,
                    onDeleteAllData: widget.chat?.deleteAllData,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
