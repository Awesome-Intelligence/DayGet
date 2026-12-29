import 'dart:async';

import 'package:kit/kit.dart' show AppLanguage, AppSettings, ThemeStyle;
import 'package:kit/kit_ui.dart'
    show
        KitAdaptiveShell,
        KitNavDestination,
        KitShell,
        KitShellNavigation,
        KitSidebarBottomBar,
        KitSidebarController,
        KitSidebarProfile,
        ThemeOptions;
import 'package:kit_agent/kit_agent.dart'
    show
        AgentMode,
        AgentRuntime,
        AiAvailabilityController,
        AiConsentController,
        createAgentRuntime;
import 'package:material_ui/material_ui.dart';

import 'chat/conversation_controller.dart';
import 'chat/dayget_storage.dart';
import 'chat/document_picker.dart';
import 'i18n/dayget_strings.dart';
import 'pages/annotation_list_page.dart';
import 'pages/chat_page.dart';
import 'pages/home_page.dart';
import 'pages/settings_page.dart';
import 'shell/dayget_shell_scope.dart';

/// 当前版本号（空壳期写常量；接 package_info_plus 之前它就是 App 版本）。
const String appVersion = '0.1.0';

/// 截图/验收用的小钩子：默认落首页；
/// `--dart-define=INITIAL_ROUTE=settings` 启动直达设置页，
/// `--dart-define=INITIAL_ROUTE=chat` 启动直达对话页。正式版可按需移除。
const String appInitialRoute = String.fromEnvironment(
  'INITIAL_ROUTE',
  defaultValue: 'home',
);

/// 云端模型 key 由构建期 `--dart-define=ANTHROPIC_API_KEY=...` 注入，
/// 不写进仓库、不落盘、不打印。没有 key 时 AI 入口仍展示但按「未配置」降级。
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

/// DayGet 根组件：持有 AppSettings、存储、AI 同意门与对话控制器，
/// 交给 [DayGetAppShell] 定主题/文案/语言。
class DayGetApp extends StatefulWidget {
  const DayGetApp({
    super.key,
    this.initialRoute = appInitialRoute,
    this.initialSettings = const AppSettings(language: AppLanguage.chinese),
    this.themeOptions = dayGetThemeOptions,
    this.initialSidebarOpen = false,
    this.storage,
    this.agentRuntime,
    this.documentPicker,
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

  /// 持久化；null 用内存实现（测试/拿不到目录时）。
  final DayGetStorage? storage;

  /// 测试注入的假/替身运行时；null 按 `--dart-define` 创建真实运行时。
  final AgentRuntime? agentRuntime;

  /// 文件选择器；null 用平台通道实现（测试/截图可注入假实现）。
  final DocumentPicker? documentPicker;

  @override
  State<DayGetApp> createState() => _DayGetAppState();
}

class _DayGetAppState extends State<DayGetApp> {
  late final ValueNotifier<AppSettings> _settings = ValueNotifier(
    widget.initialSettings,
  );
  late final DayGetStorage _storage = widget.storage ?? DayGetStorage.memory();
  late final AiConsentController _consent = AiConsentController(
    read: _storage.aiConsent.read,
    write: _storage.aiConsent.write,
  );
  late final AgentRuntime _runtime =
      widget.agentRuntime ??
      createAgentRuntime(AgentMode.local, apiKey: _apiKeyFromEnvironment);
  late final AiAvailabilityController _availability = AiAvailabilityController(
    consent: _consent,
    configured:
        widget.agentRuntime != null || _apiKeyFromEnvironment.isNotEmpty,
  );
  late final ConversationController _chat = ConversationController(
    runtime: _runtime,
    store: _storage.chatMessages,
  );

  @override
  void initState() {
    super.initState();
    _settings.addListener(_syncChatStrings);
    _syncChatStrings();
    unawaited(_chat.load());
    unawaited(_consent.load());
  }

  /// 控制器里的系统提示（错误 / 批问结果）跟随当前界面语言。
  void _syncChatStrings() {
    _chat.strings = DayGetStrings.forLanguage(_settings.value.language);
  }

  @override
  void dispose() {
    _settings.removeListener(_syncChatStrings);
    _chat.dispose();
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
      initialRoute: widget.initialRoute,
      chat: _chat,
      consent: _consent,
      availability: _availability,
      documentPicker: widget.documentPicker,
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
    this.initialRoute = appInitialRoute,
    this.chat,
    this.consent,
    this.availability,
    this.documentPicker,
  });

  final String title;

  /// 设置状态挂在 MaterialApp 之上（换深浅/语言要重建整棵主题树）。
  final ValueNotifier<AppSettings> settings;
  final ThemeOptions themeOptions;
  final bool initialSidebarOpen;
  final String initialRoute;

  /// 对话页依赖（可空：仅外壳测试时可省略）。
  final ConversationController? chat;
  final AiConsentController? consent;
  final AiAvailabilityController? availability;
  final DocumentPicker? documentPicker;

  @override
  Widget build(BuildContext context) {
    return _DayGetShell(
      settings: settings,
      title: title,
      themeOptions: themeOptions,
      initialSidebarOpen: initialSidebarOpen,
      initialRoute: initialRoute,
      chat: chat,
      consent: consent,
      availability: availability,
      documentPicker: documentPicker,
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
    required this.initialRoute,
    this.chat,
    this.consent,
    this.availability,
    this.documentPicker,
  });

  final ValueNotifier<AppSettings> settings;
  final String title;
  final ThemeOptions themeOptions;
  final bool initialSidebarOpen;
  final String initialRoute;
  final ConversationController? chat;
  final AiConsentController? consent;
  final AiAvailabilityController? availability;
  final DocumentPicker? documentPicker;

  @override
  State<_DayGetShell> createState() => _DayGetShellState();
}

class _DayGetShellState extends State<_DayGetShell> {
  late final KitSidebarController _sidebarController = KitSidebarController(
    initiallyOpen: widget.initialSidebarOpen,
  );
  final GlobalKey<ChatPageState> _chatKey = GlobalKey<ChatPageState>();
  final List<DayGetSection> _history = <DayGetSection>[];
  late DayGetSection _section = _initialSection;
  bool _collapsed = false;

  DayGetSection get _initialSection => switch (widget.initialRoute) {
    'settings' => DayGetSection.settings,
    'chat' => DayGetSection.chat,
    _ => DayGetSection.home,
  };

  @override
  void dispose() {
    _sidebarController.dispose();
    super.dispose();
  }

  void _select(DayGetSection next, {bool recordHistory = true}) {
    if (next == _section) return;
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
    _select(DayGetSection.chat, recordHistory: false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _chatKey.currentState?.jumpToAnnotation(messageId, annotationId);
    });
  }

  /// 侧栏「导入」：切到对话页并走对话页既有的文件选择/导入流程。
  void _openImport() {
    _select(DayGetSection.chat);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _chatKey.currentState?.importDocument();
    });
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
              ),
            ],
            sidebarHeader: const KitSidebarProfile(title: 'DayGet'),
            bottomBar: KitSidebarBottomBar(
              onSettings: () => _select(DayGetSection.settings),
              onNew: _openImport,
              newTooltip: s.navImport,
              newIcon: Icons.attach_file,
            ),
            body: DayGetShellScope(
              onOpenSidebar: _onSidebarButton,
              onSelect: _select,
              onBack: _back,
              canGoBack: _canGoBack,
              onJumpToAnnotation: _jumpToAnnotation,
              child: IndexedStack(
                index: _section.index,
                children: [
                  const HomePage(),
                  if (chatReady)
                    ChatPage(
                      key: _chatKey,
                      controller: chat,
                      consent: widget.consent!,
                      availability: widget.availability!,
                      documentPicker: widget.documentPicker,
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
