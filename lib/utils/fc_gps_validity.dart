import '../models/telemetry_data.dart';

/// 飞控 GPS 坐标是否在合法 WGS84 范围内（忽略 0,0）。
bool isFcGpsCoordinateValid(double lat, double lon) {
  if (lat == 0.0 && lon == 0.0) return false;
  if (lat.abs() < 0.000001 && lon.abs() < 0.000001) return false;
  return lat >= -90.0 && lat <= 90.0 && lon >= -180.0 && lon <= 180.0;
}

/// 飞控 GPS 是否已定位（与主界面「定位到飞机」逻辑一致）。
bool isFcGpsFixValid(TelemetryData t) {
  return t.satellitesVisible > 0 &&
      t.gpsFixType >= 2 &&
      isFcGpsCoordinateValid(t.latitude, t.longitude);
}

/// 地图可显示 WGS84 坐标（含 bench / SC 注入的 GLOBAL_POSITION，无 GPS 星数也可）。
bool hasDisplayableMapPosition(TelemetryData t) {
  if (isFcGpsFixValid(t)) return true;
  return isFcGpsCoordinateValid(t.latitude, t.longitude);
}
