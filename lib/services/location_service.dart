import 'dart:async';
import 'package:geolocator/geolocator.dart';
import 'package:flutter/foundation.dart';
import '../utils/coordinate_converter.dart';

/// 定位服务
/// 用于在GPS数据无效时获取手机位置
class LocationService {
  static final LocationService _instance = LocationService._internal();
  factory LocationService() => _instance;
  LocationService._internal();

  // 阳澄湖的坐标（WGS84）
  static const double yangchengLakeLatitude = 31.4139;
  static const double yangchengLakeLongitude = 120.7263;

  // 缓存上次获取的手机位置（避免频繁请求）
  Position? _cachedPosition;
  DateTime? _cacheTime;
  static const Duration _cacheValidDuration = Duration(minutes: 5); // 缓存5分钟

  /// 检查坐标是否接近0（无效坐标）
  bool _isCoordinateNearZero(double latitude, double longitude) {
    // 检查坐标是否在很小的范围内（接近0）
    const double threshold = 0.0001; // 约11米
    return (latitude.abs() < threshold && longitude.abs() < threshold);
  }

  /// 获取手机位置
  /// 返回null表示获取失败
  Future<Position?> getPhoneLocation() async {
    try {
      // 检查缓存是否有效
      if (_cachedPosition != null &&
          _cacheTime != null &&
          DateTime.now().difference(_cacheTime!) < _cacheValidDuration) {
        debugPrint('📍 [定位服务] 使用缓存的手机位置');
        return _cachedPosition;
      }

      // 检查定位服务是否启用
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        debugPrint('⚠️ [定位服务] 定位服务未启用');
        return null;
      }

      // 检查定位权限
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          debugPrint('⚠️ [定位服务] 定位权限被拒绝');
          return null;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        debugPrint('⚠️ [定位服务] 定位权限被永久拒绝');
        return null;
      }

      // 获取当前位置（设置超时时间）
      Position position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      ).timeout(
        const Duration(seconds: 5),
        onTimeout: () {
          throw TimeoutException('获取手机位置超时', const Duration(seconds: 5));
        },
      );

      // 缓存位置
      _cachedPosition = position;
      _cacheTime = DateTime.now();

      debugPrint(
          '✅ [定位服务] 成功获取手机位置: 纬度=${position.latitude}, 经度=${position.longitude}');
      return position;
    } catch (e) {
      debugPrint('❌ [定位服务] 获取手机位置失败: $e');
      return null;
    }
  }

  /// 获取默认位置（阳澄湖）
  Position getDefaultLocation() {
    return Position(
      latitude: yangchengLakeLatitude,
      longitude: yangchengLakeLongitude,
      timestamp: DateTime.now(),
      accuracy: 0.0,
      altitude: 0.0,
      altitudeAccuracy: 0.0,
      heading: 0.0,
      headingAccuracy: 0.0,
      speed: 0.0,
      speedAccuracy: 0.0,
    );
  }

  /// 检查GPS数据是否无效，如果无效则尝试获取手机位置或使用默认位置
  /// 返回有效的坐标（纬度，经度）
  Future<Map<String, double>> getValidLocation({
    required double latitude,
    required double longitude,
    required int satellitesVisible,
  }) async {
    // 检查GPS数据是否有效
    bool isGpsValid =
        satellitesVisible > 0 && !_isCoordinateNearZero(latitude, longitude);

    if (isGpsValid) {
      // GPS数据有效，直接返回
      return {
        'latitude': latitude,
        'longitude': longitude,
      };
    }

    // GPS数据无效（卫星数为0或坐标接近0），尝试获取手机位置
    debugPrint(
        '⚠️ [定位服务] GPS数据无效（卫星数=$satellitesVisible, 坐标=($latitude, $longitude)），尝试获取手机位置');

    Position? phonePosition = await getPhoneLocation();

    if (phonePosition != null) {
      // TODO: 暂时注释掉坐标转换代码，因为定位偏差太大
      // // 手机定位成功，转换为GCJ-02坐标系（与GPS数据保持一致）
      // // 注意：Android返回WGS84，iOS在中国返回GCJ-02
      // // 这里统一转换为GCJ-02
      // final converted = CoordinateConverter.wgs84ToGcj02(
      //   phonePosition.longitude,
      //   phonePosition.latitude,
      // );

      // 暂时直接使用原始坐标，不进行转换
      debugPrint(
          '✅ [定位服务] 使用手机位置: 纬度=${phonePosition.latitude}, 经度=${phonePosition.longitude}');
      return {
        'latitude': phonePosition.latitude,
        'longitude': phonePosition.longitude,
      };
    }

    // TODO: 暂时注释掉坐标转换代码，因为定位偏差太大
    // // 手机定位失败，使用默认位置（阳澄湖）
    // debugPrint('⚠️ [定位服务] 手机定位失败，使用默认位置（阳澄湖）');
    // final defaultPos = getDefaultLocation();
    // final converted = CoordinateConverter.wgs84ToGcj02(
    //   defaultPos.longitude,
    //   defaultPos.latitude,
    // );
    //
    // return {
    //   'latitude': converted.latitude,
    //   'longitude': converted.longitude,
    // };

    // 暂时直接使用默认位置，不进行转换
    debugPrint('⚠️ [定位服务] 手机定位失败，使用默认位置（阳澄湖）');
    final defaultPos = getDefaultLocation();
    return {
      'latitude': defaultPos.latitude,
      'longitude': defaultPos.longitude,
    };
  }

  /// 清除缓存
  void clearCache() {
    _cachedPosition = null;
    _cacheTime = null;
  }
}
