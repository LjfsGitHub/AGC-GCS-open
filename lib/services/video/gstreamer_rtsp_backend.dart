import 'dart:async';

import 'package:flutter/services.dart' show MethodChannel;

import 'rtsp_options.dart';
import 'rtsp_video_backend.dart';
import 'video_frame_info.dart';

/// GStreamer RTSP 后端（Windows / Android）
/// 通过 Platform Channel `com.agc.groundcontrol/rtsp_gstreamer` 与原生管道通信
class GStreamerRtspBackend implements RtspVideoBackend {
  static const MethodChannel _channel =
      MethodChannel('com.agc.groundcontrol/rtsp_gstreamer');

  final _frameInfoController = StreamController<VideoFrameInfo>.broadcast();

  bool _playing = false;
  bool _recording = false;

  /// 与 [GStreamerRtspView] 共用 `com.agc.groundcontrol/rtsp_gstreamer`：原生回调由视图侧 MethodCallHandler 处理，避免覆盖。

  /// 最后一次 start 返回的 Flutter 纹理 ID；无纹理时为 null
  int? lastTextureId;

  @override
  Future<void> start(String url, RtspOptions options) async {
    final result = await _channel.invokeMethod<Map<dynamic, dynamic>>('start', {
      'url': url,
      'lowLatency': options.lowLatency,
      'forceTcp': options.forceTcp,
      'timeoutSeconds': options.timeoutSeconds,
    });
    if (result == null) {
      _playing = false;
      return;
    }
    final tid = result['textureId'];
    lastTextureId = tid is int ? tid : (tid is num ? tid.toInt() : null);
    _playing = true;
  }

  @override
  Future<void> stop() async {
    await _channel.invokeMethod('stop');
    _playing = false;
  }

  @override
  Stream<VideoFrameInfo> get frameInfo => _frameInfoController.stream;

  @override
  bool get isPlaying => _playing;

  @override
  Future<void> startRecording(String path) async {
    await _channel.invokeMethod('startRecording', {'path': path});
    _recording = true;
  }

  @override
  Future<void> stopRecording() async {
    await _channel.invokeMethod('stopRecording');
    _recording = false;
  }

  @override
  bool get isRecording => _recording;

  @override
  Future<void> dispose() async {
    await stop();
    await _frameInfoController.close();
  }
}
