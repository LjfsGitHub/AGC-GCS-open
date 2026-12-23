/// LogReplay日志回放配置模型
///
/// 参考QGC的LogReplayLink配置：
/// - 支持.tlog/.mavlink文件格式
/// - 可调播放速度
/// - 支持暂停/继续/停止
/// - 时间戳同步
///
/// 文件格式说明：
/// - .tlog: QGroundControl遥测日志格式（MAVLink消息带时间戳）
/// - .mavlink: 纯MAVLink消息日志（可能无时间戳）
class LogReplayConfig {
  /// 日志文件路径
  final String filePath;

  /// 文件格式类型
  final LogReplayFormat format;

  /// 播放速度倍率（1.0 = 正常速度，2.0 = 2倍速，0.5 = 半速）
  final double playbackSpeed;

  /// 是否循环播放
  final bool loopPlayback;

  /// 起始播放位置（毫秒，从文件开始计算的偏移）
  final int startPositionMs;

  /// 是否启用时间戳同步（根据日志中的时间戳间隔播放）
  final bool enableTimestampSync;

  /// 模拟的系统ID（地面站ID，默认255）
  final int simulatedSystemId;

  /// 模拟的组件ID（地面站组件ID，默认190=MissionPlanner）
  final int simulatedComponentId;

  const LogReplayConfig({
    required this.filePath,
    this.format = LogReplayFormat.autoDetect,
    this.playbackSpeed = 1.0,
    this.loopPlayback = false,
    this.startPositionMs = 0,
    this.enableTimestampSync = true,
    this.simulatedSystemId = 255,
    this.simulatedComponentId = 190,
  });

  /// 创建副本并修改指定字段
  LogReplayConfig copyWith({
    String? filePath,
    LogReplayFormat? format,
    double? playbackSpeed,
    bool? loopPlayback,
    int? startPositionMs,
    bool? enableTimestampSync,
    int? simulatedSystemId,
    int? simulatedComponentId,
  }) {
    return LogReplayConfig(
      filePath: filePath ?? this.filePath,
      format: format ?? this.format,
      playbackSpeed: playbackSpeed ?? this.playbackSpeed,
      loopPlayback: loopPlayback ?? this.loopPlayback,
      startPositionMs: startPositionMs ?? this.startPositionMs,
      enableTimestampSync: enableTimestampSync ?? this.enableTimestampSync,
      simulatedSystemId: simulatedSystemId ?? this.simulatedSystemId,
      simulatedComponentId: simulatedComponentId ?? this.simulatedComponentId,
    );
  }

  /// 从JSON反序列化
  factory LogReplayConfig.fromJson(Map<String, dynamic> json) {
    return LogReplayConfig(
      filePath: json['filePath'] as String,
      format: LogReplayFormat.values[json['format'] as int? ?? 0],
      playbackSpeed: json['playbackSpeed'] as double? ?? 1.0,
      loopPlayback: json['loopPlayback'] as bool? ?? false,
      startPositionMs: json['startPositionMs'] as int? ?? 0,
      enableTimestampSync: json['enableTimestampSync'] as bool? ?? true,
      simulatedSystemId: json['simulatedSystemId'] as int? ?? 255,
      simulatedComponentId: json['simulatedComponentId'] as int? ?? 190,
    );
  }

  /// 序列化为JSON
  Map<String, dynamic> toJson() {
    return {
      'filePath': filePath,
      'format': format.index,
      'playbackSpeed': playbackSpeed,
      'loopPlayback': loopPlayback,
      'startPositionMs': startPositionMs,
      'enableTimestampSync': enableTimestampSync,
      'simulatedSystemId': simulatedSystemId,
      'simulatedComponentId': simulatedComponentId,
    };
  }

  @override
  String toString() {
    return 'LogReplayConfig(filePath: $filePath, format: $format, '
        'playbackSpeed: ${playbackSpeed}x, loop: $loopPlayback, '
        'timestampSync: $enableTimestampSync)';
  }
}

/// 日志回放文件格式
enum LogReplayFormat {
  /// 自动检测格式
  autoDetect,

  /// QGC .tlog格式（带时间戳的MAVLink消息）
  /// 文件结构：每个消息 = [8字节时间戳(uint64,大端)] + [MAVLink消息]
  tlog,

  /// 纯MAVLink格式（无时间戳）
  /// 文件结构：连续的MAVLink消息
  mavlink,

  /// ASCII文本格式（如Mission Planner的日志）
  ascii,
}

/// 日志回放状态
enum LogReplayStatus {
  /// 空闲/停止
  idle,

  /// 正在播放
  playing,

  /// 已暂停
  paused,

  /// 已完成
  completed,

  /// 发生错误
  error,
}

/// 日志回放进度信息
class LogReplayProgress {
  /// 当前播放位置（字节偏移）
  final int currentPosition;

  /// 文件总大小（字节）
  final int totalSize;

  /// 当前播放时间（毫秒，从日志开始计算）
  final int currentTimeMs;

  /// 日志总时长（毫秒，根据时间戳计算）
  final int? totalDurationMs;

  /// 已播放的消息数量
  final int messagesPlayed;

  /// 总消息数量（估算）
  final int? totalMessages;

  /// 当前状态
  final LogReplayStatus status;

  /// 错误信息（如果status为error）
  final String? errorMessage;

  const LogReplayProgress({
    required this.currentPosition,
    required this.totalSize,
    required this.currentTimeMs,
    this.totalDurationMs,
    required this.messagesPlayed,
    this.totalMessages,
    required this.status,
    this.errorMessage,
  });

  /// 计算播放进度百分比（0.0 - 1.0）
  double get progressPercent =>
      totalSize > 0 ? currentPosition / totalSize : 0.0;

  /// 格式化当前播放时间为字符串（MM:SS）
  String get formattedCurrentTime {
    final seconds = currentTimeMs ~/ 1000;
    final minutes = seconds ~/ 60;
    final remainingSeconds = seconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${remainingSeconds.toString().padLeft(2, '0')}';
  }

  /// 格式化总时长为字符串（MM:SS）
  String? get formattedTotalTime {
    if (totalDurationMs == null) return null;
    final seconds = totalDurationMs! ~/ 1000;
    final minutes = seconds ~/ 60;
    final remainingSeconds = seconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${remainingSeconds.toString().padLeft(2, '0')}';
  }

  @override
  String toString() {
    return 'LogReplayProgress(${formattedCurrentTime}/${formattedTotalTime ?? "--:--"}, '
        'messages: $messagesPlayed, status: $status)';
  }
}

/// 日志文件信息（用于文件选择器显示）
class LogFileInfo {
  /// 文件名
  final String fileName;

  /// 完整路径
  final String filePath;

  /// 文件大小（字节）
  final int fileSize;

  /// 修改时间
  final DateTime modifiedTime;

  /// 检测到的格式
  final LogReplayFormat detectedFormat;

  /// 估算的消息数量
  final int? estimatedMessages;

  /// 估算的时长（毫秒）
  final int? estimatedDurationMs;

  const LogFileInfo({
    required this.fileName,
    required this.filePath,
    required this.fileSize,
    required this.modifiedTime,
    required this.detectedFormat,
    this.estimatedMessages,
    this.estimatedDurationMs,
  });

  /// 格式化文件大小为人类可读格式
  String get formattedFileSize {
    if (fileSize < 1024) return '$fileSize B';
    if (fileSize < 1024 * 1024)
      return '${(fileSize / 1024).toStringAsFixed(1)} KB';
    return '${(fileSize / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  /// 格式化修改时间为字符串
  String get formattedModifiedTime {
    return '${modifiedTime.year}-${modifiedTime.month.toString().padLeft(2, '0')}-${modifiedTime.day.toString().padLeft(2, '0')} '
        '${modifiedTime.hour.toString().padLeft(2, '0')}:${modifiedTime.minute.toString().padLeft(2, '0')}';
  }

  @override
  String toString() {
    return 'LogFileInfo($fileName, $formattedFileSize, $detectedFormat)';
  }
}
