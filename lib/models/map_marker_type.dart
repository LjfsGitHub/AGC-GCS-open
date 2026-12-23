import 'package:flutter/material.dart';

/// 地图设备标记类型（4G 追踪 / 主地图共用）。
enum MapMarkerType {
  fixedWing,
  multirotor,
  car,
  boat;

  static MapMarkerType fromIndex(int index) {
    if (index < 0 || index >= MapMarkerType.values.length) {
      return MapMarkerType.fixedWing;
    }
    return MapMarkerType.values[index];
  }

  static MapMarkerType fromLegacyAircraftIconIndex(int index) {
    switch (index) {
      case 1:
        return MapMarkerType.multirotor;
      case 2:
        return MapMarkerType.car;
      default:
        return MapMarkerType.fixedWing;
    }
  }
}

extension MapMarkerTypeStorage on MapMarkerType {
  static const String globalKey = 'map_marker_type';

  String storageKeyForImei(String imei) => 'dtu_marker_type_$imei';

  IconData get iconData {
    switch (this) {
      case MapMarkerType.fixedWing:
        return Icons.flight;
      case MapMarkerType.multirotor:
        return Icons.control_camera;
      case MapMarkerType.car:
        return Icons.directions_car;
      case MapMarkerType.boat:
        return Icons.directions_boat;
    }
  }

  String? get svgAsset {
    switch (this) {
      case MapMarkerType.fixedWing:
        return 'assets/images/frames/map_marker_fixed_wing.svg';
      case MapMarkerType.multirotor:
        return 'assets/images/frames/plus.svg';
      case MapMarkerType.car:
        return 'assets/images/frames/rover.svg';
      case MapMarkerType.boat:
        return 'assets/images/frames/boat.svg';
    }
  }
}
