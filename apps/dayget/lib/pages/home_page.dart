import 'package:kit/kit_ui.dart'
    show
        Header,
        KitStringsScope,
        KitTheme,
        PrimaryButton,
        themedIcon,
        themedInsets,
        themedSpace;
import 'package:material_ui/material_ui.dart';

import '../i18n/dayget_strings.dart';
import '../shell/dayget_shell_scope.dart';
import '../widgets/shell_controls.dart';

/// 首页：DayGet 标题 + 对话入口；右上角图标进设置页，左上角是侧边栏入口。
class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = KitTheme.of(context);
    final strings = KitStringsScope.of(context);
    final s = DayGetStrings.of(context);
    final shell = DayGetShellScope.maybeOf(context);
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
                      'DayGet',
                      textAlign: TextAlign.center,
                      style: tokens.textTheme.displaySmall,
                    ),
                    SizedBox(height: themedSpace(context, 12)),
                    Text(
                      s.homeTagline,
                      textAlign: TextAlign.center,
                      style: tokens.textTheme.bodyLarge?.copyWith(
                        color: tokens.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    SizedBox(height: themedSpace(context, 24)),
                    PrimaryButton(
                      text: s.startChat,
                      onPressed: () {
                        if (shell != null) {
                          shell.onSelect(DayGetSection.chat);
                        } else {
                          Navigator.of(context).pushNamed('/chat');
                        }
                      },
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
