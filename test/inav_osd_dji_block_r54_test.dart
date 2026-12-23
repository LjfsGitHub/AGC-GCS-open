import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/models/inav/inav_osd.dart';
import 'package:agc_flutter/models/inav/inav_osd_extra_settings.dart';
import 'package:agc_flutter/models/inav/inav_osd_settings.dart';
import 'package:agc_flutter/providers/inav/osd_provider.dart';
import 'package:agc_flutter/providers/msp_provider.dart';
import 'package:agc_flutter/screens/inav/pages/osd_page.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_setting_field.dart';
import 'package:agc_flutter/services/msp/msp_settings_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// R54：回收 `docs/inav_deferred.md` D-12 —— `osd` 的 DJI HD FPV 设置块。
///
/// 官方依据（只读镜像）：
/// - `tabs/osd.html:284-320`：`#dji_settings` 是独立 `gui_box.dji-hd-container`，
///   标题 `osd_dji_HD_FPV`；块内 7 个 `data-setting` —— `dji_esc_temp_source`
///   （:293 select）、`dji_rssi_source`（:297 select）、`osd_speed_source`（:301
///   select）、`dji_message_speed_source`（:305 select）、
///   `dji_use_name_for_messages`（:309 checkbox）、`dji_use_adjustments`（:314
///   checkbox）、`dji_cn_alternating_duration`（:318 number）。
/// - `tabs/osd.js:2828-2830`：`if (!HARDWARE.capabilities.isDjiHdFpv)
///   $('#dji_settings').hide();` —— 非 DJI 硬件整块不出现。
/// - 文案取 `locale/zh_CN/messages.json` 的 `osd_dji_*`。
void main() {
  InavOsdProvider seeded({bool hasDjiFpv = false, bool withDjiSettings = true}) {
    final p = InavOsdProvider(mspProvider: MspProvider());
    final infos = <String, MspSettingInfo>{};
    final values = <String, dynamic>{};
    var i = 0;

    final names = <String>[
      ...kInavOsdExtraSettings.map((d) => d.name),
      'osd_speed_source',
    ];
    for (final name in names) {
      if (!withDjiSettings && name.startsWith('dji_')) continue;
      final isString = name == 'pilot_name' || name == 'name';
      infos[name] = MspSettingInfo(
        name: name,
        pgId: 1,
        // `dji_cn_alternating_duration` 官方是 number（:318），其余 uint8。
        type: isString
            ? MspSettingType.string
            : (name == 'dji_cn_alternating_duration'
                ? MspSettingType.uint16
                : MspSettingType.uint8),
        mode: 0,
        min: 0,
        max: 255,
        index: i++,
      );
      values[name] = isString ? '' : 0;
    }

    p.debugSeed(
      counts: const InavOsdLayoutCounts(layoutCount: 1, itemCount: 168),
      layouts: [
        List<InavOsdItemPosition>.generate(
            168, (i) => const InavOsdItemPosition(x: 0, y: 0, isVisible: false)),
      ],
      preferences: InavOsdPreferences.defaults().copyWith(videoSystem: 1),
      alarms: InavOsdAlarms.defaults(),
      settingInfos: infos,
      settingValues: values,
      hasDjiFpv: hasDjiFpv,
    );
    addTearDown(p.dispose);
    return p;
  }

  Future<InavOsdProvider> pumpPage(WidgetTester tester,
      {bool hasDjiFpv = false, bool withDjiSettings = true}) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final p =
        seeded(hasDjiFpv: hasDjiFpv, withDjiSettings: withDjiSettings);
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('zh'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: ChangeNotifierProvider<InavOsdProvider>.value(
          value: p,
          child: const InavOsdPage(),
        ),
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    return p;
  }

  group('DJI 块：门控（osd.js:2828-2830）', () {
    testWidgets('非 DJI 硬件不出现该块', (tester) async {
      await pumpPage(tester, hasDjiFpv: false);
      expect(find.text('DJI 数字图传系统'), findsNothing);
      expect(find.text('ESC 温度来源'), findsNothing);
    });

    testWidgets('DJI 硬件出现该块，标题是官方 osd_dji_HD_FPV', (tester) async {
      await pumpPage(tester, hasDjiFpv: true);
      expect(find.text('DJI 数字图传系统'), findsOneWidget);
    });

    testWidgets('标题在英文环境是 DJI HD FPV', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final p = seeded(hasDjiFpv: true);
      await tester.pumpWidget(MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ChangeNotifierProvider<InavOsdProvider>.value(
            value: p,
            child: const InavOsdPage(),
          ),
        ),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('DJI HD FPV'), findsOneWidget);
    });

    testWidgets('固件没有这些 setting 时整块不出现', (tester) async {
      await pumpPage(tester, hasDjiFpv: true, withDjiSettings: false);
      expect(find.text('DJI 数字图传系统'), findsNothing);
    });
  });

  group('DJI 块：内容与顺序', () {
    test('组内顺序 = 官方 DOM（不含跨组的 osd_speed_source）', () {
      final p = seeded(hasDjiFpv: true);
      expect(
        p.osdSettingsOf(InavOsdSettingGroup.dji).map((d) => d.name).toList(),
        const [
          'dji_esc_temp_source',
          'dji_rssi_source',
          'dji_message_speed_source',
          'dji_use_name_for_messages',
          'dji_use_adjustments',
          'dji_cn_alternating_duration',
        ],
      );
    });

    test('osd_speed_source 不在补充清单里重复登记', () {
      expect(
        kInavOsdExtraSettings.where((d) => d.name == 'osd_speed_source'),
        isEmpty,
      );
      // 但生成清单里必须有它（官方 :301/:307 共用）
      expect(kInavOsdSettings.where((d) => d.name == 'osd_speed_source').length,
          1);
    });

    testWidgets('七行 label 全部渲染（含跨组复用的 GPS 速度来源）', (tester) async {
      await pumpPage(tester, hasDjiFpv: true);
      for (final zh in const [
        'ESC 温度来源',
        'RSSI 来源',
        'GPS 速度来源',
        '3D 速度来源',
        '使用飞行器名称显示消息和其他元素',
        '在飞行器名称中显示调整',
        '飞行器名称交替持续时间 (1/10 秒)',
      ]) {
        expect(find.text(zh), findsOneWidget, reason: '缺少 $zh');
      }
    });

    testWidgets('顺序：两列排布下仍按官方 DOM 逐行推进', (tester) async {
      await pumpPage(tester, hasDjiFpv: true);
      double y(String t) => tester.getRect(find.text(t)).top;
      double x(String t) => tester.getRect(find.text(t)).left;
      // 1280 宽下是两列（`_OsdSettingsSection` 的 c.maxWidth > 560）。
      // 行序：ESC|RSSI → GPS速度|3D速度 → 名称|调整 → 时长
      expect(y('ESC 温度来源'), y('RSSI 来源'));
      expect(x('ESC 温度来源'), lessThan(x('RSSI 来源')));
      expect(y('ESC 温度来源'), lessThan(y('GPS 速度来源')));
      expect(y('GPS 速度来源'), y('3D 速度来源'));
      expect(x('GPS 速度来源'), lessThan(x('3D 速度来源')));
      expect(y('GPS 速度来源'),
          lessThan(y('使用飞行器名称显示消息和其他元素')));
      expect(y('使用飞行器名称显示消息和其他元素'), y('在飞行器名称中显示调整'));
      expect(y('在飞行器名称中显示调整'),
          lessThan(y('飞行器名称交替持续时间 (1/10 秒)')));
    });
  });

  group('DJI 块：控件形态', () {
    test('三个 dji select 在 kInavOsdSelectSettings 里', () {
      expect(kInavOsdSelectSettings, contains('dji_esc_temp_source'));
      expect(kInavOsdSelectSettings, contains('dji_rssi_source'));
      expect(kInavOsdSelectSettings, contains('dji_message_speed_source'));
      // 官方 osd.html:301/307 也是 select
      expect(kInavOsdSelectSettings, contains('osd_speed_source'));
    });

    testWidgets('ESC 温度来源渲染成下拉而不是数字框', (tester) async {
      await pumpPage(tester, hasDjiFpv: true);
      final field = find
          .ancestor(
            of: find.text('ESC 温度来源'),
            matching: find.byType(InavSettingField),
          )
          .first;
      expect(
        find.descendant(
            of: field, matching: find.byType(DropdownButtonFormField<int>)),
        findsWidgets,
      );
    });

    testWidgets('交替时长是数字输入（官方 number，:318）', (tester) async {
      await pumpPage(tester, hasDjiFpv: true);
      final field = find
          .ancestor(
            of: find.text('飞行器名称交替持续时间 (1/10 秒)'),
            matching: find.byType(InavSettingField),
          )
          .first;
      expect(
        find.descendant(of: field, matching: find.byType(TextFormField)),
        findsWidgets,
      );
    });
  });
}
