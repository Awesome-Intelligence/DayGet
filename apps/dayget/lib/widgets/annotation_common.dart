import 'package:kit/kit_ui.dart' show AppBadge, ConfirmDialog, KitStringsScope;
import 'package:material_ui/material_ui.dart';

import '../i18n/dayget_strings.dart';

/// 批问标记：有问题的标注挂「问」小徽章，纯高亮挂「高亮」——不共用编号，
/// 按原文出现顺序排列对应位置（Juno 第二轮：批问加小标记、纯高亮不编号）。
class AnnotationTagBadge extends StatelessWidget {
  const AnnotationTagBadge({super.key, required this.hasQuestion});

  final bool hasQuestion;

  @override
  Widget build(BuildContext context) {
    final s = DayGetStrings.of(context);
    return AppBadge(text: hasQuestion ? s.batchQuestionTag : s.highlightLabel);
  }
}

/// 删除标注前的二次确认（HIG Menus：破坏性动作要确认）。
Future<bool> confirmDeleteAnnotation(BuildContext context) {
  final s = DayGetStrings.of(context);
  final strings = KitStringsScope.of(context);
  return ConfirmDialog.show(
    context,
    title: s.deleteAnnotationTitle,
    message: s.deleteAnnotationMessage,
    confirmText: s.deleteAction,
    dismissText: strings.cancel,
    icon: Icons.delete_outline,
    destructive: true,
  );
}
