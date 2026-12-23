import 'dart:typed_data';

import '../../protocol/msp/msp_frame.dart';
import '../msp/msp_client.dart';
import '../msp/msp_codes.dart';
import '../../models/inav/inav_calibration_data.dart';

/// 板级对齐（align_board_*）：roll, pitch, yaw 各 int16，单位约 0.1 度或枚举
class InavBoardAlignment {
  final int alignRoll;
  final int alignPitch;
  final int alignYaw;

  const InavBoardAlignment({
    required this.alignRoll,
    required this.alignPitch,
    required this.alignYaw,
  });
}

class InavMagnetometerService {
  final MspClient _client;
  InavMagnetometerService(this._client);

  Future<InavBoardAlignment> readBoardAlignment() async {
    final resp = await _client.request(
      code: MspCodes.mspBoardAlignment,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 600),
      retries: 1,
    );
    final d = resp.payload;
    if (d.length < 6) {
      throw StateError(
          'MSP_BOARD_ALIGNMENT invalid payload length=${d.length}');
    }
    final bd = ByteData.sublistView(d);
    return InavBoardAlignment(
      alignRoll: bd.getInt16(0, Endian.little),
      alignPitch: bd.getInt16(2, Endian.little),
      alignYaw: bd.getInt16(4, Endian.little),
    );
  }

  Future<void> saveBoardAlignment(InavBoardAlignment alignment) async {
    final bd = ByteData(6);
    bd.setInt16(0, alignment.alignRoll, Endian.little);
    bd.setInt16(2, alignment.alignPitch, Endian.little);
    bd.setInt16(4, alignment.alignYaw, Endian.little);
    await _client.request(
      code: MspCodes.mspSetBoardAlignment,
      payload: bd.buffer.asUint8List(0, 6),
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 800),
      retries: 1,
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

  Future<void> startMagCalibration() async {
    await _client.request(
      code: MspCodes.mspMagCalibration,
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

  /// 官方 `tabs/magnetometer.js:158-168`：保存链末尾
  /// `MSP.send_message(MSPCodes.MSP_SET_REBOOT, false, false, reinitialize)`。
  /// 与 `outputs_service.dart:315`、`led_strip_service.dart:172` 写法一致。
  Future<void> reboot() => _client
      .request(
        code: MspCodes.mspSetReboot,
        version: MspProtocolVersion.v2,
        timeout: const Duration(seconds: 5),
        retries: 1,
      )
      .then((_) {});
}
