/// 视频帧/流信息（用于 UI 更新、比例计算等）
class VideoFrameInfo {
  /// 视频宽度
  final int width;

  /// 视频高度
  final int height;

  /// 宽高比 (width / height)
  double get aspectRatio => height > 0 ? width / height : 16 / 9;

  const VideoFrameInfo({
    required this.width,
    required this.height,
  });
}
