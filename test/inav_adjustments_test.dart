import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/models/inav/inav_adjustment_models.dart';
import 'package:agc_flutter/providers/inav/adjustments_provider.dart';
import 'package:agc_flutter/providers/inav_capabilities_provider.dart';
import 'package:agc_flutter/providers/msp_provider.dart';
import 'package:agc_flutter/screens/inav/pages/adjustments_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// `adjustments` 页逐控件核对回归。
///
/// 官方依据（只读镜像）：
/// - `tabs/adjustments.html:4-13`：顶部 `div.note`：`adjustmentsHelp` + “Examples” + 两条示例；
/// - `tabs/adjustments.html:15-29`：表头连读句式
///   “If enabled / when channel / is in range / then apply / using slot / via channel”；
/// - `tabs/adjustments.html:52-59`：`channel-slider` 上下的 `Min:` / `Max:` 两行；
/// - `tabs/adjustments.html:66-131`：61 个 `adjustmentsFunctionN` + 4 个 `<optgroup>`；
/// - `tabs/adjustments.html:140-146`：`adjustmentsSlot0..3` 的显示文本是 Slot 1..4（值 0..3）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  InavAdjustmentRange range({
    int slot = 0,
    int channel = 0,
    int start = 1300,
    int end = 1700,
    int function = 0,
    int switchChannel = 1,
  }) =>
      InavAdjustmentRange(
        slotIndex: slot,
        auxChannelIndex: channel,
        start: start,
        end: end,
        adjustmentFunction: function,
        auxSwitchChannelIndex: switchChannel,
      );

  Future<InavAdjustmentsProvider> pumpPage(WidgetTester tester, Size size,
      {List<InavAdjustmentRange>? ranges}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final msp = MspProvider();
    final provider = InavAdjustmentsProvider(mspProvider: msp);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<MspProvider>.value(value: msp),
        ChangeNotifierProvider<InavAdjustmentsProvider>.value(value: provider),
        ChangeNotifierProvider<InavCapabilitiesProvider>(
          create: (_) => InavCapabilitiesProvider(mspProvider: msp),
        ),
      ],
      child: const MaterialApp(
        locale: Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: InavAdjustmentsPage()),
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    provider.debugSeedRanges(
      ranges ?? [range(function: 1), range(slot: 1, channel: 2, function: 54)],
    );
    await tester.pump();
    return provider;
  }

  testWidgets('顶部说明块还原官方 note（Help + Examples + 两条示例）', (tester) async {
    await pumpPage(tester, const Size(1280, 900));
    expect(tester.takeException(), isNull);
    expect(find.textContaining('共有 4 个槽位'), findsOneWidget);
    expect(find.text('示例'), findsOneWidget);
    expect(find.textContaining('三段开关在「俯仰/横滚 P、I、D」之间切换'), findsOneWidget);
    expect(find.textContaining('速率档位选择'), findsOneWidget);
  });

  testWidgets('表头 6 列按官方连读句式', (tester) async {
    await pumpPage(tester, const Size(1280, 900));
    for (final label in ['若启用', '当通道', '处于范围', '则应用', '使用槽位', '经由通道']) {
      expect(find.text(label), findsOneWidget, reason: '缺少列 $label');
    }
  });

  testWidgets('槽位显示 1..4（值 0..3），范围上显示 Min/Max', (tester) async {
    await pumpPage(tester, const Size(1280, 900));
    expect(find.text('槽位 1'), findsOneWidget);
    expect(find.text('槽位 2'), findsOneWidget);
    // 两行槽位数值相同，因此各出现 2 次
    expect(find.text('最小: 1300'), findsNWidgets(2));
    expect(find.text('最大: 1700'), findsNWidgets(2));
  });

  testWidgets('功能下拉含官方 61 项 + 4 个分组标题', (tester) async {
    await pumpPage(tester, const Size(1280, 900));
    // 已选值直接显示为官方文案
    expect(find.text('RC 比率调整'), findsOneWidget);
    expect(find.text('推力 PID 衰减（TPA）调整'), findsOneWidget);

    // 展开第一个功能下拉（每行 4 个 int 下拉：当通道 / 功能 / 槽位 / via 通道）
    final dropdowns = find.byType(DropdownButton<int>);
    await tester.tap(dropdowns.at(1));
    await tester.pumpAndSettle();

    // 顶部两组的标题与条目
    expect(find.text('速率与 Expo'), findsWidgets);
    expect(find.text('PID 调参'), findsWidgets);
    expect(find.text('RC 偏航 Expo 调整'), findsWidgets);
    expect(find.text('手动俯仰和横滚速率调整'), findsWidgets);

    // 菜单可滚动：依次把后两组滚进视口再断言（一次性滚到底会越过中间标题）
    await tester.dragUntilVisible(
      find.text('导航与飞行'),
      find.byType(Scrollable).last,
      const Offset(0, -220),
    );
    await tester.pumpAndSettle();
    expect(find.text('导航与飞行'), findsWidgets);

    await tester.dragUntilVisible(
      find.text('多任务索引调整'),
      find.byType(Scrollable).last,
      const Offset(0, -220),
    );
    await tester.pumpAndSettle();
    expect(find.text('杂项'), findsWidgets);
    expect(find.text('多任务索引调整'), findsWidgets);

    // 关闭菜单，避免影响后续断言
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
  });

  testWidgets('手机 390 宽不溢出（表格转横向滚动）', (tester) async {
    await pumpPage(tester, const Size(390, 844));
    expect(tester.takeException(), isNull);
    expect(find.text('若启用'), findsOneWidget);
  });

  testWidgets('实时通道游标：轮询值 clamp 到 900~2100，按 AUX 通道定位', (tester) async {
    final provider = await pumpPage(tester, const Size(1280, 900));
    // 官方 adjustments.js:261 用 FC.RC.channels[auxIndex + 4]；
    // update_marker(:235-239) 把 500→900、2500→2100。
    provider.debugSeedLive([1000, 1000, 1000, 1000, 1500, 500, 2500]);
    await tester.pump();
    expect(provider.hasLiveRc, isTrue);
    InavAdjustmentRange at(int ch) => InavAdjustmentRange(
          slotIndex: 0,
          auxChannelIndex: ch,
          start: 1300,
          end: 1700,
          adjustmentFunction: 0,
          auxSwitchChannelIndex: 0,
        );
    expect(provider.channelValueOf(at(0)), 1500);
    expect(provider.channelValueOf(at(1)), 900);
    expect(provider.channelValueOf(at(2)), 2100);
    expect(provider.channelValueOf(at(6)), -1); // 超出实际通道数 → 无数据
    expect(tester.takeException(), isNull);
  });

  testWidgets('三端宽度 + 实时游标均不溢出', (tester) async {
    for (final size in [
      const Size(390, 844),
      const Size(834, 1112),
      const Size(1280, 900),
    ]) {
      final provider = await pumpPage(tester, size);
      provider.debugSeedLive([1000, 1000, 1000, 1000, 1500, 900, 2100]);
      await tester.pump();
      expect(tester.takeException(), isNull, reason: '$size 下出现溢出/异常');
    }
  });

  testWidgets('平板 834 宽不溢出', (tester) async {
    await pumpPage(tester, const Size(834, 1112));
    expect(tester.takeException(), isNull);
  });
}
