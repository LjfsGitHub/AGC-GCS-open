import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/screens/mobile_hub_screen.dart';
import 'package:agc_flutter/widgets/agc/agc.dart';

/// 手机「工具」Tab 卡片密度回归：
/// 旧实现用 childAspectRatio 按宽度撑高 + Spacer 拉开图标与文字，
/// 中间会有大片空白；现改为固定 124 的紧凑行高（108 → 124，
/// 多出来的一行留给副标题，避免每张卡都以「…」收尾）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('手机工具页卡片高度紧凑且无布局溢出', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MaterialApp(
      locale: Locale('zh'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: HubToolsView(),
    ));
    await tester.pump();

    final tiles = find.byType(AgcFeatureTile);
    expect(tiles, findsWidgets);
    for (final element in tiles.evaluate()) {
      final box = element.renderObject! as RenderBox;
      expect(
        box.size.height,
        inInclusiveRange(116.0, 124.0),
        reason: '手机工具卡片应为固定紧凑行高 124（含两行副标题），不再按宽高比撑高',
      );
    }
    expect(tester.takeException(), isNull);
  });
}
