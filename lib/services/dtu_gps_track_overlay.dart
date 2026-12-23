import 'package:flutter/foundation.dart';

import 'dtu_cloud_api_service.dart';
import '../config/app_performance_hints.dart';
import '../utils/map_geometry_limits.dart';

/// 主地图历史轨迹叠加（由 4G 设置页写入，主界面读取）。
class DtuGpsTrackOverlayController extends ChangeNotifier {
  static final DtuGpsTrackOverlayController instance =
      DtuGpsTrackOverlayController._();
  DtuGpsTrackOverlayController._();

  List<DtuTrackPoint> _points = const [];
  bool _visible = false;
  String? _imei;

  List<DtuTrackPoint> get points => List.unmodifiable(_points);
  bool get visible => _visible && _points.isNotEmpty;
  String? get imei => _imei;

  void setTrack(String imei, List<DtuTrackPoint> points, {bool show = true}) {
    _imei = imei;
    final maxPoints = AppPerformanceHints.lowPerformanceMode
        ? MapGeometryLimits.maxLowPerformanceTrackPoints
        : MapGeometryLimits.maxTrackPoints;
    _points = MapGeometryLimits.sample(points, maxPoints: maxPoints);
    _visible = show && _points.isNotEmpty;
    notifyListeners();
  }

  void setVisible(bool value) {
    if (_visible == value) return;
    _visible = value && _points.isNotEmpty;
    notifyListeners();
  }

  void clear() {
    _points = const [];
    _visible = false;
    _imei = null;
    notifyListeners();
  }
}
