/// Runtime capability matrix used by settings/debug pages.
/// Keep this map explicit so CI/tests can assert feature drift.
class VideoCapabilityMatrix {
  VideoCapabilityMatrix._();

  static const Map<String, Map<String, bool>> byPlatform = {
    'windows': {
      'rtsp': true,
      'rtp_udp': true,
      'tcp_mpeg': true,
      'mpeg_ts': true,
      'low_latency': true,
      'recording': true,
      'snapshot': true,
      'dual_stream': true,
      'thermal_stream': true,
      'uvc': true,
      'mavlink_autostream': true,
      // WFB-NG native RX (RTL8812AU + openipc MethodChannel on Windows runner).
      'openipc': true,
    },
    'android': {
      'rtsp': true,
      'rtp_udp': true,
      'tcp_mpeg': true,
      'mpeg_ts': true,
      'low_latency': true,
      'recording': true,
      'snapshot': true,
      'dual_stream': true,
      'thermal_stream': true,
      'uvc': true,
      'mavlink_autostream': true,
      'openipc': true,
    },
    'ios': {
      'openipc': false,
      'rtsp': true,
      'rtp_udp': false,
      'tcp_mpeg': false,
      'mpeg_ts': false,
      'low_latency': true,
      'recording': true,
      'snapshot': true,
      'dual_stream': false,
      'thermal_stream': false,
      'uvc': false,
      'mavlink_autostream': true,
    },
    'macos': {
      'openipc': false,
      'rtsp': true,
      'rtp_udp': false,
      'tcp_mpeg': false,
      'mpeg_ts': false,
      'low_latency': true,
      'recording': true,
      'snapshot': true,
      'dual_stream': false,
      'thermal_stream': false,
      'uvc': false,
      'mavlink_autostream': true,
    },
  };

  static bool supports(String platform, String capability) {
    final row = byPlatform[platform.toLowerCase()];
    if (row == null) return false;
    return row[capability] ?? false;
  }
}
