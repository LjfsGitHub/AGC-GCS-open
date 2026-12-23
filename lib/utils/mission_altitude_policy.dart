import '../models/mission_alt_mode.dart';
import '../models/telemetry_data.dart';
import 'vehicle_type_detector.dart';

/// 任务规划 / 引导飞行高度默认值与 frame 规范化（对齐 MP 与 AGC-ORIN）。
class MissionAltitudePolicy {
  MissionAltitudePolicy._();

  /// MP `TXT_DefaultAlt` 出厂默认 100 m（用户可在工具栏修改并持久化）。
  static const double defaultWaypointAltitudeM = 100.0;

  static const double guidedDefaultCopterM = 10.0;
  static const double guidedDefaultPlaneM = 100.0;

  /// 地图/对话框新建航点默认高度：始终 [defaultAltM]，不随 SRTM 或上一航点变化。
  static double defaultNewWaypointAltitudeM({required double defaultAltM}) {
    return defaultAltM;
  }

  /// DO/条件项示意坐标高度：可继承上一航点，否则 [defaultAltM]。
  static double storageReferenceAltitudeM({
    required double defaultAltM,
    double? lastWaypointAltM,
  }) {
    if (lastWaypointAltM != null && lastWaypointAltM > 0) {
      return lastWaypointAltM;
    }
    return defaultAltM;
  }

  static double guidedDefaultAltitudeM({
    required TelemetryData telemetry,
    required VehicleType vehicleType,
  }) {
    final rel = telemetry.relativeAltitudeM;
    if (rel > 0.5) return rel;
    switch (vehicleType) {
      case VehicleType.copter:
      case VehicleType.helicopter:
        return guidedDefaultCopterM;
      default:
        return guidedDefaultPlaneM;
    }
  }

  static bool isValidWaypointFrame(int frame, MissionAltMode mode) {
    switch (mode) {
      case MissionAltMode.relative:
        return frame == 3 || frame == 6;
      case MissionAltMode.absolute:
        return frame == 0;
      case MissionAltMode.terrain:
        return frame == 10;
    }
  }

  static int normalizedWaypointFrame(int frame, MissionAltMode mode) {
    if (mode == MissionAltMode.relative && frame == 6) return 3;
    if (isValidWaypointFrame(frame, mode)) return frame;
    return mode.mavlinkFrame;
  }
}
