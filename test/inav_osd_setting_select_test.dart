import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:agc_flutter/screens/inav/pages/osd_page.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_setting_field.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_web_theme.dart';
import 'package:agc_flutter/services/msp/msp_settings_models.dart';

/// OSD 设置区「官方是 `<select>` 的项必须是下拉」（R46）。
///
/// 官方依据：
/// - `tabs/osd.html` 共 25 个 `<select>`，其中 23 个走 settings API
///   （`:96-410`，`osd_units` 用 `data-setting-placeholder`），
///   2 个是手写下拉（`:11` 布局、`:67` 视频制式）；
/// - `js/settings.js:137` 的判据是**标签名**：`input.prop('tagName') == 'SELECT'`
///   时一律按 `min..max` 铺 `<option>`（`:153-159`），与固件是否给 lookup 表无关；
///   无 lookup 时选项文案就是数字本身（`:79-82`）；
/// - `js/settings.js:145-151`：`data-setting-invert-select="true"` 时
///   从 `max` 往 `min` 倒着铺（全仓仅 `osd_horizon_offset`，`tabs/osd.html:410`）。
void main() {
  Future<void> pumpField(
    WidgetTester tester,
    Widget field, {
    Size size = const Size(420, 300),
    double hostWidth = 300,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      theme: InavWebTheme.build(),
      home: Scaffold(
          body: Center(child: SizedBox(width: hostWidth, child: field))),
    ));
  }

  // 官方 osd.html 里同样画成 <select> 的纯数值项，例：
  // osd_switch_indicator_zero_channel（`:335`）通道号、osd_pan_servo_index（`:379`）。
  const channelInfo = MspSettingInfo(
    name: 'osd_switch_indicator_zero_channel',
    pgId: 1,
    type: MspSettingType.uint8,
    mode: 0,
    min: 0,
    max: 4,
    index: 20,
  );

  // osd_horizon_offset（`:410`）：负数在前，范围 -10..10。
  const horizonInfo = MspSettingInfo(
    name: 'osd_horizon_offset',
    pgId: 1,
    type: MspSettingType.int8,
    mode: 0,
    min: -10,
    max: 10,
    index: 21,
  );

  const unitsInfo = MspSettingInfo(
    name: 'osd_units',
    pgId: 1,
    type: MspSettingType.uint8,
    mode: 0,
    min: 0,
    max: 1,
    index: 22,
    lookupValues: ['METRIC', 'IMPERIAL'],
  );

  // 这一版 Flutter 的 `DropdownButtonFormField` 不再暴露 `items` / `value`，
  // 内部 builder 里才是真正的 `DropdownButton`，所以直接查内层控件。
  List<int?> itemValues(WidgetTester tester) {
    final dd =
        tester.widget<DropdownButton<int>>(find.byType(DropdownButton<int>));
    return dd.items!.map((e) => e.value).toList();
  }

  int? currentValue(WidgetTester tester) {
    final dd =
        tester.widget<DropdownButton<int>>(find.byType(DropdownButton<int>));
    return dd.value;
  }

  group('官方是 SELECT 的数值项', () {
    testWidgets('画下拉且选项按 min..max 升序铺满', (tester) async {
      await pumpField(
        tester,
        const InavSettingField(
          label: '开关 1 通道',
          info: channelInfo,
          value: 2,
          onChanged: null,
          forceSelect: true,
        ),
      );
      expect(find.byType(DropdownButtonFormField<int>), findsOneWidget);
      expect(find.byType(TextFormField), findsNothing);
      expect(itemValues(tester), <int>[0, 1, 2, 3, 4]);
      expect(tester.takeException(), isNull);
    });

    testWidgets('invert-select 时按 max→min 降序（负数在前）', (tester) async {
      await pumpField(
        tester,
        const InavSettingField(
          label: '地平线偏移',
          info: horizonInfo,
          value: -3,
          onChanged: null,
          forceSelect: true,
          invertOptions: true,
        ),
      );
      final values = itemValues(tester);
      expect(values.first, 10);
      expect(values.last, -10);
      expect(values.length, 21);
      // 严格递减（官方 for (ii = max; ii >= min; ii--)）。
      for (var i = 1; i < values.length; i++) {
        expect(values[i]! < values[i - 1]!, isTrue);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('当前值越界时夹到量程内而不是抛错', (tester) async {
      await pumpField(
        tester,
        const InavSettingField(
          label: '开关 1 通道',
          info: channelInfo,
          value: 29, // 固件只给 0..4
          onChanged: null,
          forceSelect: true,
        ),
      );
      expect(currentValue(tester), 4);
      expect(tester.takeException(), isNull);
    });
  });

  group('不受影响的分支', () {
    testWidgets('有 lookup 表时仍按 lookup 文案画下拉（不显示数字）', (tester) async {
      await pumpField(
        tester,
        const InavSettingField(
          label: '单位制式',
          info: unitsInfo,
          value: 1,
          onChanged: null,
          forceSelect: true,
        ),
      );
      expect(find.text('IMPERIAL'), findsOneWidget);
      expect(find.text('0'), findsNothing);
    });

    testWidgets('没标 forceSelect 的数值项仍是数字框', (tester) async {
      await pumpField(
        tester,
        const InavSettingField(
          label: '开关 1 通道',
          info: channelInfo,
          value: 2,
          onChanged: null,
        ),
      );
      expect(find.byType(TextFormField), findsOneWidget);
      expect(find.byType(DropdownButtonFormField<int>), findsNothing);
    });

    testWidgets('量程过大（≥1000 档）退化成数字框，不生成海量选项', (tester) async {
      const wide = MspSettingInfo(
        name: 'osd_alt_alarm',
        pgId: 1,
        type: MspSettingType.int16,
        mode: 0,
        min: -1000,
        max: 5000,
        index: 23,
      );
      await pumpField(
        tester,
        const InavSettingField(
          label: '高度告警',
          info: wide,
          value: 100,
          onChanged: null,
          forceSelect: true,
        ),
      );
      expect(find.byType(TextFormField), findsOneWidget);
    });
  });

  group('窄屏布局（手机 390）', () {
    testWidgets('21 档降序下拉在 390 宽下不溢出', (tester) async {
      await pumpField(
        tester,
        const InavSettingField(
          label: '地平线偏移',
          info: horizonInfo,
          value: -3,
          onChanged: null,
          forceSelect: true,
          invertOptions: true,
        ),
        size: const Size(390, 844),
        hostWidth: 366,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('官方 select 清单与模型一致', () {
    test('清单 23 项、全部是 osd.html 里的 <select>', () {
      expect(kInavOsdSelectSettings.length, 23);
      expect(kInavOsdSelectSettings.contains('osd_horizon_offset'), isTrue);
      // 手写下拉（我方布局选择）不在清单里，官方无此项。
      expect(kInavOsdSelectSettings.contains('osd_layouts'), isFalse);
      // R54 回收 D-12：DJI HD 块的三个 `dji_*_source` 也是官方 <select>
      // （`osd.html:293` / `:297` / `:305`）。
      expect(kInavOsdSelectSettings.contains('dji_rssi_source'), isTrue);
      expect(kInavOsdSelectSettings.contains('dji_esc_temp_source'), isTrue);
      expect(kInavOsdSelectSettings.contains('dji_message_speed_source'), isTrue);
    });

    test('invert 清单只有 osd_horizon_offset', () {
      expect(kInavOsdInvertSelectSettings, <String>{'osd_horizon_offset'});
    });
  });
}
