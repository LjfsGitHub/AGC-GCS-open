import 'dart:math' as math;
import 'package:latlong2/latlong.dart';
import '../models/mission_item.dart';

/// 区域规划算法
class SurveyPlanner {
  /// 生成网格扫描任务
  /// [polygon] 区域边界点（按顺序）
  /// [spacing] 扫描间距（米）
  /// [angle] **扫描/往复飞行方向**方位角（度），与 [GeoBearingOffset]、相对航点一致：
  /// **真北为 0°，顺时针增大**（0°=向北飞扫线、90°=向东、180°=向南）。
  /// 内部：未旋转时网格沿纬线往复，等价于飞行方位 **90°**（向东），故绕中心旋转 `(90° − angle)`。
  /// [altitude] 飞行高度（米）
  /// [turnRadius] 转弯半径（米）
  static List<MissionItem> generateGridSurvey({
    required List<LatLng> polygon,
    required double spacing,
    required double angle,
    required double altitude,
    double turnRadius = 10.0,
  }) {
    if (polygon.length < 3) {
      return [];
    }

    // 计算边界框
    final bounds = _calculateBounds(polygon);

    // 真北顺时针 bearing → 与默认 E-W 网格（飞行方位 90°）的夹角差
    final rotationRad = (90.0 - angle) * math.pi / 180.0;

    // 旋转坐标系（水平扫描线 = 垂直于「北」；旋转后往复方向 ≈ [angle]）
    final rotatedPolygon = polygon.map((point) {
      return _rotatePoint(point, bounds.center, -rotationRad);
    }).toList();

    // 计算旋转后的边界框
    final rotatedBounds = _calculateBounds(rotatedPolygon);

    // 生成扫描线
    final scanLines = <List<LatLng>>[];
    double currentY = rotatedBounds.minY;

    while (currentY <= rotatedBounds.maxY) {
      final line = _generateScanLine(
        rotatedPolygon,
        currentY,
        rotatedBounds.minX,
        rotatedBounds.maxX,
      );

      if (line.isNotEmpty) {
        scanLines.add(line);
      }

      // 计算下一行的Y坐标（考虑间距）
      final nextPoint =
          LatLng(currentY + spacing / 111320.0, rotatedBounds.center.longitude);
      currentY = nextPoint.latitude;
    }

    // 生成航点
    final waypoints = <MissionItem>[];
    int seq = 0;

    for (int i = 0; i < scanLines.length; i++) {
      final line = scanLines[i];

      // 将点转回原坐标系
      var originalLine = line.map((point) {
        return _rotatePoint(point, bounds.center, rotationRad);
      }).toList();

      // 如果是偶数行，反转顺序（弓字形扫描）
      if (i % 2 == 1) {
        originalLine = originalLine.reversed.toList();
      }

      // 添加航点
      for (final point in originalLine) {
        waypoints.add(MissionItem.waypoint(
          seq: seq++,
          latitude: point.latitude,
          longitude: point.longitude,
          altitude: altitude,
          param2: 3.0, // 接受半径（米），设置为3米以确保飞控接受
        ));
      }
    }

    return waypoints;
  }

  /// 生成螺旋扫描任务
  /// 从中心开始，以螺旋方式向外展开
  static List<MissionItem> generateSpiralSurvey({
    required LatLng center,
    required double radius,
    required double spacing,
    required double altitude,
  }) {
    final waypoints = <MissionItem>[];
    final distance = Distance();
    int seq = 0;

    // 验证中心点
    if (center.latitude == 0.0 && center.longitude == 0.0) {
      // 如果中心点为0，可能是未初始化，返回空列表
      return waypoints;
    }

    // 验证参数
    if (radius <= 0 || spacing <= 0) {
      return waypoints;
    }

    // 添加中心点
    waypoints.add(MissionItem.waypoint(
      seq: seq++,
      latitude: center.latitude,
      longitude: center.longitude,
      altitude: altitude,
      param2: 3.0, // 接受半径（米），设置为3米以确保飞控接受
    ));

    // 从第一圈开始（半径 = spacing）
    double currentRadius = spacing;
    double currentAngle = 0.0; // 起始角度（度）

    // 生成螺旋航点
    while (currentRadius <= radius) {
      // 计算当前圈的周长
      final circumference = 2 * math.pi * currentRadius;

      // 计算这一圈需要的航点数（至少4个点）
      final pointsPerCircle = math.max(4, (circumference / spacing).ceil());
      final angleStep = 360.0 / pointsPerCircle;

      // 生成当前圈的航点
      for (int i = 0; i < pointsPerCircle; i++) {
        final bearing = currentAngle + i * angleStep;
        // Distance.offset 的第三个参数是方位角（度），不是弧度
        // bearing: 0=北, 90=东, 180=南, 270=西
        final offset = distance.offset(center, currentRadius, bearing);

        // 验证生成的坐标
        if (offset.latitude.isNaN ||
            offset.longitude.isNaN ||
            offset.latitude == 0.0 && offset.longitude == 0.0) {
          continue; // 跳过无效坐标
        }

        waypoints.add(MissionItem.waypoint(
          seq: seq++,
          latitude: offset.latitude,
          longitude: offset.longitude,
          altitude: altitude,
          param2: 3.0, // 接受半径（米），设置为3米以确保飞控接受
        ));
      }

      // 更新角度，使下一圈从当前圈的结束位置继续（形成螺旋）
      currentAngle += pointsPerCircle * angleStep;

      // 增加半径，准备下一圈
      currentRadius += spacing;
    }

    return waypoints;
  }

  /// 计算多边形边界框
  static _Bounds _calculateBounds(List<LatLng> polygon) {
    double minLat = polygon[0].latitude;
    double maxLat = polygon[0].latitude;
    double minLon = polygon[0].longitude;
    double maxLon = polygon[0].longitude;

    for (final point in polygon) {
      minLat = minLat < point.latitude ? minLat : point.latitude;
      maxLat = maxLat > point.latitude ? maxLat : point.latitude;
      minLon = minLon < point.longitude ? minLon : point.longitude;
      maxLon = maxLon > point.longitude ? maxLon : point.longitude;
    }

    return _Bounds(
      minLat: minLat,
      maxLat: maxLat,
      minLon: minLon,
      maxLon: maxLon,
      center: LatLng((minLat + maxLat) / 2, (minLon + maxLon) / 2),
    );
  }

  /// 旋转点
  static LatLng _rotatePoint(LatLng point, LatLng center, double angleRad) {
    final dx = point.longitude - center.longitude;
    final dy = point.latitude - center.latitude;

    final cosA = math.cos(angleRad);
    final sinA = math.sin(angleRad);

    final newX = dx * cosA - dy * sinA;
    final newY = dx * sinA + dy * cosA;

    return LatLng(center.latitude + newY, center.longitude + newX);
  }

  /// 生成扫描线
  static List<LatLng> _generateScanLine(
    List<LatLng> polygon,
    double y,
    double minX,
    double maxX,
  ) {
    // 计算扫描线与多边形边界的交点
    final intersections = <LatLng>[];

    for (int i = 0; i < polygon.length; i++) {
      final p1 = polygon[i];
      final p2 = polygon[(i + 1) % polygon.length];

      // 检查线段是否与扫描线相交
      if ((p1.latitude <= y && p2.latitude >= y) ||
          (p1.latitude >= y && p2.latitude <= y)) {
        if (p1.latitude != p2.latitude) {
          final t = (y - p1.latitude) / (p2.latitude - p1.latitude);
          final x = p1.longitude + t * (p2.longitude - p1.longitude);

          if (x >= minX && x <= maxX) {
            intersections.add(LatLng(y, x));
          }
        }
      }
    }

    // 排序并返回
    intersections.sort((a, b) => a.longitude.compareTo(b.longitude));
    return intersections;
  }
}

/// 边界框
class _Bounds {
  final double minLat;
  final double maxLat;
  final double minLon;
  final double maxLon;
  final LatLng center;

  double get minY => minLat;
  double get maxY => maxLat;
  double get minX => minLon;
  double get maxX => maxLon;

  _Bounds({
    required this.minLat,
    required this.maxLat,
    required this.minLon,
    required this.maxLon,
    required this.center,
  });
}
