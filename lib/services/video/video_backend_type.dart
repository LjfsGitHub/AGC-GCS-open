import 'dart:io' show Platform;

/// 视频后端类型
/// auto: 遗留选项，加载设置时会迁移为 [defaultForPlatform]
/// vlc: 使用 flutter_vlc_player（回退）
/// exoplayer: Android 专用
/// gstreamer: Windows / Android 默认（低延迟；Android 需在 APK 编入 GStreamer 运行时）
/// iosNative: iOS 原生低延迟链路（AVFoundation + VideoToolbox）
enum VideoBackendType {
  auto,
  vlc,
  exoplayer,
  gstreamer,
  iosNative,
}

extension VideoBackendTypeExtension on VideoBackendType {
  String get storageValue {
    switch (this) {
      case VideoBackendType.auto:
        return 'auto';
      case VideoBackendType.vlc:
        return 'vlc';
      case VideoBackendType.exoplayer:
        return 'exoplayer';
      case VideoBackendType.gstreamer:
        return 'gstreamer';
      case VideoBackendType.iosNative:
        return 'ios_native';
    }
  }

  /// 未配置或无效值时的平台默认：Windows/Android 优先 GStreamer 以降低 RTSP 延迟。
  static VideoBackendType defaultForPlatform() {
    if (Platform.isIOS || Platform.isMacOS) {
      return VideoBackendType.iosNative;
    }
    if (Platform.isWindows || Platform.isAndroid) {
      return VideoBackendType.gstreamer;
    }
    return VideoBackendType.gstreamer;
  }

  /// 手机端不再使用 VLC / ExoPlayer；旧配置迁移为 GStreamer / 平台原生后端。
  static VideoBackendType normalizeForPlatform(VideoBackendType type) {
    if (Platform.isAndroid && type == VideoBackendType.exoplayer) {
      return VideoBackendType.gstreamer;
    }
    if (Platform.isIOS || Platform.isMacOS) {
      switch (type) {
        case VideoBackendType.gstreamer:
        case VideoBackendType.exoplayer:
        case VideoBackendType.vlc:
          return VideoBackendType.iosNative;
        default:
          break;
      }
    }
    if (type != VideoBackendType.vlc) return type;
    if (Platform.isIOS) return VideoBackendType.iosNative;
    if (Platform.isAndroid) return VideoBackendType.gstreamer;
    return type;
  }

  static VideoBackendType fromStorage(String? value) {
    if (value == null || value.isEmpty) {
      return defaultForPlatform();
    }
    switch (value) {
      case 'vlc':
        return normalizeForPlatform(VideoBackendType.vlc);
      case 'exoplayer':
        return Platform.isAndroid
            ? VideoBackendType.gstreamer
            : VideoBackendType.exoplayer;
      case 'gstreamer':
        return VideoBackendType.gstreamer;
      case 'ios_native':
        return VideoBackendType.iosNative;
      case 'auto':
        return VideoBackendType.auto;
      default:
        return defaultForPlatform();
    }
  }
}
