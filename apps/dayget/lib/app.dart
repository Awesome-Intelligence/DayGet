import 'dart:async';

import 'package:kit/kit.dart'
    show AppLanguage, AppSettings, ThemeStyle;
import 'package:kit/kit_ui.dart'
    show KitAppShell, ThemeOptions;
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
import 'pages/chat_page.dart';
import 'pages/home_page.dart';
import 'pages/settings_page.dart';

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
    this.storage,
    this.agentRuntime,
    this.documentPicker,
  });

  /// `'home'` / `'settings'` / `'chat'`（见 [appInitialRoute]）。
  final String initialRoute;

  /// 起始设置；测试可注入浅色/深色等。
  final AppSettings initialSettings;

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
    configured: widget.agentRuntime != null ||
        _apiKeyFromEnvironment.isNotEmpty,
  );
  late final ConversationController _chat = ConversationController(
    runtime: _runtime,
    store: _storage.chatMessages,
  );

  @override
  void initState() {
    super.initState();
    unawaited(_chat.load());
    unawaited(_consent.load());
  }

  @override
  void dispose() {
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
      initialRoute: widget.initialRoute,
      chat: _chat,
      consent: _consent,
      availability: _availability,
      documentPicker: widget.documentPicker,
    );
  }
}

/// 应用外壳 —— 主题/文案/语言/深浅/无障碍全部交给底座 [KitAppShell]：
/// 只用 `ThemeOptions` 选底座 iOS 26 风格与强调色，不自己拼 tokens 或 ThemeData。
///
/// 强调色深浅双色由 `ThemeOptions.accentColor` / `accentColorDark` 声明，
/// 底座按生效深浅自动选取；下游不再监听系统亮度或外观设置来手工换色。
class DayGetAppShell extends StatelessWidget {
  const DayGetAppShell({
    super.key,
    required this.title,
    required this.settings,
    this.initialRoute = appInitialRoute,
    this.chat,
    this.consent,
    this.availability,
    this.documentPicker,
  });

  final String title;

  /// 设置状态挂在 MaterialApp 之上（换深浅/语言要重建整棵主题树）。
  final ValueNotifier<AppSettings> settings;
  final String initialRoute;

  /// 对话页依赖（可空：仅外壳测试时可省略）。
  final ConversationController? chat;
  final AiConsentController? consent;
  final AiAvailabilityController? availability;
  final DocumentPicker? documentPicker;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppSettings>(
      valueListenable: settings,
      builder: (context, current, _) {
        return KitAppShell(
          title: title,
          settings: current,
          themeOptions: dayGetThemeOptions,
          home: _DayGetNavigator(
            settings: settings,
            initialRoute: initialRoute,
            chat: chat,
            consent: consent,
            availability: availability,
            documentPicker: documentPicker,
          ),
        );
      },
    );
  }
}

/// 页面导航：首页 `/`、设置页 `/settings`、对话页 `/chat`。
class _DayGetNavigator extends StatelessWidget {
  const _DayGetNavigator({
    required this.settings,
    required this.initialRoute,
    this.chat,
    this.consent,
    this.availability,
    this.documentPicker,
  });

  final ValueNotifier<AppSettings> settings;
  final String initialRoute;
  final ConversationController? chat;
  final AiConsentController? consent;
  final AiAvailabilityController? availability;
  final DocumentPicker? documentPicker;

  @override
  Widget build(BuildContext context) {
    final initial = switch (initialRoute) {
      'settings' => '/settings',
      'chat' => '/chat',
      _ => '/',
    };
    return Navigator(
      initialRoute: initial,
      onGenerateRoute: (routeSettings) => MaterialPageRoute<void>(
        settings: routeSettings,
        builder: (_) => switch (routeSettings.name) {
          '/settings' => SettingsPage(
            settings: settings,
            onSettingsChanged: (next) => settings.value = next,
          ),
          '/chat' when chat != null && consent != null && availability != null =>
            ChatPage(
              controller: chat!,
              consent: consent!,
              availability: availability!,
              documentPicker: documentPicker,
            ),
          _ => const HomePage(),
        },
      ),
    );
  }
}
