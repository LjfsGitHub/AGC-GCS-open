import 'rtsp_options.dart';
import 'video_frame_info.dart';

/// RTSP 视频后端抽象接口
/// 参考 QGC VideoReceiver 设计
abstract class RtspVideoBackend {
  /// 启动 RTSP 流
  Future<void> start(String url, RtspOptions options);

  /// 停止 RTSP 流
  Future<void> stop();

  /// 视频帧/尺寸信息流（用于 UI 更新宽高比等）
  Stream<VideoFrameInfo> get frameInfo;

  /// 是否正在播放
  bool get isPlaying;

  /// 启动录制到指定路径
  Future<void> startRecording(String path);

  /// 停止录制
  Future<void> stopRecording();

  /// 是否正在录制
  bool get isRecording;

  /// 释放资源
  Future<void> dispose();
}
