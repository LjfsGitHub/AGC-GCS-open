import 'dart:io' show Platform;

import 'package:flutter/services.dart';

import 'exoplayer_rtsp_backend.dart';
import 'gstreamer_runtime_diagnostic.dart';
import 'gstreamer_rtsp_backend.dart';
import 'ios_native_rtsp_backend.dart';
import 'rtsp_video_backend.dart';
import 'video_backend_type.dart';
import '../storage_service.dart';

/// 视频管理器提供者
/// 根据平台和配置选择 RTSP 后端
class VideoManagerProvider {
  static final VideoManagerProvider _instance =
      VideoManagerProvider._internal();
  factory VideoManagerProvider() => _instance;
  VideoManagerProvider._internal();

  final StorageService _storage = StorageService();

  static const MethodChannel _gstreamerChannel =
      MethodChannel('com.agc.groundcontrol/rtsp_gstreamer');

  /// 由视频窗口在启动时写入；用于日志与部分平台特性探测。
  static int? androidSdkInt;

  /// Android GStreamer 运行时是否可用（探测前默认 false，避免走桩库）
  static bool androidGstreamerRuntimeAvailable = false;
  /// 当前 APK 是否在编译时启用了 GStreamer（BuildConfig.AGC_GSTREAMER_ANDROID）
  static bool androidGstreamerCompiledInApk = false;
  static String? androidGstreamerRuntimeError;
  static bool androidGstreamerRuntimeChecked = false;

  /// Windows GStreamer 运行时是否可用
  static bool windowsGstreamerRuntimeAvailable = false;
  static bool windowsGstreamerRuntimeChecked = false;
  static Map<String, dynamic>? windowsGstreamerDiagnostics;

  /// 探测 Windows GStreamer（首帧之后异步调用；进入视频窗口时亦可 force 重探）。
  ///
  /// 不要在 [runApp] 之前 await：原生 `diagnoseRuntime` / `ensureBundledPlugins`
  /// 可能扫描/复制大量插件，会明显拖慢桌面端冷启动。
  static Future<void> ensureWindowsGstreamerCapability({bool force = false}) async {
    if (!Platform.isWindows) {
      return;
    }
    if (windowsGstreamerRuntimeChecked && !force) {
      return;
    }
    windowsGstreamerRuntimeChecked = true;
    try {
      await _probeWindowsGstreamerRuntime()
          .timeout(_windowsGstreamerProbeTimeout);
    } catch (e) {
      windowsGstreamerRuntimeAvailable = false;
      // 允许进入视频功能时再次探测
      windowsGstreamerRuntimeChecked = false;
    }
  }

  static const Duration _windowsGstreamerProbeTimeout = Duration(seconds: 8);

  static Future<void> _probeWindowsGstreamerRuntime() async {
    windowsGstreamerRuntimeAvailable =
        await GStreamerRuntimeDiagnostic.isReady();
    if (!windowsGstreamerRuntimeAvailable) {
      windowsGstreamerRuntimeAvailable =
          await GStreamerRuntimeDiagnostic.attemptAutoRepair();
    }
    windowsGstreamerDiagnostics =
        await GStreamerRuntimeDiagnostic.fetch(force: true);
  }

  /// GStreamer 运行时探测超时：原生侧首次会 loadLibrary + gst_init，
  /// 在部分 ROM 上可能很慢甚至挂起，必须设上限以免拖垮调用方（尤其启动路径）。
  static const Duration _androidGstreamerProbeTimeout = Duration(seconds: 3);

  /// 探测 Android GStreamer（进入视频/视频设置时调用，**勿在冷启动路径调用**）。
  ///
  /// 原生侧首次会 loadLibrary + gst_init，在部分 ROM 上很慢且可能与 UI 争用导致闪退。
  static Future<void> ensureAndroidGstreamerCapability({bool force = false}) async {
    if (!Platform.isAndroid) {
      return;
    }
    if (androidGstreamerRuntimeChecked && !force) {
      return;
    }
    androidGstreamerRuntimeChecked = true;
    try {
      final status = await _gstreamerChannel
          .invokeMethod<Map<Object?, Object?>>('getRuntimeStatus')
          .timeout(_androidGstreamerProbeTimeout);
      if (status != null) {
        androidGstreamerCompiledInApk = status['compiledInApk'] == true;
        androidGstreamerRuntimeAvailable = status['available'] == true;
        final err = status['error'];
        androidGstreamerRuntimeError =
            err is String && err.isNotEmpty ? err : null;
      } else {
        final ok = await _gstreamerChannel
            .invokeMethod<bool>('isAvailable')
            .timeout(_androidGstreamerProbeTimeout);
        androidGstreamerRuntimeAvailable = ok == true;
        androidGstreamerCompiledInApk = androidGstreamerRuntimeAvailable;
      }
    } catch (e) {
      // 超时或调用失败：按不可用处理，并复位 checked 以便后续再次探测。
      androidGstreamerRuntimeAvailable = false;
      androidGstreamerCompiledInApk = false;
      androidGstreamerRuntimeError = e.toString();
      androidGstreamerRuntimeChecked = false;
    }
  }

  /// 获取当前应使用的视频后端类型
  VideoBackendType getEffectiveBackendType() {
    var configured = VideoBackendTypeExtension.fromStorage(
      _storage.getString('video_backend'),
    );
    configured = VideoBackendTypeExtension.normalizeForPlatform(configured);
    // Windows 仅 GStreamer（与 QGC 一致）；VLC/ExoPlayer 在桌面端无平台通道
    if (Platform.isWindows) {
      if (configured == VideoBackendType.vlc ||
          configured == VideoBackendType.exoplayer) {
        configured = VideoBackendType.gstreamer;
      }
    }
    // Android：与 QGC 一致，配置为 GStreamer 时不静默回退 ExoPlayer（由 UI 提示运行时缺失）
    if (configured != VideoBackendType.auto) {
      return configured;
    }
    // auto: Android 仅 GStreamer（不再回退 ExoPlayer）
    if (Platform.isAndroid) {
      return VideoBackendType.gstreamer;
    }
    // Windows GStreamer 待集成，暂时使用 VLC
    if (Platform.isWindows) {
      // 与 QGC 对齐：优先 GStreamer native低延迟；未编译 GStreamer 时 GStreamerRtspView 会提示并建议改用 VLC
      return VideoBackendType.gstreamer;
    }
    if (Platform.isIOS) {
      return VideoBackendType.iosNative;
    }
    if (Platform.isMacOS) {
      return VideoBackendType.iosNative;
    }
    return VideoBackendType.gstreamer;
  }

  /// 创建 RTSP 后端实例
  /// 若平台不支持或配置为 vlc，返回 null（调用方使用 VLC）
  RtspVideoBackend? createRtspBackend() {
    final type = getEffectiveBackendType();
    switch (type) {
      case VideoBackendType.exoplayer:
        if (Platform.isAndroid) {
          return ExoPlayerRtspBackend();
        }
        return null;
      case VideoBackendType.gstreamer:
        if (Platform.isWindows || Platform.isAndroid) {
          return GStreamerRtspBackend();
        }
        return null;
      case VideoBackendType.iosNative:
        if (Platform.isIOS || Platform.isMacOS) {
          return IosNativeRtspBackend();
        }
        return null;
      case VideoBackendType.vlc:
        // flutter_vlc_player 仅 Android/iOS；Windows 不应走到 createRtspBackend
        return null;
      case VideoBackendType.auto:
        return null;
    }
  }

  /// 是否应使用原生后端（ExoPlayer 或 GStreamer）
  bool shouldUseNativeBackend() {
    final type = getEffectiveBackendType();
    if (type == VideoBackendType.vlc) return false;
    if (type == VideoBackendType.exoplayer && Platform.isAndroid) return true;
    if (type == VideoBackendType.gstreamer &&
        (Platform.isWindows || Platform.isAndroid)) {
      return true;
    }
    if (type == VideoBackendType.iosNative &&
        (Platform.isIOS || Platform.isMacOS)) {
      return true;
    }
    return false;
  }
}
