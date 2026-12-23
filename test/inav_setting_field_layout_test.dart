import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:agc_flutter/screens/inav/widgets/inav_setting_field.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_web_theme.dart';
import 'package:agc_flutter/services/msp/msp_settings_models.dart';

/// 通用 setting 字段的布局守卫。
///
/// `InavSettingField` 现在被 OSD（61 个 `osd_*`）等页面批量使用，
/// 一旦某个分支在窄列里溢出，整页都会红屏，所以三种类型都在
/// 「固定 118px 字段宽 + 窄容器」下过一遍。
void main() {
  Future<void> pumpField(
    WidgetTester tester,
    Widget field, {
    Size size = const Size(420, 300),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      theme: InavWebTheme.build(),
      home: Scaffold(body: Center(child: SizedBox(width: 300, child: field))),
    ));
  }

  const lookupInfo = MspSettingInfo(
    name: 'osd_units',
    pgId: 1,
    type: MspSettingType.uint8,
    mode: 0,
    min: 0,
    max: 4,
    index: 10,
    lookupValues: ['METRIC', 'IMPERIAL', 'UK', 'GA', 'METRIC (MPH)'],
  );

  const numberInfo = MspSettingInfo(
    name: 'osd_alt_alarm',
    pgId: 1,
    type: MspSettingType.int16,
    mode: 0,
    min: -1000,
    max: 5000,
    index: 11,
  );

  const boolInfo = MspSettingInfo(
    name: 'osd_sidebar_scroll_arrows',
    pgId: 1,
    type: MspSettingType.uint8,
    mode: 0,
    min: 0,
    max: 1,
    index: 12,
  );

  const stringInfo = MspSettingInfo(
    name: 'osd_switch_indicator_zero_name',
    pgId: 1,
    type: MspSettingType.string,
    mode: 0,
    min: 0,
    max: 0,
    index: 13,
  );

  testWidgets('枚举型画下拉且不溢出', (tester) async {
    await pumpField(
      tester,
      InavSettingField(
        label: '单位制式',
        info: lookupInfo,
        value: 0,
        onChanged: (_) {},
      ),
    );
    expect(find.byType(DropdownButtonFormField<int>), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('数值型画输入框且不溢出', (tester) async {
    await pumpField(
      tester,
      InavSettingField(
        label: '高度告警',
        info: numberInfo,
        value: 120,
        onChanged: (_) {},
      ),
    );
    expect(find.byType(TextFormField), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('0/1 型画勾选框', (tester) async {
    await pumpField(
      tester,
      InavSettingField(
        label: '侧边栏滚动箭头',
        info: boolInfo,
        value: 1,
        onChanged: (_) {},
      ),
    );
    expect(find.byType(Checkbox), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('字符串型画文本框', (tester) async {
    await pumpField(
      tester,
      InavSettingField(
        label: '开关 1 名称',
        info: stringInfo,
        value: 'ARM',
        onChanged: (_) {},
      ),
    );
    expect(find.byType(TextFormField), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('只读（onChanged 为空）时不抛异常', (tester) async {
    await pumpField(
      tester,
      const InavSettingField(
        label: '只读项',
        info: numberInfo,
        value: 5,
        onChanged: null,
      ),
    );
    expect(tester.takeException(), isNull);
  });
}
