import 'package:flutter/foundation.dart';

import '../storage_service.dart';
import 'video_observability_service.dart';
import 'video_stream_router.dart';

/// 收到 MAVLink VIDEO_STREAM_INFORMATION 时，按 QGC [VideoManager::_updateAutoStream] 思路写入视频 URI。
class MavlinkVideoAutostreamService {
  MavlinkVideoAutostreamService._();

  /// [streamType] 为 MAVLink `VIDEO_STREAM_TYPE_*`（与 ardupilotmega 方言一致：0=RTSP,1=RTPUDP,2=TCP_MPEG,3=MPEG_TS）
  static Future<void> apply(
    String uri,
    int streamType, {
    int? encoding,
  }) async {
    final storage = StorageService();
    await storage.init();

    if (!storage.getMavlinkAutostreamEnabled()) {
      return;
    }

    final sourceType = storage.getString('video_source_type') ?? 'rtsp';
    if (sourceType == 'openipc') {
      if (kDebugMode) {
        debugPrint('📹 [MAVLink视频] OpenIPC 模式，跳过自动流 URL 覆盖');
      }
      return;
    }

    if (uri.isEmpty) return;

    final decision = VideoStreamRouter.fromMavlink(
      uri: uri,
      streamType: streamType,
      encoding: encoding,
    );

    final prevUri = storage.getString('video_rtsp_url') ?? '';
    final prevType = storage.getInt('video_mavlink_stream_type', -1);
    final prevEncoding = storage.getInt('video_mavlink_stream_encoding', -1);
    if (prevUri == decision.normalizedUri &&
        prevType == decision.streamType &&
        prevEncoding == (encoding ?? -1)) {
      if (kDebugMode) {
        debugPrint('📹 [MAVLink视频] URI 未变化，跳过: ${decision.normalizedUri}');
      }
      return;
    }

    await storage.setString('video_rtsp_url', decision.normalizedUri);
    await storage.setString('video_source_type', decision.sourceType);
    await storage.setInt('video_mavlink_stream_type', decision.streamType);
    await storage.setInt('video_mavlink_stream_encoding', encoding ?? -1);
    await storage.setString('video_mavlink_uri_scheme', decision.uriScheme);
    await storage.setBool('video_session_restart_required', true);

    if (storage.getMavlinkAutostreamAutoEnableVideo()) {
      await storage.setVideoEnabled(true);
      await storage.setString('video_source_type', 'rtsp');
    }

    VideoObservabilityService().emit(
      'mavlink_autostream_updated',
      payload: {
        'uri': decision.normalizedUri,
        'streamType': decision.streamType,
        'encoding': encoding,
        'scheme': decision.uriScheme,
      },
    );
    VideoStreamRouter.debugDecision(decision);
    if (kDebugMode) {
      debugPrint(
        '📹 [MAVLink视频] 自动流已更新: ${decision.normalizedUri} (VIDEO_STREAM_TYPE=$streamType)',
      );
    }
  }
}
