import 'package:flutter/foundation.dart';

/// MAVLink VIDEO_STREAM_TYPE values used by ArduPilot/QGC.
class MavlinkVideoStreamType {
  static const int rtsp = 0;
  static const int rtpUdp = 1;
  static const int tcpMpeg = 2;
  static const int mpegTs = 3;

  static const Set<int> known = {rtsp, rtpUdp, tcpMpeg, mpegTs};
}

class MavlinkVideoStreamEncoding {
  static const int unknown = 0;
  static const int h264 = 1;
  static const int h265 = 2;
}

/// Unified routing result for AGC video session.
class VideoStreamRouteDecision {
  const VideoStreamRouteDecision({
    required this.normalizedUri,
    required this.streamType,
    required this.sourceType,
    required this.uriScheme,
  });

  final String normalizedUri;
  final int streamType;

  /// AGC source key currently used by video window.
  /// Keep `rtsp` for network stream entrypoint; `openipc` is not auto-selected here.
  final String sourceType;
  final String uriScheme;
}

/// URI normalization and routing helpers for QGC-compatible stream schemes.
class VideoStreamRouter {
  VideoStreamRouter._();

  static VideoStreamRouteDecision fromMavlink({
    required String uri,
    required int streamType,
    int? encoding,
  }) {
    final normalized =
        normalizeUri(uri: uri, streamType: streamType, encoding: encoding);
    final scheme = _schemeOf(normalized);
    return VideoStreamRouteDecision(
      normalizedUri: normalized,
      streamType: streamType,
      sourceType: 'rtsp',
      uriScheme: scheme,
    );
  }

  static String normalizeUri({
    required String uri,
    required int streamType,
    int? encoding,
  }) {
    var norm = uri.trim();
    if (norm.isEmpty) return norm;

    final hasScheme = norm.contains('://');
    if (streamType == MavlinkVideoStreamType.rtpUdp) {
      final h265 = encoding == MavlinkVideoStreamEncoding.h265;
      if (!hasScheme) {
        norm = '${h265 ? 'udp265' : 'udp'}://0.0.0.0:$norm';
      } else if (h265 && norm.toLowerCase().startsWith('udp://')) {
        norm = 'udp265://${norm.substring('udp://'.length)}';
      }
    } else if (streamType == MavlinkVideoStreamType.mpegTs && !hasScheme) {
      norm = 'mpegts://0.0.0.0:$norm';
    } else if (streamType == MavlinkVideoStreamType.tcpMpeg &&
        !norm.toLowerCase().startsWith('tcp://')) {
      norm = 'tcp://$norm';
    }

    return norm;
  }

  static String inferScheme(String? uri) => _schemeOf(uri ?? '');

  static int inferStreamType(String? uri) {
    final scheme = inferScheme(uri);
    switch (scheme) {
      case 'rtsp':
      case 'rtsps':
        return MavlinkVideoStreamType.rtsp;
      case 'udp':
      case 'udp265':
        return MavlinkVideoStreamType.rtpUdp;
      case 'tcp':
        return MavlinkVideoStreamType.tcpMpeg;
      case 'mpegts':
        return MavlinkVideoStreamType.mpegTs;
      default:
        return MavlinkVideoStreamType.rtsp;
    }
  }

  static bool isSupportedScheme(String? uri) {
    final scheme = inferScheme(uri);
    return const {'rtsp', 'rtsps', 'udp', 'udp265', 'tcp', 'mpegts'}
        .contains(scheme);
  }

  static String _schemeOf(String uri) {
    final idx = uri.indexOf('://');
    if (idx <= 0) return '';
    return uri.substring(0, idx).toLowerCase();
  }

  static void debugDecision(VideoStreamRouteDecision d) {
    if (!kDebugMode) return;
    debugPrint(
      '📹 [VideoRouter] uri=${d.normalizedUri}, type=${d.streamType}, source=${d.sourceType}, scheme=${d.uriScheme}',
    );
  }
}
