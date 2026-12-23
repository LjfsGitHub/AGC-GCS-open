import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../models/mission_shape_template.dart';

class MissionShapeTemplateGenerator {
  static const Distance _distance = Distance();

  static List<LatLng> generateCircle({
    required LatLng center,
    required MissionTemplateCircleConfig config,
    required MissionTemplateDirection direction,
  }) {
    final count = config.waypointCount.clamp(3, 999);
    final radius = config.diameterMeters / 2.0;
    final startBearing = switch (config.startPoint) {
      CircleStartPoint.top => 0.0,
      CircleStartPoint.right => 90.0,
      CircleStartPoint.bottom => 180.0,
      CircleStartPoint.left => 270.0,
    };
    final step = 360.0 / count;
    final sign = direction == MissionTemplateDirection.clockwise ? 1.0 : -1.0;

    return List<LatLng>.generate(count, (i) {
      final bearing = _normalizeBearing(startBearing + sign * step * i);
      return _distance.offset(center, radius, bearing);
    });
  }

  static List<LatLng> generateHexagon({
    required LatLng center,
    required MissionTemplateHexagonConfig config,
    required MissionTemplateDirection direction,
  }) {
    final side = config.sideLengthMeters;
    final radius = side; // 正六边形：外接圆半径 = 边长
    final orientationOffset = switch (config.orientation) {
      HexagonOrientation.flatTop => 30.0,
      HexagonOrientation.pointyTop => 0.0,
    };
    final startIndex = switch (config.startVertex) {
      HexagonStartVertex.a => 0,
      HexagonStartVertex.b => 1,
      HexagonStartVertex.c => 2,
      HexagonStartVertex.d => 3,
      HexagonStartVertex.e => 4,
      HexagonStartVertex.f => 5,
    };
    final sign = direction == MissionTemplateDirection.clockwise ? 1.0 : -1.0;
    final startBearing = orientationOffset + startIndex * 60.0;

    return List<LatLng>.generate(6, (i) {
      final bearing = _normalizeBearing(startBearing + sign * 60.0 * i);
      return _distance.offset(center, radius, bearing);
    });
  }

  static List<LatLng> generateBow({
    required LatLng center,
    required MissionTemplateBowConfig config,
  }) {
    final count = config.waypointCount.clamp(4, 999);
    final cols = 2;
    final rows = (count / cols).ceil().clamp(2, 999);
    final verticalStep = rows == 1 ? 0.0 : config.widthMeters / (rows - 1);
    final horizontalHalf = config.lengthMeters / 2.0;

    final bool startsAtTop = config.startPoint == BowStartPoint.topLeft ||
        config.startPoint == BowStartPoint.topRight;
    final bool startsAtLeft = config.startPoint == BowStartPoint.topLeft ||
        config.startPoint == BowStartPoint.bottomLeft;

    var rowOrder = List<int>.generate(rows, (i) => i);
    if (!startsAtTop) {
      rowOrder = rowOrder.reversed.toList();
    }

    final points = <LatLng>[];
    for (var rowCursor = 0; rowCursor < rowOrder.length; rowCursor++) {
      final row = rowOrder[rowCursor];
      final metersFromTop = row * verticalStep;
      final northOffset = (config.widthMeters / 2.0) - metersFromTop;
      final rowCenter = _distance.offset(
          center, northOffset.abs(), northOffset >= 0 ? 0 : 180);

      final left = _distance.offset(rowCenter, horizontalHalf, 270);
      final right = _distance.offset(rowCenter, horizontalHalf, 90);
      final goLeftFirst = rowCursor.isEven ? startsAtLeft : !startsAtLeft;
      if (goLeftFirst) {
        points.add(left);
        points.add(right);
      } else {
        points.add(right);
        points.add(left);
      }
    }

    if (points.length > count) {
      return points.sublist(0, count);
    }
    return points;
  }

  static List<LatLng> generateStar({
    required LatLng center,
    required MissionTemplateStarConfig config,
    required MissionTemplateDirection direction,
  }) {
    final side = config.sideLengthMeters;
    // 五角星边长与外接圆半径关系：s = 2R*sin(72°)
    final radius = side / (2 * math.sin(72 * math.pi / 180));
    final outer = List<LatLng>.generate(5, (i) {
      final bearing = _normalizeBearing(-90 + i * 72.0); // 顶点朝上
      return _distance.offset(center, radius, bearing);
    });

    final orderClockwise = <int>[0, 2, 4, 1, 3];
    final order = direction == MissionTemplateDirection.clockwise
        ? orderClockwise
        : orderClockwise.reversed.toList();
    return order.map((idx) => outer[idx]).toList();
  }

  static double _normalizeBearing(double b) {
    var v = b % 360;
    if (v < 0) v += 360;
    return v;
  }
}
