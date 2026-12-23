import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/models/inav/inav_storage_models.dart';
import 'package:agc_flutter/providers/inav/blackbox_provider.dart';
import 'package:agc_flutter/providers/inav_capabilities_provider.dart';
import 'package:agc_flutter/providers/msp_provider.dart';
import 'package:agc_flutter/screens/inav/pages/blackbox_page.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_web_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// Blackbox / 板载日志页（对齐官方 `tabs/onboard_logging.html`）的布局回归测试。
///
/// 官方 6 个 `gui_box_titlebar`，其中「Blackbox Configuration」按
/// `blackbox-support` 状态出现一次（`onboard_logging.js:88-99`）：
///   - 支持时：配置（左栏）+ fields（右栏）+ 串口说明 + dataflash + SD 卡 = 5 个
///   - 不支持时：只显示「去开启 BLACKBOX」那一块 = 1 个
///
/// 三端尺寸必须同时成立：手机 390×844、平板 834×1112、桌面 1280×800。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<InavBlackboxProvider> pumpPage(
      WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final msp = MspProvider();
    final provider = InavBlackboxProvider(mspProvider: msp);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<MspProvider>.value(value: msp),
          ChangeNotifierProvider<InavBlackboxProvider>.value(value: provider),
          ChangeNotifierProvider<InavCapabilitiesProvider>(
            create: (_) => InavCapabilitiesProvider(mspProvider: msp),
          ),
        ],
        child: const MaterialApp(
          locale: Locale('zh'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: InavBlackboxPage()),
        ),
      ),
    );
    // initState 里的 load() 在无串口环境会立刻四项全失败，等它跑完再铺数据，
    // 否则迟到的 load 结果会把注入的状态覆盖掉。
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    return provider;
  }

  /// 一份「已连接、板载 dataflash + SD 卡都在」的典型状态。
  void seedFull(InavBlackboxProvider p) {
    p.debugSeed(
      features: 1 << InavBlackboxProvider.blackboxFeatureBit,
      dataflash: const InavDataflashSummary(
        ready: true,
        supported: true,
        sectors: 4096,
        totalSize: 8 * 1024 * 1024,
        usedSize: 2 * 1024 * 1024,
      ),
      sdcard: const InavSdcardSummary(
        supported: true,
        state: 4, // READY
        filesystemLastError: 0,
        freeSizeKb: 12000,
        totalSizeKb: 16000,
      ),
      config: const InavBlackboxConfig(
        supported: true,
        device: 1,
        rateNum: 1,
        rateDenom: 4,
        includeFlags: 0x0F,
      ),
    );
  }

  const sizes = <String, Size>{
    '手机 390x844': Size(390, 844),
    '平板 834x1112': Size(834, 1112),
    '桌面 1280x800': Size(1280, 800),
  };

  for (final entry in sizes.entries) {
    testWidgets('Blackbox 完整版面在${entry.key}下不溢出', (tester) async {
      final p = await pumpPage(tester, entry.value);
      seedFull(p);
      await tester.pump();

      expect(tester.takeException(), isNull);
      // 5 个区块标题全部在位（左栏配置 + 右栏 fields + 串口 + dataflash + SD）
      expect(find.text('Blackbox 配置'), findsOneWidget);
      expect(find.text('Blackbox 记录字段'), findsOneWidget);
      expect(find.text('外置串口记录设备'), findsOneWidget);
      // 标题 + 设备下拉里的同名选项（官方 option 文案也是 "On-board dataflash chip"）
      expect(find.text('板载 Dataflash 芯片'), findsWidgets);
      expect(find.text('板载 SD 卡'), findsOneWidget);
      // 官方 14 个 BLACKBOX_FEATURE_* 复选框（onboard_logging.js:24-39）
      expect(find.byType(Checkbox), findsNWidgets(1 + 14));
      // 底部保存按钮文案 = blackboxButtonSave「Save and Reboot」
      expect(find.text('保存并重启'), findsWidgets);

      await tester.pumpWidget(const SizedBox.shrink()); // 停掉 2s SD 轮询
    });
  }

  testWidgets('特性位未开时只显示「去开启 BLACKBOX」一块', (tester) async {
    final p = await pumpPage(tester, const Size(1280, 800));
    p.debugSeed(
      features: 0, // bit19 未开
      dataflash: const InavDataflashSummary(
        ready: true,
        supported: true,
        sectors: 4096,
        totalSize: 8 * 1024 * 1024,
        usedSize: 0,
      ),
      config: const InavBlackboxConfig(
        supported: true,
        device: 0,
        rateNum: 1,
        rateDenom: 4,
        includeFlags: 0,
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('Blackbox 配置'), findsOneWidget);
    expect(find.text('Blackbox 记录字段'), findsNothing);
    expect(find.text('板载 Dataflash 芯片'), findsNothing);
    // 只有「Blackbox 飞行数据记录器」这一个复选框
    expect(find.byType(Checkbox), findsOneWidget);
    expect(find.text('Blackbox 飞行数据记录器'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('dataflash 为空时擦除/导出按钮置灰', (tester) async {
    final p = await pumpPage(tester, const Size(1280, 800));
    p.debugSeed(
      features: 1 << InavBlackboxProvider.blackboxFeatureBit,
      dataflash: const InavDataflashSummary(
        ready: true,
        supported: true,
        sectors: 4096,
        totalSize: 8 * 1024 * 1024,
        usedSize: 0, // 官方 JS:271 usedSize==0 → .disabled
      ),
      config: const InavBlackboxConfig(
        supported: true,
        device: 1,
        rateNum: 1,
        rateDenom: 4,
        includeFlags: 0,
      ),
    );
    await tester.pump();

    final erase = tester.widget<InavWebOutlinedButton>(
        find.widgetWithText(InavWebOutlinedButton, '擦除 flash'));
    final save = tester.widget<InavWebOutlinedButton>(
        find.widgetWithText(InavWebOutlinedButton, '保存 flash 到文件…'));
    expect(erase.onPressed, isNull);
    expect(save.onPressed, isNull);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  group('日志速率下拉（官方 onboard_logging.js:182-222）', () {
    test('当前值不在预设档时插入并按比例落位', () {
      final p = InavBlackboxProvider(mspProvider: MspProvider());
      p.debugSeed(
        config: const InavBlackboxConfig(
          supported: true,
          device: 0,
          rateNum: 3,
          rateDenom: 7, // ≈0.4286，落在 1/3(0.333) 与 1/2(0.5) 之间
          includeFlags: 0,
        ),
      );
      final values = p.rateOptions.map((r) => r.value).toList();
      expect(values.contains('3/7'), isTrue);
      expect(values.indexOf('3/7'), values.indexOf('1/3') + 1);
      expect(values.last, '1/1');
      // 标签带百分比（JS:212）
      expect(
          p.rateOptions.firstWhere((r) => r.value == '3/7').label, '3/7 (43%)');
    });

    test('已在预设档时不重复插入（gcd 约分后比较）', () {
      final p = InavBlackboxProvider(mspProvider: MspProvider());
      p.debugSeed(
        config: const InavBlackboxConfig(
          supported: true,
          device: 0,
          rateNum: 2,
          rateDenom: 8, // 约分后 = 1/4，已在预设里
          includeFlags: 0,
        ),
      );
      final values = p.rateOptions.map((r) => r.value).toList();
      expect(values.where((v) => v == '1/4').length, 1);
      expect(values.contains('2/8'), isFalse);
    });
  });
}
