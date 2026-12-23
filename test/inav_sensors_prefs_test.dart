import 'package:agc_flutter/providers/inav/sensors_provider.dart';
import 'package:agc_flutter/providers/msp_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// `sensors` 页 10 个刷新/缩放下拉的**跨会话存档**（官方 `store`）。
///
/// 官方两个 blob：`sensor_settings`（rates + scales，`tabs/sensors.js:365/400`）
/// 与 `graphs_enabled`（8 个复选框，`:266/269`）。桌面版拆成 `inav_sensor_*` 逐项键。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  InavSensorsProvider make() {
    final p = InavSensorsProvider(mspProvider: MspProvider());
    addTearDown(p.dispose);
    return p;
  }

  test('候选表与官方 html 的 option 逐档一致', () {
    // tabs/sensors.html:31-40 等 10 个 select 全是这 9 档。
    expect(kInavSensorRateOptions, [10, 20, 30, 40, 50, 100, 250, 500, 1000]);
    expect(kInavSensorGyroScaleOptions, [100, 500, 1000, 2000]); // :45-50
    expect(kInavSensorAccelScaleOptions, [0.5, 1, 2]); // :91-95
    expect(kInavSensorMagScaleOptions, [0.5, 1]); // :137-141
  });

  test('无存档时保持 html 的 selected 默认项', () async {
    SharedPreferences.setMockInitialValues({});
    final p = make();
    await p.loadPrefs();

    // html 默认：gyro/accel/mag/airspeed=50、baro/sonar=100、debug=500。
    expect(p.gyroRate, 50);
    expect(p.accelRate, 50);
    expect(p.magRate, 50);
    expect(p.airspeedRate, 50);
    expect(p.baroRate, 100);
    expect(p.sonarRate, 100);
    expect(p.debugRate, 500);
    // 缩放默认：gyro=2000 / accel=2 / mag=1。
    expect(p.gyroScale, 2000);
    expect(p.accelScale, 2);
    expect(p.magScale, 1);
    // 复选框默认勾前 4 个（js:276）。
    expect(p.isEnabled(InavSensorGraph.gyro), isTrue);
    expect(p.isEnabled(InavSensorGraph.baro), isTrue);
    expect(p.isEnabled(InavSensorGraph.sonar), isFalse);
    expect(p.isEnabled(InavSensorGraph.debug), isFalse);
  });

  test('存档回填刷新率 / 缩放 / 复选框', () async {
    SharedPreferences.setMockInitialValues({
      'inav_sensor_rate_gyro': 250,
      'inav_sensor_rate_debug': 1000,
      'inav_sensor_scale_gyro': 500.0,
      'inav_sensor_scale_accel': 0.5,
      'inav_sensor_on_sonar': true,
      'inav_sensor_on_baro': false,
    });
    final p = make();
    await p.loadPrefs();

    expect(p.gyroRate, 250);
    expect(p.debugRate, 1000);
    expect(p.baroRate, 100, reason: '未存档的项保持默认');
    expect(p.gyroScale, 500);
    expect(p.accelScale, 0.5);
    expect(p.magScale, 1);
    expect(p.isEnabled(InavSensorGraph.sonar), isTrue);
    expect(p.isEnabled(InavSensorGraph.baro), isFalse);
  });

  test('存档值不在候选表里时保留默认（不复制官方的 NaN 路径）', () async {
    // 官方 `$().val(unknown)` 会清空选中 → parseInt(null) = NaN → 传进 interval.add。
    SharedPreferences.setMockInitialValues({
      'inav_sensor_rate_gyro': 12345,
      'inav_sensor_scale_gyro': 300.0,
    });
    final p = make();
    await p.loadPrefs();

    expect(p.gyroRate, 50);
    expect(p.gyroScale, 2000);
  });

  test('改下拉后立即落盘，且只写自己那一项', () async {
    SharedPreferences.setMockInitialValues({});
    final p = make();

    p.setRate(InavSensorGraph.gyro, 100);
    p.setScale(InavSensorGraph.mag, 0.5);
    p.setEnabled(InavSensorGraph.debug, true);
    // 落盘是 unawaited 的，让微任务跑完。
    await Future<void>.delayed(Duration.zero);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('inav_sensor_rate_gyro'), 100);
    expect(prefs.getDouble('inav_sensor_scale_mag'), 0.5);
    expect(prefs.getBool('inav_sensor_on_debug'), isTrue);
    expect(prefs.getInt('inav_sensor_rate_accel'), isNull);
    expect(prefs.getDouble('inav_sensor_scale_gyro'), isNull);
  });

  test('温度流没有速率下拉，写它不落盘也不通知节拍', () async {
    SharedPreferences.setMockInitialValues({});
    final p = make();

    p.setRate(InavSensorGraph.temperature, 250);
    await Future<void>.delayed(Duration.zero);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('inav_sensor_rate_temperature'), isNull);
    // 不支持缩放的曲线同理（官方只有 gyro/accel/mag 三个 `*_scale`）。
    p.setScale(InavSensorGraph.baro, 5);
    await Future<void>.delayed(Duration.zero);
    expect(prefs.getDouble('inav_sensor_scale_baro'), isNull);
  });

  test('值没变时不重复写盘', () async {
    SharedPreferences.setMockInitialValues({'inav_sensor_rate_baro': 100});
    final p = make();
    await p.loadPrefs();

    var notified = 0;
    p.addListener(() => notified++);
    p.setRate(InavSensorGraph.baro, 100);
    await Future<void>.delayed(Duration.zero);
    expect(notified, 0, reason: '同值 change 官方也不触发 startPolling');
  });
}
