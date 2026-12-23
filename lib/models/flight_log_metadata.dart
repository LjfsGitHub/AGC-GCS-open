/// 飞行日志文件元数据
class FlightLogMetadata {
  final String version;
  final String startTime; // ISO 8601格式
  final String endTime; // ISO 8601格式
  final double duration; // 秒
  final int entryCount;
  final String? flightMode; // 主要飞行模式
  final String? filename; // 文件名（可选）

  FlightLogMetadata({
    this.version = '1.0',
    required this.startTime,
    required this.endTime,
    required this.duration,
    required this.entryCount,
    this.flightMode,
    this.filename,
  });

  /// 从JSON创建
  factory FlightLogMetadata.fromJson(Map<String, dynamic> json) {
    return FlightLogMetadata(
      version: json['version'] as String? ?? '1.0',
      startTime: json['startTime'] as String,
      endTime: json['endTime'] as String,
      duration: (json['duration'] as num).toDouble(),
      entryCount: json['entryCount'] as int,
      flightMode: json['flightMode'] as String?,
      filename: json['filename'] as String?,
    );
  }

  /// 转换为JSON
  Map<String, dynamic> toJson() {
    return {
      'version': version,
      'startTime': startTime,
      'endTime': endTime,
      'duration': duration,
      'entryCount': entryCount,
      if (flightMode != null) 'flightMode': flightMode,
      if (filename != null) 'filename': filename,
    };
  }

  /// 从开始和结束时间创建
  factory FlightLogMetadata.create({
    required DateTime startTime,
    required DateTime endTime,
    required int entryCount,
    String? flightMode,
    String? filename,
  }) {
    final duration = endTime.difference(startTime).inMilliseconds / 1000.0;
    return FlightLogMetadata(
      startTime: startTime.toUtc().toIso8601String(),
      endTime: endTime.toUtc().toIso8601String(),
      duration: duration,
      entryCount: entryCount,
      flightMode: flightMode,
      filename: filename,
    );
  }
}
