import 'package:kit/kit_ui.dart'
    show Header, KitTheme, themedInsets, themedSpace;
import 'package:material_ui/material_ui.dart';

import '../chat/annotation.dart';
import '../chat/conversation_controller.dart';
import '../chat/conversation_message.dart';
import '../i18n/dayget_strings.dart';
import '../shell/dayget_shell_scope.dart';
import '../widgets/shell_controls.dart';

/// 从标注清单点回原文时带回的定位目标。
class AnnotationJumpTarget {
  const AnnotationJumpTarget({
    required this.messageId,
    required this.annotationId,
  });

  final String messageId;
  final String annotationId;
}

/// 标注清单页：只看标注复习 —— 引用句 + 问题 + 回答，
/// 点一条跳回对话里对应回答的原文位置并展开该标注。
class AnnotationListPage extends StatelessWidget {
  const AnnotationListPage({super.key, required this.controller});

  final ConversationController controller;

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    final s = DayGetStrings.of(context);
    final sidebar = dayGetSidebarButton(context);
    final back = dayGetBackButton(
      context,
      onPopFallback: () => Navigator.of(context).maybePop(),
    );
    return Scaffold(
      body: Column(
        children: [
          Header(
            title: s.annotationListTitle,
            leading1: sidebar ?? back,
            leading2: sidebar == null ? null : back,
          ),
          Expanded(
            child: ListenableBuilder(
              listenable: controller,
              builder: (context, _) {
                final entries = _collectEntries();
                if (entries.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: themedInsets(
                        context,
                        const EdgeInsets.symmetric(horizontal: 32),
                      ),
                      child: Text(
                        s.annotationListEmptyHint,
                        textAlign: TextAlign.center,
                        style: tokens.textTheme.bodyMedium?.copyWith(
                          color: tokens.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  );
                }
                return ListView.separated(
                  padding: themedInsets(
                    context,
                    const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  ),
                  itemCount: entries.length,
                  separatorBuilder: (_, _) =>
                      SizedBox(height: themedSpace(context, 10)),
                  itemBuilder: (context, index) =>
                      _AnnotationListCard(entry: entries[index]),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  List<_AnnotationEntry> _collectEntries() {
    final entries = <_AnnotationEntry>[];
    for (final message in controller.messages) {
      if (!message.annotatable) continue;
      final ordered = controller.orderedActive(message);
      final numberById = <String, int>{
        for (var i = 0; i < ordered.length; i++) ordered[i].id: i + 1,
      };
      for (final annotation in ordered) {
        entries.add(
          _AnnotationEntry(
            message: message,
            annotation: annotation,
            number: numberById[annotation.id],
            answer: message.answerFor(annotation),
          ),
        );
      }
      for (final annotation in controller.orphanAnnotations(message)) {
        entries.add(
          _AnnotationEntry(
            message: message,
            annotation: annotation,
            answer: message.answerFor(annotation),
          ),
        );
      }
    }
    return entries;
  }
}

class _AnnotationEntry {
  const _AnnotationEntry({
    required this.message,
    required this.annotation,
    this.number,
    this.answer,
  });

  final ConversationMessage message;
  final Annotation annotation;
  final int? number;
  final AnnotationAnswer? answer;
}

class _AnnotationListCard extends StatelessWidget {
  const _AnnotationListCard({required this.entry});

  final _AnnotationEntry entry;

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    final scheme = tokens.colorScheme;
    final s = DayGetStrings.of(context);
    final annotation = entry.annotation;
    final answer = entry.answer;
    final canJump = annotation.isActive;
    void jump() {
      final target = AnnotationJumpTarget(
        messageId: entry.message.id,
        annotationId: annotation.id,
      );
      final shell = DayGetShellScope.maybeOf(context);
      if (shell != null) {
        shell.onJumpToAnnotation(target.messageId, target.annotationId);
      } else {
        Navigator.of(context).pop(target);
      }
    }

    return Material(
      color: tokens.extras.surfaceVariant,
      borderRadius: tokens.shapes.medium,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('annotation-list-item-${annotation.id}'),
        onTap: canJump ? jump : null,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (entry.number != null) ...[
                    Text(
                      circledNumber(entry.number!),
                      style: tokens.textTheme.titleSmall?.copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SizedBox(width: themedSpace(context, 6)),
                  ],
                  Expanded(
                    child: Text(
                      '「${annotation.quote}」',
                      style: tokens.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: themedSpace(context, 6)),
              if (annotation.hasQuestion)
                Text(
                  s.questionLine(annotation.question ?? ''),
                  style: tokens.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                )
              else
                Text(
                  s.pureHighlightListLabel,
                  style: tokens.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              if (answer != null) ...[
                SizedBox(height: themedSpace(context, 6)),
                Text(
                  s.answerLine(answer.text),
                  style: tokens.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurface,
                  ),
                ),
              ] else if (annotation.hasQuestion) ...[
                SizedBox(height: themedSpace(context, 6)),
                Text(
                  s.noAnswerYet,
                  style: tokens.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
              SizedBox(height: themedSpace(context, 6)),
              Text(
                canJump ? s.jumpBackHint : s.orphanCannotLocate,
                style: tokens.textTheme.labelSmall?.copyWith(
                  color: canJump ? scheme.primary : scheme.error,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
