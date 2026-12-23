import 'package:latlong2/latlong.dart';

/// 围栏区域类型（ArduPilot inclusion / exclusion）。
enum GeofenceZoneKind {
  inclusion,
  exclusion,
}

/// 单个多边形围栏。
class GeofencePolygon {
  final GeofenceZoneKind kind;
  final List<LatLng> points;

  const GeofencePolygon({
    required this.kind,
    required this.points,
  });

  GeofencePolygon copyWith({
    GeofenceZoneKind? kind,
    List<LatLng>? points,
  }) {
    return GeofencePolygon(
      kind: kind ?? this.kind,
      points: points ?? List<LatLng>.from(this.points),
    );
  }

  Map<String, dynamic> toJson() => {
        'kind': kind.name,
        'points': points
            .map((p) => {'lat': p.latitude, 'lng': p.longitude})
            .toList(),
      };

  factory GeofencePolygon.fromJson(Map<String, dynamic> json) {
    final raw = json['points'] as List<dynamic>? ?? [];
    return GeofencePolygon(
      kind: GeofenceZoneKind.values.firstWhere(
        (e) => e.name == json['kind'],
        orElse: () => GeofenceZoneKind.inclusion,
      ),
      points: raw
          .map(
            (e) => LatLng(
              (e['lat'] as num).toDouble(),
              (e['lng'] as num).toDouble(),
            ),
          )
          .toList(),
    );
  }
}

/// 电子围栏规划（可含多个多边形；首版 UI 以单个 inclusion 为主）。
class GeofencePlan {
  final List<GeofencePolygon> polygons;

  const GeofencePlan({this.polygons = const []});

  bool get isEmpty => polygons.isEmpty;

  /// 主 inclusion 多边形（地图绘制/编辑用）。
  List<LatLng> get primaryInclusionPoints {
    for (final p in polygons) {
      if (p.kind == GeofenceZoneKind.inclusion && p.points.length >= 3) {
        return p.points;
      }
    }
    if (polygons.isNotEmpty && polygons.first.points.length >= 3) {
      return polygons.first.points;
    }
    return const [];
  }

  GeofencePlan copyWith({List<GeofencePolygon>? polygons}) {
    return GeofencePlan(
      polygons: polygons ?? this.polygons,
    );
  }

  static GeofencePlan fromPoints(
    List<LatLng> points, {
    GeofenceZoneKind kind = GeofenceZoneKind.inclusion,
  }) {
    if (points.length < 3) return const GeofencePlan();
    return GeofencePlan(
      polygons: [GeofencePolygon(kind: kind, points: List<LatLng>.from(points))],
    );
  }

  Map<String, dynamic> toJson() => {
        'polygons': polygons.map((p) => p.toJson()).toList(),
      };

  factory GeofencePlan.fromJson(Map<String, dynamic> json) {
    final raw = json['polygons'] as List<dynamic>? ?? [];
    return GeofencePlan(
      polygons: raw
          .map((e) => GeofencePolygon.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

/// 地图绘制模式（与测区绘制互斥）。
enum GeofenceMapDrawMode {
  none,
  polygon,
  rectangle,
}
