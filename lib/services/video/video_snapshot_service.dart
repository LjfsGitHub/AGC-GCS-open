import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;

import '../../utils/apple_native_video_platform.dart';
import '../storage_service.dart';

class VideoSnapshotService {
  VideoSnapshotService._();
  static final VideoSnapshotService _instance = VideoSnapshotService._();
  factory VideoSnapshotService() => _instance;


  static const MethodChannel _androidRtspChannel =
      MethodChannel('com.agc.groundcontrol/rtsp_exoplayer');
  static const MethodChannel _openIpcChannel =
      MethodChannel('com.agc.groundcontrol/openipc');
  static const MethodChannel _gstreamerChannel =
      MethodChannel('com.agc.groundcontrol/rtsp_gstreamer');

  /// Captures current video frame if backend supports native snapshot.
  Future<Uint8List?> captureCurrentFrame() async {
    await StorageService().init();
    final sourceType = StorageService().getVideoSourceType()?.toLowerCase();
    final backend = StorageService().getVideoBackend()?.toLowerCase();

    if (Platform.isAndroid && sourceType == 'openipc') {
      try {
        final bytes =
            await _openIpcChannel.invokeMethod<Uint8List>('captureSnapshot');
        if (bytes != null && bytes.isNotEmpty) {
          return bytes;
        }
      } on MissingPluginException {
        return null;
      } on PlatformException catch (e) {
        debugPrint('⚠️ [截图] OpenIPC captureSnapshot: ${e.message}');
        return null;
      }
    }

    if (Platform.isWindows ||
        backend == 'gstreamer' ||
        sourceType == 'uvc') {
      final gst = await _captureGstreamerFrame();
      if (gst != null) {
        return gst;
      }
    }

    if (Platform.isAndroid && backend != 'gstreamer') {
      try {
        final bytes = await _androidRtspChannel
            .invokeMethod<Uint8List>('captureSnapshot');
        if (bytes != null && bytes.isNotEmpty) {
          return bytes;
        }
      } on MissingPluginException {
        return null;
      } on PlatformException {
        return null;
      }
    }

    if (Platform.isIOS || Platform.isMacOS) {
      try {
        final bytes = await MethodChannel(
          AppleNativeVideoPlatform.methodChannelName,
        ).invokeMethod<Uint8List>('captureSnapshot');
        if (bytes != null && bytes.isNotEmpty) {
          return bytes;
        }
      } on MissingPluginException {
        return null;
      } on PlatformException {
        return null;
      }
    }

    // Android GStreamer：Exo 通道不可用后再试 GStreamer
    if (Platform.isAndroid) {
      return _captureGstreamerFrame();
    }

    return null;
  }

  Future<Uint8List?> _captureGstreamerFrame() async {
    if (Platform.isAndroid) {
      try {
        final png = await _gstreamerChannel
            .invokeMethod<Uint8List>('captureSnapshot');
        if (png != null && png.isNotEmpty) {
          return png;
        }
      } on MissingPluginException {
        return null;
      } on PlatformException catch (e) {
        debugPrint('⚠️ [截图] GStreamer captureSnapshot: ${e.message}');
        return null;
      }
      return null;
    }
    return _captureGstreamerRgba();
  }

  Future<Uint8List?> _captureGstreamerRgba() async {
    try {
      final map = await _gstreamerChannel
          .invokeMethod<Map<dynamic, dynamic>>('captureSnapshot');
      if (map == null) {
        return null;
      }
      final rgba = map['rgba'];
      final w = map['width'];
      final h = map['height'];
      if (rgba is! Uint8List || w is! int || h is! int || w <= 0 || h <= 0) {
        return null;
      }
      return _encodeRgbaToPng(rgba, w, h);
    } on MissingPluginException {
      return null;
    } on PlatformException catch (e) {
      debugPrint('⚠️ [截图] GStreamer captureSnapshot: ${e.message}');
      return null;
    }
  }

  Uint8List? _encodeRgbaToPng(Uint8List rgba, int width, int height) {
    final expected = width * height * 4;
    if (rgba.length < expected) {
      return null;
    }
    try {
      final image = img.Image.fromBytes(
        width: width,
        height: height,
        bytes: rgba.buffer,
        numChannels: 4,
        order: img.ChannelOrder.rgba,
      );
      return Uint8List.fromList(img.encodePng(image));
    } catch (e) {
      debugPrint('⚠️ [截图] PNG 编码失败: $e');
      return null;
    }
  }
}
