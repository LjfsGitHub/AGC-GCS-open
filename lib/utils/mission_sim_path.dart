import 'package:latlong2/latlong.dart';

import '../models/mission.dart';
import '../models/mission_item.dart';
import '../screens/map_settings_screen.dart';
import 'coordinate_converter.dart';
import 'mission_loiter_preview_geometry.dart';

/// 与 [MissionMapEmbeddedLayers] 航线逻辑一致：WGS84 航点 → 地图显示坐标下的折线点列。
LatLng missionSimWgs84ToMap(
  double latitude,
  double longitude,
  MapSourceType? mapSource,
) {
  if (mapSource == null) {
    return LatLng(latitude, longitude);
  }
  final isInChina = longitude >= 73.0 &&
      longitude <= 135.0 &&
      latitude >= 18.0 &&
      latitude <= 54.0;
  switch (mapSource) {
    case MapSourceType.tianditu:
      return LatLng(latitude, longitude);
    case MapSourceType.gaode:
      return CoordinateConverter.wgs84ToGcj02(longitude, latitude);
    case MapSourceType.google:
      if (isInChina) {
        return CoordinateConverter.wgs84ToGcj02(longitude, latitude);
      }
      return LatLng(latitude, longitude);
  }
}

class _SimKnot {
  final MissionItem item;
  final LatLng mapPoint;
  const _SimKnot(this.item, this.mapPoint);
}

void _appendPathDedup(List<LatLng> path, List<LatLng> seg) {
  const eps = 1e-9;
  for (final p in seg) {
    if (path.isEmpty) {
      path.add(p);
      continue;
    }
    final q = path.last;
    if ((p.latitude - q.latitude).abs() < eps &&
        (p.longitude - q.longitude).abs() < eps) {
      continue;
    }
    path.add(p);
  }
}

List<LatLng> _buildLoiterAwarePath(
  LatLng? homeMap,
  List<_SimKnot> knots,
  double? vehicleLoiterRadiusMeters,
) {
  if (knots.isEmpty) return [];
  LatLng? anchor = homeMap;
  final path = <LatLng>[];
  var i = 0;
  while (i < knots.length) {
    final k = knots[i];
    if (MissionLoiterPreviewGeometry.isLoiterCommand(k.item.command)) {
      final itLoiter = k.item.normalizeLegacyLoiterParams();
      final r = MissionLoiterPreviewGeometry.radiusMeters(
        itLoiter,
        vehicleDefaultLoiterM: vehicleLoiterRadiusMeters,
      );
      final nextMap = i + 1 < knots.length ? knots[i + 1].mapPoint : null;
      final seg = MissionLoiterPreviewGeometry.polylineThroughLoiter(
        anchor,
        k.mapPoint,
        nextMap,
        r,
      );
      _appendPathDedup(path, seg);
      anchor = nextMap ?? (path.isNotEmpty ? path.last : k.mapPoint);
      i += 1;
      if (nextMap != null) {
        i += 1;
      }
      continue;
    }
    if (anchor != null) {
      _appendPathDedup(path, [anchor, k.mapPoint]);
    } else {
      _appendPathDedup(path, [k.mapPoint]);
    }
    anchor = k.mapPoint;
    i += 1;
  }
  return path;
}

/// 构建与地图上蓝色主航线一致的路径（地图坐标），供模拟机沿迹移动。
List<LatLng> buildMissionSimulationPathMapCoords({
  required Mission mission,
  required LatLng? homeMap,
  required MapSourceType? mapSource,
  double? vehicleLoiterRadiusMeters,
}) {
  final knots = <_SimKnot>[];
  final out = <LatLng>[];

  void flushKnots() {
    if (knots.isEmpty) return;
    final seg = _buildLoiterAwarePath(
      homeMap,
      knots,
      vehicleLoiterRadiusMeters,
    );
    _appendPathDedup(out, seg);
    knots.clear();
  }

  for (final item in mission.items) {
    if (item.seq == 0) continue;
    final command = item.command;
    if (command == 16 ||
        command == 82 ||
        command == 22 ||
        command == 21 ||
        command == 17 ||
        command == 19 ||
        command == 18) {
      if (item.x != 0 || item.y != 0) {
        knots.add(
          _SimKnot(
            item,
            missionSimWgs84ToMap(
              item.latitude,
              item.longitude,
              mapSource,
            ),
          ),
        );
      }
    } else if (command == 20) {
      if (homeMap != null && knots.isNotEmpty) {
        final path = _buildLoiterAwarePath(
          homeMap,
          knots,
          vehicleLoiterRadiusMeters,
        );
        _appendPathDedup(out, path);
        if (path.isNotEmpty) {
          _appendPathDedup(out, [path.last, homeMap]);
        }
        knots.clear();
      }
    }
  }
  flushKnots();
  return out;
}
