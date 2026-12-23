import 'dart:async';

import 'package:flutter/services.dart';

import 'rtsp_options.dart';
import 'rtsp_video_backend.dart';
import 'video_frame_info.dart';

/// ExoPlayer RTSP 后端（Android）
/// 播放由 [ExoPlayerRtspView] 的 AndroidView + creationParams 驱动；
/// 勿在此注册 MethodChannel handler（会与视图侧冲突）。
class ExoPlayerRtspBackend implements RtspVideoBackend {
  static const MethodChannel _channel =
      MethodChannel('com.agc.groundcontrol/rtsp_exoplayer');

  final _frameInfoController = StreamController<VideoFrameInfo>.broadcast();

  bool _playing = false;
  bool _recording = false;

  @override
  Future<void> start(String url, RtspOptions options) async {
    // 视图侧通过 creationParams 自动 play；此处仅标记状态
    _playing = true;
  }

  @override
  Future<void> stop() async {
    try {
      await _channel.invokeMethod('stop');
    } on PlatformException catch (_) {}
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
    try {
      await stop();
    } catch (_) {}
    await _frameInfoController.close();
  }
}
