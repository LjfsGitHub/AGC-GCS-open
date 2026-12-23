import 'package:agc_flutter/screens/inav/widgets/inav_settings_table.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// pid_tuning「Filters」子页的 range 滑杆映射 / 表格结构 / 三端布局回归。
///
/// 官方依据：
/// - `tabs/pid_tuning.html:644-780`：`#subtab-filters` 4 段 `tab_subtitle` +
///   `settings-table settings-table--filtering` 两列表；
/// - `src/css/tabs/pid_tuning.css:14-91`：`th` `#828885` 白字 18em、`td` `#f3f3f3`、
///   边框 `#ccc`、首尾行 5px 圆角；
/// - `js/gui.js:371-460`：`sliderize()`，带 `data-normal-max` 时 `scaled*=2`、
///   阈值 `round(scaledMax*0.8)` 的非线性映射。
void main() {
  group('常量对齐官方 CSS', () {
    test('th 宽 18em（根字号 12px → 216px）、窄屏退 120px', () {
      expect(InavSettingsTable.labelWidth, 216);
      expect(InavSettingsTable.labelWidthNarrow, 120);
    });

    test('th/td 底色与描边（pid_tuning.css:14-28）', () {
      expect(InavSettingsTable.labelBg, const Color(0xFF828885));
      expect(InavSettingsTable.cellBg, const Color(0xFFF3F3F3));
      expect(InavSettingsTable.cellBorder, const Color(0xFFCCCCCC));
    });
  });

  group('range 映射（gui.js:371-460）', () {
    // gyro_main_lpf_hz：min 0 / max 500 / normal-max 250（pid_tuning.html:653）
    const spec = InavRangeSpec(min: 0, max: 500, normalMax: 250);

    test('量程换算：scaled=min*2..max*2，阈值 0.8', () {
      expect(spec.scaledMin, 0);
      expect(spec.scaledMax, 1000);
      expect(spec.threshold, 800);
      expect(spec.isNonLinear, isTrue);
    });

    test('位置 -> 值：前 80% 行程铺满细调区', () {
      expect(inavSettingRangeToValue(0, spec), 0);
      expect(inavSettingRangeToValue(400, spec), 125);
      expect(inavSettingRangeToValue(800, spec), 250); // 细调区上界
      expect(inavSettingRangeToValue(801, spec), 251); // 越过后进入粗调区
      expect(inavSettingRangeToValue(1000, spec), 500);
    });

    test('值 -> 位置', () {
      expect(inavSettingValueToRange(0, spec), 0);
      expect(inavSettingValueToRange(125, spec), 400);
      expect(inavSettingValueToRange(250, spec), 800);
      expect(inavSettingValueToRange(251, spec), 801);
      expect(inavSettingValueToRange(500, spec), 1000);
    });

    test('min 非 0 时 scaledMin 跟着翻倍（gui.js:380）', () {
      const s = InavRangeSpec(min: 20, max: 500, normalMax: 250);
      expect(s.scaledMin, 40);
      expect(inavSettingRangeToValue(40, s), 20);
      expect(inavSettingRangeToValue(800, s), 250);
      expect(inavSettingValueToRange(20, s), 40);
      expect(inavSettingValueToRange(500, s), 1000);
    });

    test('无 data-normal-max 时滑杆就是 min..max 线性', () {
      const s = InavRangeSpec(min: 0, max: 100);
      expect(s.isNonLinear, isFalse);
      expect(s.threshold, s.scaledMax);
      expect(inavSettingRangeToValue(37, s), 37);
      expect(inavSettingValueToRange(37, s), 37);
    });

    test('越界值夹到量程内', () {
      expect(inavSettingRangeToValue(-50, spec), 0);
      expect(inavSettingRangeToValue(5000, spec), 500);
      expect(inavSettingValueToRange(-5, spec), 0);
      expect(inavSettingValueToRange(999, spec), 1000);
    });
  });

  group('InavSettingRangeField', () {
    Widget host(Widget child) => MaterialApp(
          home: Scaffold(body: Center(child: child)),
        );

    testWidgets('数字框显示原始值、滑杆显示换算后的位置', (tester) async {
      await tester.pumpWidget(host(InavSettingRangeField(
        settingName: 'gyro_main_lpf_hz',
        value: 250,
        spec: const InavRangeSpec(min: 0, max: 500, normalMax: 250),
        enabled: true,
        onChanged: (_) {},
      )));
      await tester.pump();

      final slider = tester.widget<Slider>(
          find.byKey(const ValueKey('gyro_main_lpf_hz-slider')));
      expect(slider.value, 800);
      expect(slider.min, 0);
      expect(slider.max, 1000);

      final field = tester.widget<TextField>(
          find.byKey(const ValueKey('gyro_main_lpf_hz-input')));
      expect(field.controller!.text, '250');
    });

    testWidgets('数字框提交后夹到量程并回调', (tester) async {
      int? got;
      await tester.pumpWidget(host(InavSettingRangeField(
        settingName: 'dterm_lpf_hz',
        value: 100,
        spec: const InavRangeSpec(min: 0, max: 500, normalMax: 200),
        enabled: true,
        onChanged: (v) => got = v,
      )));
      await tester.enterText(
          find.byKey(const ValueKey('dterm_lpf_hz-input')), '999');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(got, 500);
    });

    testWidgets('只读时滑杆禁用', (tester) async {
      await tester.pumpWidget(host(InavSettingRangeField(
        settingName: 'rpm_gyro_min_hz',
        value: 10,
        spec: const InavRangeSpec(min: 0, max: 100),
        enabled: false,
        onChanged: (_) {},
      )));
      await tester.pump();
      final slider = tester.widget<Slider>(
          find.byKey(const ValueKey('rpm_gyro_min_hz-slider')));
      expect(slider.onChanged, isNull);
    });

    testWidgets('data-step=5 时滑杆按 5 吸附（tpa_breakpoint 口径）', (tester) async {
      int? got;
      await tester.pumpWidget(host(InavSettingRangeField(
        settingName: 'tpa_breakpoint',
        value: 1000,
        spec: const InavRangeSpec(min: 1000, max: 2000, step: 5),
        enabled: true,
        onChanged: (v) => got = v,
      )));
      await tester.pump();
      final slider = tester.widget<Slider>(
          find.byKey(const ValueKey('tpa_breakpoint-slider')));
      // (2000-1000)/5 = 200 个刻度
      expect(slider.divisions, 200);
      expect(got, isNull);
    });
  });

  group('InavSettingsTable', () {
    Widget host(Widget child, {double width = 1280}) => MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: width,
                child: SingleChildScrollView(child: child),
              ),
            ),
          ),
        );

    Widget sample() => InavSettingsTable(rows: [
          InavSettingTableRow(
            label: '主陀螺仪滤波器截止频率',
            control: InavSettingRangeField(
              settingName: 'a',
              value: 100,
              spec: const InavRangeSpec(min: 0, max: 500, normalMax: 250),
              enabled: true,
              onChanged: (_) {},
            ),
          ),
          InavSettingTableRow(
            label: '矩阵滤波器类型',
            control: InavSettingSelect(
              settingName: 'b',
              values: const ['2D', '3D'],
              value: '2D',
              enabled: true,
              onChanged: (_) {},
            ),
          ),
        ]);

    testWidgets('标签与控件都渲染，th 宽 216（桌面）', (tester) async {
      await tester.pumpWidget(host(sample()));
      await tester.pump();
      expect(find.text('主陀螺仪滤波器截止频率'), findsOneWidget);
      expect(find.text('矩阵滤波器类型'), findsOneWidget);
      expect(find.byKey(const ValueKey('a-slider')), findsOneWidget);
      expect(find.byKey(const ValueKey('b-select')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('三端宽度均不溢出（390 / 834 / 1280）', (tester) async {
      for (final w in <double>[390, 834, 1280]) {
        await tester.pumpWidget(host(sample(), width: w));
        await tester.pump();
        expect(tester.takeException(), isNull, reason: 'width=$w 溢出');
      }
    });
  });
}
