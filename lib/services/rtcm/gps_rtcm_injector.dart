import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dart_mavlink/dialects/ardupilotmega.dart' as apm;

/// 将 RTCM 二进制块编码为 MAVLink [apm.GpsRtcmData] 序列（与 Mission Planner
/// [MAVLinkInterface.InjectGpsData] 中 `rtcm_message == true` 分支一致）。
class GpsRtcmInjector {
  static const int msgLen = 180;

  /// [injectSeqNo] 为 MP 的 `inject_seq_no`（写入 flags 高 5 位，仅取低 5 位）。
  /// 返回：待发送消息列表、递增后的下一序号。
  static (List<apm.GpsRtcmData> packets, int nextSeq) buildRtcmPackets({
    required Uint8List data,
    required int length,
    required int injectSeqNo,
  }) {
    if (length > msgLen * 4) {
      throw ArgumentError.value(
          length, 'length', 'RTCM chunk exceeds ${msgLen * 4} bytes');
    }
    if (length < 0 || length > data.length) {
      throw ArgumentError('length $length vs buffer ${data.length}');
    }

    var nopackets = (length % msgLen == 0)
        ? (length ~/ msgLen) + 1
        : (length ~/ msgLen) + 1;
    if (nopackets >= 4) nopackets = 4;

    final out = <apm.GpsRtcmData>[];
    for (var a = 0; a < nopackets; a++) {
      var flags = nopackets > 1 ? 1 : 0;
      flags += (a & 0x3) << 1;
      flags += (injectSeqNo & 0x1f) << 3;

      final copy = math.min(length - a * msgLen, msgLen);
      final payload = List<int>.filled(msgLen, 0);
      for (var i = 0; i < copy; i++) {
        payload[i] = data[a * msgLen + i];
      }
      out.add(apm.GpsRtcmData(flags: flags, len: copy, data: payload));
    }
    return (out, injectSeqNo + 1);
  }
}
