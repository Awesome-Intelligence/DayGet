import 'package:kit/kit_ui.dart'
    show
        AnswerChip,
        Header,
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
            action1: IconButton(
              onPressed: () {
                if (shell != null) {
                  shell.onSelect(DayGetSection.settings);
                } else {
                  Navigator.of(context).pushNamed('/settings');
                }
              },
              icon: Icon(themedIcon(context, Icons.settings_outlined)),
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
    final headingStyle = tokens.textTheme.titleMedium?.copyWith(
      fontWeight: FontWeight.w600,
    );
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
          Text(s.homeContinueTitle, style: headingStyle),
          SizedBox(height: themedSpace(context, 8)),
          _card(
            context,
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < recent.length; i++) ...[
                  if (i > 0)
                    Divider(
                      height: 1,
                      thickness: 0.5,
                      indent: 16,
                      color: tokens.ios26Surfaces.separator,
                    ),
                  _RecentRow(
                    key: ValueKey('home-recent-${recent[i].id}'),
                    conversation: recent[i],
                    onTap: () => _openConversation(context, recent[i].id),
                  ),
                ],
              ],
            ),
          ),
          SizedBox(height: themedSpace(context, 16)),
        ] else ...[
          _card(
            context,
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
                          onTap: () => _askPreset(context, s.emptyChatPresets[i]),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          SizedBox(height: themedSpace(context, 16)),
        ],
        if (counts.pending + counts.answered > 0) ...[
          Text(s.annotationListTitle, style: headingStyle),
          SizedBox(height: themedSpace(context, 8)),
          _card(
            context,
            InkWell(
              key: const ValueKey('home-annotation-summary'),
              onTap: () {
                DayGetShellScope.maybeOf(
                  context,
                )?.onSelect(DayGetSection.annotations);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                child: Row(
                  children: [
                    Icon(
                      themedIcon(context, Icons.bookmarks_outlined),
                      size: 20,
                      color: tokens.colorScheme.primary,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        s.homeAnnotationCounts(
                          counts.pending,
                          counts.answered,
                        ),
                        style: tokens.textTheme.bodyLarge,
                      ),
                    ),
                    Icon(
                      themedIcon(context, Icons.chevron_right),
                      size: 18,
                      color: tokens.colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _card(BuildContext context, Widget child) {
    final tokens = KitTheme.of(context);
    return Material(
      color: tokens.ios26Surfaces.cardBackground,
      borderRadius: tokens.shapes.medium,
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}

/// 最近对话行：标题 + 更新时间，点进对应对话。
class _RecentRow extends StatelessWidget {
  const _RecentRow({super.key, required this.conversation, required this.onTap});

  final ConversationMeta conversation;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    final s = DayGetStrings.of(context);
    final timeLabel = conversationTimeLabel(conversation.updatedAt, s);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    conversation.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tokens.textTheme.bodyLarge,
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
            const SizedBox(width: 8),
            Icon(
              themedIcon(context, Icons.chevron_right),
              size: 18,
              color: tokens.colorScheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}
