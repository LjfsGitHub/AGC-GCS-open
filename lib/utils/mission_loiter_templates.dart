import 'package:latlong2/latlong.dart';

import '../models/mission_item.dart';
import '../models/mission_takeoff_landing_settings.dart';
import 'geo_bearing_offset.dart';

/// 竞品式「起飞盘旋 / 下降盘旋」一键插入（参数来自 [MissionTakeoffLandingSettings]）。
class MissionLoiterTemplates {
  MissionLoiterTemplates._();

  /// 在任务列表 **开头** 插入：起飞至爬升高度 → 起飞盘旋点（定圈盘旋）。
  ///
  /// seq 使用临时 1、2；**不可**用 0——否则 [Mission._updateSequences] 会把 seq==0 全当作 HOME，
  /// 与列表/地图 `seq != 0` 过滤一致时会导致「插入成功但看不见」。
  static List<MissionItem> takeoffLoiterAtMissionStart({
    required LatLng homeWgs84,
    required MissionTakeoffLandingSettings settings,
  }) {
    final loiterPos = (settings.takeoffLoiterLatitude != null &&
            settings.takeoffLoiterLongitude != null)
        ? LatLng(
            settings.takeoffLoiterLatitude!,
            settings.takeoffLoiterLongitude!,
          )
        : GeoBearingOffset.offsetWgs84(
            homeWgs84,
            0,
            settings.takeoffLoiterOffsetNorthM,
          );

    final r = MissionTakeoffLandingSettings.signedLoiterRadiusM(
      settings.takeoffLoiterRadiusM,
      settings.takeoffLoiterClockwise,
    );

    return [
      MissionItem.takeoff(
        seq: 1,
        latitude: homeWgs84.latitude,
        longitude: homeWgs84.longitude,
        altitude: settings.takeoffClimbAltitudeM,
      ),
      MissionItem.loiterTurns(
        seq: 2,
        latitude: loiterPos.latitude,
        longitude: loiterPos.longitude,
        altitude: settings.takeoffLoiterAltitudeM,
        turns: settings.takeoffLoiterTurns,
        radiusM: r,
      ),
    ];
  }

  /// 在任务 **末尾** 追加：降落盘旋点 → 降落。
  static List<MissionItem> landingLoiterThenLand({
    required LatLng referenceNavWgs84,
    required LatLng landWgs84,
    required MissionTakeoffLandingSettings settings,
  }) {
    final loiterPos = (settings.landingLoiterLatitude != null &&
            settings.landingLoiterLongitude != null)
        ? LatLng(
            settings.landingLoiterLatitude!,
            settings.landingLoiterLongitude!,
          )
        : GeoBearingOffset.offsetWgs84(
            referenceNavWgs84,
            180,
            settings.landingLoiterOffsetSouthM,
          );

    final r = MissionTakeoffLandingSettings.signedLoiterRadiusM(
      settings.landingLoiterRadiusM,
      settings.landingLoiterClockwise,
    );

    final landLat = settings.landingLatitude ?? landWgs84.latitude;
    final landLon = settings.landingLongitude ?? landWgs84.longitude;

    return [
      MissionItem.loiterTurns(
        seq: 1,
        latitude: loiterPos.latitude,
        longitude: loiterPos.longitude,
        altitude: settings.landingLoiterAltitudeM,
        turns: settings.landingLoiterTurns,
        radiusM: r,
      ),
      MissionItem.land(
        seq: 2,
        latitude: landLat,
        longitude: landLon,
        param1:
            settings.landAbortAltitudeM > 0 ? settings.landAbortAltitudeM : 0.0,
      ),
    ];
  }
}
