import 'package:kit/kit_ui.dart'
    show Header, KitStringsScope, KitTheme, themedIcon, themedInsets, themedSpace;
import 'package:material_ui/material_ui.dart';

/// 空壳首页：DayDayUp 标题 + 一句占位；右上角图标进设置页。
class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    final strings = KitStringsScope.of(context);
    return Scaffold(
      body: Column(
        children: [
          Header(
            title: 'DayDayUp',
            action1: IconButton(
              onPressed: () => Navigator.of(context).pushNamed('/settings'),
              icon: Icon(themedIcon(context, Icons.settings_outlined)),
              tooltip: strings.settings,
            ),
          ),
          Expanded(
            child: Center(
              child: Padding(
                padding: themedInsets(
                  context,
                  const EdgeInsets.symmetric(horizontal: 24),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'DayDayUp',
                      textAlign: TextAlign.center,
                      style: tokens.textTheme.displaySmall,
                    ),
                    SizedBox(height: themedSpace(context, 12)),
                    Text(
                      '和 AI 一起学习',
                      textAlign: TextAlign.center,
                      style: tokens.textTheme.bodyLarge?.copyWith(
                        color: tokens.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
