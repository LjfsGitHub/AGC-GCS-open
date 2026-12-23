import '../models/mission.dart';
import '../utils/mission_execution_policy_apply.dart';
import '../utils/vehicle_type_detector.dart';

/// 飞控任务下载后与本地规划 metadata 的统一合并入口。
class MissionSync {
  MissionSync._();

  /// 将飞控 [downloaded] 与 [previousMetadata]（及可选机型）合并为编辑器/地图可用任务。
  static Mission mergeDownloaded(
    Mission downloaded, {
    MissionMetadata? previousMetadata,
    VehicleType? vehicleType,
  }) {
    return applyDownloadedMissionMetadata(
      downloaded,
      previousMetadata: previousMetadata,
      vehicleType: vehicleType,
    );
  }
}
