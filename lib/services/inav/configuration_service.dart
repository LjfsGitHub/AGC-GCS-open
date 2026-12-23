import 'dart:typed_data';

import '../../models/inav/inav_configuration_models.dart';
import '../../models/inav/inav_setup_models.dart';
import '../../protocol/msp/msp_frame.dart';
import '../msp/msp_client.dart';
import '../msp/msp_codes.dart';

class InavConfigurationService {
  final MspClient _client;
  InavConfigurationService(this._client);

  Future<int> readFeatures() async {
    final resp = await _client.request(
      code: MspCodes.mspFeature,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 900),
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
      timeout: const Duration(milliseconds: 1500),
      retries: 2,
    );
  }

  Future<InavMiscConfig> readMisc() async {
    final resp = await _client.request(
      code: MspCodes.mspv2InavMisc,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 1200),
      retries: 1,
    );
    return InavMiscConfig.decode(resp.payload);
  }

  Future<void> writeMisc(InavMiscConfig misc) async {
    await _client.request(
      code: MspCodes.mspv2InavSetMisc,
      payload: misc.encode(),
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 2000),
      retries: 2,
    );
  }

  Future<InavCurrentMeterConfig> readCurrentMeterConfig() async {
    final resp = await _client.request(
      code: MspCodes.mspCurrentMeterConfig,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 1200),
      retries: 1,
    );
    return InavCurrentMeterConfig.decode(resp.payload);
  }

  Future<void> writeCurrentMeterConfig(InavCurrentMeterConfig cfg) async {
    await _client.request(
      code: MspCodes.mspSetCurrentMeterConfig,
      payload: cfg.encode(),
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 1500),
      retries: 2,
    );
  }

  Future<InavBoardAlignment> readBoardAlignment() async {
    final resp = await _client.request(
      code: MspCodes.mspBoardAlignment,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 1200),
      retries: 1,
    );
    return InavBoardAlignment.decode(resp.payload);
  }

  Future<void> writeBoardAlignment(InavBoardAlignment a) async {
    await _client.request(
      code: MspCodes.mspSetBoardAlignment,
      payload: a.encode(),
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 1500),
      retries: 2,
    );
  }

  Future<InavVtxConfig?> readVtxConfig() async {
    try {
      final resp = await _client.request(
        code: MspCodes.mspVtxConfig,
        version: MspProtocolVersion.v2,
        timeout: const Duration(milliseconds: 1200),
        retries: 1,
      );
      if (resp.payload.length < 3) return null;
      return InavVtxConfig.decode(resp.payload);
    } catch (_) {
      return null;
    }
  }

  Future<void> writeVtxConfig(InavVtxConfig cfg) async {
    await _client.request(
      code: MspCodes.mspSetVtxConfig,
      payload: cfg.encode(),
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 1500),
      retries: 2,
    );
  }

  Future<InavAnalog> readAnalog() async {
    final resp = await _client.request(
      code: MspCodes.mspv2InavAnalog,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 800),
      retries: 1,
    );
    // Reuse existing decoder in setup models style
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

  Future<void> commitToEeprom() => _client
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
