import '../utils/app_text.dart';
import '../services/video/video_stream_router.dart';

/// QGC 兼容网络视频 URI 校验（rtsp / udp / udp265 / tcp / mpegts）。
class VideoUriValidator {
  static const _supportedSchemes = {
    'rtsp',
    'rtsps',
    'udp',
    'udp265',
    'tcp',
    'mpegts',
  };

  /// 返回 null 表示有效，非空字符串为错误原因。
  static String? validate(String? url) {
    if (url == null || url.trim().isEmpty) {
      return AppText.ui('视频流地址不能为空');
    }
    final trimmed = url.trim();
    if (!trimmed.contains('://')) {
      return AppText.ui('视频流地址必须包含协议（如 rtsp://、udp://）');
    }
    try {
      final uri = Uri.parse(trimmed);
      final scheme = uri.scheme.toLowerCase();
      if (!_supportedSchemes.contains(scheme)) {
        return '${AppText.ui('不支持的协议: ')}${scheme}${AppText.ui('（支持 rtsp/rtsps/udp/udp265/tcp/mpegts）')}';
      }
      if (!VideoStreamRouter.isSupportedScheme(trimmed)) {
        return '${AppText.ui('不支持的视频流协议: ')}${scheme}';
      }
      final host = uri.host;
      if (host.isEmpty && scheme != 'udp' && scheme != 'udp265') {
        return AppText.ui('视频流地址缺少主机名');
      }
      final port = uri.hasPort ? uri.port : _defaultPort(scheme);
      if (port < 0 || port > 65535) {
        return AppText.ui('端口无效');
      }
      return null;
    } catch (e) {
      return '${AppText.ui('视频流地址格式错误: ')}${e}';
    }
  }

  static bool isValid(String? url) => validate(url) == null;

  /// 是否为 QGC 式 UDP/MPEG-TS 监听 URI（需 GStreamer，ExoPlayer 不支持）。
  static bool requiresGstreamerBackend(String? url) {
    if (url == null || url.trim().isEmpty) return false;
    final scheme = VideoStreamRouter.inferScheme(url.trim());
    return scheme == 'udp' ||
        scheme == 'udp265' ||
        scheme == 'mpegts' ||
        scheme == 'tcp';
  }

  static int _defaultPort(String scheme) {
    switch (scheme) {
      case 'rtsp':
      case 'rtsps':
        return 554;
      case 'tcp':
        return 3001;
      default:
        return 5600;
    }
  }
}
