/// 参考竞品「起降」页：起飞盘旋 / 降落盘旋 / 降落点相关默认参数（持久化在 [MissionMetadata]）。
///
/// MAVLink：起飞后 / 前进近使用 **NAV_LOITER_TURNS**（18），半径在 **param3**（正=顺时针），与 [MissionItem.loiterTurns] 一致。
class MissionTakeoffLandingSettings {
  const MissionTakeoffLandingSettings({
    this.takeoffClimbAltitudeM = 30,
    this.takeoffLoiterAltitudeM = 100,
    this.takeoffLoiterRadiusM = 80,
    this.takeoffLoiterClockwise = true,
    this.takeoffLoiterOffsetNorthM = 150,
    this.takeoffLoiterTurns = 5,
    this.takeoffLoiterLatitude,
    this.takeoffLoiterLongitude,
    this.landingLoiterAltitudeM = 60,
    this.landingLoiterRadiusM = 80,
    this.landingLoiterClockwise = true,
    this.landingLoiterOffsetSouthM = 150,
    this.landingLoiterTurns = 5,
    this.landingLoiterLatitude,
    this.landingLoiterLongitude,
    this.landingLatitude,
    this.landingLongitude,
    this.landAbortAltitudeM = 0,
  });

  /// 起飞命令目标相对高度（m），对应竞品「起飞高度」；随后飞至盘旋点高度 [takeoffLoiterAltitudeM]。
  final double takeoffClimbAltitudeM;

  /// 起飞盘旋点高度（m）
  final double takeoffLoiterAltitudeM;

  final double takeoffLoiterRadiusM;

  /// true = 顺时针盘旋（param2 为正）
  final bool takeoffLoiterClockwise;

  /// 盘旋中心相对 HOME 真北偏移（m）；若 [takeoffLoiterLatitude]、[takeoffLoiterLongitude] 均非空则忽略。
  final double takeoffLoiterOffsetNorthM;

  /// 起飞盘旋圈数（MAV_CMD_NAV_LOITER_TURNS param1）
  final double takeoffLoiterTurns;

  final double? takeoffLoiterLatitude;
  final double? takeoffLoiterLongitude;

  final double landingLoiterAltitudeM;
  final double landingLoiterRadiusM;
  final bool landingLoiterClockwise;
  final double landingLoiterOffsetSouthM;

  /// 降落前进近盘旋圈数（MAV_CMD_NAV_LOITER_TURNS param1）
  final double landingLoiterTurns;

  final double? landingLoiterLatitude;
  final double? landingLoiterLongitude;

  /// 降落点；均为 null 时插入模板使用当前 HOME。
  final double? landingLatitude;
  final double? landingLongitude;

  /// NAV_LAND param1 中止/开伞高度等（m），0 表示不按此字段强调
  final double landAbortAltitudeM;

  factory MissionTakeoffLandingSettings.defaults() =>
      const MissionTakeoffLandingSettings();

  MissionTakeoffLandingSettings copyWith({
    double? takeoffClimbAltitudeM,
    double? takeoffLoiterAltitudeM,
    double? takeoffLoiterRadiusM,
    bool? takeoffLoiterClockwise,
    double? takeoffLoiterOffsetNorthM,
    double? takeoffLoiterTurns,
    double? takeoffLoiterLatitude,
    double? takeoffLoiterLongitude,
    double? landingLoiterAltitudeM,
    double? landingLoiterRadiusM,
    bool? landingLoiterClockwise,
    double? landingLoiterOffsetSouthM,
    double? landingLoiterTurns,
    double? landingLoiterLatitude,
    double? landingLoiterLongitude,
    double? landingLatitude,
    double? landingLongitude,
    double? landAbortAltitudeM,
    bool clearTakeoffLoiterLatLon = false,
    bool clearLandingLoiterLatLon = false,
    bool clearLandingLatLon = false,
  }) {
    return MissionTakeoffLandingSettings(
      takeoffClimbAltitudeM:
          takeoffClimbAltitudeM ?? this.takeoffClimbAltitudeM,
      takeoffLoiterAltitudeM:
          takeoffLoiterAltitudeM ?? this.takeoffLoiterAltitudeM,
      takeoffLoiterRadiusM: takeoffLoiterRadiusM ?? this.takeoffLoiterRadiusM,
      takeoffLoiterClockwise:
          takeoffLoiterClockwise ?? this.takeoffLoiterClockwise,
      takeoffLoiterOffsetNorthM:
          takeoffLoiterOffsetNorthM ?? this.takeoffLoiterOffsetNorthM,
      takeoffLoiterTurns: takeoffLoiterTurns ?? this.takeoffLoiterTurns,
      takeoffLoiterLatitude: clearTakeoffLoiterLatLon
          ? null
          : (takeoffLoiterLatitude ?? this.takeoffLoiterLatitude),
      takeoffLoiterLongitude: clearTakeoffLoiterLatLon
          ? null
          : (takeoffLoiterLongitude ?? this.takeoffLoiterLongitude),
      landingLoiterAltitudeM:
          landingLoiterAltitudeM ?? this.landingLoiterAltitudeM,
      landingLoiterRadiusM: landingLoiterRadiusM ?? this.landingLoiterRadiusM,
      landingLoiterClockwise:
          landingLoiterClockwise ?? this.landingLoiterClockwise,
      landingLoiterOffsetSouthM:
          landingLoiterOffsetSouthM ?? this.landingLoiterOffsetSouthM,
      landingLoiterTurns: landingLoiterTurns ?? this.landingLoiterTurns,
      landingLoiterLatitude: clearLandingLoiterLatLon
          ? null
          : (landingLoiterLatitude ?? this.landingLoiterLatitude),
      landingLoiterLongitude: clearLandingLoiterLatLon
          ? null
          : (landingLoiterLongitude ?? this.landingLoiterLongitude),
      landingLatitude:
          clearLandingLatLon ? null : (landingLatitude ?? this.landingLatitude),
      landingLongitude: clearLandingLatLon
          ? null
          : (landingLongitude ?? this.landingLongitude),
      landAbortAltitudeM: landAbortAltitudeM ?? this.landAbortAltitudeM,
    );
  }

  Map<String, dynamic> toJson() => {
        'takeoffClimbAltitudeM': takeoffClimbAltitudeM,
        'takeoffLoiterAltitudeM': takeoffLoiterAltitudeM,
        'takeoffLoiterRadiusM': takeoffLoiterRadiusM,
        'takeoffLoiterClockwise': takeoffLoiterClockwise,
        'takeoffLoiterOffsetNorthM': takeoffLoiterOffsetNorthM,
        'takeoffLoiterTurns': takeoffLoiterTurns,
        'takeoffLoiterLatitude': takeoffLoiterLatitude,
        'takeoffLoiterLongitude': takeoffLoiterLongitude,
        'landingLoiterAltitudeM': landingLoiterAltitudeM,
        'landingLoiterRadiusM': landingLoiterRadiusM,
        'landingLoiterClockwise': landingLoiterClockwise,
        'landingLoiterOffsetSouthM': landingLoiterOffsetSouthM,
        'landingLoiterTurns': landingLoiterTurns,
        'landingLoiterLatitude': landingLoiterLatitude,
        'landingLoiterLongitude': landingLoiterLongitude,
        'landingLatitude': landingLatitude,
        'landingLongitude': landingLongitude,
        'landAbortAltitudeM': landAbortAltitudeM,
      };

  factory MissionTakeoffLandingSettings.fromJson(Map<String, dynamic>? json) {
    if (json == null || json.isEmpty) {
      return MissionTakeoffLandingSettings.defaults();
    }
    double d(String k, double def) => (json[k] as num?)?.toDouble() ?? def;
    bool b(String k, bool def) => json[k] as bool? ?? def;
    double? dn(String k) => (json[k] as num?)?.toDouble();

    final takeoffTurns = (json['takeoffLoiterTurns'] as num?)?.toDouble();
    final landingTurns = (json['landingLoiterTurns'] as num?)?.toDouble();

    return MissionTakeoffLandingSettings(
      takeoffClimbAltitudeM: d('takeoffClimbAltitudeM', 30),
      takeoffLoiterAltitudeM: d('takeoffLoiterAltitudeM', 100),
      takeoffLoiterRadiusM: d('takeoffLoiterRadiusM', 80),
      takeoffLoiterClockwise: b('takeoffLoiterClockwise', true),
      takeoffLoiterOffsetNorthM: d('takeoffLoiterOffsetNorthM', 150),
      takeoffLoiterTurns: takeoffTurns ?? 5.0,
      takeoffLoiterLatitude: dn('takeoffLoiterLatitude'),
      takeoffLoiterLongitude: dn('takeoffLoiterLongitude'),
      landingLoiterAltitudeM: d('landingLoiterAltitudeM', 60),
      landingLoiterRadiusM: d('landingLoiterRadiusM', 80),
      landingLoiterClockwise: b('landingLoiterClockwise', true),
      landingLoiterOffsetSouthM: d('landingLoiterOffsetSouthM', 150),
      landingLoiterTurns: landingTurns ?? 5.0,
      landingLoiterLatitude: dn('landingLoiterLatitude'),
      landingLoiterLongitude: dn('landingLoiterLongitude'),
      landingLatitude: dn('landingLatitude'),
      landingLongitude: dn('landingLongitude'),
      landAbortAltitudeM: d('landAbortAltitudeM', 0),
    );
  }

  static double signedLoiterRadiusM(double radiusM, bool clockwise) {
    final r = radiusM.abs();
    return clockwise ? r : -r;
  }
}
