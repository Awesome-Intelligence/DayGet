import 'package:kit/kit_ui.dart' show KitStringsScope, themedIcon;
import 'package:material_ui/material_ui.dart';

import '../i18n/dayget_strings.dart';
import '../shell/dayget_shell_scope.dart';

/// 页头侧边栏入口：手机宽度推开推挤式侧边栏，宽屏切换常驻侧栏折叠。
///
/// 页面单独渲染（没有 [DayGetShellScope]）时不显示入口。
Widget? dayGetSidebarButton(BuildContext context) {
  final shell = DayGetShellScope.maybeOf(context);
  if (shell == null) return null;
  final s = DayGetStrings.of(context);
  return IconButton(
    key: const ValueKey('dayget_sidebar_button'),
    onPressed: shell.onOpenSidebar,
    icon: Icon(themedIcon(context, Icons.view_sidebar_outlined)),
    tooltip: s.sidebarTooltip,
  );
}

/// 页头返回按钮：外壳内有历史（或不在首页）时回上一分区；
/// 独立渲染时退回流式 `maybePop`。
Widget? dayGetBackButton(
  BuildContext context, {
  required VoidCallback onPopFallback,
}) {
  final shell = DayGetShellScope.maybeOf(context);
  final strings = KitStringsScope.of(context);
  if (shell == null) {
    return IconButton(
      onPressed: onPopFallback,
      icon: Icon(themedIcon(context, Icons.arrow_back)),
      tooltip: strings.back,
    );
  }
  if (!shell.canGoBack) return null;
  return IconButton(
    onPressed: shell.onBack,
    icon: Icon(themedIcon(context, Icons.arrow_back)),
    tooltip: strings.back,
  );
}
