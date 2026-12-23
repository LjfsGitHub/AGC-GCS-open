import 'dart:typed_data';

import '../../models/inav/inav_outputs_models.dart';
import '../../models/inav/inav_setup_models.dart';
import '../../protocol/msp/msp_frame.dart';
import '../msp/msp_client.dart';
import '../msp/msp_codes.dart';

class InavOutputsService {
  final MspClient _client;
  InavOutputsService(this._client);

  Future<InavMiscV2> readMiscV2() async {
    final resp = await _client.request(
      code: MspCodes.mspv2InavMisc,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 900),
      retries: 1,
    );
    final bd = ByteData.sublistView(resp.payload);
    var o = 0;
    final midrc = bd.getInt16(o, Endian.little);
    o += 2;
    final minthrottle = bd.getUint16(o, Endian.little);
    o += 2;
    final maxthrottle = bd.getUint16(o, Endian.little);
    o += 2;
    final mincommand = bd.getUint16(o, Endian.little);
    o += 2;
    final failsafeThrottle = bd.getUint16(o, Endian.little);
    return InavMiscV2(
      midrc: midrc,
      minthrottle: minthrottle,
      maxthrottle: maxthrottle,
      mincommand: mincommand,
      failsafeThrottle: failsafeThrottle,
    );
  }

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

  Future<void> writeFeatures(int flags) async {
    final bd = ByteData(4)..setUint32(0, flags, Endian.little);
    await _client.request(
      code: MspCodes.mspSetFeature,
      payload: bd.buffer.asUint8List(),
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 1200),
      retries: 2,
    );
  }

  Future<Inav3dConfig> read3dConfig() async {
    final resp = await _client.request(
      code: MspCodes.msp3d,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 800),
      retries: 1,
    );
    final bd = ByteData.sublistView(resp.payload);
    if (resp.payload.length < 6) {
      return const Inav3dConfig(
          deadbandLow: 1425, deadbandHigh: 1575, neutral: 1500);
    }
    final low = bd.getUint16(0, Endian.little);
    final high = bd.getUint16(2, Endian.little);
    final neutral = bd.getUint16(4, Endian.little);
    return Inav3dConfig(deadbandLow: low, deadbandHigh: high, neutral: neutral);
  }

  Future<void> write3dConfig(Inav3dConfig cfg) async {
    final bd = ByteData(6);
    bd.setUint16(0, cfg.deadbandLow & 0xFFFF, Endian.little);
    bd.setUint16(2, cfg.deadbandHigh & 0xFFFF, Endian.little);
    bd.setUint16(4, cfg.neutral & 0xFFFF, Endian.little);
    await _client.request(
      code: MspCodes.mspSet3d,
      payload: bd.buffer.asUint8List(),
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 1200),
      retries: 2,
    );
  }

  Future<InavMixerConfigV2> readMixerConfigV2() async {
    final resp = await _client.request(
      code: MspCodes.msp2InavMixer,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 900),
      retries: 1,
    );
    final bd = ByteData.sublistView(resp.payload);
    if (resp.payload.length < 9) {
      throw StateError(
          'MSP2_INAV_MIXER invalid payload length=${resp.payload.length}');
    }
    // Reference INAV configurator parsing.
    final yawMotorDirection = bd.getInt8(0);
    final yawJumpPreventionLimit = bd.getUint8(1);
    final motorStopOnLow = bd.getUint8(2);
    final platformType = bd.getInt8(3);
    final hasFlaps = bd.getInt8(4);
    final appliedMixerPreset = bd.getInt16(5, Endian.little);
    final numberOfMotors = bd.getInt8(7);
    final numberOfServos = bd.getInt8(8);
    return InavMixerConfigV2(
      yawMotorDirection: yawMotorDirection,
      yawJumpPreventionLimit: yawJumpPreventionLimit,
      motorStopOnLow: motorStopOnLow,
      platformType: platformType,
      hasFlaps: hasFlaps,
      appliedMixerPreset: appliedMixerPreset,
      numberOfMotors: numberOfMotors,
      numberOfServos: numberOfServos,
    );
  }

  Future<List<InavServoConfigEntry>> readServoConfig() async {
    final resp = await _client.request(
      code: MspCodes.msp2InavServoConfig,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 1200),
      retries: 1,
    );
    final d = resp.payload;
    final bd = ByteData.sublistView(d);
    final list = <InavServoConfigEntry>[];
    if (d.isEmpty) return list;
    if (d.length % 7 != 0) {
      // best effort parse
      // ignore trailing bytes
    }
    for (var i = 0; i + 6 < d.length; i += 7) {
      list.add(
        InavServoConfigEntry(
          min: bd.getInt16(i + 0, Endian.little),
          max: bd.getInt16(i + 2, Endian.little),
          middle: bd.getInt16(i + 4, Endian.little),
          rate: bd.getInt8(i + 6),
        ),
      );
    }
    return list;
  }

  Future<void> writeServoConfigEntry(
      {required int index, required InavServoConfigEntry entry}) async {
    final payload = Uint8List(8);
    payload[0] = index & 0xFF;
    final bd = ByteData.sublistView(payload, 1);
    bd.setUint16(0, entry.min & 0xFFFF, Endian.little);
    bd.setUint16(2, entry.max & 0xFFFF, Endian.little);
    bd.setUint16(4, entry.middle & 0xFFFF, Endian.little);
    payload[7] = entry.rate & 0xFF; // int8 -> u8
    await _client.request(
      code: MspCodes.msp2InavSetServoConfig,
      payload: payload,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 900),
      retries: 2,
    );
  }

  Future<List<int>> readMotorOutputs() async {
    final resp = await _client.request(
      code: MspCodes.mspMotor,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 600),
      retries: 1,
    );
    final d = resp.payload;
    final bd = ByteData.sublistView(d);
    final out = <int>[];
    for (var i = 0; i + 1 < d.length; i += 2) {
      out.add(bd.getUint16(i, Endian.little));
    }
    return out;
  }

  Future<List<int>> readServoOutputs() async {
    final resp = await _client.request(
      code: MspCodes.mspServo,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 600),
      retries: 1,
    );
    final d = resp.payload;
    final bd = ByteData.sublistView(d);
    final out = <int>[];
    for (var i = 0; i + 1 < d.length; i += 2) {
      out.add(bd.getUint16(i, Endian.little));
    }
    return out;
  }

  Future<void> setMotors8(List<int> motorValues) async {
    final values = List<int>.from(motorValues);
    if (values.length < 8) {
      values.addAll(List<int>.filled(8 - values.length, 0));
    } else if (values.length > 8) {
      values.removeRange(8, values.length);
    }

    final payload = Uint8List(16);
    final bd = ByteData.sublistView(payload);
    for (var i = 0; i < 8; i++) {
      bd.setUint16(i * 2, values[i] & 0xFFFF, Endian.little);
    }
    await _client.request(
      code: MspCodes.mspSetMotor,
      payload: payload,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 800),
      retries: 0,
    );
  }

  Future<List<int>> readActiveBoxes() async {
    final resp = await _client.request(
      code: MspCodes.mspActiveBoxes,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 600),
      retries: 1,
    );
    final d = resp.payload;
    final bd = ByteData.sublistView(d);
    final words = <int>[];
    for (var i = 0; i + 3 < d.length; i += 4) {
      words.add(bd.getUint32(i, Endian.little));
    }
    return words;
  }

  Future<InavAnalog> readAnalog() async {
    // Reuse the same parser as setup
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

  Future<List<double>> readAccelG() async {
    // MSP_RAW_IMU: int16 acc[3] + gyro[3] + mag[3]
    final resp = await _client.request(
      code: MspCodes.mspRawImu,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 500),
      retries: 1,
    );
    final d = resp.payload;
    if (d.length < 6) return const [0, 0, 0];
    final bd = ByteData.sublistView(d);
    // INAV configurator: acc scaled by 512 (mpu6050)
    final ax = bd.getInt16(0, Endian.little) / 512.0;
    final ay = bd.getInt16(2, Endian.little) / 512.0;
    final az = bd.getInt16(4, Endian.little) / 512.0;
    return [ax, ay, az];
  }

  Future<void> commit() => _client
      .request(
        code: MspCodes.mspEepromWrite,
        version: MspProtocolVersion.v2,
        timeout: const Duration(seconds: 5),
        retries: 1,
      )
      .then((_) {});

  Future<void> reboot() => _client
      .request(
        code: MspCodes.mspSetReboot,
        version: MspProtocolVersion.v2,
        timeout: const Duration(seconds: 5),
        retries: 1,
      )
      .then((_) {});
}
