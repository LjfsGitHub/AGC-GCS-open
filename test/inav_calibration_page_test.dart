import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/models/inav/inav_calibration_data.dart';
import 'package:agc_flutter/providers/inav/calibration_provider.dart';
import 'package:agc_flutter/providers/msp_provider.dart';
import 'package:agc_flutter/screens/inav/pages/calibration_page.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_web_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// 「校准」页布局回归测试（对齐官方 `tabs/calibration.html`，179 行）。
///
/// 官方 4 个 `gui_box_titlebar`：加速度计校准（含**嵌套**的加速度计数值子盒）、
/// 罗盘校准、光流计校准 = 左 75% / 右 25% 两栏（`calibration.css` + `calibration.html:6,74`）。
/// 三端尺寸必须同时成立：手机 390×844、平板 834×1112、桌面 1280×800。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// 一份「未校准、罗盘 + 光流都在」的出厂状态：
  /// accGain 全 4096 / accZero 全 0 正是官方 `FC.getAccelerometerCalibrated()`
  /// （`js/fc.js:847-851`）判定「未校准」的条件。
  InavCalibrationData factoryData({int accPosMask = 0}) => InavCalibrationData(
        accPosMask: accPosMask,
        accZeroX: 0,
        accZeroY: 0,
        accZeroZ: 0,
        accGainX: 4096,
        accGainY: 4096,
        accGainZ: 4096,
        magZeroX: -13,
        magZeroY: 27,
        magZeroZ: 41,
        magGainX: 1024,
        magGainY: 1013,
        magGainZ: 1101,
        opflowScale: 3.125,
      );

  Future<InavCalibrationProvider> pumpPage(
      WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final msp = MspProvider();
    // 不走 load()：无串口环境下 load 必然全失败，直接注状态更贴近「已连上」的版面。
    final provider = InavCalibrationProvider(mspProvider: msp);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<MspProvider>.value(value: msp),
          ChangeNotifierProvider<InavCalibrationProvider>.value(value: provider),
        ],
        child: const MaterialApp(
          locale: Locale('zh'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: InavCalibrationPage()),
        ),
      ),
    );
    await tester.pump();
    return provider;
  }

  const sizes = <String, Size>{
    '手机 390x844': Size(390, 844),
    '平板 834x1112': Size(834, 1112),
    '桌面 1280x800': Size(1280, 800),
  };

  for (final entry in sizes.entries) {
    testWidgets('校准页 4 个区块在${entry.key}下完整且不溢出', (tester) async {
      final p = await pumpPage(tester, entry.value);
      p.debugSeed(
        data: factoryData(),
        activeSensors: (1 << 2) | (1 << 5), // 罗盘 + 光流
        armingFlags: 0,
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      // 官方 4 个标题条（calibrationHead1 / 2 / 4 / 5）
      expect(find.text('加速度计校准'), findsOneWidget);
      expect(find.text('加速度计数值'), findsOneWidget);
      expect(find.text('罗盘校准'), findsOneWidget);
      expect(find.text('光流计校准'), findsOneWidget);

      // 6 张步骤图（calibration.html:25-48），未校准时 6 个 step 全用 *_grey.svg
      expect(find.byType(SvgPicture), findsNWidgets(6));
      // 官方 `stepTitle1..6` 在 zh_CN 里也是英文（`locale/zh_CN/messages.json`）
      expect(find.text('Step 1'), findsOneWidget);
      expect(find.text('Step 6'), findsOneWidget);

      // 罗盘 6 行（官方 MagXText..MagGainZText）
      for (final label in [
        'Zero X',
        'Zero Y',
        'Zero Z',
        'Gain X',
        'Gain Y',
        'Gain Z',
      ]) {
        expect(find.text(label), findsOneWidget, reason: '罗盘行 $label 缺失');
      }
      // 加速度计两行（官方 accZero / accGain）
      expect(find.text('加速度计零值'), findsOneWidget);
      expect(find.text('加速度计取值'), findsOneWidget);
      // 数值框内容
      expect(find.text('-13'), findsOneWidget);
      expect(find.text('3.125'), findsOneWidget);
    });
  }

  testWidgets('对齐官方：数据加载后「保存并重启」即可点（无需先改动）', (tester) async {
    final p = await pumpPage(tester, const Size(1280, 800));
    p.debugSeed(
      data: factoryData(accPosMask: 0x3F),
      activeSensors: (1 << 2) | (1 << 5),
      armingFlags: 0,
    );
    await tester.pump();

    // calibration.html:138 的保存按钮（configurationButtonSave）官方常亮；
    // 六面校准只写 RAM，落盘全靠这个按钮，不能按 isDirty 灰显。
    final saveBtn = tester.widget<InavWebPrimaryButton>(
        find.widgetWithText(InavWebPrimaryButton, '保存并重启'));
    expect(saveBtn.onPressed, isNotNull,
        reason: '校准完成后按钮必须可点：官方保存=写回校准数据+EEPROM+重启');
  });

  testWidgets('未校准显示「校准」按钮，已校准切「重置」按钮', (tester) async {
    final p = await pumpPage(tester, const Size(1280, 800));

    // 出厂默认值 → 官方 getAccelerometerCalibrated() 判为未校准
    p.debugSeed(data: factoryData(), activeSensors: 0x3F, armingFlags: 0);
    await tester.pump();
    expect(find.text('校准加速度计'), findsOneWidget);
    expect(find.text('重置加速度计校准'), findsNothing);

    // 增益/零偏非默认 + armingFlags bit13 清零 → 已校准
    p.debugSeed(
      data: factoryData().copyWith(
        accGainX: 4123,
        accGainY: 4090,
        accGainZ: 4104,
        accZeroX: 12,
        accZeroY: -7,
        accZeroZ: 3,
      ),
      armingFlags: 0x00100000, // 只置了别的位，bit13 为 0
    );
    await tester.pump();
    expect(find.text('重置加速度计校准'), findsOneWidget);
    expect(find.text('校准加速度计'), findsNothing);
  });

  testWidgets('armingFlags bit13（加速度计未校准）压过非默认增益', (tester) async {
    final p = await pumpPage(tester, const Size(1280, 800));
    p.debugSeed(
      data: factoryData().copyWith(accGainX: 4123, accZeroX: 12),
      // runtime_config.h:33 ARMING_DISABLED_ACCELEROMETER_NOT_CALIBRATED
      armingFlags: 1 << 13,
    );
    await tester.pump();
    expect(find.text('校准加速度计'), findsOneWidget);
    expect(find.text('重置加速度计校准'), findsNothing);
  });

  testWidgets('没有罗盘/光流时对应区块降透明度且按钮不可点', (tester) async {
    final p = await pumpPage(tester, const Size(1280, 800));
    p.debugSeed(data: factoryData(), activeSensors: 0, armingFlags: 0);
    await tester.pump();

    final magBtn = tester.widget<InavWebPrimaryButton>(
        find.widgetWithText(InavWebPrimaryButton, '校准罗盘'));
    final opflowBtn = tester.widget<InavWebPrimaryButton>(
        find.widgetWithText(InavWebPrimaryButton, '校准光流计'));
    expect(magBtn.onPressed, isNull);
    expect(opflowBtn.onPressed, isNull);
    // 官方 calibration.js:229-237：只把按钮与数值表降到 0.4
    expect(find.byType(Opacity), findsWidgets);
  });

  testWidgets('开始校准会立刻把 6 张步骤图复位为未完成', (tester) async {
    final p = await pumpPage(tester, const Size(1280, 800));
    p.debugSeed(data: factoryData(accPosMask: 0x3F), armingFlags: 0);
    await tester.pump();
    expect(p.accPanelMask, 0x3F);

    p.beginAccCalibration(); // 官方 calibration.js:139-145
    await tester.pump();
    expect(p.accPanelMask, 0);
    expect(p.isAccFullyCalibrated, isFalse);
  });

  /// R52：官方 `calibration.css:15-18` 给 `.tile` 默认 `background-size:140px` /
  /// `background-position-y:30px`，只有 `.step1` / `.step2`（`:79-97`）改成 185px / 10px。
  testWidgets('步骤 1、2 的图是 185px，步骤 3~6 是 140px（官方 CSS 口径）', (tester) async {
    final p = await pumpPage(tester, const Size(1280, 800));
    p.debugSeed(data: factoryData(), armingFlags: 0);
    await tester.pump();

    final svgs = tester.widgetList<SvgPicture>(find.byType(SvgPicture)).toList();
    expect(svgs.length, 6);
    expect([for (final s in svgs) s.width], [185.0, 185.0, 140.0, 140.0, 140.0, 140.0]);
  });

  /// R52：官方 `calibration.js:97-107` 的 `updateCalibrationSteps()` 只切
  /// `finished` / 灰两态（`finished` 才显示 `.indicator` 的 check.svg），
  /// 从不加 `active` —— 所以「完成 6 个」时是 6 张彩色图 + 6 个对勾。
  testWidgets('步骤图只有完成/未完成两态，完成时每格多一个对勾', (tester) async {
    final p = await pumpPage(tester, const Size(1280, 800));
    p.debugSeed(data: factoryData(accPosMask: 0), armingFlags: 0);
    await tester.pump();
    expect(find.byType(SvgPicture), findsNWidgets(6));

    p.debugSeed(data: factoryData(accPosMask: 0x3F), armingFlags: 0);
    await tester.pump();
    // 6 张非灰图 + 6 个 check.svg
    expect(find.byType(SvgPicture), findsNWidgets(12));

    final icons = tester
        .widgetList<SvgPicture>(find.byType(SvgPicture))
        .map((s) => (s.bytesLoader as SvgAssetLoader).assetName)
        .toList();
    expect(icons.where((n) => n.endsWith('_grey.svg')), isEmpty);
    expect(icons.where((n) => n.endsWith('check.svg')).length, 6);
  });
}
