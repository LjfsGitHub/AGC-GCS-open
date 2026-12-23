import 'dart:typed_data';

import '../../models/inav/inav_calibration_data.dart';
import '../../protocol/msp/msp_frame.dart';
import '../msp/msp_client.dart';
import '../msp/msp_codes.dart';

/// `MSPV2_INAV_STATUS` 里本页真正用到的两个字段。
class InavFcStatus {
  /// `packSensorStatus()` 位掩码，决定罗盘 / 光流区块是否可用。
  final int activeSensors;

  /// `armingFlags`，bit13 = `ARMING_DISABLED_ACCELEROMETER_NOT_CALIBRATED`。
  final int armingFlags;

  const InavFcStatus({required this.activeSensors, required this.armingFlags});
}

class InavCalibrationService {
  final MspClient _client;
  InavCalibrationService(this._client);

  /// 读 `MSPV2_INAV_STATUS`（官方 `MSP_HANDLER.queryFcStatus`）。
  ///
  /// 载荷布局对照官方镜像 `inav/src/main/fc/fc_msp.c:583-597`：
  /// u16 cycleTime / u16 i2cError / u16 sensorStatus / u16 avgLoad /
  /// u8 profile|batteryProfile / **u32 armingFlags** / 4B boxModeFlags / u8 mixerProfile。
  ///
  /// 官方 calibration 页只用 activeSensors 决定罗盘/光流置灰（`calibration.js:229-237`），
  /// 但「加速度计是否已校准」走的是 `FC.getAccelerometerCalibrated()`（`fc.js:843-861`），
  /// 其中一项就是 armingFlags bit13，所以这里一并读出来。
  Future<InavFcStatus> readStatus() async {
    final resp = await _client.request(
      code: MspCodes.mspv2InavStatus,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 600),
      retries: 1,
    );
    final bd = ByteData.sublistView(resp.payload);
    return InavFcStatus(
      activeSensors: bd.getUint16(4, Endian.little),
      armingFlags: resp.payload.length >= 13 ? bd.getUint32(9, Endian.little) : 0,
    );
  }

  Future<InavCalibrationData> loadCalibrationData() async {
    final resp = await _client.request(
      code: MspCodes.mspCalibrationData,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 1200),
      retries: 2,
    );
    final d = resp.payload;
    final bd = ByteData.sublistView(d);
    final mask = bd.getUint8(0);

    return InavCalibrationData(
      accPosMask: mask,
      accZeroX: bd.getInt16(1, Endian.little),
      accZeroY: bd.getInt16(3, Endian.little),
      accZeroZ: bd.getInt16(5, Endian.little),
      accGainX: bd.getInt16(7, Endian.little),
      accGainY: bd.getInt16(9, Endian.little),
      accGainZ: bd.getInt16(11, Endian.little),
      magZeroX: bd.getInt16(13, Endian.little),
      magZeroY: bd.getInt16(15, Endian.little),
      magZeroZ: bd.getInt16(17, Endian.little),
      opflowScale: bd.getInt16(19, Endian.little) / 256.0,
      magGainX: bd.getInt16(21, Endian.little),
      magGainY: bd.getInt16(23, Endian.little),
      magGainZ: bd.getInt16(25, Endian.little),
    );
  }

  Future<void> saveCalibrationData(InavCalibrationData data) async {
    // 注意：写入载荷 **不含** accPosMask。
    // 读取（MSP_CALIBRATION_DATA）首字节是 flags，而写入（MSP_SET_CALIBRATION_DATA）
    // 固件从 offset 0 直接读 accZero（fc_msp.c:3064 `dataSize>=18` 即 sbufReadAxisU16(accZero)），
    // 官方 MSPHelper.js:2117 也是首字节即 accZero.X。多写这个字节会让整套校准值整体左移 1 字节，
    // 保存/复位一次就写坏加速度计、罗盘零偏与增益。
    final b = BytesBuilder(copy: false);
    b.add(_i16(data.accZeroX));
    b.add(_i16(data.accZeroY));
    b.add(_i16(data.accZeroZ));
    b.add(_i16(data.accGainX));
    b.add(_i16(data.accGainY));
    b.add(_i16(data.accGainZ));
    b.add(_i16(data.magZeroX));
    b.add(_i16(data.magZeroY));
    b.add(_i16(data.magZeroZ));
    b.add(_i16((data.opflowScale * 256.0).round()));
    b.add(_i16(data.magGainX));
    b.add(_i16(data.magGainY));
    b.add(_i16(data.magGainZ));

    await _client.request(
      code: MspCodes.mspSetCalibrationData,
      payload: b.takeBytes(),
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 1500),
      retries: 2,
    );
  }

  Future<void> startAccCalibration() async {
    await _client.request(
      code: MspCodes.mspAccCalibration,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 800),
      retries: 1,
    );
  }

  Future<void> startMagCalibration() async {
    await _client.request(
      code: MspCodes.mspMagCalibration,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 800),
      retries: 1,
    );
  }

  Future<void> startOpflowCalibration() async {
    await _client.request(
      code: MspCodes.msp2InavOpflowCalibration,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 800),
      retries: 1,
    );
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

  static Uint8List _i16(int v) {
    final bd = ByteData(2)..setInt16(0, v, Endian.little);
    return bd.buffer.asUint8List();
  }
}
