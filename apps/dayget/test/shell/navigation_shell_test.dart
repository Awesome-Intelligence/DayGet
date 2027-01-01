import 'package:dayget/app.dart';
import 'package:dayget/chat/document_import.dart';
import 'package:dayget/chat/document_picker.dart';
import 'package:dayget/pages/chat_page.dart';
import 'package:dayget/pages/settings_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit_ui.dart' show AppBottomNavigation, KitSidebar;
import 'package:material_ui/material_ui.dart';

class _CountingPicker implements DocumentPicker {
  int calls = 0;

  @override
  Future<PickedDocument?> pick() async {
    calls++;
    return null;
  }
}

Future<void> _pumpPhone(
  WidgetTester tester, {
  String initialRoute = 'home',
  DocumentPicker? picker,
}) async {
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    DayGetApp(initialRoute: initialRoute, documentPicker: picker),
  );
  await tester.pumpAndSettle();
}

KitSidebar _sidebar(WidgetTester tester) =>
    tester.widget<KitSidebar>(find.byType(KitSidebar, skipOffstage: false));

void main() {
  testWidgets('手机宽度：页头侧边栏入口可见，点开为推挤式，分组与条目齐全', (tester) async {
    await _pumpPhone(tester);

    final entry = find.byTooltip('侧边栏');
    expect(entry, findsOneWidget);
    expect(tester.getRect(entry).width, greaterThan(0));

    final content = find.byKey(const ValueKey('kit_push_sidebar_content'));
    expect(tester.getTopLeft(content).dx, closeTo(0, 0.5));

    await tester.tap(entry);
    await tester.pumpAndSettle();

    // 推挤式：内容整体右移侧栏宽度（256），不是盖在上面的抽屉。
    expect(tester.getTopLeft(content).dx, closeTo(256, 0.5));

    final sidebar = find.byType(KitSidebar);
    expect(
      find.descendant(of: sidebar, matching: find.text('学习')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: sidebar, matching: find.text('应用')),
      findsOneWidget,
    );
    for (final label in ['首页', '对话', '标注清单', '设置']) {
      expect(
        find.descendant(of: sidebar, matching: find.text(label)),
        findsOneWidget,
        reason: '侧边栏应包含「$label」',
      );
    }
    // 底部栏：只留新建（导入）圆钮；设置圆钮去重（设置入口只在「应用」分组里出现一次）。
    expect(
      find.descendant(
        of: sidebar,
        matching: find.byKey(const ValueKey('kit_sidebar_bottom_settings')),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: sidebar,
        matching: find.byTooltip('设置'),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: sidebar,
        matching: find.byTooltip('导入'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: sidebar,
        matching: find.byKey(const ValueKey('kit_sidebar_bottom_search')),
      ),
      findsNothing,
    );
    // 首页当前选中（index 0）。
    expect(_sidebar(tester).selectedIndex, 0);
  });

  testWidgets('点侧边栏条目切到对应页面并保持选中态；设置/对话/标注清单均可直达', (tester) async {
    await _pumpPhone(tester);

    await tester.tap(find.byTooltip('侧边栏'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(KitSidebar), matching: find.text('对话')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ChatPage), findsOneWidget);
    expect(_sidebar(tester).selectedIndex, 1);
    // 对话第一屏顶部只留导入，不再重复侧边栏/返回入口（底部导航直达）。
    expect(find.byTooltip('侧边栏'), findsNothing);

    // 底部 tab 直达标注清单（index 2），侧栏收起后也能切。
    await tester.tap(
      find.descendant(
        of: find.byType(AppBottomNavigation),
        matching: find.text('标注清单'),
      ),
    );
    await tester.pumpAndSettle();
    expect(_sidebar(tester).selectedIndex, 2);

    // 回到首页，再推开侧栏点「设置」（设置入口：侧栏「应用」分组唯一一项）。
    await tester.tap(
      find.descendant(
        of: find.byType(AppBottomNavigation),
        matching: find.text('首页'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('侧边栏'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(KitSidebar), matching: find.text('设置')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(SettingsPage), findsOneWidget);
    expect(_sidebar(tester).selectedIndex, 3);
  });

  testWidgets('侧边栏底部栏「导入」走对话页既有导入流程', (tester) async {
    final picker = _CountingPicker();
    await _pumpPhone(tester, picker: picker);

    await tester.tap(find.byTooltip('侧边栏'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(KitSidebar),
        matching: find.byKey(const ValueKey('kit_sidebar_bottom_new')),
      ),
    );
    await tester.pumpAndSettle();

    expect(picker.calls, 1);
    expect(find.byType(ChatPage), findsOneWidget);
  });

  testWidgets('底部 tab 只留首页/对话/标注清单；设置页打开时底栏保持可见但不高亮任何一项', (
    tester,
  ) async {
    await _pumpPhone(tester);
    final bottomBar = find.byType(AppBottomNavigation);
    expect(bottomBar, findsOneWidget);
    expect(
      tester
          .widget<AppBottomNavigation>(bottomBar)
          .items
          .map((e) => e.label)
          .toList(),
      ['首页', '对话', '标注清单'],
      reason: '设置是侧栏专属目的地，不应出现在底部 tab',
    );
    expect(
      find.descendant(of: bottomBar, matching: find.text('设置')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('kit_bottom_nav_indicator')),
      findsOneWidget,
      reason: '首页选中时底栏有选中态',
    );

    // 首页右上角齿轮进设置页（非侧栏入口）。
    await tester.tap(find.byTooltip('设置'));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsPage), findsOneWidget);
    expect(find.byType(AppBottomNavigation), findsOneWidget);
    expect(
      find.byKey(const ValueKey('kit_bottom_nav_indicator')),
      findsNothing,
      reason: '设置页是侧栏专属项，底栏不应高亮任何 tab',
    );

    // 点底栏「对话」：映射回 destinations 原索引 1，切到对话页并恢复高亮。
    await tester.tap(
      find.descendant(of: bottomBar, matching: find.text('对话')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ChatPage), findsOneWidget);
    expect(
      find.byKey(const ValueKey('kit_bottom_nav_indicator')),
      findsOneWidget,
    );
  });

  testWidgets('宽屏：侧边栏常驻，页头按钮切换折叠', (tester) async {
    tester.view.physicalSize = const Size(1100 * 2, 800 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const DayGetApp());
    await tester.pumpAndSettle();

    expect(find.byType(KitSidebar), findsOneWidget);
    final expanded = tester.getSize(find.byType(KitSidebar)).width;
    expect(expanded, closeTo(KitSidebar.defaultExpandedWidth, 0.5));

    await tester.tap(find.byTooltip('侧边栏'));
    await tester.pumpAndSettle();
    expect(
      tester.getSize(find.byType(KitSidebar)).width,
      closeTo(KitSidebar.defaultCollapsedWidth, 0.5),
    );
  });
}
