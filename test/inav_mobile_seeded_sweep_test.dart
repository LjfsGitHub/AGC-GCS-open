import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/models/inav/inav_led_strip.dart';
import 'package:agc_flutter/models/inav/inav_mixer_models.dart';
import 'package:agc_flutter/models/inav/inav_mixer_presets.dart';
import 'package:agc_flutter/models/inav/inav_modes_models.dart';
import 'package:agc_flutter/models/inav/inav_output_mapping.dart';
import 'package:agc_flutter/models/inav/inav_mission_models.dart';
import 'package:agc_flutter/models/inav/inav_outputs_models.dart';
import 'package:agc_flutter/models/inav/inav_pid_tuning_models.dart';
import 'package:agc_flutter/models/inav/inav_storage_models.dart';
import 'package:agc_flutter/models/inav/inav_osd.dart';
import 'package:agc_flutter/providers/inav/led_strip_provider.dart';
import 'package:agc_flutter/providers/inav/mixer_provider.dart';
import 'package:agc_flutter/providers/inav/modes_provider.dart';
import 'package:agc_flutter/providers/inav/blackbox_provider.dart';
import 'package:agc_flutter/providers/inav/mission_provider.dart';
import 'package:agc_flutter/providers/inav/pid_tuning_provider.dart';
import 'package:agc_flutter/providers/inav/programming_provider.dart';
import 'package:agc_flutter/providers/inav/osd_provider.dart';
import 'package:agc_flutter/providers/inav_capabilities_provider.dart';
import 'package:agc_flutter/providers/msp_provider.dart';
import 'package:agc_flutter/screens/inav/pages/led_page.dart';
import 'package:agc_flutter/screens/inav/pages/mixer_page.dart';
import 'package:agc_flutter/screens/inav/pages/modes_page.dart';
import 'package:agc_flutter/screens/inav/pages/blackbox_page.dart';
import 'package:agc_flutter/screens/inav/pages/mission_page.dart';
import 'package:agc_flutter/screens/inav/pages/pid_page.dart';
import 'package:agc_flutter/screens/inav/pages/programming_page.dart';
import 'package:agc_flutter/screens/inav/pages/osd_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

/// 手机宽度下「有数据才出现」的布局回归。
///
/// 上一轮的全页 sweep 用的是空态，抓不到按设备数据展开的行
/// ——输出页 10 路电机的柱子行就是这样漏掉的（用户截图
/// `OVERFLOWED BY 40 PIXELS`）。这里把各页按真实条目数量填满，
/// 再在 320~834 的连续宽度上过一遍。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// 真实窄窗宽度：320（小屏）、360/390（常见手机）、
  /// 489/602（用户截图里的两种窗口宽度）、834（平板）。
  const widths = <double>[320, 360, 390, 489, 602, 834];

  Future<void> pumpSeeded(
    WidgetTester tester,
    double width, {
    required Widget page,
    required MspProvider msp,
    required SingleChildWidget provider,
  }) async {
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<MspProvider>.value(value: msp),
          ChangeNotifierProvider<InavCapabilitiesProvider>(
            create: (_) => InavCapabilitiesProvider(mspProvider: msp),
          ),
          provider,
        ],
        child: MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: page),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
  }

  group('OSD 页（40 个元素 × 3 布局）', () {
    for (final w in widths) {
      testWidgets('OSD 在 ${w.toInt()} 宽不溢出', (tester) async {
        final msp = MspProvider();
        final osd = InavOsdProvider(mspProvider: msp)
          ..debugSeed(
            counts: const InavOsdLayoutCounts(layoutCount: 3, itemCount: 40),
            layouts: [
              for (var l = 0; l < 3; l++)
                [
                  for (var i = 0; i < 40; i++)
                    InavOsdItemPosition(
                        x: i % 30, y: i % 16, isVisible: i.isEven),
                ],
            ],
          );
        addTearDown(osd.dispose);
        await pumpSeeded(
          tester,
          w,
          page: const InavOsdPage(),
          msp: msp,
          provider: ChangeNotifierProvider<InavOsdProvider>.value(value: osd),
        );
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('LED 灯带页（32 颗灯）', () {
    for (final w in widths) {
      testWidgets('LED 灯带在 ${w.toInt()} 宽不溢出', (tester) async {
        final msp = MspProvider();
        final led = InavLedStripProvider(mspProvider: msp)
          ..debugSeed(
            leds: List<InavLedStripLed>.generate(
                32, (i) => InavLedStripLed.empty(i)),
          );
        addTearDown(led.dispose);
        await pumpSeeded(
          tester,
          w,
          page: const InavLedPage(),
          msp: msp,
          provider: ChangeNotifierProvider<InavLedStripProvider>.value(value: led),
        );
        expect(tester.takeException(), isNull);
      });
    }
  });
  // 混控页在 build 里自建 InavMixerProvider（会遮蔽外部注入），
  // 它的有数据回归在 `test/inav_narrow_layout_test.dart`（从后代元素取 provider）。

  group('编程页（20 条逻辑条件）', () {
    for (final w in widths) {
      testWidgets('编程在 ${w.toInt()} 宽不溢出', (tester) async {
        final msp = MspProvider();
        final prog = InavProgrammingProvider(mspProvider: msp)
          ..debugSeed(
            logicConditions: [
              for (var i = 0; i < 20; i++)
                const InavLogicCondition(
                  enabled: true,
                  activatorId: -1,
                  operation: 1,
                  operandAType: 0,
                  operandAValue: 0,
                  operandBType: 0,
                  operandBValue: 0,
                  flags: 0,
                ),
            ],
            logicConditionValues: List<int>.filled(20, 0),
            logicConfiguredMask: 0xFFFFF,
          );
        addTearDown(prog.dispose);
        await pumpSeeded(
          tester,
          w,
          page: const InavProgrammingPage(),
          msp: msp,
          provider: ChangeNotifierProvider<InavProgrammingProvider>.value(value: prog),
        );
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('PID 调整页（11 行 PID 数据）', () {
    for (final w in widths) {
      testWidgets('PID 在 ${w.toInt()} 宽不溢出', (tester) async {
        final msp = MspProvider();
        final pid = InavPidTuningProvider(mspProvider: msp)
          ..debugSeedPid(InavPidData(banks: [
            for (var i = 0; i < 11; i++)
              const InavPidRow(p: 45, i: 30, d: 20, ff: 60),
          ]));
        addTearDown(pid.dispose);
        await pumpSeeded(
          tester,
          w,
          page: const InavPidPage(),
          msp: msp,
          provider: ChangeNotifierProvider<InavPidTuningProvider>.value(value: pid),
        );
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('板载日志页（黑匣子配置）', () {
    for (final w in widths) {
      testWidgets('板载日志在 ${w.toInt()} 宽不溢出', (tester) async {
        final msp = MspProvider();
        final bb = InavBlackboxProvider(mspProvider: msp)
          ..debugSeed(
            features: 1 << 19,
            config: const InavBlackboxConfig(
              supported: true,
              device: 1,
              rateNum: 1,
              rateDenom: 4,
              includeFlags: 0x3FF,
            ),
          );
        addTearDown(bb.dispose);
        await pumpSeeded(
          tester,
          w,
          page: const InavBlackboxPage(),
          msp: msp,
          provider: ChangeNotifierProvider<InavBlackboxProvider>.value(value: bb),
        );
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('模式页（16 条模式区间）', () {
    for (final w in widths) {
      testWidgets('辅助模式在 ${w.toInt()} 宽不溢出', (tester) async {
        final msp = MspProvider();
        final modes = InavModesProvider(mspProvider: msp)
          ..debugSeedRanges([
            for (var i = 0; i < 16; i++)
              InavModeRange(
                slotIndex: i,
                id: i % 8,
                auxChannelIndex: i % 4,
                start: 1300,
                end: 1700,
              ),
          ])
          ..debugSeedLive(
            rc: [1500, 1500, 1000, 1500, 1500, 1500, 1500, 1500],
            boxIds: List<int>.generate(8, (i) => i),
          );
        addTearDown(modes.dispose);
        await pumpSeeded(
          tester,
          w,
          page: const InavModesPage(),
          msp: msp,
          provider: ChangeNotifierProvider<InavModesProvider>.value(value: modes),
        );
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('任务页（12 个航点）', () {
    InavWaypoint wp(int no) => InavWaypoint(
          number: no,
          action: 1,
          latE7: 300000000 + no * 1000,
          lonE7: 1200000000 + no * 1000,
          altCm: 5000,
          p1: 0,
          p2: 0,
          p3: 0,
          endMission: 0,
        );

    for (final w in widths) {
      testWidgets('任务控制在 ${w.toInt()} 宽不溢出', (tester) async {
        final msp = MspProvider();
        final mission = InavMissionProvider(mspProvider: msp)
          ..debugSeed(
            info: const InavMissionInfo(
                maxWaypoints: 120, validMission: 1, busyPoints: 0),
            waypoints: [for (var i = 1; i <= 12; i++) wp(i)],
            filename: 'sweep.mission',
          );
        addTearDown(mission.dispose);
        await pumpSeeded(
          tester,
          w,
          page: const InavMissionPage(),
          msp: msp,
          provider: ChangeNotifierProvider<InavMissionProvider>.value(
              value: mission),
        );
        expect(tester.takeException(), isNull);
      });
    }
  });

}
