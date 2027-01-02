import 'package:dayget/app.dart';
import 'package:dayget/chat/document_import.dart';
import 'package:dayget/chat/document_picker.dart';
import 'package:dayget/pages/chat_page.dart';
import 'package:dayget/pages/settings_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit_ui.dart'
    show AppBottomNavigation, Header, KitSidebar, LiquidGlass;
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
  testWidgets('手机宽度：侧边栏为对话历史主体（新建/搜索/设置+导入标签），导航行已移除', (
    tester,
  ) async {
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
    // 顶部新建对话 + 搜索框 + 底部固定设置行 / 导入文件行（都带文字标签）。
    expect(
      find.descendant(
        of: sidebar,
        matching: find.byKey(const ValueKey('sidebar-new-conversation')),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: sidebar, matching: find.text('新建对话')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: sidebar,
        matching: find.byKey(const ValueKey('sidebar-history-search')),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: sidebar,
        matching: find.byKey(const ValueKey('sidebar-settings-row')),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: sidebar, matching: find.text('设置')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: sidebar,
        matching: find.byKey(const ValueKey('sidebar-import-row')),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: sidebar, matching: find.text('导入文件')),
      findsOneWidget,
    );
    // 侧栏不再有首页 / 对话 / 标注清单导航行（导航交给底部三 tab）。
    for (final label in ['首页', '对话', '标注清单', '学习', '应用']) {
      expect(
        find.descendant(of: sidebar, matching: find.text(label)),
        findsNothing,
        reason: '旧导航行「$label」不应再出现在侧栏',
      );
    }
    // 旧侧栏底部栏圆形导入钮已移除（导入文件改为底部带标签行）。
    expect(
      find.descendant(
        of: sidebar,
        matching: find.byKey(const ValueKey('kit_sidebar_bottom_new')),
      ),
      findsNothing,
    );
    expect(_sidebar(tester).selectedIndex, 0);
    // 底部三 tab 仍在（被推到右侧露出区域里）。
    expect(find.byType(AppBottomNavigation), findsOneWidget);
  });

  testWidgets('侧栏点「新建对话」切到对话页并收起侧栏；设置行直达设置页', (tester) async {
    await _pumpPhone(tester);

    await tester.tap(find.byTooltip('侧边栏'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('sidebar-new-conversation')));
    await tester.pumpAndSettle();
    expect(find.byType(ChatPage), findsOneWidget);
    final content = find.byKey(const ValueKey('kit_push_sidebar_content'));
    expect(tester.getTopLeft(content).dx, closeTo(0, 0.5), reason: '点条目后侧栏收起');

    // 底部 tab 直达标注清单，再回首页。
    await tester.tap(
      find.descendant(
        of: find.byType(AppBottomNavigation),
        matching: find.text('标注清单'),
      ),
    );
    await tester.pumpAndSettle();
    expect(_sidebar(tester).selectedIndex, 2);
    await tester.tap(
      find.descendant(
        of: find.byType(AppBottomNavigation),
        matching: find.text('首页'),
      ),
    );
    await tester.pumpAndSettle();

    // 侧栏底部设置行 → 设置页（并收起侧栏）。
    await tester.tap(find.byTooltip('侧边栏'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('sidebar-settings-row')));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsPage), findsOneWidget);
    expect(_sidebar(tester).selectedIndex, 3);
  });

  testWidgets('侧栏底部「导入文件」行走对话页既有导入流程', (tester) async {
    final picker = _CountingPicker();
    await _pumpPhone(tester, picker: picker);

    await tester.tap(find.byTooltip('侧边栏'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('sidebar-import-row')));
    await tester.pumpAndSettle();

    expect(picker.calls, 1);
    expect(find.byType(ChatPage), findsOneWidget);
    final content = find.byKey(const ValueKey('kit_push_sidebar_content'));
    expect(tester.getTopLeft(content).dx, closeTo(0, 0.5));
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

  testWidgets('宽屏：对话历史侧边栏常驻，页头按钮折叠成窄 Rail（图标列）', (tester) async {
    tester.view.physicalSize = const Size(1100 * 2, 800 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const DayGetApp());
    await tester.pumpAndSettle();

    expect(find.byType(KitSidebar), findsOneWidget);
    final expanded = tester.getSize(find.byType(KitSidebar)).width;
    expect(expanded, closeTo(KitSidebar.defaultExpandedWidth, 0.5));
    final sidebar = find.byType(KitSidebar);
    expect(
      find.descendant(
        of: sidebar,
        matching: find.byKey(const ValueKey('sidebar-new-conversation')),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: sidebar, matching: find.text('导入文件')),
      findsOneWidget,
    );

    await tester.tap(find.byTooltip('侧边栏'));
    await tester.pumpAndSettle();
    expect(
      tester.getSize(find.byType(KitSidebar)).width,
      closeTo(KitSidebar.defaultCollapsedWidth, 0.5),
    );
    // 窄 Rail：侧栏只留图标（新建/设置/导入），无文字标签；首页主按钮文字照常。
    expect(
      find.descendant(of: sidebar, matching: find.text('导入文件')),
      findsNothing,
    );
    expect(
      find.descendant(of: sidebar, matching: find.byTooltip('导入文件')),
      findsOneWidget,
    );
  });

  testWidgets('设置页顶栏防误触：只留返回箭头（44pt 玻璃圆钮），不并排侧栏入口；首页齿轮仍在', (
    tester,
  ) async {
    await _pumpPhone(tester);
    // 首页右上角齿轮是设置的第二条入口（双保险）。
    expect(find.byTooltip('设置'), findsOneWidget);
    await tester.tap(find.byTooltip('设置'));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsPage), findsOneWidget);

    // 设置页顶栏只有一个返回入口，没有并排的侧栏图标（避免连点返回误开侧栏）。
    expect(find.byTooltip('返回'), findsOneWidget);
    expect(find.byTooltip('侧边栏'), findsNothing);
    expect(find.byKey(const ValueKey('dayget_sidebar_button')), findsNothing);
    final back = tester.getRect(find.byTooltip('返回'));
    expect(back.width, greaterThanOrEqualTo(44));
    expect(back.height, greaterThanOrEqualTo(44));

    // 点返回回首页；侧栏底部「设置」行仍可直达设置（双保险未破坏）。
    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsPage), findsNothing);
    await tester.tap(find.byTooltip('侧边栏'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('sidebar-settings-row')), findsOneWidget);
  });

  testWidgets('标注清单页顶栏只留返回（无侧栏/新建/搜索入口），热区 ≥44pt，返回回上一页不错位', (
    tester,
  ) async {
    await _pumpPhone(tester);
    // 首页 → 底栏「对话」→ 底栏「标注清单」；点返回应回上一页（对话页）。
    await tester.tap(
      find.descendant(
        of: find.byType(AppBottomNavigation),
        matching: find.text('对话'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ChatPage), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(AppBottomNavigation),
        matching: find.text('标注清单'),
      ),
    );
    await tester.pumpAndSettle();
    expect(_sidebar(tester).selectedIndex, 2);

    // 页头保留标题明示所在页；除返回与标题外顶栏无其他元素。
    final header = find.byType(Header);
    expect(header, findsOneWidget);
    expect(
      find.descendant(of: header, matching: find.text('标注清单')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: header, matching: find.byTooltip('返回')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: header, matching: find.byType(LiquidGlass)),
      findsOneWidget,
      reason: '顶栏只有返回这一颗玻璃圆钮，没有侧栏/新建/搜索等入口',
    );
    expect(find.byKey(const ValueKey('dayget_sidebar_button')), findsNothing);
    expect(find.byTooltip('侧边栏'), findsNothing);
    expect(find.byTooltip('新建对话'), findsNothing);
    expect(find.byTooltip('搜索'), findsNothing);
    expect(find.byKey(const ValueKey('chat-model-switcher')), findsNothing);

    // 返回热区不小于 44pt（HIG）。
    final back = tester.getRect(find.byTooltip('返回'));
    expect(back.width, greaterThanOrEqualTo(44));
    expect(back.height, greaterThanOrEqualTo(44));

    // 点返回回上一页（对话页），不是回首页也不停留在清单页。
    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    expect(find.byType(ChatPage), findsOneWidget);
    expect(_sidebar(tester).selectedIndex, 1);

    // 同样从首页直接开标注清单：返回回首页。
    await tester.tap(
      find.descendant(
        of: find.byType(AppBottomNavigation),
        matching: find.text('首页'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AppBottomNavigation),
        matching: find.text('标注清单'),
      ),
    );
    await tester.pumpAndSettle();
    expect(_sidebar(tester).selectedIndex, 2);
    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    expect(_sidebar(tester).selectedIndex, 0);
    expect(find.text('和 AI 一起学习'), findsOneWidget);
  });
}
