import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../utils/apple_native_video_platform.dart';
import 'rtsp_options.dart';
import 'rtsp_video_backend.dart';
import 'video_frame_info.dart';

/// iOS / macOS AVFoundation 低延迟 RTSP 后端。
class IosNativeRtspBackend implements RtspVideoBackend {
  static MethodChannel get _channel =>
      MethodChannel(AppleNativeVideoPlatform.methodChannelName);

  final _frameInfoController = StreamController<VideoFrameInfo>.broadcast();
  final _errorController = StreamController<String>.broadcast();
  bool _playing = false;
  bool _recording = false;

  IosNativeRtspBackend() {
    _channel.setMethodCallHandler(_handleMethodCall);
  }

  /// 原生层播放错误（如 VLCKit 无法打开 RTSP）
  Stream<String> get errors => _errorController.stream;

  Future<dynamic> _handleMethodCall(MethodCall call) async {
    if (call.method == 'onVideoSizeChanged') {
      final args = call.arguments as Map<dynamic, dynamic>?;
      if (args != null) {
        final w = (args['width'] as num?)?.toInt() ?? 0;
        final h = (args['height'] as num?)?.toInt() ?? 0;
        if (w > 0 && h > 0) {
          _frameInfoController.add(VideoFrameInfo(width: w, height: h));
        }
      }
    } else if (call.method == 'onError') {
      final args = call.arguments as Map<dynamic, dynamic>?;
      final message = (args?['message'] as String?) ?? 'RTSP playback error';
      debugPrint('❌ [AppleNativeVideo] $message');
      _errorController.add(message);
    }
    return null;
  }

  @override
  Future<void> start(String url, RtspOptions options) async {
    await _channel.invokeMethod<void>('start', {
      'url': url,
      'lowLatency': options.lowLatency,
      'forceTcp': options.forceTcp,
      'timeoutSeconds': options.timeoutSeconds,
    });
    _playing = true;
  }

  @override
  Future<void> stop() async {
    await _channel.invokeMethod<void>('stop');
    _playing = false;
  }

  @override
  Stream<VideoFrameInfo> get frameInfo => _frameInfoController.stream;

  @override
  bool get isPlaying => _playing;

  @override
  Future<void> startRecording(String path) async {
    await _channel.invokeMethod<void>('startRecording', {'path': path});
    _recording = true;
  }

  @override
  Future<void> stopRecording() async {
    await _channel.invokeMethod<void>('stopRecording');
    _recording = false;
  }

  @override
  bool get isRecording => _recording;

  @override
  Future<void> dispose() async {
    await stop();
    await _frameInfoController.close();
    await _errorController.close();
  }
}
