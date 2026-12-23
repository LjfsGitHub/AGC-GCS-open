import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../../models/inav/inav_receiver_models.dart';
import '../../protocol/msp/msp_frame.dart';
import '../msp/msp_client.dart';
import '../msp/msp_codes.dart';

class InavReceiverService {
  final MspClient _client;
  InavReceiverService(this._client);

  Future<InavRcChannels> readRc({
    bool realtime = false,
    Duration timeout = const Duration(milliseconds: 500),
    int retries = 1,
  }) async {
    final resp = await _client.request(
        code: 105,
        version: MspProtocolVersion.v2,
        timeout: timeout,
        retries: retries,
        highPriority: realtime,
        usbMinTimeout: !realtime);
    final bd = ByteData.sublistView(resp.payload);
    final count = resp.payload.length ~/ 2;
    final ch = <int>[];
    for (var i = 0; i < count; i++) {
      ch.add(bd.getUint16(i * 2, Endian.little));
    }
    return InavRcChannels(ch);
  }

  Future<InavRcMap> readRcMap() async {
    final resp = await _client.request(
        code: 64,
        version: MspProtocolVersion.v2,
        timeout: const Duration(milliseconds: 800),
        retries: 1);
    return InavRcMap(resp.payload.toList());
  }

  Future<void> writeRcMap(InavRcMap map) async {
    await _client.request(
      code: 65,
      payload: Uint8List.fromList(map.map.map((e) => e & 0xFF).toList()),
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 1200),
      retries: 2,
    );
  }

  Future<InavRxConfig> readRxConfig() async {
    final resp = await _client.request(
        code: 44,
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

    final serialRxProvider = u8();
    final maxCheck = u16();
    final midRc = u16();
    final minCheck = u16();
    u8(); // spektrum bind
    final rxMinUsec = u16();
    final rxMaxUsec = u16();
    o += 4; // bf compat null bytes
    u8(); // spirx_protocol
    o += 4; // spirx_id
    u8(); // spirx_channel_count
    o += 1; // fpvCamAngle compat
    final receiverType = u8();

    return InavRxConfig(
      receiverType: receiverType,
      serialRxProvider: serialRxProvider,
      maxCheck: maxCheck,
      midRc: midRc,
      minCheck: minCheck,
      rxMinUsec: rxMinUsec,
      rxMaxUsec: rxMaxUsec,
    );
  }

  // 当前先实现读取；写入可在后续补齐 MSP_SET_RX_CONFIG（若固件支持）
  Future<bool> probeWriteRxConfig() async {
    try {
      await _client.request(
          code: 45,
          version: MspProtocolVersion.v2,
          timeout: const Duration(milliseconds: 400),
          retries: 0);
      return true;
    } catch (e) {
      debugPrint('probeWriteRxConfig failed: $e');
      return false;
    }
  }

  Future<InavRcDeadband> readRcDeadband() async {
    final resp = await _client.request(
      code: MspCodes.mspRcDeadband,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 800),
      retries: 1,
    );
    final bd = ByteData.sublistView(resp.payload);
    if (resp.payload.length < 5) {
      return const InavRcDeadband(
          deadband: 0, yawDeadband: 0, altHoldDeadband: 0, deadbandThrottle: 0);
    }
    return InavRcDeadband(
      deadband: bd.getUint8(0),
      yawDeadband: bd.getUint8(1),
      altHoldDeadband: bd.getUint8(2),
      deadbandThrottle: bd.getUint16(3, Endian.little),
    );
  }

  Future<void> writeRcDeadband(InavRcDeadband d) async {
    final payload = ByteData(5);
    payload.setUint8(0, d.deadband & 0xFF);
    payload.setUint8(1, d.yawDeadband & 0xFF);
    payload.setUint8(2, d.altHoldDeadband & 0xFF);
    payload.setUint16(3, d.deadbandThrottle & 0xFFFF, Endian.little);
    await _client.request(
      code: MspCodes.mspSetRcDeadband,
      payload: payload.buffer.asUint8List(),
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 1000),
      retries: 2,
    );
  }

  Future<void> commit() async {
    await _client.request(
        code: 250,
        version: MspProtocolVersion.v2,
        timeout: const Duration(seconds: 5),
        retries: 1);
  }

  Future<void> reboot() async {
    await _client.request(
        code: 68,
        version: MspProtocolVersion.v2,
        timeout: const Duration(seconds: 5),
        retries: 1);
  }
}
