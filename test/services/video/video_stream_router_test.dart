import 'package:flutter_test/flutter_test.dart';
import 'package:agc_flutter/services/video/video_stream_router.dart';

void main() {
  group('VideoStreamRouter.normalizeUri', () {
    test('normalizes raw udp port with RTPUDP type', () {
      final uri = VideoStreamRouter.normalizeUri(
        uri: '5600',
        streamType: MavlinkVideoStreamType.rtpUdp,
      );
      expect(uri, 'udp://0.0.0.0:5600');
    });

    test('normalizes raw port with MPEG_TS type', () {
      final uri = VideoStreamRouter.normalizeUri(
        uri: '5700',
        streamType: MavlinkVideoStreamType.mpegTs,
      );
      expect(uri, 'mpegts://0.0.0.0:5700');
    });

    test('normalizes tcp uri without scheme', () {
      final uri = VideoStreamRouter.normalizeUri(
        uri: '192.168.0.10:3001',
        streamType: MavlinkVideoStreamType.tcpMpeg,
      );
      expect(uri, 'tcp://192.168.0.10:3001');
    });
  });

  group('VideoStreamRouter.inferStreamType', () {
    test('infers udp265 as RTPUDP type', () {
      final t = VideoStreamRouter.inferStreamType('udp265://0.0.0.0:5600');
      expect(t, MavlinkVideoStreamType.rtpUdp);
    });

    test('falls back to RTSP type for unknown scheme', () {
      final t = VideoStreamRouter.inferStreamType('abc://foo');
      expect(t, MavlinkVideoStreamType.rtsp);
    });
  });
}
