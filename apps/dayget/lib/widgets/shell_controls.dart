import 'package:kit/kit_ui.dart'
    show KitIconButton, KitSidebarButton, KitStringsScope, KitTheme;
import 'package:material_ui/material_ui.dart';

import '../shell/dayget_shell_scope.dart';

/// 页头侧边栏入口：统一入口底座提供的 [KitSidebarButton]（对齐 Trace
/// `SidebarLeadingButton`）：手机宽度推开 / 收起推挤式侧边栏，宽屏切换常驻侧栏折叠。
///
/// 页面单独渲染（没有 [DayGetShellScope]）时不显示入口。
Widget? dayGetSidebarButton(BuildContext context) {
  final shell = DayGetShellScope.maybeOf(context);
  if (shell == null) return null;
  return const KitSidebarButton(key: ValueKey('dayget_sidebar_button'));
}

/// 页头返回按钮：外壳内有历史（或不在首页）时回上一分区；
/// 独立渲染时退回流式 `maybePop`。统一走底座 [KitIconButton]（44pt 热区 +
/// tooltip/无障碍 + 主题图标；替代 raw `IconButton`）。
Widget? dayGetBackButton(
  BuildContext context, {
  required VoidCallback onPopFallback,
}) {
  final shell = DayGetShellScope.maybeOf(context);
  final strings = KitStringsScope.of(context);
  final tokens = KitTheme.of(context);
  if (shell == null) {
    return KitIconButton(
      onPressed: onPopFallback,
      icon: Icons.arrow_back,
      tooltip: strings.back,
      color: tokens.colorScheme.onSurface,
    );
  }
  if (!shell.canGoBack) return null;
  return KitIconButton(
    onPressed: shell.onBack,
    icon: Icons.arrow_back,
    tooltip: strings.back,
    color: tokens.colorScheme.onSurface,
  );
}
