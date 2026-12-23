import 'package:latlong2/latlong.dart';

import '../models/geofence_plan.dart';
import '../models/mission_item.dart';
import 'mavlink_common_cmd_constants.dart' as m;

/// 将 [GeofencePlan] 编码为 ArduPilot `MAV_MISSION_TYPE_FENCE` 任务项。
List<MissionItem> geofencePlanToMissionItems(GeofencePlan plan) {
  final out = <MissionItem>[];
  var seq = 0;
  for (final poly in plan.polygons) {
    if (poly.points.length < 3) continue;
    final cmd = poly.kind == GeofenceZoneKind.inclusion
        ? m.mavCmdNavFencePolygonVertexInclusion
        : m.mavCmdNavFencePolygonVertexExclusion;
    final n = poly.points.length;
    for (var i = 0; i < n; i++) {
      final p = poly.points[i];
      out.add(
        MissionItem(
          seq: seq,
          command: cmd,
          param1: n.toDouble(),
          param2: (i + 1).toDouble(),
          param3: 0,
          param4: 0,
          x: (p.latitude * 1e7).round(),
          y: (p.longitude * 1e7).round(),
          z: 0,
          frame: 3, // MAV_FRAME_GLOBAL_RELATIVE_ALT（与任务航点一致）
          autocontinue: 1,
          missionType: m.mavMissionTypeFence,
        ),
      );
      seq++;
    }
  }
  return out;
}

/// 自飞控下载的围栏任务项解码为 [GeofencePlan]。
GeofencePlan geofencePlanFromMissionItems(List<MissionItem> items) {
  final polygons = <GeofencePolygon>[];
  GeofenceZoneKind? kind;
  final buf = <LatLng>[];
  var expected = 0;

  void flush() {
    if (buf.length >= 3 && kind != null) {
      polygons.add(GeofencePolygon(kind: kind!, points: List<LatLng>.from(buf)));
    }
    buf.clear();
    kind = null;
    expected = 0;
  }

  for (final item in items) {
    final cmd = item.command;
    GeofenceZoneKind? itemKind;
    if (cmd == m.mavCmdNavFencePolygonVertexInclusion) {
      itemKind = GeofenceZoneKind.inclusion;
    } else if (cmd == m.mavCmdNavFencePolygonVertexExclusion) {
      itemKind = GeofenceZoneKind.exclusion;
    } else {
      continue;
    }

    final total = item.param1.round();
    final index = item.param2.round();
    if (total < 3 || index < 1 || index > total) continue;

    if (kind != itemKind || expected != total) {
      flush();
      kind = itemKind;
      expected = total;
    }

    buf.add(LatLng(item.latitude, item.longitude));
    if (buf.length == expected) {
      flush();
    }
  }
  flush();
  return GeofencePlan(polygons: polygons);
}

/// 由矩形对角两点生成顺时针四顶点（WGS84）。
List<LatLng> rectangleCornersFromDiagonal(LatLng a, LatLng b) {
  final minLat = a.latitude < b.latitude ? a.latitude : b.latitude;
  final maxLat = a.latitude > b.latitude ? a.latitude : b.latitude;
  final minLng = a.longitude < b.longitude ? a.longitude : b.longitude;
  final maxLng = a.longitude > b.longitude ? a.longitude : b.longitude;
  return [
    LatLng(minLat, minLng),
    LatLng(minLat, maxLng),
    LatLng(maxLat, maxLng),
    LatLng(maxLat, minLng),
  ];
}
