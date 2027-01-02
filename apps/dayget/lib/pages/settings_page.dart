import 'package:kit/kit.dart' show AppLanguage, AppSettings, AppearanceMode;
import 'package:kit/kit_ui.dart'
    show
        AiProviderSettingsPanel,
        AppSettingsRow,
        BrandFooter,
        ConfirmDialog,
        DeleteConfirmDialog,
        Header,
        KitStringsScope,
        KitStringsExtra,
        KitTheme,
        NoticeSeverity,
        SelectDialog,
        SettingsCard,
        SettingsSectionHeader,
        showAppNotice,
        themedInsets;
import 'package:kit_agent/kit_agent.dart'
    show AiAvailability, AiAvailabilityController, AiAvailabilityReason, AiConsentController;
import 'package:material_ui/material_ui.dart';

import '../ai/ai_config_controller.dart';
import '../app.dart' show appVersion;
import '../i18n/dayget_strings.dart';
import '../widgets/shell_controls.dart';

/// 设置页：AI 分组（状态 / 服务商 / 模型 / API Key / 连接测试 / 同意入口）+
/// 深浅模式 / 界面语言（底座 AppSettings）+ 品牌页脚 BrandFooter。
///
/// 复用 kit 的设置组件与文案；不挂「主题风格」选择器 —— DayGet 只用底座
/// iOS 26 主题（`dayGetThemeOptions` 只开放 `ThemeStyle.ios26`），黑白灰品牌感
/// 通过 `ThemeOptions.accentColor` 表达，不自定义主题 tokens。
class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.settings,
    required this.onSettingsChanged,
    this.aiConfig,
    this.consent,
    this.availability,
    this.desktopKeyStorageNotice = false,
    this.storageMemoryNotice = false,
    this.onDeleteAllData,
  });

  final ValueNotifier<AppSettings> settings;
  final ValueChanged<AppSettings> onSettingsChanged;

  /// AI 配置控制器（可空：仅外壳测试时可省略，省略时不渲染 AI 分组）。
  final AiConfigController? aiConfig;

  /// 底座 AI 同意门控制器。
  final AiConsentController? consent;

  /// 底座 AI 可用性控制器。
  final AiAvailabilityController? availability;

  /// 桌面端（macOS / Windows / Linux）安全存储未接入：明示 key 仅本次会话内存暂存。
  final bool desktopKeyStorageNotice;
  final bool storageMemoryNotice;

  /// 删除全部本地对话数据（消息+标注+列表）；null 时不渲染入口。
  final Future<void> Function()? onDeleteAllData;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  @override
  void initState() {
    super.initState();
    _attachListeners();
  }

  @override
  void didUpdateWidget(SettingsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.aiConfig != widget.aiConfig ||
        oldWidget.consent != widget.consent ||
        oldWidget.availability != widget.availability) {
      _detachListeners(oldWidget);
      _attachListeners();
    }
  }

  @override
  void dispose() {
    _detachListeners(widget);
    super.dispose();
  }

  void _attachListeners() {
    widget.aiConfig?.addListener(_onAiStateChanged);
    widget.consent?.addListener(_onAiStateChanged);
    widget.availability?.addListener(_onAiStateChanged);
  }

  void _detachListeners(SettingsPage target) {
    target.aiConfig?.removeListener(_onAiStateChanged);
    target.consent?.removeListener(_onAiStateChanged);
    target.availability?.removeListener(_onAiStateChanged);
  }

  void _onAiStateChanged() {
    if (mounted) setState(() {});
  }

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
    widget.onSettingsChanged(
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
    widget.onSettingsChanged(
      current.copyWith(language: AppLanguage.values[picked]),
    );
  }

  /// 清除 API Key 前二次确认（底座 DeleteConfirmDialog，与全仓删除确认一致）。
  Future<bool> _confirmClearKey(BuildContext context) async {
    final s = DayGetStrings.of(context);
    final ok = await DeleteConfirmDialog.show(
      context,
      title: s.aiClearKeyTitle,
      message: s.aiClearKeyMessage,
    );
    if (!ok || !context.mounted) return false;
    showAppNotice(
      context,
      message: s.aiKeyCleared,
      severity: NoticeSeverity.info,
    );
    return true;
  }

  Future<void> _toggleConsent(BuildContext context) async {
    final consent = widget.consent;
    if (consent == null) return;
    final s = DayGetStrings.of(context);
    final strings = KitStringsScope.of(context);
    final consented = consent.hasConsented;
    final ok = await ConfirmDialog.show(
      context,
      title: s.aiConsentDialogTitle,
      message: s.consentMessageFor(
        widget.aiConfig?.config.providerLabel ?? 'AI',
      ),
      confirmText: consented ? s.aiConsentRevoke : s.consentAgree,
      dismissText: strings.cancel,
      destructive: consented,
    );
    if (!context.mounted || !ok) return;
    if (consented) {
      consent.revoke();
    } else {
      consent.resolve(true);
    }
  }

  Future<void> _confirmDeleteAllData(BuildContext context) async {
    final s = DayGetStrings.of(context);
    final ok = await DeleteConfirmDialog.show(
      context,
      title: s.deleteAllData,
      message: s.deleteAllDataMessage,
    );
    if (!context.mounted || !ok) return;
    await widget.onDeleteAllData?.call();
    if (!context.mounted) return;
    showAppNotice(
      context,
      message: s.deleteAllDataDone,
      severity: NoticeSeverity.success,
    );
  }

  String _statusLabel(DayGetStrings s, AiAvailability availability) =>
      switch (availability.reason) {
        AiAvailabilityReason.available => s.aiStatusAvailable,
        AiAvailabilityReason.notConfigured => s.aiStatusNotConfigured,
        AiAvailabilityReason.consentRequired => s.aiStatusNotConsented,
        _ => s.aiStatusUnavailable,
      };

  String _statusDetail(
    BuildContext context,
    DayGetStrings s,
    AiAvailability availability,
  ) {
    final strings = KitStringsScope.of(context);
    return switch (availability.reason) {
      AiAvailabilityReason.available => s.aiStatusAvailableDetail,
      AiAvailabilityReason.notConfigured => s.aiStatusNotConfiguredDetail,
      AiAvailabilityReason.consentRequired => s.aiStatusNotConsentedDetail,
      _ => strings.aiUnavailableMessage(availability.reason),
    };
  }

  void _showStatusDetail(BuildContext context, AiAvailability availability) {
    final s = DayGetStrings.of(context);
    showAppNotice(
      context,
      message: _statusDetail(context, s, availability),
      severity: availability.isAvailable
          ? NoticeSeverity.success
          : NoticeSeverity.info,
    );
  }

  @override
  Widget build(BuildContext context) {
    // 设置页是侧栏「应用」分组直达的分区，页头只留返回箭头、不放侧栏入口：
    // - 两个入口并排易误触（连点返回可能误开侧栏），单入口 44pt 玻璃圆钮热区清晰；
    // - 设置仍可双路进入：首页右上角齿轮 + 侧栏底部「设置」行，侧栏在首页/对话/
    //   标注清单页都能打开，设置页不再需要重复入口。
    final back = dayGetBackButton(
      context,
      onPopFallback: () => Navigator.of(context).maybePop(),
    );
    return ValueListenableBuilder<AppSettings>(
      valueListenable: widget.settings,
      builder: (context, current, _) {
        final strings = KitStringsScope.of(context);
        final tokens = KitTheme.of(context);
        final s = DayGetStrings.of(context);
        final ai = widget.aiConfig;
        final consent = widget.consent;
        final availability = widget.availability;
        return Scaffold(
          body: Column(
            children: [
              Header(title: strings.settings, leading1: back),
              Expanded(
                child: Builder(
                  builder: (context) {
                    final avail = availability?.current;
                    return ListView(
                      // 底部留白含悬浮胶囊底栏占用高度（外壳注入），
                      // 最后一项可完整滚到胶囊上方。
                      padding: themedInsets(
                        context,
                        EdgeInsets.only(
                          bottom: 24 + MediaQuery.paddingOf(context).bottom,
                        ),
                      ),
                      children: [
                        if (ai != null && consent != null && avail != null) ...[
                          SettingsSectionHeader(title: s.aiSectionTitle),
                          SettingsCard(
                            children: [
                              AppSettingsRow(
                                key: const ValueKey('ai-status-row'),
                                icon: Icons.auto_awesome_outlined,
                                title: s.aiStatusTitle,
                                value: _statusLabel(s, avail),
                                showChevron: false,
                                onClick: () =>
                                    _showStatusDetail(context, avail),
                              ),
                              AppSettingsRow(
                                key: const ValueKey('ai-consent-row'),
                                icon: Icons.privacy_tip_outlined,
                                title: s.aiConsentRowTitle,
                                value: consent.hasConsented
                                    ? s.aiConsentGivenFor(
                                        ai.config.providerLabel,
                                      )
                                    : s.aiConsentNotGivenFor(
                                        ai.config.providerLabel,
                                      ),
                                onClick: () => _toggleConsent(context),
                              ),
                            ],
                          ),
                          // 服务商 / 模型 / 自定义端点 / API Key / 连接测试整段接
                          // 底座 AiProviderSettingsPanel（自定义模型入口开启）；
                          // DayGet 只保留上面的可用状态与同意门（consent 语义）。
                          AiProviderSettingsPanel(
                            controller: ai.providerController,
                            showHeader: false,
                            allowCustomModel: true,
                            customModelLabel: s.aiModelCustom,
                            customModelTitle: s.aiModelInputTitle,
                            customModelHint: s.aiModelHint,
                            confirmClearKey: () => _confirmClearKey(context),
                          ),
                          const SizedBox(height: 8),
                          if (!ai.isComplete)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    s.aiSetupGuideTitle,
                                    style: tokens.textTheme.titleSmall,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    s.aiSetupSteps,
                                    style: tokens.textTheme.bodySmall
                                        ?.copyWith(
                                          color: tokens
                                              .colorScheme
                                              .onSurfaceVariant,
                                        ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    s.aiKeySourceGuide(
                                      ai.config.providerLabel,
                                      ai.config.preset.consoleHost,
                                    ),
                                    style: tokens.textTheme.bodySmall
                                        ?.copyWith(
                                          color: tokens
                                              .colorScheme
                                              .onSurfaceVariant,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                          if (widget.storageMemoryNotice)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                              child: Text(
                                s.storageMemoryNotice,
                                style: tokens.textTheme.bodySmall?.copyWith(
                                  color: tokens.colorScheme.error,
                                ),
                              ),
                            ),
                          if (widget.desktopKeyStorageNotice)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                              child: Text(
                                s.aiDesktopStorageNotice,
                                style: tokens.textTheme.bodySmall?.copyWith(
                                  color: tokens.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                        ],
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
                              subtitle: strings.languageName(
                                current.language,
                              ),
                              onClick: () => _pickLanguage(context, current),
                            ),
                          ],
                        ),
                        if (widget.onDeleteAllData != null) ...[
                          SettingsSectionHeader(title: s.deleteAllData),
                          SettingsCard(
                            children: [
                              AppSettingsRow(
                                key: const ValueKey('delete-all-data-row'),
                                icon: Icons.delete_outline,
                                title: s.deleteAllData,
                                titleColor: tokens.colorScheme.error,
                                showChevron: false,
                                onClick: () => _confirmDeleteAllData(context),
                              ),
                              AppSettingsRow(
                                key: const ValueKey('privacy-policy-row'),
                                icon: Icons.privacy_tip_outlined,
                                title: s.privacyPolicy,
                                value: s.privacyPolicyPending,
                                showChevron: false,
                                onClick: () {},
                              ),
                            ],
                          ),
                        ],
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
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
