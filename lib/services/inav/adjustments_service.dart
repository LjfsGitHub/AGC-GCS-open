import 'dart:typed_data';

import '../../models/inav/inav_adjustment_models.dart';
import '../../protocol/msp/msp_frame.dart';
import '../msp/msp_client.dart';

class InavAdjustmentsService {
  final MspClient _client;
  InavAdjustmentsService(this._client);

  Future<List<InavAdjustmentRange>> loadAdjustmentRanges() async {
    final resp = await _client.request(
      code: 52,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 1200),
      retries: 2,
    );
    final bytes = resp.payload;
    final list = <InavAdjustmentRange>[];
    for (var o = 0; o + 5 < bytes.length; o += 6) {
      final slotIndex = bytes[o];
      final auxChannelIndex = bytes[o + 1];
      final start = 900 + (bytes[o + 2] * 25);
      final end = 900 + (bytes[o + 3] * 25);
      final adjustmentFunction = bytes[o + 4];
      final auxSwitchChannelIndex = bytes[o + 5];
      list.add(InavAdjustmentRange(
        slotIndex: slotIndex,
        auxChannelIndex: auxChannelIndex,
        start: start,
        end: end,
        adjustmentFunction: adjustmentFunction,
        auxSwitchChannelIndex: auxSwitchChannelIndex,
      ));
    }
    return list;
  }

  Future<void> saveAdjustmentRanges(List<InavAdjustmentRange> list) async {
    for (var i = 0; i < list.length; i++) {
      final r = list[i];
      final payload = Uint8List(7);
      payload[0] = i & 0xFF;
      payload[1] = r.slotIndex & 0xFF;
      payload[2] = r.auxChannelIndex & 0xFF;
      payload[3] = ((r.start - 900) ~/ 25).clamp(0, 48) & 0xFF;
      payload[4] = ((r.end - 900) ~/ 25).clamp(0, 48) & 0xFF;
      payload[5] = r.adjustmentFunction & 0xFF;
      payload[6] = r.auxSwitchChannelIndex & 0xFF;
      await _client.request(
        code: 53,
        payload: payload,
        version: MspProtocolVersion.v2,
        timeout: const Duration(milliseconds: 800),
        retries: 2,
      );
    }
  }

  Future<int> getAuxChannelCount() async {
    final resp = await _client.request(
      code: 105,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 500),
      retries: 1,
    );
    final count = resp.payload.length ~/ 2;
    return count > 4 ? count - 4 : 4;
  }

  Future<void> commit() async {
    await _client.request(
      code: 250,
      version: MspProtocolVersion.v2,
      timeout: const Duration(seconds: 5),
      retries: 1,
    );
  }
}
