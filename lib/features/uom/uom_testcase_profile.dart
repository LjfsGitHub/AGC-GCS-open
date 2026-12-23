import '../../utils/app_text.dart';
import 'dart:convert';

/// UOM 联调测试参数（与正式报送并行用于自检）。
class UomTestcaseProfile {
  const UomTestcaseProfile({
    required this.caseName,
    required this.startTimeMs,
    required this.endTimeMs,
    required this.maxUnknownRatio,
    required this.maxSendIntervalMs,
    required this.maxRealtimeLagMs,
    required this.minTrackPointsPerFlight,
    required this.minFlightCount,
  });

  final String caseName;
  final int startTimeMs;
  final int endTimeMs;
  final double maxUnknownRatio;
  final int maxSendIntervalMs;
  final int maxRealtimeLagMs;
  final int minTrackPointsPerFlight;
  final int minFlightCount;

  UomTestcaseProfile copyWith({
    String? caseName,
    int? startTimeMs,
    int? endTimeMs,
    double? maxUnknownRatio,
    int? maxSendIntervalMs,
    int? maxRealtimeLagMs,
    int? minTrackPointsPerFlight,
    int? minFlightCount,
  }) {
    return UomTestcaseProfile(
      caseName: caseName ?? this.caseName,
      startTimeMs: startTimeMs ?? this.startTimeMs,
      endTimeMs: endTimeMs ?? this.endTimeMs,
      maxUnknownRatio: maxUnknownRatio ?? this.maxUnknownRatio,
      maxSendIntervalMs: maxSendIntervalMs ?? this.maxSendIntervalMs,
      maxRealtimeLagMs: maxRealtimeLagMs ?? this.maxRealtimeLagMs,
      minTrackPointsPerFlight:
          minTrackPointsPerFlight ?? this.minTrackPointsPerFlight,
      minFlightCount: minFlightCount ?? this.minFlightCount,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'caseName': caseName,
        'startTimeMs': startTimeMs,
        'endTimeMs': endTimeMs,
        'maxUnknownRatio': maxUnknownRatio,
        'maxSendIntervalMs': maxSendIntervalMs,
        'maxRealtimeLagMs': maxRealtimeLagMs,
        'minTrackPointsPerFlight': minTrackPointsPerFlight,
        'minFlightCount': minFlightCount,
      };

  String toStorageJson() => jsonEncode(toJson());

  static UomTestcaseProfile fromJson(Map<String, dynamic> json) =>
      UomTestcaseProfile(
        caseName: '${json['caseName'] ?? AppText.ui('默认联调样例')}',
        startTimeMs: int.tryParse('${json['startTimeMs'] ?? 0}') ?? 0,
        endTimeMs: int.tryParse('${json['endTimeMs'] ?? 0}') ?? 0,
        maxUnknownRatio:
            double.tryParse('${json['maxUnknownRatio'] ?? 0.1}') ?? 0.1,
        maxSendIntervalMs:
            int.tryParse('${json['maxSendIntervalMs'] ?? 1000}') ?? 1000,
        maxRealtimeLagMs:
            int.tryParse('${json['maxRealtimeLagMs'] ?? 60000}') ?? 60000,
        minTrackPointsPerFlight:
            int.tryParse('${json['minTrackPointsPerFlight'] ?? 60}') ?? 60,
        minFlightCount: int.tryParse('${json['minFlightCount'] ?? 1}') ?? 1,
      );

  static UomTestcaseProfile defaultValue() => UomTestcaseProfile(
        caseName: AppText.ui('默认联调样例'),
        startTimeMs: 0,
        endTimeMs: 0,
        maxUnknownRatio: 0.1,
        maxSendIntervalMs: 1000,
        maxRealtimeLagMs: 60000,
        minTrackPointsPerFlight: 60,
        minFlightCount: 1,
      );
}
