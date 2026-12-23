import 'dart:typed_data';

import '../../models/inav/inav_modes_models.dart';
import '../../protocol/msp/msp_frame.dart';
import '../msp/msp_client.dart';
import '../msp/msp_codes.dart';

class InavModesService {
  final MspClient _client;
  InavModesService(this._client);

  Future<List<int>> loadBoxIds() async {
    // MSP_BOXIDS = 119
    final resp = await _client.request(
        code: 119,
        version: MspProtocolVersion.v2,
        timeout: const Duration(milliseconds: 1200),
        retries: 2);
    return resp.payload.toList();
  }

  /// MSP_ACTIVEBOXES(113)：当前已由飞控激活的模式位图。
  ///
  /// 官方 `tabs/auxiliary.js:407` 用 `FC.isModeBitSet(origId)` 判断 `on` 状态；
  /// `origId` 就是该模式在 `BOXIDS` 里的下标，所以位索引 = `boxIds.indexOf(id)`。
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

  /// MSP_RC(105)：实时通道值（u16 数组）。
  ///
  /// 官方 `tabs/auxiliary.js:504` 以 50ms 间隔拉取，用通道值画滑杆上的位置标记，
  /// 并据此算出每个模式的 `inRange` 状态。通道总数减 4 即 AUX 通道数
  /// （`var auxChannelCount = FC.RC.active_channels - 4;`，见 `:393`）。
  Future<List<int>> readRcChannels({bool realtime = false}) async {
    final resp = await _client.request(
      code: MspCodes.mspRc,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 500),
      retries: 0,
      highPriority: realtime,
      usbMinTimeout: !realtime,
    );
    final bd = ByteData.sublistView(resp.payload);
    final count = resp.payload.length ~/ 2;
    final ch = <int>[];
    for (var i = 0; i < count; i++) {
      ch.add(bd.getUint16(i * 2, Endian.little));
    }
    return ch;
  }

  Future<List<InavModeRange>> loadModeRanges() async {
    final resp = await _client.request(
        code: 34,
        version: MspProtocolVersion.v2,
        timeout: const Duration(milliseconds: 1200),
        retries: 2);
    final bytes = resp.payload;
    final ranges = <InavModeRange>[];
    var slot = 0;
    for (var o = 0; o + 3 < bytes.length; o += 4, slot++) {
      final id = bytes[o];
      final aux = bytes[o + 1];
      final start = 900 + (bytes[o + 2] * 25);
      final end = 900 + (bytes[o + 3] * 25);
      ranges.add(InavModeRange(
          slotIndex: slot,
          id: id,
          auxChannelIndex: aux,
          start: start,
          end: end));
    }
    return ranges;
  }

  Future<void> saveModeRanges(List<InavModeRange> ranges) async {
    // INAV 里通过多次 MSP_SET_MODE_RANGE 顺序写入，每次 payload 5 bytes:
    // [slotIndex, id, auxChannelIndex, startStep, endStep]
    for (final r in ranges) {
      final payload = Uint8List(5);
      payload[0] = r.slotIndex & 0xFF;
      payload[1] = r.id & 0xFF;
      payload[2] = r.auxChannelIndex & 0xFF;
      payload[3] = ((r.start - 900) ~/ 25).clamp(0, 48) & 0xFF;
      payload[4] = ((r.end - 900) ~/ 25).clamp(0, 48) & 0xFF;
      await _client.request(
        code: 35,
        payload: payload,
        version: MspProtocolVersion.v2,
        timeout: const Duration(milliseconds: 800),
        retries: 2,
      );
    }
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
