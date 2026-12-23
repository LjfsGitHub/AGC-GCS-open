import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/widgets/flight_control/compass_calibration_demo_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 罗盘校准「校准示意」六面 3D 演示：时间轴 + 弹窗三端布局与降级回归。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('六面时间轴', () {
    const timeline = CompassCalibrationDemoTimeline();

    test('六个姿态顺序与角度正确', () {
      expect(kCompassCalibrationDemoPoses.length, 6);
      expect(CompassCalibrationDemoTimeline.stepCount, 6);
      expect(kCompassCalibrationDemoPoses[0].rollDeg, 0);
      expect(kCompassCalibrationDemoPoses[1].rollDeg, -90); // 左侧朝下
      expect(kCompassCalibrationDemoPoses[2].rollDeg, 90); // 右侧朝下
      expect(kCompassCalibrationDemoPoses[3].pitchDeg, 90);
      expect(kCompassCalibrationDemoPoses[4].pitchDeg, -90);
      expect(kCompassCalibrationDemoPoses[5].rollDeg, 180);
    });

    test('每个面过渡后绕竖直轴转满一圈', () {
      const settle = CompassCalibrationDemoTimeline.settling;
      const spin = CompassCalibrationDemoTimeline.spinning;
      final start = timeline.frameAt(Duration.zero);
      expect(start.stepIndex, 0);
      expect(start.phase, CalibrationDemoPhase.settling);
      expect(start.yawDeg, 0);

      final spinStart = timeline.frameAt(settle);
      expect(spinStart.phase, CalibrationDemoPhase.spinning);
      expect(spinStart.yawDeg, 0);

      final half = timeline.frameAt(settle + Duration(milliseconds: spin.inMilliseconds ~/ 2));
      expect(half.phase, CalibrationDemoPhase.spinning);
      expect(half.yawDeg, closeTo(180, 1));

      final spinEnd = timeline.frameAt(settle + spin);
      expect(spinEnd.phase, CalibrationDemoPhase.holding);
      expect(spinEnd.yawDeg, 360);

      final next = timeline.frameAt(
          CompassCalibrationDemoTimeline.stepDuration + settle);
      expect(next.stepIndex, 1);
      expect(next.rollDeg, -90);
      expect(next.pitchDeg, 0);
    });

    test('六面循环且进度单调', () {
      final cycle = timeline.cycleDuration;
      expect(cycle, CompassCalibrationDemoTimeline.stepDuration * 6);
      expect(timeline.frameAt(cycle).stepIndex, 0);
      expect(timeline.frameAt(cycle + const Duration(milliseconds: 1))
          .stepIndex, 0);
      final a = timeline.frameAt(const Duration(seconds: 2));
      final b = timeline.frameAt(const Duration(seconds: 6));
      expect(b.totalProgress, greaterThan(a.totalProgress));
      expect(timeline.frameAt(cycle - const Duration(milliseconds: 2))
          .totalProgress, greaterThan(0.95));
    });

    test('变速只缩放时间轴，不改变姿态序列', () {
      const fast = CompassCalibrationDemoTimeline(speed: 2.0);
      const slow = CompassCalibrationDemoTimeline(speed: 0.5);
      expect(fast.scaledStepDuration.inMilliseconds,
          CompassCalibrationDemoTimeline.stepDuration.inMilliseconds ~/ 2);
      expect(slow.scaledStepDuration.inMilliseconds,
          CompassCalibrationDemoTimeline.stepDuration.inMilliseconds * 2);
      final fastStep1 = fast.frameAt(
          fast.scaledStepDuration +
              const Duration(milliseconds: 400)); // 2x 下的 settling
      expect(fastStep1.stepIndex, 1);
      expect(fastStep1.phase, CalibrationDemoPhase.spinning);
      expect(fastStep1.rollDeg, -90);
    });

    test('静止时量化帧相同，不触发重建', () {
      final a = timeline.frameAt(const Duration(milliseconds: 4100));
      final b = timeline.frameAt(const Duration(milliseconds: 4110));
      expect(a.sameAs(b), isTrue);
      final c = timeline.frameAt(const Duration(milliseconds: 2500));
      expect(a.sameAs(c), isFalse);
    });
  });

  group('校准示意弹窗', () {
    Future<void> pumpDialog(
      WidgetTester tester, {
      required Size screen,
      int mavType = 0,
      int initialStep = 0,
      bool force2d = false,
      Widget Function(BuildContext, CompassCalibrationDemoViewArgs)?
          viewBuilder,
    }) async {
      tester.view.physicalSize = screen;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(builder: (context) {
            return Center(
              child: ElevatedButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => CompassCalibrationDemoDialog(
                    mavType: mavType,
                    initialStep: initialStep,
                    force2d: force2d,
                    viewBuilder: viewBuilder,
                  ),
                ),
                child: const Text('open'),
              ),
            );
          }),
        ),
      ));
      await tester.tap(find.text('open'));
      // 不用 pumpAndSettle：演示定时器会持续调度帧。
      await tester.pump(const Duration(milliseconds: 300));
    }

    Future<void> unmount(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 200));
    }

    testWidgets('固定翼/多旋翼按 mavType 选模型，3D 角度随动画推进',
        (tester) async {
      final seen = <CompassCalibrationDemoViewArgs>[];
      await pumpDialog(
        tester,
        screen: const Size(1200, 800),
        mavType: 1, // MAV_TYPE_FIXED_WING
        viewBuilder: (context, args) {
          seen.add(args);
          return const SizedBox.expand(key: Key('fake3d'));
        },
      );
      expect(seen, isNotEmpty);
      expect(seen.last.modelName, 'twin_plane');
      expect(find.textContaining('校准示意'), findsOneWidget);
      expect(find.text('1/6'), findsOneWidget);
      expect(find.textContaining('正面朝上'), findsWidgets);

      seen.clear();
      await tester.pump(const Duration(milliseconds: 2000));
      expect(seen, isNotEmpty, reason: '动画应持续向 3D 视图注入姿态');
      expect(seen.last.yawDeg, greaterThan(0));
      expect(seen.last.yawDeg, lessThanOrEqualTo(360));
      expect(tester.takeException(), isNull);
      await unmount(tester);
    });

    testWidgets('未连接(mavType=0)时不显示 fallback BACK 卡片', (tester) async {
      final seen = <CompassCalibrationDemoViewArgs>[];
      await pumpDialog(
        tester,
        screen: const Size(1200, 800),
        mavType: 0,
        viewBuilder: (context, args) {
          seen.add(args);
          return const SizedBox.expand(key: Key('fake3d'));
        },
      );
      expect(seen.last.modelName, isNot('fallback'));
      expect(seen.last.modelName, 'twin_plane');
      await unmount(tester);
    });

    testWidgets('多旋翼机型映射为 quad_x', (tester) async {
      final seen = <CompassCalibrationDemoViewArgs>[];
      await pumpDialog(
        tester,
        screen: const Size(1200, 800),
        mavType: 2,
        viewBuilder: (context, args) {
          seen.add(args);
          return const SizedBox.expand(key: Key('fake3d'));
        },
      );
      expect(seen.last.modelName, 'quad_x');
      await unmount(tester);
    });

    testWidgets('暂停后不再注入，卸载无残留定时器', (tester) async {
      final seen = <CompassCalibrationDemoViewArgs>[];
      await pumpDialog(
        tester,
        screen: const Size(1000, 800),
        viewBuilder: (context, args) {
          seen.add(args);
          return const SizedBox.expand(key: Key('fake3d'));
        },
      );
      await tester.tap(find.byTooltip('暂停'));
      await tester.pump();
      seen.clear();
      await tester.pump(const Duration(milliseconds: 600));
      expect(seen, isEmpty, reason: '暂停后定时器必须停止');
      expect(tester.takeException(), isNull);
      await unmount(tester);
    });

    testWidgets('上一面/下一面可跳转，重播回到第一步', (tester) async {
      await pumpDialog(
        tester,
        screen: const Size(1000, 800),
        viewBuilder: (context, args) =>
            const SizedBox.expand(key: Key('fake3d')),
      );
      await tester.tap(find.byTooltip('下一面'));
      await tester.pump(const Duration(milliseconds: 60));
      expect(find.text('2/6'), findsOneWidget);
      await tester.tap(find.byTooltip('上一面'));
      await tester.pump(const Duration(milliseconds: 60));
      expect(find.text('1/6'), findsOneWidget);
      await tester.tap(find.byTooltip('重播'));
      await tester.pump(const Duration(milliseconds: 60));
      expect(find.text('1/6'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await unmount(tester);
    });

    testWidgets('initialStep 直接定位到指定面', (tester) async {
      await pumpDialog(
        tester,
        screen: const Size(1000, 800),
        initialStep: 2,
        viewBuilder: (context, args) =>
            const SizedBox.expand(key: Key('fake3d')),
      );
      expect(find.text('3/6'), findsOneWidget);
      expect(find.textContaining('右侧朝下'), findsWidgets);
      expect(tester.takeException(), isNull);
      await unmount(tester);
    });

    testWidgets('说明区六面示意图有 6 个可点击缩略图', (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: CompassCalibrationPoseStrip(mavType: 2),
          ),
        ),
      ));
      expect(find.byType(InkWell), findsNWidgets(6));
      expect(find.textContaining('点击示意图'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('3D 不可用时降级为六面 2D 图', (tester) async {
      await pumpDialog(
        tester,
        screen: const Size(1000, 800),
        force2d: true,
      );
      expect(find.textContaining('3D 不可用'), findsOneWidget);
      expect(find.textContaining('左侧朝下'), findsOneWidget);
      expect(find.textContaining('背面朝下'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await unmount(tester);
    });

    for (final screen in const <Size>[
      Size(360, 640), // 手机竖屏
      Size(740, 420), // 手机/Pad 横屏短屏
      Size(800, 900), // Pad 竖屏
      Size(1400, 900), // 桌面
    ]) {
      testWidgets('三端尺寸 ${screen.width.toInt()}x${screen.height.toInt()} 无溢出',
          (tester) async {
        await pumpDialog(
          tester,
          screen: screen,
          force2d: true,
        );
        // 弹窗主体的 SizedBox 是唯一同时显式指定宽高的盒子。
        final dialogBox = find.byWidgetPredicate(
          (w) =>
              w is SizedBox &&
              w.width != null &&
              w.height != null &&
              w.width! >= 280,
        );
        expect(dialogBox, findsOneWidget);
        final dialogSize = tester.getSize(dialogBox);
        expect(dialogSize.width, lessThanOrEqualTo(screen.width));
        expect(dialogSize.height, lessThanOrEqualTo(screen.height));
        expect(tester.takeException(), isNull);
        await unmount(tester);
      });
    }
  });
}
