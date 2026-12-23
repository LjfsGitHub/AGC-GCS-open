import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/models/telemetry_data.dart';
import 'package:agc_flutter/providers/telemetry_provider.dart';
import 'package:agc_flutter/screens/flight_control_settings/px4/px4_all_params_settings.dart';
import 'package:agc_flutter/screens/flight_control_settings/px4/px4_calibration_settings.dart';
import 'package:agc_flutter/screens/flight_control_settings/px4/px4_dronecan_settings.dart';
import 'package:agc_flutter/screens/flight_control_settings/px4/px4_gps_settings.dart';
import 'package:agc_flutter/screens/flight_control_settings/px4/px4_mode_settings.dart';
import 'package:agc_flutter/screens/flight_control_settings/px4/px4_output_settings.dart';
import 'package:agc_flutter/screens/flight_control_settings/px4/px4_overview_settings.dart';
import 'package:agc_flutter/screens/flight_control_settings/px4/px4_pid_settings.dart';
import 'package:agc_flutter/screens/flight_control_settings/px4/px4_power_settings.dart';
import 'package:agc_flutter/services/alert_service.dart';
import 'package:agc_flutter/providers/telemetry_speed_unit_provider.dart';
import 'package:agc_flutter/widgets/telemetry_hud/telemetry_hud_top_bar_config.dart';

/// PX4 9 个专属设置页的冒烟测试。
///
/// 目的：把「崩溃」与「空态漏显示」两类回归钉住，不校验具体布局，
/// 这样后续调整参数分组不会频繁失败。
///
/// 注意：不实例化真实 [TelemetryProvider] —— 它内部有周期性定时器，
/// 在 widget test 里会触发 `!timersPending` 断言。这里用一个轻量假实现，
/// 只提供页面真正读到的 surface（isConnected / parameters / mavType /
/// isLoadingParameters / requestFcScreenParameters）。
class _FakeTelemetry extends ChangeNotifier implements TelemetryProvider {
  _FakeTelemetry(this._params);

  final Map<String, double> _params;
  final List<String> requestedScreens = <String>[];

  @override
  Map<String, double> get parameters => Map.unmodifiable(_params);

  @override
  bool get isConnected => _params.isNotEmpty;

  @override
  bool get isLoadingParameters => false;

  final TelemetryData _data = TelemetryData()..mavType = 2; // 多旋翼

  @override
  TelemetryData get telemetryData => _data;

  @override
  AlertService get alertService => AlertService();

  @override
  bool get isArmedForDisplay => false;

  @override
  bool get isMspProtocol => false;

  @override
  void requestFcScreenParameters(
    String screenId, {
    bool forceRefresh = false,
    int? mavType,
  }) {
    requestedScreens.add(screenId);
  }

  // 其余接口在页面里不会被调用；用 noSuchMethod 兜住，避免逐条实现。
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  /// PX4 典型参数集（取自真机 AET U7 实测 818 项中的关键子集）。
  Map<String, double> px4Params() => <String, double>{
        'SYS_AUTOSTART': 4001,
        'SYS_AUTOCONFIG': 0,
        'SYS_MC_EST_GROUP': 2,
        'COM_FLTMODE1': 0,
        'COM_FLTMODE2': 2,
        'COM_FLTMODE3': 5,
        'COM_FLTMODE4': 17,
        'COM_FLTMODE5': 21,
        'COM_FLTMODE6': 22,
        'COM_ARM_WO_GPS': 1,
        'COM_ARM_SWISBTN': 0,
        'COM_ARM_AUTH_REQ': 0,
        'COM_ARM_CHK_ESCS': 0,
        'COM_LOW_BAT_ACT': 3,
        'COM_FAIL_ACT_T': 5.0,
        'COM_MOT_TEST_EN': 1,
        'CAL_GYRO0_ID': 0,
        'CAL_ACC0_ID': 0,
        'CAL_MAG0_ID': 0,
        'CAL_BARO0_ID': 0,
        'CAL_GYRO0_XOFF': 0.0,
        'CAL_ACC0_XOFF': 0.0,
        'CAL_MAG0_XOFF': 0.0,
        'SENS_BOARD_ROT': 0,
        'SENS_DPRES_OFF': 0.0,
        'CAL_ACC_PRIME': 0,
        'BAT1_N_CELLS': 6,
        'BAT1_SOURCE': 0,
        'BAT1_V_DIV': 18.1,
        'BAT1_A_PER_V': 36.4,
        'BAT1_V_CHARGED': 4.2,
        'BAT1_V_EMPTY': 3.5,
        'BAT2_N_CELLS': 0,
        'PWM_MAIN_MIN': 1000,
        'PWM_MAIN_MAX': 2000,
        'PWM_AUX_MIN': 1000,
        'PWM_AUX_MAX': 2000,
        'DSHOT_CONFIG': 0,
        'SYS_USE_IO': 1,
        'RC_MAP_FLTMODE': 5,
        'RC_MAP_ROLL': 1,
        'RC_MAP_PITCH': 2,
        'RC_MAP_THROTTLE': 3,
        'RC_MAP_YAW': 4,
        'RC1_MIN': 1000,
        'RC1_MAX': 2000,
        'MC_ROLL_P': 6.5,
        'MC_PITCH_P': 6.5,
        'MC_YAW_P': 2.8,
        'MC_ROLLRATE_P': 0.15,
        'MC_ROLLRATE_I': 0.2,
        'MC_ROLLRATE_D': 0.003,
        'MC_ROLLRATE_K': 1.0,
        'MPC_XY_P': 0.95,
        'MPC_Z_P': 1.0,
        'FW_PR_P': 0.08,
        'FW_RR_P': 0.06,
        'FW_YR_P': 0.05,
        'FW_R_TC': 0.4,
        'FW_AIRSPD_MIN': 10.0,
        'GPS_1_CONFIG': 101,
        'GPS_1_PROTOCOL': 1,
        'SER_GPS1_BAUD': 115200,
        'EKF2_GPS_CHECK': 21,
        'EKF2_GPS_P_GATE': 5.0,
        'UAVCAN_ENABLE': 0,
        'UAVCAN_BITRATE': 1000000,
        'RTL_RETURN_ALT': 60.0,
        'RTL_DESCEND_ALT': 30.0,
        'NAV_RCL_ACT': 2,
      };

  Widget host(Widget child, {Map<String, double>? params}) {
    final telemetry = _FakeTelemetry(params ?? <String, double>{});
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<TelemetryProvider>.value(value: telemetry),
        ChangeNotifierProvider(create: (_) => TelemetrySpeedUnitProvider()),
        ChangeNotifierProvider(create: (_) => TelemetryHudTopBarConfig()),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('zh'),
        home: Scaffold(body: child),
      ),
    );
  }

  Future<bool> noopSet(String name, double value) async => true;

  /// 9 个页面统一构造器表：新增页面时在这里补一条即可纳入冒烟覆盖。
  final pages = <String, Widget Function()>{
    'overview': () => Px4OverviewSettings(setParameterSync: noopSet),
    'calibration': () =>
        Px4CalibrationSettings(setParameterSync: noopSet, isPanelActive: true),
    'output': () => Px4OutputSettings(setParameterSync: noopSet),
    'mode': () => Px4ModeSettings(setParameterSync: noopSet),
    'power': () => Px4PowerSettings(setParameterSync: noopSet),
    'pid': () => Px4PidSettings(setParameterSync: noopSet),
    'gps': () => Px4GpsSettings(setParameterSync: noopSet),
    'dronecan': () => Px4DroneCanSettings(setParameterSync: noopSet),
    'allParams': () => Px4AllParamsSettings(setParameterSync: noopSet),
  };

  group('PX4 设置页空态（未连飞控 / 参数未加载）', () {
    for (final entry in pages.entries) {
      testWidgets('${entry.key} 空参数时不抛异常', (tester) async {
        await tester.pumpWidget(host(entry.value()));
        await tester.pump();
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('PX4 设置页参数齐全', () {
    for (final entry in pages.entries) {
      testWidgets('${entry.key} 有参数时能渲染', (tester) async {
        await tester.pumpWidget(host(entry.value(), params: px4Params()));
        await tester.pump();
        expect(tester.takeException(), isNull);
      });
    }
  });

  testWidgets('全部参数页可按参数名搜索', (tester) async {
    await tester.pumpWidget(
      host(Px4AllParamsSettings(setParameterSync: noopSet), params: px4Params()),
    );
    await tester.pump();

    expect(find.byType(TextField), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'BAT1');
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('参数未就绪时显示空态文案而非空白', (tester) async {
    await tester.pumpWidget(host(Px4PowerSettings(setParameterSync: noopSet)));
    await tester.pump();
    // Px4SettingsScaffold 在无参数且 renderWhenEmpty=false 时给出提示
    expect(find.textContaining('参数'), findsWidgets);
  });
}
