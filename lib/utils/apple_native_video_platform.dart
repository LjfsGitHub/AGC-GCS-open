import 'dart:io' show Platform;

/// iOS / macOS 共用 AVFoundation RTSP 原生链路常量。
class AppleNativeVideoPlatform {
  AppleNativeVideoPlatform._();

  static bool get isSupported => Platform.isIOS || Platform.isMacOS;

  static String get methodChannelName => Platform.isMacOS
      ? 'com.agc.groundcontrol/macos_native_video'
      : 'com.agc.groundcontrol/ios_native_video';

  static String get platformViewType => Platform.isMacOS
      ? 'macos_native_video_view'
      : 'ios_native_video_view';
}
