import 'dart:typed_data';

import 'rtcm3_deframer.dart';
import 'rtcm_base_position_decoder.dart';
import 'rtk_models.dart';

typedef RtcmFrameCallback = void Function(Uint8List frame, int msgType);
typedef BasePositionCallback = void Function(BasePosition base);

class CorrectionParserHub {
  final Rtcm3Deframer _rtcmDeframer = Rtcm3Deframer();

  void clear() => _rtcmDeframer.clear();

  void feed(
    Uint8List chunk,
    RtkRuntimeStats stats, {
    required RtcmFrameCallback onRtcm,
    required BasePositionCallback onBasePosition,
  }) {
    stats.bytesFromSource += chunk.length;
    _countNonRtcmFrames(chunk, stats);
    _rtcmDeframer.feed(chunk, (frame) {
      final t = _extractRtcmMessageType(frame);
      stats.rtcmFrames += 1;
      if (t != null) {
        stats.countRtcmType(t);
        _markRtcmHealth(stats, t);
      }
      final base = RtcmBasePositionDecoder.tryDecode(frame);
      if (base != null) {
        stats.lastBaseUpdateAt = DateTime.now();
        onBasePosition(base);
      }
      onRtcm(frame, t ?? -1);
    });
  }

  int? _extractRtcmMessageType(Uint8List frame) {
    if (frame.length < 6 || frame[0] != 0xD3) return null;
    return ((frame[3] << 4) | (frame[4] >> 4)) & 0x0FFF;
  }

  void _countNonRtcmFrames(Uint8List chunk, RtkRuntimeStats stats) {
    for (var i = 0; i < chunk.length; i++) {
      final b = chunk[i];
      if (b == 0xB5 && i + 1 < chunk.length && chunk[i + 1] == 0x62) {
        stats.ubxFrames += 1;
      } else if (b == 0x55) {
        stats.sbpFrames += 1;
      } else if (b == 0x24) {
        stats.nmeaFrames += 1;
      } else if (b != 0xD3) {
        stats.otherFrames += 1;
      }
    }
  }

  void _markRtcmHealth(RtkRuntimeStats stats, int msgType) {
    final now = DateTime.now();
    if ((msgType >= 1001 && msgType <= 1004) ||
        (msgType >= 1071 && msgType <= 1077)) {
      stats.gpsRtcmLastSeenAt = now;
    }
    if ((msgType >= 1009 && msgType <= 1012) ||
        (msgType >= 1081 && msgType <= 1087)) {
      stats.glonassRtcmLastSeenAt = now;
    }
    if (msgType >= 1091 && msgType <= 1097) {
      stats.galileoRtcmLastSeenAt = now;
    }
    if (msgType >= 1121 && msgType <= 1127) {
      stats.beidouRtcmLastSeenAt = now;
    }
    if (msgType == 1005 || msgType == 1006 || msgType == 4072) {
      stats.baseRtcmLastSeenAt = now;
    }
  }
}
