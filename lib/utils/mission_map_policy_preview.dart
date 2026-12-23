import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../models/mission.dart';
import '../models/mission_execution_policy.dart';
import '../models/mission_item.dart';
import 'mission_geometric_transform.dart';
import 'map_geometry_limits.dart';

/// 在地图上预览 [MissionExecutionPolicy]：闭合航线、循环（DO_JUMP 回第一条）示意段。
///
/// 与 [applyExecutionPolicyForUpload] 语义对齐；不插入真实任务项，仅叠加折线。
List<Polyline> buildMissionExecutionPolicyPreviewPolylines({
  required Mission mission,
  required MissionExecutionPolicy policy,
  required LatLng Function(double latDeg, double lonDeg) toMap,
}) {
  const dist = Distance();
  final out = <Polyline>[];

  final allMap = <LatLng>[];
  MissionItem? firstNavWp;
  for (final item in mission.items) {
    if (item.seq == 0) continue;
    if (item.command == 20) continue;
    if (!missionItemContributesToMapPathPolyline(item)) continue;
    final point = toMap(item.latitude, item.longitude);
    if (!MapGeometryLimits.isValidCoordinate(
      point.latitude,
      point.longitude,
    )) {
      continue;
    }
    allMap.add(point);
    if (firstNavWp == null && (item.command == 16 || item.command == 82)) {
      firstNavWp = item;
    }
  }
  if (allMap.length < 2) return out;

  const sw = 3.0;
  const bw = 1.0;

  final last = allMap.last;

  LatLng? closeToMap;
  if (policy.closedRoute && allMap.length >= 3) {
    closeToMap = firstNavWp != null
        ? toMap(firstNavWp.latitude, firstNavWp.longitude)
        : allMap.first;
    if (dist.as(LengthUnit.Meter, last, closeToMap) > 2.0) {
      out.add(
        Polyline(
          points: [last, closeToMap],
          strokeWidth: sw,
          color: Colors.cyan.withValues(alpha: 0.58),
          borderStrokeWidth: bw,
          borderColor: Colors.white.withValues(alpha: 0.45),
        ),
      );
    }
  }

  if (policy.loopBehavior == MissionLoopBehavior.finite ||
      policy.loopBehavior == MissionLoopBehavior.infinite) {
    LatLng? loopTo;
    for (final item in mission.items) {
      if (item.seq == 0) continue;
      if (!missionItemContributesToMapPathPolyline(item)) continue;
      final point = toMap(item.latitude, item.longitude);
      if (!MapGeometryLimits.isValidCoordinate(
        point.latitude,
        point.longitude,
      )) {
        continue;
      }
      loopTo = point;
      break;
    }
    if (loopTo != null && dist.as(LengthUnit.Meter, last, loopTo) > 2.0) {
      if (closeToMap != null &&
          dist.as(LengthUnit.Meter, closeToMap, loopTo) < 2.0) {
        // 与闭合段终点重合时不重复画线
      } else {
        out.add(
          Polyline(
            points: [last, loopTo],
            strokeWidth: sw,
            color: Colors.amber.withValues(alpha: 0.72),
            borderStrokeWidth: bw,
            borderColor: Colors.white.withValues(alpha: 0.45),
          ),
        );
      }
    }
  }

  return out;
}
