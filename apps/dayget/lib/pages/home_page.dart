import 'package:kit/kit_ui.dart'
    show
        AnswerChip,
        AppListItem,
        GroupedSection,
        Header,
        KitIconButton,
        KitStringsScope,
        KitTheme,
        PrimaryButton,
        themedIcon,
        themedInsets,
        themedSpace;
import 'package:material_ui/material_ui.dart';

import '../chat/conversation_controller.dart';
import '../i18n/dayget_strings.dart';
import '../shell/dayget_shell_scope.dart';
import '../widgets/conversation_time.dart';
import '../widgets/shell_controls.dart';

/// 首页「继续学习」：去重复大标题（标题只在页头）；明确「新建对话」主按钮；
/// 最近 3 条真实对话（标题 + 更新时间，点进对应对话；空态一句引导 + 示例问题）；
/// 标注还没答 / 已回答真实计数（为零不占块，点进标注清单）。右上角齿轮保留进设置。
///
/// 卡片 / 分组 / 列表行全部走底座公共组件（[GroupedSection] 自带分组卡与发丝
/// 分隔线，行用 [AppListItem]），不再手拼 Material 卡片与 Divider。
class HomePage extends StatelessWidget {
  const HomePage({super.key, this.controller});

  /// 对话控制器（外壳注入；独立预览 / 无对话时为空）。
  final ConversationController? controller;

  void _newConversation(BuildContext context) {
    final shell = DayGetShellScope.maybeOf(context);
    if (shell != null) {
      shell.onNewConversation(null);
      return;
    }
    controller?.newConversation();
  }

  void _askPreset(BuildContext context, String question) {
    final shell = DayGetShellScope.maybeOf(context);
    if (shell != null) {
      shell.onNewConversation(question);
      return;
    }
    controller?.newConversation();
  }

  void _openConversation(BuildContext context, String id) {
    final shell = DayGetShellScope.maybeOf(context);
    if (shell != null) {
      shell.onOpenConversation(id);
      return;
    }
    controller?.switchConversation(id);
  }

  @override
  Widget build(BuildContext context) {
    final strings = KitStringsScope.of(context);
    final shell = DayGetShellScope.maybeOf(context);
    final chat = controller;
    return Scaffold(
      body: Column(
        children: [
          Header(
            title: 'DayGet',
            leading1: dayGetSidebarButton(context),
            action1: KitIconButton(
              onPressed: () {
                if (shell != null) {
                  shell.onSelect(DayGetSection.settings);
                } else {
                  Navigator.of(context).pushNamed('/settings');
                }
              },
              icon: Icons.settings_outlined,
              tooltip: strings.settings,
            ),
          ),
          Expanded(
            child: chat == null
                ? _buildBody(
                    context,
                    recent: const [],
                    counts: (pending: 0, answered: 0),
                  )
                : ListenableBuilder(
                    listenable: chat,
                    builder: (context, _) => _buildBody(
                      context,
                      recent: chat.historyConversations.take(3).toList(),
                      counts: chat.annotationQuestionCounts,
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(
    BuildContext context, {
    required List<ConversationMeta> recent,
    required ({int pending, int answered}) counts,
  }) {
    final tokens = KitTheme.of(context);
    final s = DayGetStrings.of(context);
    // 外壳把悬浮胶囊底栏占用高度注入 MediaQuery.padding.bottom：在原有留白
    // 上再加这段高度，最后一项才能完整滚到胶囊上方（不被永久遮挡）。
    final barInset = MediaQuery.paddingOf(context).bottom;
    return ListView(
      padding: themedInsets(
        context,
        EdgeInsets.fromLTRB(16, 8, 16, 24 + barInset),
      ),
      children: [
        Text(
          s.homeTagline,
          style: tokens.textTheme.titleMedium?.copyWith(
            color: tokens.colorScheme.onSurfaceVariant,
          ),
        ),
        SizedBox(height: themedSpace(context, 12)),
        PrimaryButton(
          key: const ValueKey('home-new-chat'),
          text: s.newChatAction,
          expand: true,
          onPressed: () => _newConversation(context),
        ),
        SizedBox(height: themedSpace(context, 20)),
        if (recent.isNotEmpty) ...[
          GroupedSection(
            header: s.homeContinueTitle,
            children: [
              for (final conversation in recent)
                _RecentItem(
                  key: ValueKey('home-recent-${conversation.id}'),
                  conversation: conversation,
                  onTap: () => _openConversation(context, conversation.id),
                ),
            ],
          ),
          SizedBox(height: themedSpace(context, 16)),
        ] else ...[
          GroupedSection(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      s.homeEmptyGuide,
                      style: tokens.textTheme.bodyMedium?.copyWith(
                        color: tokens.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    SizedBox(height: themedSpace(context, 12)),
                    Text(
                      s.examplePresetsLabel,
                      style: tokens.textTheme.labelMedium?.copyWith(
                        color: tokens.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    SizedBox(height: themedSpace(context, 8)),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (var i = 0; i < s.emptyChatPresets.length; i++)
                          AnswerChip(
                            key: ValueKey('home-example-$i'),
                            text: s.emptyChatPresets[i],
                            onTap: () =>
                                _askPreset(context, s.emptyChatPresets[i]),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: themedSpace(context, 16)),
        ],
        GroupedSection(
          children: [
            AppListItem(
              key: const ValueKey('home-podcast-entry'),
              headlineText: s.podcastLibraryTitle,
              supportingText: s.homePodcastSubtitle,
              trailingContent: Icon(
                themedIcon(context, Icons.chevron_right),
                size: 18,
                color: tokens.colorScheme.onSurfaceVariant,
              ),
              onTap: () =>
                  DayGetShellScope.maybeOf(context)?.onOpenPodcast(context),
            ),
          ],
        ),
        SizedBox(height: themedSpace(context, 16)),
        if (counts.pending + counts.answered > 0)
          GroupedSection(
            header: s.annotationListTitle,
            children: [
              AppListItem(
                key: const ValueKey('home-annotation-summary'),
                headlineText: s.homeAnnotationCounts(
                  counts.pending,
                  counts.answered,
                ),
                trailingContent: Icon(
                  themedIcon(context, Icons.chevron_right),
                  size: 18,
                  color: tokens.colorScheme.onSurfaceVariant,
                ),
                onTap: () {
                  DayGetShellScope.maybeOf(
                    context,
                  )?.onSelect(DayGetSection.annotations);
                },
              ),
            ],
          ),
      ],
    );
  }
}

/// 最近对话行：接底座 [AppListItem]（标题 + 更新时间 + 尾部箭头）。
class _RecentItem extends StatelessWidget {
  const _RecentItem({
    super.key,
    required this.conversation,
    required this.onTap,
  });

  final ConversationMeta conversation;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    final s = DayGetStrings.of(context);
    final timeLabel = conversationTimeLabel(conversation.updatedAt, s);
    return AppListItem(
      headlineText: conversation.title,
      supportingText: timeLabel.isEmpty ? null : timeLabel,
      trailingContent: Icon(
        themedIcon(context, Icons.chevron_right),
        size: 18,
        color: tokens.colorScheme.onSurfaceVariant,
      ),
      onTap: onTap,
    );
  }
}
