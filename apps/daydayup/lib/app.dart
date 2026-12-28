import 'package:kit/kit.dart'
    show AppLanguage, AppSettings, AppearanceMode;
import 'package:kit/kit_ui.dart'
    show
        KitStrings,
        KitStringsScope,
        KitTheme,
        appSupportedLocales,
        kitThemeData;
import 'package:material_ui/material_ui.dart';

import 'pages/home_page.dart';
import 'pages/settings_page.dart';
import 'theme/mono_theme.dart';

/// 当前版本号（空壳期写常量；接 package_info_plus 之前它就是 App 版本）。
const String appVersion = '0.1.0';

/// 空壳期截图/验收用的小钩子：默认落首页；
/// `--dart-define=INITIAL_ROUTE=settings` 启动直达设置页。正式版可按需移除。
const String appInitialRoute = String.fromEnvironment(
  'INITIAL_ROUTE',
  defaultValue: 'home',
);

/// DayDayUp 根组件：持有 AppSettings，交给 [DayDayUpAppShell] 定主题/文案/语言。
class DayDayUpApp extends StatefulWidget {
  const DayDayUpApp({
    super.key,
    this.initialRoute = appInitialRoute,
    this.initialSettings = const AppSettings(language: AppLanguage.chinese),
  });

  /// `'home'` 或 `'settings'`（见 [appInitialRoute]）。
  final String initialRoute;

  /// 起始设置；测试可注入浅色/深色等。
  final AppSettings initialSettings;

  @override
  State<DayDayUpApp> createState() => _DayDayUpAppState();
}

class _DayDayUpAppState extends State<DayDayUpApp> {
  late final ValueNotifier<AppSettings> _settings = ValueNotifier(
    widget.initialSettings,
  );

  @override
  void dispose() {
    _settings.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DayDayUpAppShell(
      title: 'DayDayUp',
      settings: _settings,
      initialRoute: widget.initialRoute,
    );
  }
}

/// 应用外壳 —— 照 apps/demo 的 Ios26AppShell 砍到最小：
/// MaterialApp + kit 的 tokens/KitTheme/KitStringsScope，不挂任何背景质感层。
class DayDayUpAppShell extends StatelessWidget {
  const DayDayUpAppShell({
    super.key,
    required this.title,
    required this.settings,
    this.initialRoute = appInitialRoute,
  });

  final String title;

  /// 设置状态挂在 MaterialApp 之上（换深浅/语言要重建整棵树）。
  final ValueNotifier<AppSettings> settings;
  final String initialRoute;

  Widget _inject(BuildContext context, Widget? child) {
    // Theme 已按 themeMode 定好，反查实际生效的深浅（跟随系统时不用自己监听）。
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final mq = MediaQuery.maybeOf(context);
    final highContrast = mq?.highContrast ?? false;
    final tokens = dayDayUpMonoTokens(isDark, highContrast: highContrast);
    final current = settings.value;
    final effectiveLanguage = current.language == AppLanguage.system
        ? AppLanguage.fromLocale(Localizations.localeOf(context))
        : current.language;
    final content = child ?? const SizedBox.shrink();
    return Theme(
      data: kitThemeData(tokens),
      child: KitTheme(
        tokens: tokens,
        reducedMotion:
            current.reducedMotion ||
            (mq?.disableAnimations ?? false) ||
            (mq?.reduceMotion ?? false),
        reduceTransparency: highContrast,
        child: KitStringsScope(
          strings: KitStrings.forLanguage(effectiveLanguage),
          child: content,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppSettings>(
      valueListenable: settings,
      builder: (context, current, _) => MaterialApp(
        title: title,
        debugShowCheckedModeBanner: false,
        theme: kitThemeData(dayDayUpMonoTokens(false)),
        darkTheme: kitThemeData(dayDayUpMonoTokens(true)),
        themeMode: _themeModeOf(current.appearanceMode),
        locale: _localeOf(current.language),
        supportedLocales: appSupportedLocales,
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        initialRoute: initialRoute == 'settings' ? '/settings' : '/',
        routes: {
          '/': (_) => const HomePage(),
          '/settings': (_) => SettingsPage(
            settings: settings,
            onSettingsChanged: (next) => settings.value = next,
          ),
        },
        builder: _inject,
      ),
    );
  }
}

ThemeMode _themeModeOf(AppearanceMode mode) => switch (mode) {
  AppearanceMode.system => ThemeMode.system,
  AppearanceMode.light => ThemeMode.light,
  AppearanceMode.dark => ThemeMode.dark,
};

Locale? _localeOf(AppLanguage language) => switch (language) {
  AppLanguage.system => null,
  AppLanguage.chinese => const Locale('zh'),
  AppLanguage.traditionalChinese => Locale.fromSubtags(
    languageCode: 'zh',
    scriptCode: 'Hant',
  ),
  AppLanguage.english => const Locale('en'),
  AppLanguage.japanese => const Locale('ja'),
};
