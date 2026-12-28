import 'package:daydayup/app.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit/kit_ui.dart';
import 'package:material_ui/material_ui.dart' show AssetImage, Image;

void main() {
  Image brandLogo(WidgetTester tester) => tester.widget<Image>(
        find.descendant(
          of: find.byType(BrandFooter),
          matching: find.byType(Image),
        ),
      );

  testWidgets('首页显示 DayDayUp 标题与占位句，右上角图标可进设置页', (tester) async {
    await tester.pumpWidget(const DayDayUpApp());
    await tester.pumpAndSettle();

    expect(find.text('DayDayUp'), findsWidgets);
    expect(find.text('和 AI 一起学习'), findsOneWidget);

    await tester.tap(find.byTooltip('设置'));
    await tester.pumpAndSettle();

    expect(find.text('设置'), findsOneWidget);
    expect(find.byType(BrandFooter), findsOneWidget);
    expect(brandLogo(tester).image, isA<AssetImage>());

    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    expect(find.text('和 AI 一起学习'), findsOneWidget);
  });

  testWidgets('INITIAL_ROUTE=settings 启动直达设置页并展示品牌页脚', (tester) async {
    await tester.pumpWidget(
      const DayDayUpApp(initialRoute: 'settings'),
    );
    await tester.pumpAndSettle();

    expect(find.byType(BrandFooter), findsOneWidget);
    expect(find.text('关于'), findsOneWidget);
    expect(find.text('DayDayUp'), findsOneWidget);
    expect(find.text('版本 $appVersion'), findsOneWidget);
    final image = brandLogo(tester);
    final provider = image.image as AssetImage;
    expect(provider.assetName, BrandFooter.brandLogoAsset);
    expect(provider.package, BrandFooter.brandLogoPackage);
  });
}
