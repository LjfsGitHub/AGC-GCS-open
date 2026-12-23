import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:agc_flutter/models/inav/inav_osd.dart';

/// INAV 7.x 的 `MSP2_INAV_OSD_ALARMS` 只有 24 字节（没有 ADSB 两项），
/// 9.x 是 28 字节。解码必须容忍 24，不能抛 RangeError；写入端两代都只收
/// 24 字节。偏好包 7.x 9 字节 / 9.x 10 字节，写回长度必须跟着来。
void main() {
  test('7.x 24B 告警包可解码，ADSB 两项为 0', () {
    final p = Uint8List(24)
      ..[0] = 45 // rssi
      ..[1] = 10 // time_alarm LE
      ..[15] = 30; // current_alarm（rssi+7×u16 之后）
    final a = InavOsdAlarms.decode(p);
    expect(a.rssi, 45);
    expect(a.flyMinutes, 10);
    expect(a.current, 30);
    expect(a.adsbDistanceWarning, 0);
    expect(a.adsbDistanceAlert, 0);
  });

  test('9.x 28B 告警包读到 ADSB 两项', () {
    final p = Uint8List(28);
    final bd = ByteData.sublistView(p);
    bd.setInt16(24, 1500, Endian.little);
    bd.setInt16(26, 800, Endian.little);
    final a = InavOsdAlarms.decode(p);
    expect(a.adsbDistanceWarning, 1500);
    expect(a.adsbDistanceAlert, 800);
  });

  test('告警写入固定 24 字节（固件仔细长度不匹配）', () {
    final out = InavOsdAlarms.defaults().encode();
    expect(out.length, 24);
  });

  test('偏好写入恒为 9 字节（7.x 与未开 USE_ADSB 的 9.x 都只收 9）', () {
    // 7.x 读 9 字节
    final old = InavOsdPreferences.decode(Uint8List(9));
    expect(old.encode().length, 9);

    // 9.x 读 10 字节（adsb_warning_style 只读），写回仍必须是 9
    final nu = InavOsdPreferences.decode(Uint8List(10)..[9] = 2);
    expect(nu.adsbWarningStyle, 2);
    expect(nu.encode().length, 9);
    expect(nu.copyWith(videoSystem: 3).encode().length, 9);
  });
}
