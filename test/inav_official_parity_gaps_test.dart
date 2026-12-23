import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/models/inav/inav_configuration_models.dart';
import 'package:agc_flutter/models/inav/inav_failsafe_config.dart';
import 'package:agc_flutter/models/inav/inav_modes_models.dart';
import 'package:agc_flutter/models/inav/inav_osd.dart';
import 'package:agc_flutter/models/inav/inav_osd_extra_settings.dart';
import 'package:agc_flutter/models/inav/inav_osd_settings.dart';
import 'package:agc_flutter/models/inav/inav_pid_tuning_models.dart';
import 'package:agc_flutter/providers/inav/configuration_provider.dart';
import 'package:agc_flutter/providers/inav/failsafe_provider.dart';
import 'package:agc_flutter/providers/inav/modes_provider.dart';
import 'package:agc_flutter/providers/inav/osd_provider.dart';
import 'package:agc_flutter/providers/inav/pid_tuning_provider.dart';
import 'package:agc_flutter/providers/inav/receiver_provider.dart';
import 'package:agc_flutter/providers/inav_capabilities_provider.dart';
import 'package:agc_flutter/providers/msp_provider.dart';
import 'package:agc_flutter/screens/inav/pages/configuration_page.dart';
import 'package:agc_flutter/screens/inav/pages/failsafe_page.dart';
import 'package:agc_flutter/screens/inav/pages/modes_page.dart';
import 'package:agc_flutter/screens/inav/pages/osd_page.dart';
import 'package:agc_flutter/screens/inav/pages/pid_page.dart';
import 'package:agc_flutter/screens/inav/pages/receiver_page.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_settings_table.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 官方行为差异收口回归（只读镜像 commit 95504dc / v9.1.2）。
/// 六项：auxiliary Auto 选通道、receiver FrSky 门控+帮助、pid_tuning EZ Tune 联动、
/// osd 逐项控件、configuration 顶部警告、failsafe 单位/范围/帮助。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const sizes = <Size>[
    Size(390, 844), // 手机
    Size(834, 1112), // 平板
    Size(1280, 800), // 桌面
  ];

  void setSize(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  Widget host(Widget child) => MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: child),
      );

  // ── 1. auxiliary Auto 选通道 ─────────────────────────────────────────
  group('1 auxiliary.js:158-169/479-511 Auto 自动选通道', () {
    InavModeRange autoRange() => const InavModeRange(
        slotIndex: 0, id: 0, auxChannelIndex: -1, start: 1300, end: 1700);

    test('抖动最大的 AUX 通道（差值≥100）自动写入选中 Auto 的 range', () {
      final p = InavModesProvider(mspProvider: MspProvider());
      p.debugSetRssiChannel(3); // RSSI 是通道下标 2，不是 AUX
      p.debugSeedRanges([autoRange()]);
      // 基线帧（官方 fillPrevChannelsValues）
      p.applyAutoSelectChannel([1500, 1500, 1000, 1000, 1000, 1000, 1000, 1000]);
      // AUX2（下标 5）变动 300 → 应切到 aux=1（CH6）
      p.applyAutoSelectChannel([1500, 1500, 1000, 1000, 1000, 1300, 1000, 1000]);
      expect(p.ranges.first.auxChannelIndex, 1);
      p.dispose();
    });

    test('差值<100 不切换；抖动最大的恰好是 RSSI 时不切换（官方只排除最大值）', () {
      final p = InavModesProvider(mspProvider: MspProvider());
      p.debugSetRssiChannel(6); // 排除下标 5
      p.debugSeedRanges([autoRange()]);
      p.applyAutoSelectChannel([1500, 1500, 1000, 1000, 1000, 1000, 1000, 1000]);
      // 全部 <100 → 不动
      p.applyAutoSelectChannel([1500, 1500, 1000, 1000, 1050, 1020, 1000, 1000]);
      expect(p.ranges.first.auxChannelIndex, -1);
      // 最大变化落在 RSSI(下标5) → 官方直接 return，不挑次大的通道
      p.applyAutoSelectChannel([1500, 1500, 1000, 1000, 1050, 1300, 1070, 1000]);
      expect(p.ranges.first.auxChannelIndex, -1);
      p.dispose();
    });

    test('RSSI 非最大变化时切到抖动最大的普通 AUX 通道', () {
      final p = InavModesProvider(mspProvider: MspProvider());
      p.debugSetRssiChannel(6);
      p.debugSeedRanges([autoRange()]);
      p.applyAutoSelectChannel([1500, 1500, 1000, 1000, 1000, 1000, 1000, 1000]);
      // 下标6 变化 200（最大，非 RSSI）；下标5(RSSI) 仅 50 → 应切 aux=2
      p.applyAutoSelectChannel([1500, 1500, 1000, 1000, 1000, 1050, 1200, 1000]);
      expect(p.ranges.first.auxChannelIndex, 2);
      p.dispose();
    });

    for (final size in sizes) {
      testWidgets('${size.width.toInt()} 宽：Auto 选项 + 实时说明', (tester) async {
        setSize(tester, size);
        SharedPreferences.setMockInitialValues(<String, Object>{});
        final msp = MspProvider();
        final provider = InavModesProvider(mspProvider: msp);
        provider.debugSeedRanges([autoRange()]);
        await tester.pumpWidget(MultiProvider(
          providers: [
            ChangeNotifierProvider<MspProvider>.value(value: msp),
            ChangeNotifierProvider<InavModesProvider>.value(value: provider),
            ChangeNotifierProvider<InavCapabilitiesProvider>(
              create: (_) => InavCapabilitiesProvider(mspProvider: msp),
            ),
          ],
          child: host(const InavModesPage()),
        ));
        await tester.pump();
        // load() 离线失败后重新注入，确保 Auto 行在场
        provider.debugSeedRanges([autoRange()]);
        await tester.pump();
        expect(find.text('自动'), findsOneWidget);
        expect(find.textContaining('「自动」通道是实时的'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });

  // ── 2. receiver FrSky 门控 + 帮助 ────────────────────────────────────
  group('2 receiver.js:63-86 / receiver.html:5-9 FrSky 门控与安全提示', () {
    InavReceiverProvider seedProvider(String protocol, {bool isSerial = true}) {
      final p = InavReceiverProvider(mspProvider: MspProvider());
      p.debugSeed(
        receiverTypeLookup: const ['NONE', 'PWM', 'PPM', 'SERIAL', 'MSP'],
        receiverTypeIndex: isSerial ? 3 : 1,
        serialRxProviderLookup: const [
          'CRSF',
          'SBUS',
          'FPORT',
          'FPORT2',
          'FBUS',
          'IBUS',
        ],
        serialRxProviderIndex: const ['CRSF', 'SBUS', 'FPORT', 'FPORT2', 'FBUS', 'IBUS']
            .indexOf(protocol),
      );
      p.updateFrskyPitchRoll(false); // 让 _FrSkySection 有内容可渲染
      return p;
    }

    for (final proto in ['SBUS', 'FPORT', 'FPORT2', 'FBUS']) {
      test('$proto 命中官方白名单', () {
        final p = seedProvider(proto);
        expect(p.isFrSkyProtocol, isTrue);
        expect(p.isSerialReceiver, isTrue);
        p.dispose();
      });
    }
    for (final proto in ['CRSF', 'IBUS', 'SBUS X']) {
      test('$proto 不在白名单（精确匹配，非 contains）', () {
        final p = seedProvider(proto);
        expect(p.isFrSkyProtocol, isFalse);
        p.dispose();
      });
    }
    test('非 SERIAL 即使协议是 SBUS 也不显示 FrSky 块', () {
      final p = seedProvider('SBUS', isSerial: false);
      expect(p.isSerialReceiver, isFalse);
      p.dispose();
    });

    Future<void> pumpReceiver(WidgetTester tester, Size size,
        {required String protocol, required bool isSerial}) async {
      setSize(tester, size);
      final msp = MspProvider();
      final rp = seedProvider(protocol, isSerial: isSerial);
      addTearDown(rp.dispose);
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider<MspProvider>.value(value: msp),
          ChangeNotifierProvider<InavCapabilitiesProvider>(
            create: (_) => InavCapabilitiesProvider(mspProvider: msp),
          ),
          ChangeNotifierProvider<InavReceiverProvider>.value(value: rp),
        ],
        child: host(const InavReceiverPage()),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
    }

    for (final size in sizes) {
      testWidgets('${size.width.toInt()} 宽：SERIAL+SBUS 显示 FrSky、含红字警告',
          (tester) async {
        await pumpReceiver(tester, size, protocol: 'SBUS', isSerial: true);
        expect(find.text('FrSky 选项'), findsOneWidget);
        expect(find.textContaining('重要：'), findsOneWidget);
        expect(find.textContaining('飞行前阅读文档的失控保护章节'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('${size.width.toInt()} 宽：CRSF 隐藏 FrSky 块', (tester) async {
        await pumpReceiver(tester, size, protocol: 'CRSF', isSerial: true);
        expect(find.text('FrSky 选项'), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  });

  // ── 3. pid_tuning EZ Tune 联动隐藏 ───────────────────────────────────
  group('3 pid_tuning.js:243-250 EZ Tune 隐藏 not-for-ez-tune', () {
    InavRateProfile rate() => const InavRateProfile(
          stabilizedRollRateDps: 360,
          stabilizedPitchRateDps: 360,
          stabilizedYawRateDps: 180,
          stabilizedRollPitchExpoPercent: 70,
          stabilizedYawExpoPercent: 70,
          manualRollRate: 100,
          manualPitchRate: 100,
          manualYawRate: 100,
          manualRollPitchExpoPercent: 0,
          manualYawExpoPercent: 0,
          tpaRatePercent: 60,
          tpaBreakpoint: 1350,
          throttleMidPercent: 50,
          throttleExpoPercent: 0,
        );

    InavEzTune ez(bool enabled) => InavEzTune(
          enabled: enabled,
          filterHz: 100,
          axisRatio: 100,
          response: 100,
          damping: 100,
          stability: 100,
          aggressiveness: 100,
          rate: 100,
          expo: 100,
          snappiness: 100,
        );

    Future<InavPidTuningProvider> pumpPid(
        WidgetTester tester, Size size, bool ezEnabled) async {
      setSize(tester, size);
      final msp = MspProvider();
      final p = InavPidTuningProvider(mspProvider: msp);
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider<MspProvider>.value(value: msp),
          ChangeNotifierProvider<InavCapabilitiesProvider>(
            create: (_) => InavCapabilitiesProvider(mspProvider: msp),
          ),
          ChangeNotifierProvider<InavPidTuningProvider>.value(value: p),
        ],
        child: host(const InavPidPage()),
      ));
      await tester.pump();
      p.debugSeedPid(const InavPidData(banks: <InavPidRow>[]), rate: rate());
      p.setEzTune(ez(ezEnabled));
      await tester.pump();
      await tester.tap(find.text('Rates & Expo'));
      await tester.pump();
      return p;
    }

    for (final size in sizes) {
      testWidgets('${size.width.toInt()} 宽：EZ Tune 开启隐藏两张自稳卡',
          (tester) async {
        await pumpPid(tester, size, true);
        expect(find.text('自稳速率'), findsNothing);
        expect(find.text('自稳曲线'), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('${size.width.toInt()} 宽：EZ Tune 关闭显示两张自稳卡',
          (tester) async {
        await pumpPid(tester, size, false);
        expect(find.text('自稳速率'), findsOneWidget);
        expect(find.text('自稳曲线'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });

  // ── 4. osd 逐项控件 ──────────────────────────────────────────────────
  group('4 osd.js:2977-3036 元素列表 helpicon/可见性/位置', () {
    InavOsdProvider seedOsd() {
      final p = InavOsdProvider(mspProvider: MspProvider());
      p.debugSeed(
        counts: const InavOsdLayoutCounts(layoutCount: 1, itemCount: 20),
        layouts: [
          List<InavOsdItemPosition>.generate(
              20, (_) => const InavOsdItemPosition(x: 0, y: 0, isVisible: false)),
        ],
        preferences: InavOsdPreferences.defaults().copyWith(videoSystem: 1),
        alarms: InavOsdAlarms.defaults(),
        settingInfos: const {},
        settingValues: const {},
      );
      return p;
    }

    Future<InavOsdProvider> pumpOsd(WidgetTester tester, Size size) async {
      setSize(tester, size);
      final p = seedOsd();
      addTearDown(p.dispose);
      await tester.pumpWidget(ChangeNotifierProvider<InavOsdProvider>.value(
        value: p,
        child: host(const InavOsdPage()),
      ));
      await tester.pump();
      return p;
    }

    testWidgets('逐行有可见复选框 / 位置输入 / helpicon，并写入 provider', (tester) async {
      final p = await pumpOsd(tester, const Size(1280, 800));
      expect(find.byKey(const ValueKey('osd-visible-0')), findsOneWidget);
      expect(find.byKey(const ValueKey('osd-position-0')), findsOneWidget);
      expect(find.byType(InavSettingHelp), findsWidgets);

      await tester.tap(find.byKey(const ValueKey('osd-visible-0')));
      await tester.pump();
      expect(p.positionOf(layoutIndex: 0, itemId: 0)!.isVisible, isTrue);
      expect(p.isDirty, isTrue);

      // position=60 → x=60%30=0, y=60~/30=2（官方 LINE=30 换算）
      await tester.enterText(
          find.byKey(const ValueKey('osd-position-0')), '60');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      final pos = p.positionOf(layoutIndex: 0, itemId: 0)!;
      expect(pos.x, 0);
      expect(pos.y, 2);
    });

    for (final size in sizes) {
      testWidgets('${size.width.toInt()} 宽：逐项控件不溢出', (tester) async {
        await pumpOsd(tester, size);
        expect(find.byKey(const ValueKey('osd-visible-0')), findsOneWidget);
        expect(find.byKey(const ValueKey('osd-position-0')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });

  // ── 5. configuration 顶部警告 ────────────────────────────────────────
  group('5 configuration.html:5-9 顶部 configurationFeaturesHelp', () {
    Future<void> pumpConfig(WidgetTester tester, Size size) async {
      setSize(tester, size);
      final msp = MspProvider();
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider<MspProvider>.value(value: msp),
          ChangeNotifierProvider<InavCapabilitiesProvider>(
            create: (_) => InavCapabilitiesProvider(mspProvider: msp),
          ),
          ChangeNotifierProvider<InavConfigurationProvider>(
            create: (_) => InavConfigurationProvider(mspProvider: msp),
          ),
        ],
        child: host(const InavConfigurationPage()),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
    }

    for (final size in sizes) {
      testWidgets('${size.width.toInt()} 宽：两段 Note + 红字「不要」',
          (tester) async {
        await pumpConfig(tester, size);
        expect(find.textContaining('并非所有组合功能都有效'), findsOneWidget);
        expect(find.textContaining('不要'), findsOneWidget);
        expect(find.textContaining('关闭第一个端口的 MSP'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });

  // ── 6. failsafe 单位 / 范围 / 帮助 ───────────────────────────────────
  group('6 failsafe.html:10-66 单位/范围/helpicon', () {
    InavFailsafeConfig cfg() => const InavFailsafeConfig(
          failsafeDelay: 10,
          failsafeOffDelay: 20,
          failsafeThrottle: 1000,
          failsafeKillSwitch: 0,
          failsafeThrottleLowDelay: 0,
          failsafeProcedure: 0,
          failsafeRecoveryDelay: 0,
          failsafeFwRollAngle: 0,
          failsafeFwPitchAngle: 0,
          failsafeFwYawRate: 0,
          failsafeStickMotionThreshold: 0,
          failsafeMinDistance: 2000,
          failsafeMinDistanceProcedure: 0,
        );

    Future<InavFailsafeProvider> pumpFailsafe(
        WidgetTester tester, Size size) async {
      setSize(tester, size);
      final msp = MspProvider();
      final p = InavFailsafeProvider(mspProvider: msp);
      p.update(cfg());
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider<MspProvider>.value(value: msp),
          ChangeNotifierProvider<InavCapabilitiesProvider>(
            create: (_) => InavCapabilitiesProvider(mspProvider: msp),
          ),
          ChangeNotifierProvider<InavFailsafeProvider>.value(value: p),
        ],
        child: host(const InavFailsafePage()),
      ));
      await tester.pump();
      return p;
    }

    bool hasSuffix(Widget w, String unit) =>
        w is InputDecorator && w.decoration.suffixText == unit;

    testWidgets('4 个框带 dsec/us/cm 单位、5 个 helpicon，输入超范围被钳位',
        (tester) async {
      final p = await pumpFailsafe(tester, const Size(1280, 800));
      expect(find.byWidgetPredicate((w) => hasSuffix(w, 'dsec')), findsNWidgets(2));
      expect(find.byWidgetPredicate((w) => hasSuffix(w, 'us')), findsOneWidget);
      expect(find.byWidgetPredicate((w) => hasSuffix(w, 'cm')), findsOneWidget);
      expect(find.byType(InavSettingHelp), findsNWidgets(5));

      await tester.enterText(
          find.byKey(const ValueKey('failsafeDelay-0')), '300');
      expect(p.config!.failsafeDelay, 200); // max=200
    });

    for (final size in sizes) {
      testWidgets('${size.width.toInt()} 宽：单位/帮助不溢出', (tester) async {
        await pumpFailsafe(tester, size);
        expect(find.byWidgetPredicate((w) => hasSuffix(w, 'dsec')), findsNWidgets(2));
        expect(find.byType(InavSettingHelp), findsNWidgets(5));
        expect(tester.takeException(), isNull);
      });
    }
  });
}
