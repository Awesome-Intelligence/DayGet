import 'package:dayget/app.dart';
import 'package:dayget/pages/settings_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit.dart'
    show AppLanguage, AppSettings, AppearanceMode, ThemeStyle;
import 'package:kit/kit_ui.dart';
import 'package:material_ui/material_ui.dart'
    show AssetImage, Image, Scrollable;

void main() {
  // 页脚里现在有两个 Image：appLogo（DayGet 产品 logo）和公司 logo，按资产名取后者。
  Image brandLogo(WidgetTester tester) => tester.widget<Image>(
        find.descendant(
          of: find.byType(BrandFooter),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Image &&
                widget.image is AssetImage &&
                (widget.image as AssetImage).assetName ==
                    BrandFooter.brandLogoAsset,
          ),
        ),
      );

  Future<void> scrollToBrandFooter(WidgetTester tester) async {
    await tester.scrollUntilVisible(
      find.byType(BrandFooter),
      200,
      scrollable: find
          .descendant(
            of: find.byType(SettingsPage),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
  }

  testWidgets('首页显示 DayGet 标题与占位句，右上角图标可进设置页', (tester) async {
    await tester.pumpWidget(const DayGetApp());
    await tester.pumpAndSettle();

    expect(find.text('DayGet'), findsWidgets);
    expect(find.text('和 AI 一起学习'), findsOneWidget);

    await tester.tap(find.byTooltip('设置'));
    await tester.pumpAndSettle();

    expect(find.byType(SettingsPage), findsOneWidget);
    expect(find.text('设置'), findsWidgets);
    await scrollToBrandFooter(tester);
    expect(find.byType(BrandFooter), findsOneWidget);
    expect(brandLogo(tester).image, isA<AssetImage>());

    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    expect(find.text('和 AI 一起学习'), findsOneWidget);
  });

  testWidgets('INITIAL_ROUTE=settings 启动直达设置页并展示品牌页脚', (tester) async {
    await tester.pumpWidget(
      const DayGetApp(initialRoute: 'settings'),
    );
    await tester.pumpAndSettle();

    await scrollToBrandFooter(tester);
    expect(find.byType(BrandFooter), findsOneWidget);
    expect(find.text('关于'), findsOneWidget);
    expect(find.text('DayGet'), findsOneWidget);
    expect(find.text('版本 $appVersion'), findsOneWidget);
    final image = brandLogo(tester);
    final provider = image.image as AssetImage;
    expect(provider.assetName, BrandFooter.brandLogoAsset);
    expect(provider.package, BrandFooter.brandLogoPackage);
  });

  test('入口 ThemeOptions 只开放 iOS 风格主题，其余风格全部关闭', () {
    expect(dayGetThemeOptions.themeStyles, {ThemeStyle.ios26});
    expect(dayGetThemeOptions.resolveStyle(ThemeStyle.swiss), ThemeStyle.ios26);
    expect(dayGetThemeOptions.resolveStyle(ThemeStyle.eInk), ThemeStyle.ios26);
    // 其余开关保持底座默认（深色模式、品牌页脚、玻璃等均不变）。
    expect(dayGetThemeOptions.darkMode, isTrue);
    expect(dayGetThemeOptions.brandFooter, isTrue);
    expect(dayGetThemeOptions.glassEffects, isTrue);
    expect(dayGetThemeOptions.glassBackdrop, isTrue);
    expect(dayGetThemeOptions.paperTexture, isTrue);
    expect(dayGetThemeOptions.roundedCorners, isTrue);
    expect(dayGetThemeOptions.fontScaling, isTrue);
    expect(dayGetThemeOptions.animations, isTrue);
    expect(dayGetThemeOptions.sfSymbols, isTrue);
    // 黑白灰品牌强调色用底座的浅/深双色声明，底座按生效深浅自动选取。
    expect(dayGetThemeOptions.accentColor, dayGetAccentLight);
    expect(dayGetThemeOptions.accentColorDark, dayGetAccentDark);
  });

  testWidgets('设置页读取到的 ThemeOptions 只允许 iOS 风格，不出现其他主题选项', (tester) async {
    await tester.pumpWidget(const DayGetApp(initialRoute: 'settings'));
    await tester.pumpAndSettle();

    final context = tester.element(find.byType(SettingsPage));
    expect(KitTheme.optionsOf(context).themeStyles, {ThemeStyle.ios26});
    expect(KitTheme.of(context).themeStyle, ThemeStyle.ios26);
    expect(KitTheme.of(context).colorScheme.primary, dayGetAccentLight);
    expect(find.text('Swiss'), findsNothing);
    expect(find.text('E-Ink'), findsNothing);
  });

  testWidgets('强制深色时使用底座 iOS 26 深色 tokens 与深色强调色', (tester) async {
    await tester.pumpWidget(
      const DayGetApp(
        initialSettings: AppSettings(
          appearanceMode: AppearanceMode.dark,
          language: AppLanguage.chinese,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final context = tester.element(find.text('和 AI 一起学习'));
    final tokens = KitTheme.of(context);
    expect(tokens.themeStyle, ThemeStyle.ios26);
    expect(tokens.isDark, isTrue);
    expect(tokens.colorScheme.primary, dayGetAccentDark);
  });
}
