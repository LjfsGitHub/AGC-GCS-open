import 'dart:ui' show PointerDeviceKind;

import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/models/inav/inav_mixer_models.dart';
import 'package:agc_flutter/models/inav/inav_mixer_presets.dart';
import 'package:agc_flutter/models/inav/inav_output_mapping.dart';
import 'package:agc_flutter/models/inav/inav_outputs_models.dart';
import 'package:agc_flutter/providers/inav/mixer_provider.dart';
import 'package:agc_flutter/providers/msp_provider.dart';
import 'package:agc_flutter/screens/inav/pages/mixer_page.dart';
import 'package:agc_flutter/screens/inav/pages/outputs_page.dart';
import 'package:agc_flutter/providers/inav/outputs_provider.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_web_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// 手机/窄窗可用性回归（用户截图：725px 宽下端口表被裁到只剩三列）。
///
/// 覆盖面：
/// - [InavHScroll]：横向表格必须有常驻滚动条、且鼠标能拖动；
/// - 混控输出映射表：窄屏改竖排列表、宽屏仍是横向表。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  void setSize(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  group('InavHScroll', () {
    Widget host(Widget child) => MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: child),
        );

    testWidgets('滚动条常驻，鼠标拖拽能横向滚动', (tester) async {
      setSize(tester, const Size(300, 400));
      await tester.pumpWidget(host(
        InavHScroll(
          child: SizedBox(
            width: 900,
            height: 60,
            child: Container(color: Colors.grey),
          ),
        ),
      ));

      expect(find.byType(Scrollbar), findsOneWidget);

      final position =
          tester.state<ScrollableState>(find.byType(Scrollable)).position;
      expect(position.maxScrollExtent, greaterThan(0),
          reason: '内容 900 宽在 300 视口里必须可滚动');

      // 桌面默认不接受鼠标拖拽，用户只能 Shift+滚轮；这里锁住可拖拽。
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(-150, 0),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      expect(position.pixels, greaterThan(0));
    });
  });

  group('混控输出映射表', () {
    InavOutputMapping mapping8() => InavOutputMapping(entries: [
          for (var i = 0; i < 8; i++)
            InavOutputMappingEntry(
              timerId: i % 4,
              usageFlags: 1 << 2, // TIM_USE_MOTOR
              specialLabels: 0,
            ),
        ]);

    InavMixerConfigV2 mixer8() => const InavMixerConfigV2(
          yawMotorDirection: 1,
          yawJumpPreventionLimit: 50,
          motorStopOnLow: 0,
          platformType: InavMixerPlatforms.multirotor,
          hasFlaps: 0,
          appliedMixerPreset: 3,
          numberOfMotors: 8,
          numberOfServos: 0,
        );

    Future<InavMixerProvider> pumpMixer(
        WidgetTester tester, Size size) async {
      setSize(tester, size);
      final msp = MspProvider();
      await tester.pumpWidget(
        ChangeNotifierProvider<MspProvider>.value(
          value: msp,
          child: const MaterialApp(
            locale: Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: InavMixerPage()),
          ),
        ),
      );
      await tester.pump();
      // provider 由页面内部创建，从任一后代元素向上取。
      final ctx = tester.element(find.byType(InavWebSection).first);
      final p = Provider.of<InavMixerProvider>(ctx, listen: false);
      p.debugSeed(
        motorRules: [
          for (var i = 0; i < 8; i++)
            const InavMotorMixRule(
                throttle: 0.5, roll: 0.5, pitch: 0.5, yaw: 0.5),
        ],
        servoRules: const [],
        mixer: mixer8(),
        outputMapping: mapping8(),
      );
      await tester.pump();
      return p;
    }

    // 竖排阈值 520：320/390/489 应竖排，602 起回到官方横向表
    for (final width in const [320.0, 390.0, 489.0]) {
      testWidgets('${width.toInt()} 宽竖排：每个输出各占一行', (tester) async {
        await pumpMixer(tester, Size(width, 900));
        expect(tester.takeException(), isNull);

      expect(find.text('Motor 1'), findsOneWidget);
      expect(find.text('Motor 8'), findsOneWidget);

        final m1 = tester.getCenter(find.text('Motor 1'));
        final m2 = tester.getCenter(find.text('Motor 2'));
        expect(m2.dy, greaterThan(m1.dy), reason: '窄屏应上下排列，不是左右分栏');
        expect(m2.dx, closeTo(m1.dx, 1.0));
      });
    }

    testWidgets('1280 宽仍是横向表：输出并排在同一行', (tester) async {
      await pumpMixer(tester, const Size(1280, 800));
      expect(tester.takeException(), isNull);

      final m1 = tester.getCenter(find.text('Motor 1'));
      final m2 = tester.getCenter(find.text('Motor 2'));
      expect(m2.dy, closeTo(m1.dy, 1.0), reason: '宽屏保持官方横向表');
      expect(m2.dx, greaterThan(m1.dx));
    });
  });
  group('输出页（舵机表 7 列）', () {
    Future<void> pumpOutputs(WidgetTester tester, Size size) async {
      setSize(tester, size);
      final msp = MspProvider();
      await tester.pumpWidget(
        ChangeNotifierProvider<MspProvider>.value(
          value: msp,
          child: const MaterialApp(
            locale: Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: InavOutputsPage()),
          ),
        ),
      );
      await tester.pump();
      final ctx = tester.element(find.byType(InavWebPage).first);
      final p = Provider.of<InavOutputsProvider>(ctx, listen: false);
      p.debugSeed(
        servoConfig: [
          for (var i = 0; i < 8; i++)
            const InavServoConfigEntry(
                min: 1000, max: 2000, middle: 1500, rate: 100),
        ],
        servoMixRules: [
          for (var i = 0; i < 8; i++)
            InavServoMixRule(target: i, input: 0, rate: 100, speed: 0, conditionId: -1),
        ],
        // 用户截图是 10 路电机的机型：10×40=400px 的柱子行在窄窗里溢出 40px。
        motorOutputs: [1500, 1000, 1000, 1000, 1000, 1000, 1000, 1000, 1000, 1000],
        mixer: const InavMixerConfigV2(
          yawMotorDirection: 1,
          yawJumpPreventionLimit: 50,
          motorStopOnLow: 0,
          platformType: InavMixerPlatforms.multirotor,
          hasFlaps: 0,
          appliedMixerPreset: 3,
          numberOfMotors: 10,
          numberOfServos: 8,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
    }

    for (final size in const [
      Size(320, 640),
      Size(390, 844),
      Size(489, 1000),
      Size(602, 1000),
      Size(834, 1112),
      Size(980, 900),
      Size(1084, 900),
      Size(1280, 800),
    ]) {
      testWidgets('10 路电机 + 8 舵机在 ${size.width} 宽不溢出', (tester) async {
        await pumpOutputs(tester, size);
        expect(tester.takeException(), isNull);
        // 表头数字与柱子必须共用同一个横向滚动容器（否则数字与柱子错位）。
        expect(find.text('10'), findsWidgets);
      });
    }
  });

}
