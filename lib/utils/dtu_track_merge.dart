import 'package:latlong2/latlong.dart';

import '../services/dtu_cloud_api_service.dart';

const _fcSource = 'fc_mavlink';
const _dtuSource = 'dtu_ch2';
const _fcPreferWindowSec = 60;

const _distance = Distance();

/// 轨迹查询后处理：飞控 GPS 有效时段内丢弃同窗口的模块 GPS 点。
List<DtuTrackPoint> mergeTrackPreferFc(List<DtuTrackPoint> raw) {
  if (raw.length <= 1) return List.from(raw);
  final sorted = List<DtuTrackPoint>.from(raw)
    ..sort((a, b) => a.recordedAt.compareTo(b.recordedAt));

  final fcTimes = sorted
      .where((p) => p.source == _fcSource)
      .map((p) => p.recordedAt)
      .toList();

  if (fcTimes.isEmpty) return sorted;

  bool withinFcWindow(DateTime t) {
    for (final fc in fcTimes) {
      if (t.difference(fc).inSeconds.abs() <= _fcPreferWindowSec) {
        return true;
      }
    }
    return false;
  }

  return sorted.where((p) {
    if (p.source == _dtuSource && withinFcWindow(p.recordedAt)) {
      return false;
    }
    return true;
  }).toList();
}

/// 合并后轨迹相邻不同源且跳距 >200m 的线段应跳过（供统计计算复用）。
bool shouldSkipTrackSegment(DtuTrackPoint a, DtuTrackPoint b) {
  if (a.source.isEmpty || b.source.isEmpty || a.source == b.source) {
    return false;
  }
  final meters = _distance.as(
    LengthUnit.Meter,
    LatLng(a.lat, a.lon),
    LatLng(b.lat, b.lon),
  );
  return meters > 200;
}
