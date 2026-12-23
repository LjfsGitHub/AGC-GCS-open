/// 本地待上传或已关联云端的测速会话。
class DtuSpeedSession {
  final String localId;
  final String imei;
  final double maxSpeedKmh;
  final Duration? duration;
  final DateTime testedAt;
  final int? cloudReportId;

  const DtuSpeedSession({
    required this.localId,
    required this.imei,
    required this.maxSpeedKmh,
    this.duration,
    required this.testedAt,
    this.cloudReportId,
  });

  bool get uploaded => cloudReportId != null;

  DtuSpeedSession copyWith({
    int? cloudReportId,
    bool clearCloudReportId = false,
  }) {
    return DtuSpeedSession(
      localId: localId,
      imei: imei,
      maxSpeedKmh: maxSpeedKmh,
      duration: duration,
      testedAt: testedAt,
      cloudReportId:
          clearCloudReportId ? null : (cloudReportId ?? this.cloudReportId),
    );
  }

  Map<String, dynamic> toJson() => {
        'local_id': localId,
        'imei': imei,
        'max_speed_kmh': maxSpeedKmh,
        if (duration != null) 'duration_ms': duration!.inMilliseconds,
        'tested_at': testedAt.toUtc().toIso8601String(),
        if (cloudReportId != null) 'cloud_report_id': cloudReportId,
      };

  factory DtuSpeedSession.fromJson(Map<String, dynamic> json) {
    Duration? dur;
    final ms = json['duration_ms'];
    if (ms is num) dur = Duration(milliseconds: ms.toInt());
    final testedRaw = json['tested_at']?.toString() ?? '';
    final testedAt = DateTime.tryParse(testedRaw) ?? DateTime.now();
    return DtuSpeedSession(
      localId: json['local_id']?.toString() ?? '',
      imei: json['imei']?.toString() ?? '',
      maxSpeedKmh: (json['max_speed_kmh'] as num?)?.toDouble() ?? 0,
      duration: dur,
      testedAt: testedAt,
      cloudReportId: json['cloud_report_id'] is num
          ? (json['cloud_report_id'] as num).toInt()
          : null,
    );
  }
}

/// 云服已上传的测速记录。
class DtuSpeedReport {
  final int id;
  final String imei;
  final double maxSpeedKmh;
  final DateTime recordedAt;

  const DtuSpeedReport({
    required this.id,
    required this.imei,
    required this.maxSpeedKmh,
    required this.recordedAt,
  });

  factory DtuSpeedReport.fromJson(Map<String, dynamic> json) {
    final atRaw = json['recorded_at']?.toString() ?? '';
    return DtuSpeedReport(
      id: json['id'] is num ? (json['id'] as num).toInt() : 0,
      imei: json['imei']?.toString() ?? '',
      maxSpeedKmh: (json['max_speed_kmh'] as num?)?.toDouble() ?? 0,
      recordedAt: DateTime.tryParse(atRaw) ?? DateTime.now(),
    );
  }
}
