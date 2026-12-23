import 'dart:math';
import 'package:latlong2/latlong.dart';

import '../screens/map_settings_screen.dart';

/// 坐标系转换工具类
/// 用于处理WGS84、GCJ-02、BD-09坐标系之间的转换
///
/// 坐标系说明：
/// - WGS84: GPS原始坐标系，国际通用
/// - GCJ-02: 中国国家测绘局加密坐标系（火星坐标），天地图、高德地图使用
/// - BD-09: 百度地图在GCJ-02基础上再次加密的坐标系
class CoordinateConverter {
  // 椭球体参数
  static const double _a = 6378245.0; // 长半轴
  static const double _ee = 0.00669342162296594323; // 扁率
  static const double _xPi = 3.14159265358979324 * 3000.0 / 180.0;

  /// 判断坐标是否在中国境内（粗略判断）
  /// 中国大致范围：纬度 18°N - 54°N，经度 73°E - 135°E
  static bool _isInChina(double lng, double lat) {
    return lng >= 73.0 && lng <= 135.0 && lat >= 18.0 && lat <= 54.0;
  }

  /// WGS84（飞控/GPS 原始）→ 当前地图底图坐标系下的显示点。
  ///
  /// - 天地图 `*_w`：WGS84，不转换
  /// - 高德：GCJ-02
  /// - 谷歌：中国境内 GCJ-02，境外 WGS84
  static LatLng wgs84ForMapDisplay(
    double latitude,
    double longitude,
    MapSourceType mapSource,
  ) {
    switch (mapSource) {
      case MapSourceType.tianditu:
        return LatLng(latitude, longitude);
      case MapSourceType.gaode:
        return wgs84ToGcj02(longitude, latitude);
      case MapSourceType.google:
        if (_isInChina(longitude, latitude)) {
          return wgs84ToGcj02(longitude, latitude);
        }
        return LatLng(latitude, longitude);
    }
  }

  /// 地图点击/航点编辑坐标 → 飞控 WGS84（[wgs84ForMapDisplay] 的逆变换）。
  static LatLng mapDisplayToWgs84(
    double latitude,
    double longitude,
    MapSourceType mapSource,
  ) {
    switch (mapSource) {
      case MapSourceType.tianditu:
        return LatLng(latitude, longitude);
      case MapSourceType.gaode:
        return gcj02ToWgs84(longitude, latitude);
      case MapSourceType.google:
        if (_isInChina(longitude, latitude)) {
          return gcj02ToWgs84(longitude, latitude);
        }
        return LatLng(latitude, longitude);
    }
  }

  /// WGS84转GCJ-02（火星坐标）
  ///
  /// [lng] 经度（WGS84）
  /// [lat] 纬度（WGS84）
  /// 返回转换后的GCJ-02坐标（LatLng格式：纬度, 经度）
  static LatLng wgs84ToGcj02(double lng, double lat) {
    // 如果不在中国境内，不需要转换
    if (!_isInChina(lng, lat)) {
      return LatLng(lat, lng);
    }

    double dLat = _transformLat(lng - 105.0, lat - 35.0);
    double dLng = _transformLng(lng - 105.0, lat - 35.0);
    double radLat = lat / 180.0 * pi;
    double magic = sin(radLat);
    magic = 1 - _ee * magic * magic;
    double sqrtMagic = sqrt(magic);
    dLat = (dLat * 180.0) / ((_a * (1 - _ee)) / (magic * sqrtMagic) * pi);
    dLng = (dLng * 180.0) / (_a / sqrtMagic * cos(radLat) * pi);
    double mgLat = lat + dLat;
    double mgLng = lng + dLng;
    return LatLng(mgLat, mgLng);
  }

  /// GCJ-02转WGS84（反向转换，迭代求解以提高精度）
  ///
  /// [lng] 经度（GCJ-02）
  /// [lat] 纬度（GCJ-02）
  /// 返回转换后的WGS84坐标（LatLng格式：纬度, 经度）
  static LatLng gcj02ToWgs84(double lng, double lat) {
    if (!_isInChina(lng, lat)) {
      return LatLng(lat, lng);
    }

    var wgsLat = lat;
    var wgsLng = lng;
    for (var i = 0; i < 32; i++) {
      final gcj = wgs84ToGcj02(wgsLng, wgsLat);
      final dLat = lat - gcj.latitude;
      final dLng = lng - gcj.longitude;
      wgsLat += dLat;
      wgsLng += dLng;
      if (dLat.abs() < 1e-9 && dLng.abs() < 1e-9) {
        break;
      }
    }
    return LatLng(wgsLat, wgsLng);
  }

  /// GCJ-02转BD-09（百度坐标）
  ///
  /// [lng] 经度（GCJ-02）
  /// [lat] 纬度（GCJ-02）
  /// 返回转换后的BD-09坐标（LatLng格式：纬度, 经度）
  static LatLng gcj02ToBd09(double lng, double lat) {
    double z = sqrt(lng * lng + lat * lat) + 0.00002 * sin(lat * _xPi);
    double theta = atan2(lat, lng) + 0.000003 * cos(lng * _xPi);
    double bdLng = z * cos(theta) + 0.0065;
    double bdLat = z * sin(theta) + 0.006;
    return LatLng(bdLat, bdLng);
  }

  /// BD-09转GCJ-02（反向转换）
  ///
  /// [lng] 经度（BD-09）
  /// [lat] 纬度（BD-09）
  /// 返回转换后的GCJ-02坐标（LatLng格式：纬度, 经度）
  static LatLng bd09ToGcj02(double lng, double lat) {
    double x = lng - 0.0065;
    double y = lat - 0.006;
    double z = sqrt(x * x + y * y) - 0.00002 * sin(y * _xPi);
    double theta = atan2(y, x) - 0.000003 * cos(x * _xPi);
    double gcjLng = z * cos(theta);
    double gcjLat = z * sin(theta);
    return LatLng(gcjLat, gcjLng);
  }

  /// WGS84转BD-09（两步转换：WGS84 -> GCJ-02 -> BD-09）
  ///
  /// [lng] 经度（WGS84）
  /// [lat] 纬度（WGS84）
  /// 返回转换后的BD-09坐标（LatLng格式：纬度, 经度）
  static LatLng wgs84ToBd09(double lng, double lat) {
    LatLng gcj02 = wgs84ToGcj02(lng, lat);
    return gcj02ToBd09(gcj02.longitude, gcj02.latitude);
  }

  /// BD-09转WGS84（两步转换：BD-09 -> GCJ-02 -> WGS84）
  ///
  /// [lng] 经度（BD-09）
  /// [lat] 纬度（BD-09）
  /// 返回转换后的WGS84坐标（LatLng格式：纬度, 经度）
  static LatLng bd09ToWgs84(double lng, double lat) {
    LatLng gcj02 = bd09ToGcj02(lng, lat);
    return gcj02ToWgs84(gcj02.longitude, gcj02.latitude);
  }

  /// 纬度转换辅助函数
  static double _transformLat(double x, double y) {
    double ret = -100.0 +
        2.0 * x +
        3.0 * y +
        0.2 * y * y +
        0.1 * x * y +
        0.2 * sqrt(x.abs());
    ret += (20.0 * sin(6.0 * x * pi) + 20.0 * sin(2.0 * x * pi)) * 2.0 / 3.0;
    ret += (20.0 * sin(y * pi) + 40.0 * sin(y / 3.0 * pi)) * 2.0 / 3.0;
    ret += (160.0 * sin(y / 12.0 * pi) + 320 * sin(y * pi / 30.0)) * 2.0 / 3.0;
    return ret;
  }

  /// 经度转换辅助函数
  static double _transformLng(double x, double y) {
    double ret =
        300.0 + x + 2.0 * y + 0.1 * x * x + 0.1 * x * y + 0.1 * sqrt(x.abs());
    ret += (20.0 * sin(6.0 * x * pi) + 20.0 * sin(2.0 * x * pi)) * 2.0 / 3.0;
    ret += (20.0 * sin(x * pi) + 40.0 * sin(x / 3.0 * pi)) * 2.0 / 3.0;
    ret +=
        (150.0 * sin(x / 12.0 * pi) + 300.0 * sin(x / 30.0 * pi)) * 2.0 / 3.0;
    return ret;
  }
}
