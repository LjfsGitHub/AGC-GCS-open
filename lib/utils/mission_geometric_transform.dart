import 'package:latlong2/latlong.dart';

import '../models/mission.dart';
import '../models/mission_item.dart';
import 'mavlink_mission_command_catalog.dart';

/// 将角度差归一化到 [-180, 180]，用于「目标方位 − 当前基线方位」。
double normalizeRotationDeltaDegrees(double deltaDegrees) {
  var d = deltaDegrees;
  while (d > 180.0) {
    d -= 360.0;
  }
  while (d < -180.0) {
    d += 360.0;
  }
  return d;
}

/// 主航线折线顶点：与 Mission Planner `WPOverlay` 的 navigatable points 口径一致。
///
/// 排除 RTL，但保留带坐标的起飞/降落类 NAV 命令；`DO_LAND_START` 是 MP 的特例，
/// 带坐标时也接入航线。`DO_SET_ROI` 明确不接入（MP：dont route through it）。
bool missionItemContributesToMapPathPolyline(MissionItem item) {
  if (item.seq == 0) return false;
  if (item.command == 20) return false;
  if (MavlinkMissionCommandCatalog.isLandStartCommand(item.command)) {
    return item.x != 0 || item.y != 0;
  }
  if (!MavlinkMissionCommandCatalog.isNavFlyToCommand(item.command)) {
    return false;
  }
  return MavlinkMissionCommandCatalog.showsWaypointMarkerOnMissionMap(
    seq: item.seq,
    command: item.command,
    x: item.x,
    y: item.y,
  );
}

/// 当前地图折线段的起始任务下标（RTL / 着陆切分 / DO_LAND_START 之后为新段）。
int missionMapPathSegmentStartIndex(
  List<MissionItem> items,
  int pathItemIndex,
) {
  if (pathItemIndex <= 0) return 0;
  for (var i = pathItemIndex - 1; i >= 0; i--) {
    final item = items[i];
    if (item.seq == 0) continue;
    if (item.command == 20) return i + 1;
    if (missionItemEndsMapPathSegmentAfterPoint(item)) return i + 1;
    if (missionItemRestartsMapPathSegmentAfterPoint(item)) return i;
  }
  return 0;
}

/// MP 将 HOME 辅助线与主航线分开；当**本段**首点或其前序为起飞/降落过程点时，
/// 主航线不再从 HOME 直接连过去（仅看当前段，避免 RTL 后降落盘旋无法从 HOME 接入）。
bool missionPathSegmentShouldAnchorToHome(
  List<MissionItem> items,
  int firstPathItemIndex,
) {
  if (firstPathItemIndex < 0 || firstPathItemIndex >= items.length) {
    return true;
  }
  final segmentStart =
      missionMapPathSegmentStartIndex(items, firstPathItemIndex);
  final firstItem = items[firstPathItemIndex];
  if (MavlinkMissionCommandCatalog.isTakeoffOrLandingProcedureCommand(
        firstItem.command,
      ) ||
      MavlinkMissionCommandCatalog.isLandStartCommand(firstItem.command)) {
    return false;
  }
  for (var i = segmentStart; i < firstPathItemIndex; i++) {
    final item = items[i];
    if (item.seq == 0) continue;
    if (MavlinkMissionCommandCatalog.isTakeoffOrLandingProcedureCommand(
          item.command,
        ) ||
        MavlinkMissionCommandCatalog.isLandStartCommand(item.command)) {
      return false;
    }
  }
  return true;
}

/// MP 在带坐标的 `DO_LAND_START` 处结束前一段，再以同一点作为着陆段起点。
bool missionItemRestartsMapPathSegmentAfterPoint(MissionItem item) {
  return missionItemContributesToMapPathPolyline(item) &&
      MavlinkMissionCommandCatalog.isLandStartCommand(item.command);
}

/// MP 在带坐标的 LAND/VTOL_LAND 后结束当前段，避免继续连到后续任务点。
bool missionItemEndsMapPathSegmentAfterPoint(MissionItem item) {
  return missionItemContributesToMapPathPolyline(item) &&
      MavlinkMissionCommandCatalog.isMapPathTerminalLandingCommand(
        item.command,
      );
}

/// 与 [WaypointEditDialog] / [MavlinkMissionCommandCatalog] 一致，且排除 (0,0) 与 RTL。
bool missionItemHasMovableGeoPosition(MissionItem item) {
  if (item.command == 20) return false;
  if (item.x == 0 && item.y == 0) return false;
  // DO_LAND_START 在不少任务里会携带有效坐标（着陆序列锚点）；
  // 只要坐标非 0，就应参与全选拖动/平移/旋转。
  if (item.command == 189) return true;
  return MavlinkMissionCommandCatalog.needsCoordinateInputs(item.command);
}

/// 将 [indices] 中可移动航点绕 [pivot]（WGS84）顺时针旋转 [clockwiseDegrees]°。
/// 若 [pivotMissionIndex] 非空且在 [indices] 中，对应任务项坐标不变（作为枢轴）。
Mission rotateWaypointsAroundPivotLatLng(
  Mission mission,
  Set<int> indices,
  LatLng pivot,
  int? pivotMissionIndex,
  double clockwiseDegrees,
) {
  if (indices.isEmpty) return mission;

  const d = Distance();
  final newItems = List<MissionItem>.from(mission.items);

  for (final i in indices) {
    if (i < 0 || i >= newItems.length) continue;
    if (!missionItemHasMovableGeoPosition(newItems[i])) continue;
    if (pivotMissionIndex != null && i == pivotMissionIndex) continue;

    final p = LatLng(newItems[i].latitude, newItems[i].longitude);
    final bear = d.bearing(pivot, p);
    final dist = d.distance(pivot, p);
    final np = d.offset(pivot, dist, bear + clockwiseDegrees);
    newItems[i] = newItems[i].copyWith(
      x: (np.latitude * 1e7).round(),
      y: (np.longitude * 1e7).round(),
    );
  }

  return Mission(
    items: newItems,
    currentSeq: mission.currentSeq,
    metadata: mission.metadata,
  );
}

/// 以 [reference] 为基准：先计算参考点沿真北方位 [bearingTrueNorthClockwiseDegrees]、
/// 移动 [distanceMeters] 后的位移向量（经纬度差），再对 [indices] 中可移动航点施加**同一**位移。
/// 与竞品「参考点 + 角度 + 相对距离」的平移一致。
Mission translateWaypointsByReferencePolar(
  Mission mission,
  Set<int> indices,
  LatLng reference,
  double distanceMeters,
  double bearingTrueNorthClockwiseDegrees,
) {
  if (indices.isEmpty || distanceMeters <= 0) return mission;

  const d = Distance();
  final refPrime = d.offset(
    reference,
    distanceMeters,
    bearingTrueNorthClockwiseDegrees,
  );
  final dLat = refPrime.latitude - reference.latitude;
  final dLon = refPrime.longitude - reference.longitude;

  final newItems = List<MissionItem>.from(mission.items);
  for (final i in indices) {
    if (i < 0 || i >= newItems.length) continue;
    if (!missionItemHasMovableGeoPosition(newItems[i])) continue;
    final p = LatLng(newItems[i].latitude, newItems[i].longitude);
    final np = LatLng(p.latitude + dLat, p.longitude + dLon);
    newItems[i] = newItems[i].copyWith(
      x: (np.latitude * 1e7).round(),
      y: (np.longitude * 1e7).round(),
    );
  }

  return Mission(
    items: newItems,
    currentSeq: mission.currentSeq,
    metadata: mission.metadata,
  );
}

/// 以 [reference] 为基准：将其移动到 [target]，并把该位移统一Apply到 [indices] 中可移动航点。
Mission translateWaypointsByReferenceTarget(
  Mission mission,
  Set<int> indices,
  LatLng reference,
  LatLng target,
) {
  if (indices.isEmpty) return mission;

  final dLat = target.latitude - reference.latitude;
  final dLon = target.longitude - reference.longitude;
  if (dLat.abs() < 1e-12 && dLon.abs() < 1e-12) return mission;

  final newItems = List<MissionItem>.from(mission.items);
  for (final i in indices) {
    if (i < 0 || i >= newItems.length) continue;
    if (!missionItemHasMovableGeoPosition(newItems[i])) continue;
    final p = LatLng(newItems[i].latitude, newItems[i].longitude);
    final np = LatLng(p.latitude + dLat, p.longitude + dLon);
    newItems[i] = newItems[i].copyWith(
      x: (np.latitude * 1e7).round(),
      y: (np.longitude * 1e7).round(),
    );
  }

  return Mission(
    items: newItems,
    currentSeq: mission.currentSeq,
    metadata: mission.metadata,
  );
}

/// 将 [indices] 中可移动航点绕 [pivotIndex]（WGS84）顺时针旋转 [clockwiseDegrees]°；枢轴点坐标不变。
Mission rotateWaypointsAroundPivotWgs84(
  Mission mission,
  Set<int> indices,
  int pivotIndex,
  double clockwiseDegrees,
) {
  if (indices.isEmpty ||
      pivotIndex < 0 ||
      pivotIndex >= mission.items.length ||
      !indices.contains(pivotIndex)) {
    return mission;
  }
  final pivotItem = mission.items[pivotIndex];
  final pivotLatLng = LatLng(pivotItem.latitude, pivotItem.longitude);
  return rotateWaypointsAroundPivotLatLng(
    mission,
    indices,
    pivotLatLng,
    pivotIndex,
    clockwiseDegrees,
  );
}

/// 右侧列表中第 [nonHomeListIndex] 个航点（0-based，不含 HOME）在 [items] 中的下标。
///
/// 与 [Mission.normalizePlanningSequences] 后顺序一致；勿用 [List.indexOf]，重复坐标/参数时
/// [indexOf] 会命中错误项，导致拖拽排序后地图标记与选中状态错位。
int missionItemIndexForNonHomeListPosition(
  List<MissionItem> items,
  int nonHomeListIndex,
) {
  if (nonHomeListIndex < 0) return -1;
  var n = 0;
  for (var i = 0; i < items.length; i++) {
    if (items[i].seq == 0) continue;
    if (n == nonHomeListIndex) return i;
    n++;
  }
  return -1;
}

/// [missionItemIndex] 在「仅 seq≠0」列表中的 0-based 序号；非航点或越界返回 -1。
int nonHomeListIndexForMissionItemIndex(
  List<MissionItem> items,
  int missionItemIndex,
) {
  if (missionItemIndex < 0 || missionItemIndex >= items.length) return -1;
  if (items[missionItemIndex].seq == 0) return -1;
  var n = 0;
  for (var i = 0; i < items.length; i++) {
    if (items[i].seq == 0) continue;
    if (i == missionItemIndex) return n;
    n++;
  }
  return -1;
}
