import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/models/inav/inav_pid_tuning_models.dart';
import 'package:agc_flutter/providers/inav/pid_tuning_provider.dart';
import 'package:agc_flutter/providers/msp_provider.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_pid_mechanics_subtab.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_settings_table.dart';
import 'package:agc_flutter/services/msp/msp_settings_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// pid_tuning「Mechanics」子页的结构 / 单位 / 小数位 / 三端布局回归。
///
/// 官方依据（官方镜像，只读）：
/// - `tabs/pid_tuning.html:781-905`：`#subtab-mechanics` 4 段 `tab_subtitle` +
///   4 张 `settings-table`，**13 行**（4 + 4 + 3 + 2）；
/// - 只有 5 行带 `data-presentation="range"`（`sliderize()` 才插滑杆），
///   其余 8 行是纯数字框（`js/gui.js:371` 只处理带该属性的输入）；
/// - `src/css/tabs/pid_tuning.css:1-12`：`.rate-tpa_input` 宽 150 / 高 20 /
///   1px silver / 圆角 3 / 12px 左对齐；
/// - `js/settings.js:259-306` + `main.css:2475-2484`：`data-unit` 叠在框内右侧，
///   `percent→%`、`msec→ms`、`deg→°`；
/// - `js/settings.js:556-566`：`data-step="0.001"` → 3 位小数。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  MspSettingInfo info(String name, int min, int max,
          {MspSettingType type = MspSettingType.uint16}) =>
      MspSettingInfo(
        name: name,
        pgId: 0,
        type: type,
        mode: 0,
        min: min,
        max: max,
        index: 1,
      );

  /// 逐行对齐 `pid_tuning.html:781-905` 的 13 行（名 / 量程 / 当前值）。
  InavPidTuningProvider seeded() {
    final p = InavPidTuningProvider(mspProvider: MspProvider());
    p.debugSeedPid(
      const InavPidData(banks: <InavPidRow>[]),
      rate: const InavRateProfile(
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
      ),
    );
    void seed(MspSettingInfo i, dynamic v) => p.debugSeedSetting(i, v);

    // 段 1：I-term 机械特性
    seed(info('mc_iterm_relax_cutoff', 1, 30), 15);
    seed(info('antigravity_gain', 0, 10, type: MspSettingType.float32), 1.05);
    seed(info('antigravity_accelerator', 0, 500,
        type: MspSettingType.float32), 5.0);
    seed(info('antigravity_cutoff_lpf_hz', 1, 50), 15);
    // 段 2：D-term 机械特性
    seed(info('d_boost_min', 0, 2, type: MspSettingType.float32), 0.5);
    seed(info('d_boost_max', 0, 2, type: MspSettingType.float32), 1.6);
    seed(info('d_boost_max_at_acceleration', 0, 100000), 5000);
    seed(info('d_boost_gyro_delta_lpf_hz', 10, 500), 80);
    // 段 3：推力 PID 衰减
    seed(info('tpa_rate', 0, 200, type: MspSettingType.uint8), 60);
    seed(info('tpa_breakpoint', 1000, 2000), 1350);
    seed(info('fw_tpa_time_constant', 0, 5000), 1500);
    // 段 4：固定翼水平调整
    seed(info('fw_level_pitch_trim', -10, 10,
        type: MspSettingType.float32), 2.5);
    seed(info('fw_yaw_iterm_freeze_bank_angle', 0, 90,
        type: MspSettingType.uint8), 30);
    return p;
  }

  Future<void> pumpMech(WidgetTester tester, Size size,
      {InavPidTuningProvider? provider, bool readOnly = false}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final p = provider ?? seeded();
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('zh'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SizedBox(
          width: size.width,
          child: SingleChildScrollView(
            child: InavPidMechanicsSubtab(p: p, readOnly: readOnly),
          ),
        ),
      ),
    ));
    await tester.pump();
  }

  group('InavSettingNumberField（无滑杆的数字框）', () {
    Widget host(Widget child) => MaterialApp(
          home: Scaffold(body: Center(child: child)),
        );

    testWidgets('0.001 精度按 3 位小数显示、去掉尾随 0', (tester) async {
      await tester.pumpWidget(host(InavSettingNumberField(
        settingName: 'antigravity_gain',
        value: 1.05,
        min: 0,
        max: 10,
        decimalPlaces: 3,
        enabled: true,
        onChanged: (_) {},
      )));
      await tester.pump();
      final f = tester.widget<TextField>(
          find.byKey(const ValueKey('antigravity_gain-number')));
      expect(f.controller!.text, '1.05');
    });

    testWidgets('整数模式不显示小数点', (tester) async {
      await tester.pumpWidget(host(InavSettingNumberField(
        settingName: 'd_boost_max_at_acceleration',
        value: 5000,
        min: 0,
        max: 100000,
        enabled: true,
        onChanged: (_) {},
      )));
      await tester.pump();
      final f = tester.widget<TextField>(
          find.byKey(const ValueKey('d_boost_max_at_acceleration-number')));
      expect(f.controller!.text, '5000');
    });

    testWidgets('提交越界夹到量程并回调', (tester) async {
      num? got;
      await tester.pumpWidget(host(InavSettingNumberField(
        settingName: 'd_boost_min',
        value: 0.5,
        min: 0,
        max: 2,
        decimalPlaces: 3,
        enabled: true,
        onChanged: (v) => got = v,
      )));
      await tester.enterText(
          find.byKey(const ValueKey('d_boost_min-number')), '9.9');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(got, 2);
    });

    testWidgets('小数按 step 位数四舍五入', (tester) async {
      num? got;
      await tester.pumpWidget(host(InavSettingNumberField(
        settingName: 'fw_level_pitch_trim',
        value: 0,
        min: -10,
        max: 10,
        decimalPlaces: 3,
        enabled: true,
        onChanged: (v) => got = v,
      )));
      await tester.enterText(
          find.byKey(const ValueKey('fw_level_pitch_trim-number')), '2.3456');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(got, 2.346);
    });

    testWidgets('data-unit 叠在框内右侧（suffixText）', (tester) async {
      await tester.pumpWidget(host(InavSettingNumberField(
        settingName: 'fw_level_pitch_trim',
        value: 2.5,
        min: -10,
        max: 10,
        decimalPlaces: 3,
        unitLabel: '°',
        enabled: true,
        onChanged: (_) {},
      )));
      await tester.pump();
      final f = tester.widget<TextField>(
          find.byKey(const ValueKey('fw_level_pitch_trim-number')));
      expect(f.decoration?.suffixText, '°');
    });

    testWidgets('只读时输入框禁用', (tester) async {
      await tester.pumpWidget(host(InavSettingNumberField(
        settingName: 'antigravity_accelerator',
        value: 5,
        min: 0,
        max: 500,
        decimalPlaces: 3,
        enabled: false,
        onChanged: (_) {},
      )));
      await tester.pump();
      final f = tester.widget<TextField>(
          find.byKey(const ValueKey('antigravity_accelerator-number')));
      expect(f.enabled, isFalse);
    });
  });

  group('Mechanics 子页结构（pid_tuning.html:781-905）', () {
    testWidgets('4 段 tab_subtitle + 13 行标签', (tester) async {
      await pumpMech(tester, const Size(1280, 800));

      for (final t in <String>[
        'I-term 机械特性',
        'D-term 机械特性',
        '推力PID衰减',
        '固定翼水平调整',
      ]) {
        expect(find.text(t), findsOneWidget, reason: '缺少分段标题 $t');
      }

      for (final t in <String>[
        'Iterm Relax 截止频率',
        '反重力增益',
        '反重力加速器',
        '反重力截止频率',
        '最小D-Boost比例',
        '最大D-Boost比例',
        '加速度最大D-Boost值[dps^2]',
        'D-Boost陀螺仪LPF',
        '推力PID衰减（TPA）',
        'TPA 起始点',
        '固定翼TPA时间常数',
        '水平调整 [deg]',
        'Yaw I-term 冻结倾斜角度',
      ]) {
        expect(find.text(t), findsOneWidget, reason: '缺少行 $t');
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('只有 5 行带滑杆，其余是纯数字框', (tester) async {
      await pumpMech(tester, const Size(1280, 800));

      for (final n in <String>[
        'mc_iterm_relax_cutoff',
        'd_boost_gyro_delta_lpf_hz',
        'tpa_rate',
        'tpa_breakpoint',
        'fw_yaw_iterm_freeze_bank_angle',
      ]) {
        expect(find.byKey(ValueKey('$n-slider')), findsOneWidget,
            reason: '$n 应有滑杆（data-presentation="range"）');
      }
      // 8 行纯数字框：官方没有 data-presentation，不插滑杆
      for (final n in <String>[
        'antigravity_gain',
        'antigravity_accelerator',
        'antigravity_cutoff_lpf_hz',
        'd_boost_min',
        'd_boost_max',
        'd_boost_max_at_acceleration',
        'fw_tpa_time_constant',
        'fw_level_pitch_trim',
      ]) {
        expect(find.byKey(ValueKey('$n-number')), findsOneWidget,
            reason: '$n 应为纯数字框');
        expect(find.byKey(ValueKey('$n-slider')), findsNothing,
            reason: '$n 官方没有滑杆');
      }
    });

    testWidgets('d_boost_gyro_delta_lpf_hz 走非线性（normal-max 160）', (tester) async {
      await pumpMech(tester, const Size(1280, 800));
      final s = tester.widget<Slider>(
          find.byKey(const ValueKey('d_boost_gyro_delta_lpf_hz-slider')));
      // min=10 max=500 normal-max=160 → scaled 20..1000，阈值 round(1000*0.8)=800
      expect(s.min, 20);
      expect(s.max, 1000);
    });

    testWidgets('tpa_breakpoint 按 data-step=5 吸附', (tester) async {
      await pumpMech(tester, const Size(1280, 800));
      final s = tester.widget<Slider>(
          find.byKey(const ValueKey('tpa_breakpoint-slider')));
      expect(s.min, 1000);
      expect(s.max, 2000);
      expect(s.divisions, 200); // (2000-1000)/5
    });

    testWidgets('data-unit 显示为 % / ms / °', (tester) async {
      await pumpMech(tester, const Size(1280, 800));

      final tpa = tester.widget<TextField>(
          find.byKey(const ValueKey('tpa_rate-input')));
      expect(tpa.decoration?.suffixText, '%');

      final tc = tester.widget<TextField>(
          find.byKey(const ValueKey('fw_tpa_time_constant-number')));
      expect(tc.decoration?.suffixText, 'ms');

      final trim = tester.widget<TextField>(
          find.byKey(const ValueKey('fw_level_pitch_trim-number')));
      expect(trim.decoration?.suffixText, '°');
    });

    testWidgets('0.001 字段的数字框文本带小数', (tester) async {
      await pumpMech(tester, const Size(1280, 800));
      final f = tester.widget<TextField>(
          find.byKey(const ValueKey('d_boost_max-number')));
      expect(f.controller!.text, '1.6');
    });

    testWidgets('缺少 setting 时行内提示「不支持」而不是崩溃', (tester) async {
      final p = InavPidTuningProvider(mspProvider: MspProvider());
      p.debugSeedPid(const InavPidData(banks: <InavPidRow>[]));
      await pumpMech(tester, const Size(1280, 800), provider: p);
      expect(find.textContaining('不支持'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('只读时滑杆禁用', (tester) async {
      await pumpMech(tester, const Size(1280, 800), readOnly: true);
      final s = tester.widget<Slider>(
          find.byKey(const ValueKey('mc_iterm_relax_cutoff-slider')));
      expect(s.onChanged, isNull);
    });
  });

  group('三端布局不溢出', () {
    for (final size in const <Size>[
      Size(390, 844), // 手机
      Size(834, 1112), // 平板
      Size(1280, 800), // 桌面
    ]) {
      testWidgets('${size.width.toInt()}×${size.height.toInt()}', (tester) async {
        await pumpMech(tester, size);
        expect(tester.takeException(), isNull, reason: '${size.width} 溢出');
      });
    }
  });
}
