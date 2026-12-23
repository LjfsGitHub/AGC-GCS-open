import 'dart:typed_data';

import '../../models/inav/inav_misc_models.dart';
import '../../models/inav/inav_setup_models.dart';
import '../../protocol/msp/msp_frame.dart';
import '../msp/msp_client.dart';
import '../msp/msp_codes.dart';

class InavSetupService {
  final MspClient _client;
  InavSetupService(this._client);

  /// 读特性位（`MSP_FEATURES`，官方 `js/fc.js:668-670` 的 `isMotorOutputEnabled()`
  /// 就是查 `PWM_OUTPUT_ENABLE`）。setup 页用它决定是否提示「PWM 输出已禁用」。
  Future<int> readFeatures() async {
    final resp = await _client.request(
      code: MspCodes.mspFeature,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 800),
      retries: 1,
    );
    if (resp.payload.length < 4) return 0;
    return ByteData.sublistView(resp.payload).getUint32(0, Endian.little);
  }

  /// Read INAV mixer config and return `appliedMixerPreset` (like INAV configurator).
  Future<int> readAppliedMixerPreset() async {
    final resp = await _client.request(
      code: MspCodes.msp2InavMixer,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 900),
      retries: 1,
    );
    final d = resp.payload;
    if (d.length < 7) {
      throw StateError('MSP2_INAV_MIXER invalid payload length=${d.length}');
    }
    final bd = ByteData.sublistView(d);
    // INAV configurator `MSPHelper.js`:
    // appliedMixerPreset = int16 at offset 5
    return bd.getInt16(5, Endian.little);
  }

  Future<InavStatus> readStatus() async {
    final resp = await _client.request(
      code: MspCodes.mspv2InavStatus,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 600),
      retries: 1,
    );
    final bd = ByteData.sublistView(resp.payload);
    var o = 0;
    final cycle = bd.getUint16(o, Endian.little);
    o += 2;
    final i2c = bd.getUint16(o, Endian.little);
    o += 2;
    final sensors = bd.getUint16(o, Endian.little);
    o += 2;
    final cpu = bd.getUint16(o, Endian.little);
    o += 2;
    final profileByte = bd.getUint8(o++);
    final profile = profileByte & 0x0F;
    final batteryProfile = (profileByte & 0xF0) >> 4;
    final armingFlags = bd.getUint32(o, Endian.little);
    o += 4;

    // mixer profile 是最后一个字节的低4位
    final last = resp.payload.isNotEmpty ? resp.payload.last : 0;
    final mixerProfile = last & 0x0F;

    return InavStatus(
      cycleTimeUs: cycle,
      i2cError: i2c,
      activeSensors: sensors,
      cpuLoad: cpu,
      profile: profile,
      batteryProfile: batteryProfile,
      mixerProfile: mixerProfile,
      armingFlags: armingFlags,
    );
  }

  Future<InavAnalog> readAnalog() async {
    final resp = await _client.request(
      code: MspCodes.mspv2InavAnalog,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 600),
      retries: 1,
    );
    final bd = ByteData.sublistView(resp.payload);
    var o = 0;
    final tmp = bd.getUint8(o++);
    final batteryFull = (tmp & 1) != 0;
    final useCap = ((tmp & 2) >> 1) != 0;
    final batteryState = (tmp & 12) >> 2;
    final cellCount = (tmp & 0xF0) >> 4;
    final voltage = bd.getUint16(o, Endian.little) / 100.0;
    o += 2;
    final current = bd.getInt16(o, Endian.little) / 100.0;
    o += 2;
    final power = bd.getInt32(o, Endian.little) / 100.0;
    o += 4;
    final mAh = bd.getInt32(o, Endian.little);
    o += 4;
    final mWh = bd.getInt32(o, Endian.little);
    o += 4;
    final remaining = bd.getUint32(o, Endian.little);
    o += 4;
    final percent = bd.getUint8(o++);
    final rssi = bd.getUint16(o, Endian.little);
    o += 2;

    return InavAnalog(
      batteryFullWhenPluggedIn: batteryFull,
      useCapacityThresholds: useCap,
      batteryState: batteryState,
      cellCount: cellCount,
      voltageV: voltage,
      currentA: current,
      powerW: power,
      mAhDrawn: mAh,
      mWhDrawn: mWh,
      remainingCapacity: remaining,
      batteryPercent: percent,
      rssi: rssi,
    );
  }

  Future<InavMisc> readMisc() async {
    final resp = await _client.request(
      code: MspCodes.mspv2InavMisc,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 900),
      retries: 1,
    );
    final d = resp.payload;
    final bd = ByteData.sublistView(d);
    var o = 0;

    void need(int n) {
      if (o + n > d.length)
        throw StateError('MSPV2_INAV_MISC invalid payload length=${d.length}');
    }

    // Follow INAV Configurator `MSPHelper.js` decode offsets.
    need(2);
    o += 2; // midrc i16
    need(2);
    o += 2; // minthrottle u16
    need(2);
    o += 2; // maxthrottle u16
    need(2);
    o += 2; // mincommand u16
    need(2);
    o += 2; // failsafe_throttle u16

    need(1);
    o += 1; // gps_type u8
    need(1);
    o += 1; // sensors_baudrate u8
    need(1);
    o += 1; // gps_ubx_sbas i8
    need(1);
    o += 1; // rssi_channel u8

    need(2);
    o += 2; // mag_declination i16

    need(2);
    o += 2; // vbatscale u16
    need(1);
    o += 1; // voltage_source u8

    need(1);
    final batteryCells = bd.getUint8(o++);

    need(2);
    final vbatDetect = bd.getUint16(o, Endian.little) / 100.0;
    o += 2;
    need(2);
    final vbatMin = bd.getUint16(o, Endian.little) / 100.0;
    o += 2;
    need(2);
    final vbatMax = bd.getUint16(o, Endian.little) / 100.0;
    o += 2;
    need(2);
    final vbatWarn = bd.getUint16(o, Endian.little) / 100.0;
    o += 2;

    need(4);
    final cap = bd.getUint32(o, Endian.little);
    o += 4;
    need(4);
    final capWarn = bd.getUint32(o, Endian.little);
    o += 4;
    need(4);
    final capCritical = bd.getUint32(o, Endian.little);
    o += 4;
    need(1);
    final unitByte = bd.getUint8(o++);
    final unit = unitByte != 0
        ? InavBatteryCapacityUnit.mWh
        : InavBatteryCapacityUnit.mAh;

    return InavMisc(
      batteryCapacity: cap,
      batteryCapacityWarning: capWarn,
      batteryCapacityCritical: capCritical,
      batteryCapacityUnit: unit,
      batteryCells: batteryCells,
      vbatDetectCellVoltage: vbatDetect,
      vbatMinCellVoltage: vbatMin,
      vbatMaxCellVoltage: vbatMax,
      vbatWarningCellVoltage: vbatWarn,
    );
  }

  /// 读取姿态。
  ///
  /// [realtime] = true 时走高优先级、不参与 USB 超时地板，供 20Hz 轮询使用：
  /// 高频轮询丢一帧无所谓，等 1200ms 只会把整条 MSP 链路堵死。
  Future<InavAttitude> readAttitude({
    bool realtime = false,
    Duration timeout = const Duration(milliseconds: 450),
    int retries = 1,
  }) async {
    final resp = await _client.request(
      code: MspCodes.mspAttitude,
      version: MspProtocolVersion.v2,
      timeout: timeout,
      retries: retries,
      highPriority: realtime,
      usbMinTimeout: !realtime,
    );
    final d = resp.payload;
    if (d.length < 6) {
      throw StateError('MSP_ATTITUDE invalid payload length=${d.length}');
    }
    final bd = ByteData.sublistView(d);
    // 与 inav-configurator MSPHelper.js 一致：roll/pitch 为 0.1 度单位，yaw/heading 为 1 度单位
    final roll = bd.getInt16(0, Endian.little) / 10.0;
    final pitch = bd.getInt16(2, Endian.little) / 10.0;
    final yaw = bd.getInt16(4, Endian.little).toDouble(); // yaw 已是度数，不除以 10
    return InavAttitude(rollDeg: roll, pitchDeg: pitch, yawDeg: yaw);
  }

  Future<InavRawGps> readRawGps() async {
    final resp = await _client.request(
      code: MspCodes.mspRawGps,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 900),
      retries: 1,
    );
    final d = resp.payload;
    if (d.length < 10) {
      throw StateError('MSP_RAW_GPS invalid payload length=${d.length}');
    }
    final bd = ByteData.sublistView(d);
    final fix = bd.getUint8(0);
    final sats = bd.getUint8(1);
    final lat = bd.getInt32(2, Endian.little);
    final lon = bd.getInt32(6, Endian.little);
    return InavRawGps(fixType: fix, numSat: sats, latE7: lat, lonE7: lon);
  }

  Future<void> resetConfAndReboot() async {
    await _client.request(
      code: MspCodes.mspResetConf,
      version: MspProtocolVersion.v2,
      timeout: const Duration(seconds: 2),
      retries: 1,
    );
    await _client.request(
      code: MspCodes.mspSetReboot,
      version: MspProtocolVersion.v2,
      timeout: const Duration(seconds: 5),
      retries: 1,
    );
  }
}
