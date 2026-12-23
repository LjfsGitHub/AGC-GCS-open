import '../models/mission_alt_mode.dart';

/// 对标 MP [FlightPlanner.setfromMap] 的 Verify Height 高度换算（纯函数，便于单测）。
class MissionVerifyHeight {
  MissionVerifyHeight._();

  /// 计算新航点存储高度 [z]（米），与当前 [altMode] 及 frame 语义一致。
  ///
  /// [srtmWpMsl] / [srtmHomeMsl] 为 SRTM 海拔（米）；不可用时传 null 则回退 [defaultAltM]。
  static double computeStoredAltitudeM({
    required MissionAltMode altMode,
    required double defaultAltM,
    required bool verifyHeight,
    double? srtmWpMsl,
    double? srtmHomeMsl,
  }) {
    if (!verifyHeight) {
      return defaultAltM;
    }

    switch (altMode) {
      case MissionAltMode.terrain:
        return defaultAltM;
      case MissionAltMode.absolute:
        if (srtmWpMsl == null) return defaultAltM;
        return srtmWpMsl + defaultAltM;
      case MissionAltMode.relative:
        if (srtmWpMsl == null || srtmHomeMsl == null) return defaultAltM;
        return srtmWpMsl + defaultAltM - srtmHomeMsl;
    }
  }
}
