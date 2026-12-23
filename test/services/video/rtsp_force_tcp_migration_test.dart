import 'package:agc_flutter/services/storage_service.dart';
import 'package:agc_flutter/services/video/video_telemetry_link_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('migrateRtspForceTcpIfNeeded clears forceTcp for aggregate V4 RTSP URL', () async {
    SharedPreferences.setMockInitialValues({
      'video_rtsp_force_tcp': true,
      'video_rtsp_url': 'rtsp://192.168.x.x:8554/1',
    });

    final storage = StorageService();
    await storage.init();

    expect(storage.getVideoRtspForceTcp(), isFalse);
    expect(storage.getBool('video_rtsp_force_tcp_v4_migrated', false), isTrue);
    expect(
      VideoTelemetryLinkService.shouldAutoTelemetryForRtsp(
        storage.getString('video_rtsp_url') ?? '',
      ),
      isTrue,
    );
  });

  test('shouldAutoTelemetryForRtsp excludes localhost mock URL', () {
    expect(
      VideoTelemetryLinkService.shouldAutoTelemetryForRtsp(
        'rtsp://127.0.0.1:8554/stream',
      ),
      isFalse,
    );
  });
}
