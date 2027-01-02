import 'dart:async';

import 'package:kit/kit_ui.dart'
    show
        ConfirmDialog,
        InputDialog,
        KitSearchBar,
        KitShellScope,
        KitStringsScope,
        KitTheme,
        SecondaryButton,
        SimpleMenuAnchor,
        SimpleMenuItem,
        themedIcon;
import 'package:material_ui/material_ui.dart';

import '../chat/conversation_controller.dart';
import '../i18n/dayget_strings.dart';
import 'conversation_time.dart';

/// 侧边栏主体：对话历史。
///
/// 结构（自上而下）：新建对话按钮 → 搜索框 → 历史列表（置顶优先、其余按
/// 更新时间新 → 旧；当前对话高亮；每行右侧菜单：置顶/取消置顶、重命名、
/// 删除需确认）→ 底部固定「设置」行（带标签）+「导入文件」行（回形针 + 标签）。
///
/// 窄屏推挤式侧栏里点任一条目（对话 / 新建 / 设置 / 导入）先收起侧栏再执行；
/// 宽屏常驻侧栏不折叠。`collapsed == true`（宽屏折叠成 72pt 窄 Rail）时
/// 只渲染紧凑图标列。
class HistorySidebar extends StatefulWidget {
  const HistorySidebar({
    super.key,
    required this.controller,
    required this.onNewConversation,
    required this.onOpenConversation,
    required this.onOpenSettings,
    required this.onImport,
    this.collapsed = false,
    this.initialQuery = '',
  });

  final ConversationController controller;
  final VoidCallback onNewConversation;
  final ValueChanged<String> onOpenConversation;
  final VoidCallback onOpenSettings;
  final VoidCallback onImport;

  /// 宽屏折叠成窄 Rail（由 KitSidebar.contentBuilder 传入）。
  final bool collapsed;

  /// 搜索框初始查询词（截图 / 验收用小钩子；默认空）。
  final String initialQuery;

  @override
  State<HistorySidebar> createState() => _HistorySidebarState();
}

class _HistorySidebarState extends State<HistorySidebar> {
  late String _query = widget.initialQuery;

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

  Future<void> _rename(
    BuildContext context,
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
    widget.controller.renameConversation(conversation.id, next);
  }

  Future<void> _delete(
    BuildContext context,
    ConversationMeta conversation,
  ) async {
    final s = DayGetStrings.of(context);
    final ok = await ConfirmDialog.show(
      context,
      title: s.deleteConversationConfirmTitle,
      message: s.deleteConversationConfirmMessage,
      confirmText: s.deleteAction,
      destructive: true,
    );
    if (!ok) return;
    await widget.controller.deleteConversation(conversation.id);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.collapsed) return _buildRail(context);
    final s = DayGetStrings.of(context);
    final tokens = KitTheme.of(context);
    final strings = KitStringsScope.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
          child: SecondaryButton(
            key: const ValueKey('sidebar-new-conversation'),
            text: s.newChatAction,
            icon: Icons.edit_outlined,
            expand: true,
            onPressed: () => _newConversation(context),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
          child: KitSearchBar(
            key: const ValueKey('sidebar-history-search'),
            query: _query,
            onQueryChange: (value) => setState(() => _query = value),
            onSearch: () {},
          ),
        ),
        Expanded(
          child: ListenableBuilder(
            listenable: widget.controller,
            builder: (context, _) {
              final items = widget.controller.searchConversations(_query);
              if (items.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 24,
                  ),
                  child: Text(
                    _query.trim().isEmpty
                        ? s.sidebarNoConversations
                        : strings.noResultsFound,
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
              final pinned = [
                for (final item in items)
                  if (item.pinned) item,
              ];
              final recent = [
                for (final item in items)
                  if (!item.pinned) item,
              ];
              Widget row(ConversationMeta item) => _HistoryRow(
                key: ValueKey('sidebar-conversation-${item.id}'),
                conversation: item,
                selected: item.id == widget.controller.currentConversationId,
                onTap: () => _openConversation(context, item.id),
                onAction: (index) {
                  switch (index) {
                    case 0:
                      widget.controller.setPinned(item.id, !item.pinned);
                    case 1:
                      unawaited(_rename(context, item));
                    case 2:
                      unawaited(_delete(context, item));
                  }
                },
              );
              final hasSections = pinned.isNotEmpty && recent.isNotEmpty;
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
            },
          ),
        ),
        Container(height: 1, color: tokens.ios26Surfaces.separator),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
          child: Column(
            children: [
              _FooterRow(
                key: const ValueKey('sidebar-settings-row'),
                icon: Icons.settings_outlined,
                label: s.navSettings,
                onTap: () {
                  _closeNarrowSidebar(context);
                  widget.onOpenSettings();
                },
              ),
              _FooterRow(
                key: const ValueKey('sidebar-import-row'),
                icon: Icons.attach_file,
                label: s.importFileTooltip,
                onTap: () {
                  _closeNarrowSidebar(context);
                  widget.onImport();
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// 宽屏折叠成窄 Rail：只留图标（新建对话 / 设置 / 导入文件）。
  Widget _buildRail(BuildContext context) {
    final s = DayGetStrings.of(context);
    final tokens = KitTheme.of(context);
    Widget iconButton({
      required Key key,
      required IconData icon,
      required String tooltip,
      required VoidCallback onPressed,
    }) => IconButton(
      key: key,
      onPressed: onPressed,
      tooltip: tooltip,
      icon: Icon(
        themedIcon(context, icon),
        size: 22,
        color: tokens.colorScheme.onSurface,
      ),
    );
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        children: [
          iconButton(
            key: const ValueKey('sidebar-new-conversation'),
            icon: Icons.edit_outlined,
            tooltip: s.newChatAction,
            onPressed: widget.onNewConversation,
          ),
          iconButton(
            key: const ValueKey('sidebar-settings-row'),
            icon: Icons.settings_outlined,
            tooltip: s.navSettings,
            onPressed: widget.onOpenSettings,
          ),
          iconButton(
            key: const ValueKey('sidebar-import-row'),
            icon: Icons.attach_file,
            tooltip: s.importFileTooltip,
            onPressed: widget.onImport,
          ),
        ],
      ),
    );
  }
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

/// 侧栏底部固定行（设置 / 导入文件）：图标 + 文字标签，44pt 热区。
class _FooterRow extends StatelessWidget {
  const _FooterRow({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                Icon(
                  themedIcon(context, icon),
                  size: 20,
                  color: tokens.colorScheme.onSurface,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tokens.textTheme.bodyLarge?.copyWith(
                      color: tokens.colorScheme.onSurface,
                    ),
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
                  builder: (context, toggle) => IconButton(
                    key: ValueKey(
                      'sidebar-conversation-menu-${conversation.id}',
                    ),
                    tooltip: strings.moreOptions,
                    onPressed: toggle,
                    icon: Icon(
                      themedIcon(context, Icons.more_horiz),
                      size: 20,
                      color: tokens.colorScheme.onSurfaceVariant,
                    ),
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
