import 'package:kit/kit_ui.dart'
    show
        AppNotice,
        KitTheme,
        NoticeSeverity,
        SmallSecondaryButton,
        themedInsets,
        themedSpace;
import 'package:material_ui/material_ui.dart';

import '../chat/annotation.dart';

/// 点标注徽章 / 未定位标注 / 高亮文本：查看片段、问题与 AI 回答，可删除。
Future<void> showAnnotationDetail(
  BuildContext context, {
  required Annotation annotation,
  required int? number,
  AnnotationAnswer? answer,
  VoidCallback? onDelete,
}) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => _AnnotationDetailDialog(
      annotation: annotation,
      number: number,
      answer: answer,
      onDelete: onDelete,
    ),
  );
}

class _AnnotationDetailDialog extends StatelessWidget {
  const _AnnotationDetailDialog({
    required this.annotation,
    required this.number,
    required this.answer,
    this.onDelete,
  });

  final Annotation annotation;
  final int? number;
  final AnnotationAnswer? answer;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    final scheme = tokens.colorScheme;
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SingleChildScrollView(
          padding: themedInsets(context, const EdgeInsets.all(20)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  if (number != null) ...[
                    Text(
                      circledNumber(number!),
                      style: tokens.textTheme.titleMedium?.copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SizedBox(width: themedSpace(context, 8)),
                  ],
                  Expanded(
                    child: Text(
                      '标注详情',
                      style: tokens.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: themedSpace(context, 12)),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: tokens.extras.surfaceVariant,
                  borderRadius: tokens.shapes.small,
                ),
                child: Text(
                  '「${annotation.quote}」',
                  style: tokens.textTheme.bodyLarge,
                ),
              ),
              if (annotation.question != null) ...[
                SizedBox(height: themedSpace(context, 12)),
                _LabeledText(label: '问题', text: annotation.question!),
              ] else ...[
                SizedBox(height: themedSpace(context, 10)),
                Text(
                  '纯高亮（没有问题，不参与批问）',
                  style: tokens.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
              if (answer != null) ...[
                SizedBox(height: themedSpace(context, 12)),
                _LabeledText(label: '回答', text: answer!.text),
              ],
              if (!annotation.isActive) ...[
                SizedBox(height: themedSpace(context, 12)),
                const AppNotice(
                  message: '原文已变化，无法定位到原文',
                  severity: NoticeSeverity.warning,
                ),
              ],
              SizedBox(height: themedSpace(context, 16)),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (onDelete != null) ...[
                    TextButton(
                      key: ValueKey('delete-annotation-${annotation.id}'),
                      style: TextButton.styleFrom(
                        foregroundColor: scheme.error,
                        minimumSize: const Size(44, 44),
                      ),
                      onPressed: () {
                        Navigator.of(context).pop();
                        onDelete!();
                      },
                      child: const Text('删除'),
                    ),
                    SizedBox(width: themedSpace(context, 8)),
                  ],
                  SmallSecondaryButton(
                    text: '关闭',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LabeledText extends StatelessWidget {
  const _LabeledText({required this.label, required this.text});

  final String label;
  final String text;

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: tokens.textTheme.labelMedium?.copyWith(
            color: tokens.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 4),
        Text(text, style: tokens.textTheme.bodyMedium),
      ],
    );
  }
}
