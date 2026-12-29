import 'package:kit/kit.dart' show AppLanguage, AppSettings, AppearanceMode;
import 'package:kit/kit_ui.dart'
    show
        AppSettingsRow,
        BrandFooter,
        Header,
        KitStringsScope,
        KitStringsExtra,
        SelectDialog,
        SettingsCard,
        SettingsSectionHeader,
        themedInsets;
import 'package:material_ui/material_ui.dart';

import '../app.dart' show appVersion;
import '../widgets/shell_controls.dart';

/// 空壳设置页：深浅模式 / 界面语言（底座 AppSettings）+ 品牌页脚 BrandFooter。
///
/// 复用 kit 的设置组件与文案；不挂「主题风格」选择器 —— DayGet 只用底座
/// iOS 26 主题（`dayGetThemeOptions` 只开放 `ThemeStyle.ios26`），黑白灰品牌感
/// 通过 `ThemeOptions.accentColor` 表达，不自定义主题 tokens。
class SettingsPage extends StatelessWidget {
  const SettingsPage({
    super.key,
    required this.settings,
    required this.onSettingsChanged,
  });

  final ValueNotifier<AppSettings> settings;
  final ValueChanged<AppSettings> onSettingsChanged;

  Future<void> _pickAppearance(
    BuildContext context,
    AppSettings current,
  ) async {
    final strings = KitStringsScope.of(context);
    final picked = await SelectDialog.show(
      context,
      title: strings.appearanceMode,
      options: [
        for (final mode in AppearanceMode.values)
          strings.appearanceModeName(mode),
      ],
      selectedIndex: AppearanceMode.values.indexOf(current.appearanceMode),
    );
    if (picked == null) return;
    onSettingsChanged(
      current.copyWith(appearanceMode: AppearanceMode.values[picked]),
    );
  }

  Future<void> _pickLanguage(BuildContext context, AppSettings current) async {
    final strings = KitStringsScope.of(context);
    final picked = await SelectDialog.show(
      context,
      title: strings.languageSetting,
      options: [
        for (final lang in AppLanguage.values) strings.languageName(lang),
      ],
      selectedIndex: AppLanguage.values.indexOf(current.language),
    );
    if (picked == null) return;
    onSettingsChanged(current.copyWith(language: AppLanguage.values[picked]));
  }

  @override
  Widget build(BuildContext context) {
    final sidebar = dayGetSidebarButton(context);
    final back = dayGetBackButton(
      context,
      onPopFallback: () => Navigator.of(context).maybePop(),
    );
    return ValueListenableBuilder<AppSettings>(
      valueListenable: settings,
      builder: (context, current, _) {
        final strings = KitStringsScope.of(context);
        return Scaffold(
          body: Column(
            children: [
              Header(
                title: strings.settings,
                leading1: sidebar ?? back,
                leading2: sidebar == null ? null : back,
              ),
              Expanded(
                child: ListView(
                  padding: themedInsets(
                    context,
                    const EdgeInsets.only(bottom: 24),
                  ),
                  children: [
                    SettingsSectionHeader(title: strings.appearance),
                    SettingsCard(
                      children: [
                        AppSettingsRow(
                          icon: Icons.dark_mode_outlined,
                          title: strings.appearanceMode,
                          subtitle: strings.appearanceModeName(
                            current.appearanceMode,
                          ),
                          onClick: () => _pickAppearance(context, current),
                        ),
                      ],
                    ),
                    SettingsSectionHeader(title: strings.language),
                    SettingsCard(
                      children: [
                        AppSettingsRow(
                          icon: Icons.language_outlined,
                          title: strings.languageSetting,
                          subtitle: strings.languageName(current.language),
                          onClick: () => _pickLanguage(context, current),
                        ),
                      ],
                    ),
                    SettingsSectionHeader(title: strings.about),
                    BrandFooter(
                      appName: 'DayGet',
                      appLogo: Image.asset(
                        'assets/logo/dayget-app-logo.png',
                        width: 56,
                        height: 56,
                        semanticLabel: 'DayGet',
                      ),
                      version: appVersion,
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
