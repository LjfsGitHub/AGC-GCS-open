import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/providers/inav/advanced_tuning_provider.dart';
import 'package:agc_flutter/providers/msp_provider.dart';
import 'package:agc_flutter/screens/inav/pages/advanced_tuning_page.dart';
import 'package:agc_flutter/services/msp/msp_settings_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// 进阶调整页（对齐官方 `tabs/advanced_tuning.html` 699 行 / `advanced_tuning.js` 129 行）。
///
/// 官方要点：
/// - HTML 里共 102 个 `data-setting`，但 `inav_allow_dead_reckoning` 整块被
///   `<!-- -->` 注释掉（`advanced_tuning.html:503-509`），**实际渲染 101 个**；
/// - 平台三分支（`advanced_tuning.js:56-70`）：固定翼只露 `.airplaneTuning`、
///   多旋翼只露 `.multirotorTuning`、平台未知两套都露且都不显示平台后缀；
/// - `.notFixedWingTuning`（`advanced_tuning.html:491`）只有 `nav_rth_tail_first`，
///   固定翼下隐藏；
/// - 单位走 `js/settings.js:259-306` 的 `unitDisplayNames`：us→uS、deg→°、
///   cw→cW、decideg→deci°；没有 `data-unit` 的行不显示单位；
/// - 必填警告 `.inputRequiredWarning`（`main.css:63-65`）是 3px `#d40000`，
///   规则见 `advanced_tuning.js:94-112`。

/// 官方剔除注释后的渲染顺序（`data-setting` 出现顺序，共 101 项）。
const List<String> _officialOrder = [
  'nav_fw_launch_idle_thr', 'nav_fw_launch_idle_motor_delay',
  'nav_fw_launch_wiggle_to_wake_idle', 'nav_fw_launch_max_angle',
  'nav_fw_launch_motor_delay', 'nav_fw_launch_min_time',
  'nav_fw_launch_spinup_time', 'nav_fw_launch_thr',
  'nav_fw_launch_climb_angle', 'nav_fw_launch_timeout',
  'nav_fw_launch_max_altitude', 'nav_fw_launch_end_time',
  'nav_fw_land_approach_length',
  'nav_fw_land_final_approach_pitch2throttle_mod', 'nav_fw_land_glide_alt',
  'nav_fw_land_flare_alt', 'nav_fw_land_glide_pitch',
  'nav_fw_land_flare_pitch', 'nav_fw_land_max_tailwind', 'idle_power',
  'cruise_power', 'nav_fw_cruise_speed', 'rth_energy_margin',
  'nav_fw_min_thr', 'nav_fw_max_thr', 'nav_fw_cruise_thr',
  'nav_fw_allow_manual_thr_increase', 'fw_min_throttle_down_pitch',
  'nav_fw_pitch2thr', 'nav_fw_pitch2thr_smoothing',
  'nav_fw_pitch2thr_threshold', 'nav_fw_bank_angle',
  'nav_fw_manual_climb_rate', 'nav_fw_climb_angle', 'nav_fw_dive_angle',
  'nav_cruise_yaw_rate', 'nav_fw_loiter_radius', 'fw_loiter_direction',
  'nav_fw_control_smoothness', 'nav_fw_soaring_motor_stop',
  'nav_fw_soaring_pitch_deadband', 'nav_fw_alt_control_response',
  'nav_user_control_mode', 'nav_auto_speed', 'nav_max_auto_speed',
  'nav_manual_speed', 'nav_mc_auto_climb_rate', 'nav_mc_manual_climb_rate',
  'nav_mc_bank_angle', 'nav_mc_althold_throttle', 'nav_mc_hover_thr',
  'nav_mc_wp_slowdown', 'nav_mc_braking_speed_threshold',
  'nav_mc_braking_disengage_speed', 'nav_mc_braking_timeout',
  'nav_mc_braking_boost_factor', 'nav_mc_braking_boost_timeout',
  'nav_mc_braking_boost_speed_threshold',
  'nav_mc_braking_boost_disengage_speed', 'nav_mc_braking_bank_angle',
  'nav_rth_alt_mode', 'nav_rth_altitude', 'nav_rth_home_altitude',
  'nav_rth_climb_first', 'nav_rth_climb_first_stage_mode',
  'nav_rth_climb_first_stage_altitude', 'nav_rth_use_linear_descent',
  'nav_rth_linear_descent_start_distance', 'nav_rth_climb_ignore_emerg',
  'nav_rth_alt_control_override', 'nav_rth_trackback_mode',
  'nav_rth_trackback_distance', 'safehome_usage_mode',
  'safehome_max_distance', 'nav_rth_tail_first', 'nav_rth_allow_landing',
  'nav_min_rth_distance', 'nav_rth_abort_threshold',
  'failsafe_mission_delay', 'geozone_detection_distance',
  'geozone_avoid_altitude_range', 'geozone_safe_altitude_distance',
  'geozone_safehome_as_inclusive', 'geozone_safehome_zone_action',
  'geozone_mr_stop_distance', 'geozone_no_way_home_action',
  'nav_max_altitude', 'nav_overrides_motor_stop', 'nav_wp_radius',
  'nav_wp_max_safe_distance', 'nav_wp_load_on_boot',
  'nav_wp_enforce_altitude', 'nav_fw_wp_tracking_accuracy',
  'nav_fw_wp_tracking_max_angle', 'nav_fw_wp_turn_smoothing',
  'nav_wp_mission_restart', 'nav_land_maxalt_vspd',
  'nav_land_slowdown_maxalt', 'nav_land_slowdown_minalt',
  'nav_land_minalt_vspd', 'nav_emerg_landing_speed',
];

/// 分组边界：固定翼 0..41、多旋翼 42..59、通用 60..100（含末项）。
const int _airplaneEnd = 42;
const int _multirotorEnd = 60;

/// 官方 `<select>` 行（固件以枚举回传）。
const Set<String> _lookupNames = {
  'nav_fw_launch_wiggle_to_wake_idle',
  'fw_loiter_direction',
  'nav_user_control_mode',
  'nav_mc_althold_throttle',
  'nav_rth_alt_mode',
  'nav_rth_climb_first',
  'nav_rth_climb_first_stage_mode',
  'nav_rth_trackback_mode',
  'safehome_usage_mode',
  'nav_rth_allow_landing',
  'geozone_safehome_zone_action',
  'geozone_no_way_home_action',
  'nav_overrides_motor_stop',
  'nav_fw_wp_turn_smoothing',
  'nav_wp_mission_restart',
};

Map<String, MspSettingInfo> _buildInfos() {
  final out = <String, MspSettingInfo>{};
  for (var i = 0; i < _officialOrder.length; i++) {
    final name = _officialOrder[i];
    final isLookup = _lookupNames.contains(name);
    out[name] = MspSettingInfo(
      name: name,
      pgId: 1,
      type: MspSettingType.uint16,
      mode: isLookup ? 1 : 0,
      min: 0,
      max: 2000,
      index: i,
      lookupValues: isLookup ? const ['AUTO', 'MANUAL'] : null,
    );
  }
  return out;
}

Map<String, dynamic> _buildValues() {
  final out = <String, dynamic>{};
  for (final name in _officialOrder) {
    out[name] = _lookupNames.contains(name) ? 'AUTO' : 1000;
  }
  return out;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('集合与顺序（advanced_tuning.html）', () {
    test('官方渲染 101 项，被注释掉的只有 inav_allow_dead_reckoning', () {
      expect(_officialOrder.length, 101);
      expect(_officialOrder.contains('inav_allow_dead_reckoning'), isFalse);
    });

    test('provider 的 setting 名清单与页面渲染顺序逐项一致', () {
      // 这份表同时被搜索索引复用，所以不允许和页面顺序分叉。
      expect(inavAdvancedTuningSettingNames, _officialOrder);
    });
  });

  group('必填警告（advanced_tuning.js:94-112）', () {
    late InavAdvancedTuningProvider p;

    setUp(() {
      p = InavAdvancedTuningProvider(mspProvider: MspProvider());
      p.debugSeed(infos: _buildInfos(), values: _buildValues());
    });

    tearDown(() => p.dispose());

    test('怠速油门：延迟 > 0 且怠速油门 < 1150 才警告', () {
      p.setSettingValueByName('nav_fw_launch_idle_motor_delay', 0);
      p.setSettingValueByName('nav_fw_launch_wiggle_to_wake_idle', 'AUTO');
      p.setSettingValueByName('nav_fw_launch_idle_thr', 1000);
      expect(p.idleThrottleRequiredWarning, isFalse);

      p.setSettingValueByName('nav_fw_launch_idle_motor_delay', 500);
      expect(p.idleThrottleRequiredWarning, isTrue,
          reason: '延迟 500 且怠速 1000 < 1150');

      p.setSettingValueByName('nav_fw_launch_idle_thr', 1150);
      expect(p.idleThrottleRequiredWarning, isFalse, reason: '1150 不算低');
    });

    test('线性下降：启用后返航高度 < 1000cm 才警告', () {
      p.setSettingValueByName('nav_rth_use_linear_descent', 0);
      p.setSettingValueByName('nav_rth_home_altitude', 500);
      expect(p.linearDescentHomeAltRequiredWarning, isFalse);

      p.setSettingValueByName('nav_rth_use_linear_descent', 1);
      expect(p.linearDescentHomeAltRequiredWarning, isTrue);

      p.setSettingValueByName('nav_rth_home_altitude', 1000);
      expect(p.linearDescentHomeAltRequiredWarning, isFalse);
    });
  });

  group('页面（advanced_tuning.html）', () {
    Future<InavAdvancedTuningProvider> pumpPage(
      WidgetTester tester,
      Size size, {
      required int platformType,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final msp = MspProvider();
      final p = InavAdvancedTuningProvider(mspProvider: msp);
      addTearDown(p.dispose);
      p.debugSeed(
        infos: _buildInfos(),
        values: _buildValues(),
        platformType: platformType,
        // GEOZONE 位（bit 4）：官方 `advanced_tuning.js:72-74` 靠它决定
        // `#geozoneSettings` 显不显示。
        features: 1 << 4,
      );

      await tester.pumpWidget(
        ChangeNotifierProvider<InavAdvancedTuningProvider>.value(
          value: p,
          child: const MaterialApp(
            locale: Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: InavAdvancedTuningPage(autoLoad: false)),
          ),
        ),
      );
      await tester.pump();
      return p;
    }

    /// 按控件树顺序取出的 `CLI: <setting>` 提示，即实际渲染顺序。
    List<String> renderedOrder(WidgetTester tester) => [
          for (final t in tester.widgetList<Tooltip>(find.byType(Tooltip)))
            if ((t.message ?? '').startsWith('CLI: '))
              t.message!.substring(5),
        ];

    testWidgets('三端都能渲染全部区块', (tester) async {
      for (final size in const [Size(390, 844), Size(834, 1112), Size(1280, 800)]) {
        await pumpPage(tester, size, platformType: 2);
        expect(find.text('固定翼发射设置'), findsOneWidget, reason: '$size');
        expect(find.text('返航设置'), findsOneWidget, reason: '$size');
        expect(find.text('通用设置'), findsOneWidget, reason: '$size');
        expect(tester.takeException(), isNull, reason: '$size');
      }
    });

    testWidgets('平台未知：两套都渲染，顺序与官方 DOM 完全一致', (tester) async {
      await pumpPage(tester, const Size(1280, 800), platformType: 2);
      expect(renderedOrder(tester), _officialOrder);
    });

    testWidgets('固定翼：只露固定翼块，且隐藏 notFixedWingTuning（尾先返航）',
        (tester) async {
      await pumpPage(tester, const Size(1280, 800), platformType: 1);
      final order = renderedOrder(tester);
      expect(order, [
        for (var i = 0; i < _officialOrder.length; i++)
          if (i < _airplaneEnd || i >= _multirotorEnd)
            if (_officialOrder[i] != 'nav_rth_tail_first') _officialOrder[i],
      ]);
    });

    testWidgets('多旋翼：只露多旋翼块，尾先返航保留', (tester) async {
      await pumpPage(tester, const Size(1280, 800), platformType: 0);
      final order = renderedOrder(tester);
      expect(order, [
        for (var i = 0; i < _officialOrder.length; i++)
          if (i >= _airplaneEnd) _officialOrder[i],
      ]);
      expect(order.contains('nav_rth_tail_first'), isTrue);
    });

    testWidgets('标题按平台拼后缀（advanced_tuning.html:3）', (tester) async {
      await pumpPage(tester, const Size(1280, 800), platformType: 1);
      expect(find.textContaining('：固定翼'), findsOneWidget);

      await pumpPage(tester, const Size(1280, 800), platformType: 0);
      expect(find.textContaining('：多旋翼'), findsOneWidget);

      await pumpPage(tester, const Size(1280, 800), platformType: 2);
      expect(find.textContaining('：固定翼'), findsNothing);
      expect(find.textContaining('：多旋翼'), findsNothing);
    });

    testWidgets('单位用官方 unitDisplayNames 的显示名', (tester) async {
      await pumpPage(tester, const Size(1280, 800), platformType: 2);
      // settings.js:261-279：cw→cW、us→uS、deg→°、decideg→deci°。
      expect(find.text('cW'), findsWidgets);
      expect(find.text('uS'), findsWidgets);
      expect(find.text('°'), findsWidgets);
      expect(find.text('deci°'), findsWidgets);
      // 改之前的旧写法不该再出现。
      for (final stale in ['us', 'deg', 'decideg', 'cw', 'deg/s']) {
        expect(find.text(stale), findsNothing, reason: '仍残留单位 $stale');
      }
    });

    testWidgets('GEozone 关闭时整块不渲染（advanced_tuning.js:72-74）',
        (tester) async {
      final msp = MspProvider();
      final p = InavAdvancedTuningProvider(mspProvider: msp);
      addTearDown(p.dispose);
      p.debugSeed(
        infos: _buildInfos(),
        values: _buildValues(),
        platformType: 2,
        features: 0,
      );
      await tester.pumpWidget(
        ChangeNotifierProvider<InavAdvancedTuningProvider>.value(
          value: p,
          child: const MaterialApp(
            locale: Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: InavAdvancedTuningPage(autoLoad: false)),
          ),
        ),
      );
      await tester.pump();
      expect(renderedOrder(tester).contains('geozone_detection_distance'),
          isFalse);
    });
  });
}
