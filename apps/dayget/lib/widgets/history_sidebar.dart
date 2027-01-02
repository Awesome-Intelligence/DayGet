import 'dart:async';

import 'package:kit/kit_ui.dart'
    show
        DeleteConfirmDialog,
        InputDialog,
        KitIconButton,
        KitShellScope,
        KitStringsScope,
        KitTheme,
        SimpleMenuAnchor,
        SimpleMenuItem,
        themedIcon,
        themedInsets;
import 'package:material_ui/material_ui.dart';

import '../chat/conversation_controller.dart';
import '../i18n/dayget_strings.dart';
import 'conversation_time.dart';

/// 侧边栏主体：对话历史。
///
/// 结构（自上而下）：历史列表（置顶优先、其余按更新时间新 → 旧；当前对话
/// 高亮；每行右侧菜单：置顶/取消置顶、重命名、删除需确认）。新建对话 / 设置 /
/// 搜索统一由底座 [KitSidebarBottomBar]（设置圆钮 + 搜索胶囊 + 新建圆钮）承载，
/// 接入在 app.dart 的 `KitShell.navigation.bottomBar`；导入文件入口只保留对话页
/// 输入框附件钮，侧栏不再有导入行/图标。
///
/// 窄屏推挤式侧栏里点任一条目（对话 / 新建 / 设置）先收起侧栏再执行；
/// 宽屏常驻侧栏不折叠。`collapsed == true`（宽屏折叠成 72pt 窄 Rail）时
/// 只渲染紧凑图标列（新建 + 设置）。
class HistorySidebar extends StatefulWidget {
  const HistorySidebar({
    super.key,
    required this.controller,
    required this.onNewConversation,
    required this.onOpenConversation,
    required this.onOpenSettings,
    this.collapsed = false,
  });

  final ConversationController controller;
  final VoidCallback onNewConversation;
  final ValueChanged<String> onOpenConversation;
  final VoidCallback onOpenSettings;

  /// 宽屏折叠成窄 Rail（由 KitSidebar.contentBuilder 传入）。
  final bool collapsed;

  @override
  State<HistorySidebar> createState() => _HistorySidebarState();
}

class _HistorySidebarState extends State<HistorySidebar> {
  /// 窄屏推挤/抽屉态先把侧栏收起来再切换；宽屏常驻侧栏保持展开。
  void _closeNarrowSidebar(BuildContext context) {
    final scope = KitShellScope.maybeOf(context);
    if (scope != null && !scope.isWide) scope.closeSidebar();
  }

  void _openConversation(BuildContext context, String id) {
    _closeNarrowSidebar(context);
    widget.onOpenConversation(id);
  }

  void _newConversation(BuildContext context) {
    _closeNarrowSidebar(context);
    widget.onNewConversation();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.collapsed) return _buildRail(context);
    final s = DayGetStrings.of(context);
    final tokens = KitTheme.of(context);
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final items = widget.controller.searchConversations('');
        if (items.isEmpty) {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
            child: Text(
              s.sidebarNoConversations,
              textAlign: TextAlign.center,
              style: tokens.textTheme.bodyMedium?.copyWith(
                color: tokens.colorScheme.onSurfaceVariant,
              ),
            ),
          );
        }
        // 置顶与选中用两套视觉语言：置顶 = 独立「置顶」分区标题 + 中性
        // 图钉；当前选中 = 行背景高亮 + 标题强调色加粗。两者同时成立
        // （置顶且正打开）时既在置顶分区里、又有选中底色，一眼能分清。
        return _HistoryList(
          controller: widget.controller,
          items: items,
          onTap: (id) => _openConversation(context, id),
        );
      },
    );
  }

  /// 宽屏折叠成窄 Rail：只留图标（新建对话 + 设置；导入入口不在侧栏）。
  Widget _buildRail(BuildContext context) {
    final s = DayGetStrings.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        children: [
          KitIconButton(
            key: const ValueKey('sidebar-new-conversation'),
            icon: Icons.edit_outlined,
            tooltip: s.newChatAction,
            onPressed: () => _newConversation(context),
          ),
          KitIconButton(
            key: const ValueKey('sidebar-settings-row'),
            icon: Icons.settings_outlined,
            tooltip: s.navSettings,
            onPressed: widget.onOpenSettings,
          ),
        ],
      ),
    );
  }
}

/// 全屏搜索页结果（由 `KitSidebarSearch.builder` 注入）：按标题 / 正文过滤历史。
///
/// 与侧栏主体共用同一套行与置顶/最近分区；点条目先关闭搜索页再打开对话。
class HistorySidebarSearchResults extends StatelessWidget {
  const HistorySidebarSearchResults({
    super.key,
    required this.controller,
    required this.query,
    required this.onOpenConversation,
  });

  final ConversationController controller;
  final String query;
  final ValueChanged<String> onOpenConversation;

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    final s = DayGetStrings.of(context);
    final strings = KitStringsScope.of(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final items = controller.searchConversations(query);
        if (items.isEmpty) {
          return Padding(
            padding: themedInsets(context, const EdgeInsets.all(24)),
            child: Text(
              query.trim().isEmpty ? s.sidebarNoConversations : strings.noResultsFound,
              key: const ValueKey('sidebar-search-empty'),
              textAlign: TextAlign.center,
              style: tokens.textTheme.bodyMedium?.copyWith(
                color: tokens.colorScheme.onSurfaceVariant,
              ),
            ),
          );
        }
        return _HistoryList(
          controller: controller,
          items: items,
          onTap: (id) {
            Navigator.of(context).maybePop();
            onOpenConversation(id);
          },
        );
      },
    );
  }
}

/// 历史列表主体（侧栏与搜索页共用）：置顶 / 最近分区 + 每行操作菜单。
class _HistoryList extends StatelessWidget {
  const _HistoryList({
    required this.controller,
    required this.items,
    required this.onTap,
  });

  final ConversationController controller;
  final List<ConversationMeta> items;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    final s = DayGetStrings.of(context);
    final pinned = [
      for (final item in items)
        if (item.pinned) item,
    ];
    final recent = [
      for (final item in items)
        if (!item.pinned) item,
    ];
    final hasSections = pinned.isNotEmpty && recent.isNotEmpty;
    Widget row(ConversationMeta item) => _HistoryRow(
      key: ValueKey('sidebar-conversation-${item.id}'),
      conversation: item,
      selected: item.id == controller.currentConversationId,
      onTap: () => onTap(item.id),
      onAction: (index) {
        switch (index) {
          case 0:
            controller.setPinned(item.id, !item.pinned);
          case 1:
            unawaited(renameConversationDialog(context, controller, item));
          case 2:
            unawaited(deleteConversationDialog(context, controller, item));
        }
      },
    );
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      children: [
        if (pinned.isNotEmpty) ...[
          _SidebarSectionLabel(
            key: const ValueKey('sidebar-pinned-header'),
            text: s.pinnedSectionTitle,
          ),
          for (final item in pinned) row(item),
        ],
        if (hasSections) const SizedBox(height: 8),
        if (recent.isNotEmpty) ...[
          if (hasSections)
            _SidebarSectionLabel(
              key: const ValueKey('sidebar-recent-header'),
              text: s.recentSectionTitle,
            ),
          for (final item in recent) row(item),
        ],
      ],
    );
  }
}

/// 重命名对话弹窗（侧栏与搜索页共用）。
Future<void> renameConversationDialog(
  BuildContext context,
  ConversationController controller,
  ConversationMeta conversation,
) async {
  final s = DayGetStrings.of(context);
  final next = await InputDialog.show(
    context,
    title: s.renameConversation,
    initialValue: conversation.title,
    confirmText: s.renameConversation,
  );
  if (next == null) return;
  controller.renameConversation(conversation.id, next);
}

/// 删除对话二次确认（底座 DeleteConfirmDialog，全仓口径一致）。
Future<void> deleteConversationDialog(
  BuildContext context,
  ConversationController controller,
  ConversationMeta conversation,
) async {
  final s = DayGetStrings.of(context);
  final ok = await DeleteConfirmDialog.show(
    context,
    title: s.deleteConversationConfirmTitle,
    message: s.deleteConversationConfirmMessage,
  );
  if (!ok) return;
  await controller.deleteConversation(conversation.id);
}

/// 侧栏历史分区标题（置顶 / 最近）：小号灰字，与列表行区分开。
class _SidebarSectionLabel extends StatelessWidget {
  const _SidebarSectionLabel({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(12, 6, 12, 4),
      child: Text(
        text,
        style: tokens.textTheme.labelMedium?.copyWith(
          color: tokens.colorScheme.onSurfaceVariant,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// 一条对话历史行：标题 + 更新时间 + 右侧操作菜单（置顶/重命名/删除）。
class _HistoryRow extends StatelessWidget {
  const _HistoryRow({
    super.key,
    required this.conversation,
    required this.selected,
    required this.onTap,
    required this.onAction,
  });

  final ConversationMeta conversation;
  final bool selected;
  final VoidCallback onTap;
  final ValueChanged<int> onAction;

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    final s = DayGetStrings.of(context);
    final strings = KitStringsScope.of(context);
    final accent = tokens.colorScheme.primary;
    final radius = BorderRadius.circular(12);
    final timeLabel = conversationTimeLabel(conversation.updatedAt, s);
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        key: ValueKey('sidebar-conversation-bg-${conversation.id}'),
        color: selected ? accent.withValues(alpha: 0.12) : Colors.transparent,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(12, 6, 2, 6),
            child: Row(
              children: [
                if (conversation.pinned)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6),
                    child: Icon(
                      themedIcon(context, Icons.push_pin),
                      size: 14,
                      // 图钉保持中性灰，不跟着选中态变强调色：置顶靠分区 +
                      // 图钉表达，选中靠底色 + 强调色标题表达，互不抢语义。
                      color: tokens.colorScheme.onSurfaceVariant,
                    ),
                  ),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        conversation.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tokens.textTheme.bodyLarge?.copyWith(
                          color: selected ? accent : tokens.colorScheme.onSurface,
                          fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                        ),
                      ),
                      if (timeLabel.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          timeLabel,
                          maxLines: 1,
                          style: tokens.textTheme.bodySmall?.copyWith(
                            color: tokens.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                SimpleMenuAnchor(
                  items: [
                    SimpleMenuItem(
                      title: conversation.pinned
                          ? s.unpinConversation
                          : s.pinConversation,
                      icon: conversation.pinned
                          ? Icons.push_pin_outlined
                          : Icons.push_pin,
                    ),
                    SimpleMenuItem(
                      title: s.renameConversation,
                      icon: Icons.edit_outlined,
                    ),
                    SimpleMenuItem(
                      title: s.deleteAction,
                      icon: Icons.delete_outline,
                      destructive: true,
                    ),
                  ],
                  onItemSelected: (index, _) => onAction(index),
                  builder: (context, toggle) => KitIconButton(
                    key: ValueKey(
                      'sidebar-conversation-menu-${conversation.id}',
                    ),
                    tooltip: strings.moreOptions,
                    icon: Icons.more_horiz,
                    iconSize: 20,
                    color: tokens.colorScheme.onSurfaceVariant,
                    onPressed: toggle,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
