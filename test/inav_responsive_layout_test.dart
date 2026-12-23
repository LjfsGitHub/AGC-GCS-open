import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_web_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// INAV 页面级响应式回归。
///
/// 覆盖三端 × 横竖屏最容易翻车的几条规则：
/// - 矮屏（手机横屏）提前进入双列
/// - 手机竖屏 / 平板竖屏保持单列
/// - 标题栏多个操作按钮在手机宽度下不溢出（改为横向滚动）
/// - 表格在手机宽度下改为横向滚动，不把每列压成 40px
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('InavLayout 断点规则', () {
    test('桌面 1180 常规阈值下为双列，抬高阈值后为单列', () {
      final l = InavLayout.fromSize(const Size(1180, 800));
      expect(l.isDesktop, isTrue);
      expect(l.isCompactHeight, isFalse);
      expect(l.useTwoColumn(), isTrue);
      expect(l.useTwoColumn(1200), isFalse);
    });

    test('手机横屏 844x390 属矮屏，阈值下调并提前双列', () {
      final l = InavLayout.fromSize(const Size(844, 390));
      expect(l.isCompactHeight, isTrue);
      expect(l.twoColumnThreshold(), InavWebBreakpoints.compactTwoColumn);
      expect(l.useTwoColumn(), isTrue);
    });

    test('手机竖屏 390x844 为单列，且矮屏规则不生效', () {
      final l = InavLayout.fromSize(const Size(390, 844));
      expect(l.isPhone, isTrue);
      expect(l.isCompactHeight, isFalse);
      expect(l.useTwoColumn(), isFalse);
      // 密度对齐官方 `.spacer_box`：手机 8px
      expect(l.pagePadding, const EdgeInsets.all(8));
    });

    test('平板竖屏 820x1120 为单列（无侧栏时内容宽度不足）', () {
      final l = InavLayout.fromSize(const Size(820, 1120));
      expect(l.isTablet, isTrue);
      expect(l.useTwoColumn(), isFalse);
    });

    test('矮屏会压缩图表高度到下限', () {
      final compact = InavLayout.fromSize(const Size(844, 390));
      final normal = InavLayout.fromSize(const Size(1180, 800));
      expect(compact.chartHeight(320, min: 200), 200);
      expect(normal.chartHeight(320, min: 200), 320);
    });
  });

  Future<void> pumpAt(WidgetTester tester, Size size, Widget child) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('zh'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: child),
    ));
  }

  testWidgets('InavWebPage 手机宽度多操作按钮不溢出', (tester) async {
    await pumpAt(
      tester,
      const Size(390, 844),
      InavWebPage(
        title: '设置',
        intro: '这段介绍文案在手机上应当被隐藏，避免把标题和按钮挤爆。',
        actions: [
          for (var i = 0; i < 4; i++)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: TextButton(
                onPressed: () {},
                child: Text('操作$i'),
              ),
            ),
        ],
        child: const Text('内容区'),
      ),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('InavWebTable 在手机宽度下改为横向滚动', (tester) async {
    await pumpAt(
      tester,
      const Size(390, 844),
      SingleChildScrollView(
        child: InavWebTable(
          columns: const ['编号', '名称', '数值', '单位', '备注'],
          rows: [
            for (var r = 0; r < 3; r++)
              [for (var c = 0; c < 5; c++) Text('$r-$c')],
          ],
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    // 手机下应出现横向滚动容器，且表格被撑到最小可读宽度。
    expect(
      find.byWidgetPredicate((w) =>
          w is SingleChildScrollView &&
          w.scrollDirection == Axis.horizontal),
      findsOneWidget,
    );
  });

  testWidgets('InavWebTwoColumn 在手机横屏下并排、竖屏下堆叠', (tester) async {
    Widget twoCol() => InavWebTwoColumn(
          left: const Text('左侧内容'),
          right: const Text('右侧内容'),
        );

    await pumpAt(tester, const Size(844, 390), twoCol());
    expect(tester.takeException(), isNull);
    final landscapeY = tester.getTopLeft(find.text('右侧内容')).dy;
    final landscapeLeftY = tester.getTopLeft(find.text('左侧内容')).dy;
    expect(landscapeY, landscapeLeftY, reason: '横屏矮屏应左右并排');

    await pumpAt(tester, const Size(390, 844), twoCol());
    expect(tester.takeException(), isNull);
    expect(
      tester.getTopLeft(find.text('右侧内容')).dy,
      greaterThan(tester.getTopLeft(find.text('左侧内容')).dy),
      reason: '竖屏应上下堆叠',
    );
  });
}
