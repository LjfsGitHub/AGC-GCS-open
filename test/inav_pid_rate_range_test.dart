import 'package:agc_flutter/screens/inav/widgets/inav_settings_table.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// `pid_tuning` 的 Rates & Expo 子页那 3 根「该插但没插」的 range 滑杆（R45）。
///
/// 官方依据：
/// - `tabs/pid_tuning.html:551`：`heading_hold_rate_limit`
///   `data-setting="heading_hold_rate_limit" data-presentation="range"`；
/// - `tabs/pid_tuning.html:564/571`：`max_angle_inclination_rll` /
///   `max_angle_inclination_pit` 同样带 `data-presentation="range"`；
/// - `js/gui.js:371-460` 的 `sliderize()`：三者都没有 `data-normal-max`，
///   所以 `scaledMin/scaledMax = min/max`、`threshold = scaledMax`，滑杆线性；
/// - `src/css/tabs/pid_tuning.css:404-428`：标签 `width:150px`，
///   `input[type=range] { flex-grow:100 }`。
void main() {
  Widget host(Widget child) => MaterialApp(
        home: Scaffold(body: Center(child: SizedBox(width: 520, child: child))),
      );

  group('线性量程（无 data-normal-max 的 sliderize 分支）', () {
    // heading_hold_rate_limit：固件 0..65535 量级下界远大于常见值，这里取
    // 100..1000 模拟真实固件区间（`settings.js:165` 直接把 min/max 交给滑杆）。
    const spec = InavRangeSpec(min: 100, max: 1000);

    test('scaledMin/scaledMax 不翻倍，阈值即满量程', () {
      expect(spec.isNonLinear, isFalse);
      expect(spec.scaledMin, 100);
      expect(spec.scaledMax, 1000);
      expect(spec.threshold, 1000);
    });

    test('位置与值一一对应（线性）', () {
      for (final v in <int>[100, 137, 500, 999, 1000]) {
        expect(inavSettingRangeToValue(v, spec), v);
        expect(inavSettingValueToRange(v, spec), v);
      }
    });

    test('越界夹到 min..max', () {
      expect(inavSettingRangeToValue(0, spec), 100);
      expect(inavSettingRangeToValue(5000, spec), 1000);
      expect(inavSettingValueToRange(0, spec), 100);
      expect(inavSettingValueToRange(5000, spec), 1000);
    });
  });

  group('InavSettingRangeRow 结构对齐 pid-slider-row', () {
    testWidgets('标签 150px + 数字框 + 滑杆，三者同排', (tester) async {
      await tester.pumpWidget(host(InavSettingRangeRow(
        label: '航向保持速率 (°/s)',
        settingName: 'heading_hold_rate_limit',
        value: 400,
        spec: const InavRangeSpec(min: 100, max: 1000),
        enabled: true,
        onChanged: (_) {},
      )));

      expect(find.text('航向保持速率 (°/s)'), findsOneWidget);
      expect(find.byType(Slider), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);

      // 官方 `.pid-slider-row span { width:150px }`
      expect(InavSettingRangeRow.defaultLabelWidth, 150);
      final labelBox = tester.getSize(find
          .ancestor(
              of: find.text('航向保持速率 (°/s)'),
              matching: find.byType(SizedBox))
          .first);
      expect(labelBox.width, 150);

      // 数字框在滑杆左侧（`sliderize()` 把 `$range.insertAfter($input)`）
      final inputX = tester.getCenter(find.byType(TextField)).dx;
      final sliderX = tester.getCenter(find.byType(Slider)).dx;
      expect(inputX, lessThan(sliderX));
    });

    testWidgets('滑杆量程/初值取固件 min..max 与当前值', (tester) async {
      await tester.pumpWidget(host(InavSettingRangeRow(
        label: '横滚',
        settingName: 'max_angle_inclination_rll',
        value: 550,
        spec: const InavRangeSpec(min: 100, max: 900),
        enabled: true,
        onChanged: (_) {},
      )));

      final slider = tester.widget<Slider>(find.byType(Slider));
      expect(slider.min, 100);
      expect(slider.max, 900);
      expect(slider.value, 550);
      expect(find.text('550'), findsOneWidget);
    });

    testWidgets('拖到最右端回调满量程值', (tester) async {
      final seen = <int>[];
      await tester.pumpWidget(host(InavSettingRangeRow(
        label: '横滚',
        settingName: 'max_angle_inclination_rll',
        value: 100,
        spec: const InavRangeSpec(min: 100, max: 900),
        enabled: true,
        onChanged: seen.add,
      )));

      await tester.tap(find.byType(Slider)); // 点在轨道中点
      await tester.pump();
      expect(seen, isNotEmpty);
      final mid = seen.last;
      expect(mid, greaterThan(100));
      expect(mid, lessThan(900));

      // 直接驱动 onChanged 到端点，验证调用方拿到的就是原值（线性无缩放）
      final slider = tester.widget<Slider>(find.byType(Slider));
      slider.onChanged!(900);
      await tester.pump();
      expect(seen.last, 900);
    });

    testWidgets('禁用时不响应拖动', (tester) async {
      await tester.pumpWidget(host(InavSettingRangeRow(
        label: '俯仰',
        settingName: 'max_angle_inclination_pit',
        value: 400,
        spec: const InavRangeSpec(min: 100, max: 900),
        enabled: false,
        onChanged: (_) => fail('禁用态不应回调'),
      )));

      final slider = tester.widget<Slider>(find.byType(Slider));
      expect(slider.onChanged, isNull);
      expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
    });

    testWidgets('390 宽不溢出（数字框 75px + 剩余给滑杆）', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: InavSettingRangeRow(
            label: '航向保持速率 (°/s)',
            settingName: 'heading_hold_rate_limit',
            value: 400,
            spec: const InavRangeSpec(min: 100, max: 1000),
            enabled: true,
            onChanged: (_) {},
          ),
        ),
      ));

      expect(tester.takeException(), isNull);
      final sliderWidth = tester.getSize(find.byType(Slider)).width;
      expect(sliderWidth, greaterThan(100)); // 150 标签 + 75 框后仍有行程
    });
  });

  group('三行的量程来自固件 settings 字典', () {
    test('InavRangeSpec 由 MspSettingInfo 的 min/max 构造后保持线性', () {
      // 官方 `settings.js:165`：`GUI.sliderize(input, s.value, s.setting.min, s.setting.max)`
      const spec = InavRangeSpec(min: 100, max: 65535);
      expect(spec.isNonLinear, isFalse);
      expect(inavSettingRangeToValue(65535, spec), 65535);
      expect(inavSettingValueToRange(65535, spec), 65535);
    });
  });
}
