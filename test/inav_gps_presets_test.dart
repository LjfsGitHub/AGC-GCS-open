import 'package:agc_flutter/providers/inav/gps_provider.dart';
import 'package:flutter_test/flutter_test.dart';

/// GPS 页配置区常量的对账测试。
///
/// 这几张表都是从官方 `js/fc.js` / `tabs/gps.js` 抄的，索引**直接**写进
/// 飞控（协议 → `gps_type`，SBAS → `gps_ubx_sbas`）。顺序错一位，
/// 用户选「European EGNOS」实际写进去的可能是 WAAS。
void main() {
  test('GPS 协议表与官方 getGpsProtocols 一致', () {
    expect(inavGpsProtocolNames, ['UBLOX', 'MSP', 'FAKE']);
  });

  test('SBAS 表与官方 getGpsSbasProviders 一致（7 项，Disabled 在最后）', () {
    expect(inavGpsSbasNames.length, 7);
    expect(inavGpsSbasNames.first, 'Autodetect');
    expect(inavGpsSbasNames[1], 'European EGNOS');
    expect(inavGpsSbasNames[2], 'North American WAAS');
    expect(inavGpsSbasNames[5], 'SouthPAN (AU/NZ)');
    expect(inavGpsSbasNames.last, 'Disabled');
  });

  test('预设 6 个，manual 在最后', () {
    expect(inavGpsPresets.length, 6);
    expect(inavGpsPresets.map((e) => e.id).toList(), [
      'm8',
      'm9-precision',
      'm9-sport',
      'm10',
      'm10-highperf',
      'manual',
    ]);
  });

  test('预设参数与官方 GPS_PRESETS 一致', () {
    InavGpsPreset byId(String id) =>
        inavGpsPresets.firstWhere((e) => e.id == id);

    // M8：四系统 + 8Hz
    expect(byId('m8').galileo, isTrue);
    expect(byId('m8').glonass, isTrue);
    expect(byId('m8').beidou, isTrue);
    expect(byId('m8').rate, 8);

    // M9 精度：三系统 + 5Hz
    expect(byId('m9-precision').glonass, isFalse);
    expect(byId('m9-precision').rate, 5);

    // M9 运动：三系统 + 10Hz
    expect(byId('m9-sport').rate, 10);

    // M10：8Hz；M10 高性能：四系统 + 10Hz
    expect(byId('m10').rate, 8);
    expect(byId('m10').glonass, isFalse);
    expect(byId('m10-highperf').glonass, isTrue);
    expect(byId('m10-highperf').rate, 10);
  });

  test('硬件版本自动识别：0x48/0x49/0x4A，其余给 null（走 manual）', () {
    expect(inavGpsPresetForHwVersion(0x48), 'm8');
    expect(inavGpsPresetForHwVersion(0x49), 'm9-precision');
    expect(inavGpsPresetForHwVersion(0x4A), 'm10');
    expect(inavGpsPresetForHwVersion(0x00), isNull);
    expect(inavGpsPresetForHwVersion(0xFF), isNull);
  });

  test('setting 名单就是官方 gps.html 里的 6 项', () {
    expect(inavGpsSettingNames, [
      'gps_ublox_nav_hz',
      'gps_ublox_use_galileo',
      'gps_ublox_use_beidou',
      'gps_ublox_use_glonass',
      'tz_offset',
      'tz_automatic_dst',
    ]);
  });
}
