import 'package:material_ui/material_ui.dart';

/// DayGet 导航外壳的顶级分区（顺序即侧边栏 / 底栏目的地顺序）。
enum DayGetSection { home, chat, annotations, settings }

/// 向页面下发外壳动作（打开侧边栏、切换分区、返回、标注清单跳回原文、
/// 打开 / 新建对话）。
///
/// 页面单独渲染（没有外壳）时 `maybeOf` 返回 null，页面应退回流式导航。
class DayGetShellScope extends InheritedWidget {
  const DayGetShellScope({
    super.key,
    required this.onOpenSidebar,
    required this.onSelect,
    required this.onBack,
    required this.canGoBack,
    required this.onJumpToAnnotation,
    required this.onOpenConversation,
    required this.onNewConversation,
    required this.onOpenPodcast,
    required super.child,
  });

  /// 窄屏打开推挤式侧边栏；宽屏切换常驻侧边栏折叠/展开。
  final VoidCallback onOpenSidebar;

  /// 切换到某个顶级分区（侧边栏 / 底栏条目与页面内快捷入口共用）。
  final ValueChanged<DayGetSection> onSelect;

  /// 返回上一个访问的分区（无可返回时回首页）。
  final VoidCallback onBack;

  /// 当前是否存在可返回的历史 / 非首页分区。
  final bool canGoBack;

  /// 从标注清单点条目跳回对话原文并展开标注。
  final void Function(String messageId, String annotationId) onJumpToAnnotation;

  /// 打开指定对话并切到对话页（首页最近对话 / 侧栏历史共用）。
  final ValueChanged<String> onOpenConversation;

  /// 新建对话并切到对话页；[question] 非空时新对话里直接把该问题发给 AI
  /// （首页空态示例问题用）。
  final void Function(String? question) onNewConversation;

  /// 打开播客库（从首页入口进；用首页的 context 推路由）。
  final void Function(BuildContext context) onOpenPodcast;

  static DayGetShellScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DayGetShellScope>();

  @override
  bool updateShouldNotify(DayGetShellScope oldWidget) =>
      onOpenSidebar != oldWidget.onOpenSidebar ||
      onSelect != oldWidget.onSelect ||
      onBack != oldWidget.onBack ||
      canGoBack != oldWidget.canGoBack ||
      onJumpToAnnotation != oldWidget.onJumpToAnnotation ||
      onOpenConversation != oldWidget.onOpenConversation ||
      onNewConversation != oldWidget.onNewConversation ||
      onOpenPodcast != oldWidget.onOpenPodcast;
}
