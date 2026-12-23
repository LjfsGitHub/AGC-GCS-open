/// 将飞控 [TelemetryData.missionCurrent] / [missionCount] 转为与任务地图一致的显示。
///
/// 约定：上传任务时 HOME 为 seq=0，第一条用户航点为 seq=1（与 [kFirstUserSeqAfterHomeInsert] 一致）。
class MissionCurrentDisplay {
  MissionCurrentDisplay._();

  /// 用户航点总数（不含 HOME）。
  static int userWaypointTotal(int missionCount) {
    if (missionCount <= 1) return missionCount > 0 ? 0 : 0;
    return missionCount - 1;
  }

  /// 当前用户航点序号（1..n）；在 HOME 或非任务时为 null。
  static int? userWaypointIndex(int missionCurrent) {
    if (missionCurrent <= 0) return null;
    return missionCurrent;
  }

  /// 侧栏「当前 / 总数」。
  static String formatProgress(int missionCurrent, int missionCount) {
    final total = userWaypointTotal(missionCount);
    if (total <= 0) return '--';
    final idx = userWaypointIndex(missionCurrent);
    if (idx == null) return '--';
    return '$idx / $total';
  }

  /// HUD 顶栏副标题（WP1、HOME 等）。
  static String hudWaypointLabel(int missionCurrent) {
    if (missionCurrent <= 0) return 'HOME';
    return 'WP$missionCurrent';
  }

  /// 状态文本 `Mission: {index} …` 中的 index 与地图标号对齐（去掉误用的 +1）。
  ///
  /// 飞控序号即任务 seq；HOME=0 时若文案仍带序号 0，显示为 0，用户航点从 1 起。
  static String formatMissionStatusSeq(String rawIndex) {
    final n = int.tryParse(rawIndex.trim());
    if (n == null) return rawIndex;
    return '$n';
  }
}
