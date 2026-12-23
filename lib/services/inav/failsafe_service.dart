import 'dart:typed_data';

import '../../models/inav/inav_failsafe_config.dart';
import '../../protocol/msp/msp_frame.dart';
import '../msp/msp_client.dart';
import '../msp/msp_codes.dart';

class InavFailsafeService {
  final MspClient _client;
  InavFailsafeService(this._client);

  Future<InavFailsafeConfig> read() async {
    final resp = await _client.request(
        code: MspCodes.mspFailsafeConfig,
        version: MspProtocolVersion.v2,
        timeout: const Duration(milliseconds: 1200),
        retries: 2);
    final bd = ByteData.sublistView(resp.payload);
    var o = 0;
    int u8() => bd.getUint8(o++);
    int u16() {
      final v = bd.getUint16(o, Endian.little);
      o += 2;
      return v;
    }

    final delay = u8();
    final offDelay = u8();
    final throttle = u16();
    final kill = u8();
    final throttleLowDelay = u16();
    final procedure = u8();
    final recoveryDelay = u8();
    final fwRoll = u16();
    final fwPitch = u16();
    final fwYaw = u16();
    final stickMotion = u16();
    final minDist = u16();
    final minDistProc = u8();

    return InavFailsafeConfig(
      failsafeDelay: delay,
      failsafeOffDelay: offDelay,
      failsafeThrottle: throttle,
      failsafeKillSwitch: kill,
      failsafeThrottleLowDelay: throttleLowDelay,
      failsafeProcedure: procedure,
      failsafeRecoveryDelay: recoveryDelay,
      failsafeFwRollAngle: fwRoll,
      failsafeFwPitchAngle: fwPitch,
      failsafeFwYawRate: fwYaw,
      failsafeStickMotionThreshold: stickMotion,
      failsafeMinDistance: minDist,
      failsafeMinDistanceProcedure: minDistProc,
    );
  }

  Future<void> write(InavFailsafeConfig cfg) async {
    final bytes = Uint8List(20);
    final bd = ByteData.sublistView(bytes);
    var o = 0;
    void w8(int v) => bd.setUint8(o++, v & 0xFF);
    void w16(int v) {
      bd.setUint16(o, v & 0xFFFF, Endian.little);
      o += 2;
    }

    w8(cfg.failsafeDelay);
    w8(cfg.failsafeOffDelay);
    w16(cfg.failsafeThrottle);
    w8(cfg.failsafeKillSwitch);
    w16(cfg.failsafeThrottleLowDelay);
    w8(cfg.failsafeProcedure);
    w8(cfg.failsafeRecoveryDelay);
    w16(cfg.failsafeFwRollAngle);
    w16(cfg.failsafeFwPitchAngle);
    w16(cfg.failsafeFwYawRate);
    w16(cfg.failsafeStickMotionThreshold);
    w16(cfg.failsafeMinDistance);
    w8(cfg.failsafeMinDistanceProcedure);

    await _client.request(
        code: MspCodes.mspSetFailsafeConfig,
        payload: bytes,
        version: MspProtocolVersion.v2,
        timeout: const Duration(milliseconds: 1500),
        retries: 2);
  }

  Future<void> commit() async {
    await _client.request(
        code: MspCodes.mspEepromWrite,
        version: MspProtocolVersion.v2,
        timeout: const Duration(seconds: 5),
        retries: 1);
  }

  Future<void> reboot() async {
    await _client.request(
        code: MspCodes.mspSetReboot,
        version: MspProtocolVersion.v2,
        timeout: const Duration(seconds: 5),
        retries: 1);
  }
}
