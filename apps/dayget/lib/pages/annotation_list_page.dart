import 'package:kit/kit_ui.dart'
    show Header, KitTheme, themedIcon, themedInsets, themedSpace;
import 'package:material_ui/material_ui.dart';

import '../chat/annotation.dart';
import '../chat/conversation_controller.dart';
import '../chat/conversation_message.dart';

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
    final stringsTitle = KitTheme.of(context);
    return Scaffold(
      body: Column(
        children: [
          Header(
            title: '标注清单',
            leading1: IconButton(
              onPressed: () => Navigator.of(context).maybePop(),
              icon: Icon(themedIcon(context, Icons.arrow_back)),
              tooltip: '返回',
            ),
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
                        '还没有标注：在 AI 回答上划一句试试',
                        textAlign: TextAlign.center,
                        style: stringsTitle.textTheme.bodyMedium?.copyWith(
                          color: stringsTitle.colorScheme.onSurfaceVariant,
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
    required this.answer,
    this.number,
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
    final annotation = entry.annotation;
    final answer = entry.answer;
    final canJump = annotation.isActive;
    return Material(
      color: tokens.extras.surfaceVariant,
      borderRadius: tokens.shapes.medium,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('annotation-list-item-${annotation.id}'),
        onTap: canJump
            ? () => Navigator.of(context).pop(
                  AnnotationJumpTarget(
                    messageId: entry.message.id,
                    annotationId: annotation.id,
                  ),
                )
            : null,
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
                  '问题：${annotation.question}',
                  style: tokens.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                )
              else
                Text(
                  '纯高亮（没有问题）',
                  style: tokens.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              if (answer != null) ...[
                SizedBox(height: themedSpace(context, 6)),
                Text(
                  '回答：${answer.text}',
                  style: tokens.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurface,
                  ),
                ),
              ] else if (annotation.hasQuestion) ...[
                SizedBox(height: themedSpace(context, 6)),
                Text(
                  '还没有回答',
                  style: tokens.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
              SizedBox(height: themedSpace(context, 6)),
              Text(
                canJump ? '点此跳回原文位置' : '原文已变化，无法定位',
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
