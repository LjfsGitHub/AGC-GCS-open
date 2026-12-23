import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:vector_math/vector_math_64.dart' as vm;
import '../models/flight_log_entry.dart';
import 'package:latlong2/latlong.dart';

/// 3D相机控制器
/// 管理相机位置、旋转、缩放等
class CameraController {
  // 相机位置
  vm.Vector3 _position = vm.Vector3(0, 1000, 2000);

  // 目标点（相机看向的点）
  vm.Vector3 _target = vm.Vector3(0, 0, 0);

  // 上方向
  vm.Vector3 _up = vm.Vector3(0, 1, 0);

  // 相机距离目标的距离
  double _distance = 2000.0;

  // 水平角度（绕Y轴旋转）
  double _azimuth = math.pi / 4; // 45度

  // 垂直角度（仰角）
  double _elevation = math.pi / 6; // 30度

  // 缩放级别
  double _zoom = 1.0;

  // 是否跟随轨迹
  bool _followTrajectory = false;

  // 跟随的目标位置
  vm.Vector3? _followTarget;

  /// 相机位置
  vm.Vector3 get position => _position;

  /// 目标点
  vm.Vector3 get target => _target;

  /// 上方向
  vm.Vector3 get up => _up;

  /// 距离
  double get distance => _distance;

  /// 水平角度
  double get azimuth => _azimuth;

  /// 垂直角度
  double get elevation => _elevation;

  /// 缩放级别
  double get zoom => _zoom;

  /// 是否跟随轨迹
  bool get followTrajectory => _followTrajectory;

  /// 设置相机位置
  void setPosition(double x, double y, double z) {
    _position.setValues(x, y, z);
    _updateDistance();
  }

  /// 设置目标点
  void setTarget(double x, double y, double z) {
    _target.setValues(x, y, z);
    _updateDistance();
  }

  /// 设置跟随目标
  void setFollowTarget(vm.Vector3? target) {
    _followTarget = target;
    if (target != null && _followTrajectory) {
      _target.setFrom(target);
      _updatePosition();
    }
  }

  /// 设置跟随轨迹
  void setFollowTrajectory(bool follow) {
    _followTrajectory = follow;
    if (follow && _followTarget != null) {
      _target.setFrom(_followTarget!);
      _updatePosition();
    }
  }

  /// 旋转相机（轨道控制）
  void rotate(double deltaAzimuth, double deltaElevation) {
    _azimuth += deltaAzimuth;
    _elevation = (_elevation + deltaElevation).clamp(0.01, math.pi / 2 - 0.01);
    _updatePosition();
  }

  /// 缩放
  void zoomIn(double factor) {
    _zoom = (_zoom * factor).clamp(0.1, 10.0);
    _distance = _distance / factor;
    _updatePosition();
  }

  /// 平移
  void pan(double deltaX, double deltaY) {
    // 计算相机的右方向和前方向
    final forward = (_target - _position).normalized();
    final right = forward.cross(_up).normalized();
    final upDir = right.cross(forward).normalized();

    // 平移目标点
    _target += right * deltaX + upDir * deltaY;
    _updatePosition();
  }

  /// 更新相机位置（基于角度和距离）
  void _updatePosition() {
    final x = _distance * math.cos(_elevation) * math.cos(_azimuth);
    final y = _distance * math.sin(_elevation);
    final z = _distance * math.cos(_elevation) * math.sin(_azimuth);

    _position.setValues(
      _target.x + x * _zoom,
      _target.y + y * _zoom,
      _target.z + z * _zoom,
    );
  }

  /// 更新距离（基于当前位置和目标）
  void _updateDistance() {
    _distance = (_position - _target).length;
  }

  /// 获取视图矩阵
  vm.Matrix4 getViewMatrix() {
    return vm.makeViewMatrix(_position, _target, _up);
  }

  /// 获取投影矩阵
  vm.Matrix4 getProjectionMatrix({
    double fov = 45.0,
    double aspect = 16.0 / 9.0,
    double near = 0.1,
    double far = 100000.0,
  }) {
    return vm.makePerspectiveMatrix(fov * math.pi / 180, aspect, near, far);
  }

  /// 聚焦到轨迹中心
  void focusOnTrajectory(List<FlightLogEntry> entries) {
    if (entries.isEmpty) {
      return;
    }

    // 计算轨迹边界框
    double minX = double.infinity, maxX = double.negativeInfinity;
    double minY = double.infinity, maxY = double.negativeInfinity;
    double minZ = double.infinity, maxZ = double.negativeInfinity;

    const scale = 111000.0; // 1度约等于111km
    final firstEntry = entries.first;
    final centerLat = firstEntry.latitude;
    final centerLon = firstEntry.longitude;

    for (final entry in entries) {
      if (entry.latitude == 0.0 && entry.longitude == 0.0) {
        continue;
      }

      final x = (entry.longitude - centerLon) * scale;
      final y = entry.altitude;
      final z = -(entry.latitude - centerLat) * scale;

      minX = math.min(minX, x);
      maxX = math.max(maxX, x);
      minY = math.min(minY, y);
      maxY = math.max(maxY, y);
      minZ = math.min(minZ, z);
      maxZ = math.max(maxZ, z);
    }

    // 计算中心点
    final centerX = (minX + maxX) / 2;
    final centerY = (minY + maxY) / 2;
    final centerZ = (minZ + maxZ) / 2;

    // 计算包围盒大小
    final sizeX = maxX - minX;
    final sizeY = maxY - minY;
    final sizeZ = maxZ - minZ;
    final maxSize = math.max(math.max(sizeX, sizeY), sizeZ);

    // 设置目标点
    _target.setValues(centerX, centerY, centerZ);

    // 设置距离（使整个轨迹可见）
    _distance = maxSize * 2.0;
    _zoom = 1.0;

    // 设置角度
    _azimuth = math.pi / 4;
    _elevation = math.pi / 6;

    _updatePosition();

    debugPrint('✅ [CameraController] 相机已聚焦到轨迹中心');
    debugPrint('   中心: ($centerX, $centerY, $centerZ)');
    debugPrint('   距离: $_distance');
  }

  /// 跟随飞机位置
  void followAircraft(FlightLogEntry entry) {
    if (entry.latitude == 0.0 && entry.longitude == 0.0) {
      return;
    }

    const scale = 111000.0;
    final x = (entry.longitude - entry.longitude) * scale; // 相对于第一个点
    final y = entry.altitude;
    final z = -(entry.latitude - entry.latitude) * scale;

    _followTarget = vm.Vector3(x, y, z);

    if (_followTrajectory) {
      _target.setFrom(_followTarget!);
      _updatePosition();
    }
  }

  /// 重置相机
  void reset() {
    _position.setValues(0, 1000, 2000);
    _target.setValues(0, 0, 0);
    _distance = 2000.0;
    _azimuth = math.pi / 4;
    _elevation = math.pi / 6;
    _zoom = 1.0;
    _followTrajectory = false;
    _followTarget = null;
  }
}
