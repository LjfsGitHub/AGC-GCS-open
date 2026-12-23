import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import 'dtu_cloud_api_service.dart';
import 'storage_service.dart';
import '../utils/dtu_track_merge.dart';

/// 当日 / 累计行程与极速（客户端聚合，按 IMEI 持久化）。
class DtuTrackingStats {
  final double todayMaxSpeedKmh;
  final double todayDistanceKm;
  final double totalDistanceKm;
  final DateTime statsDate;

  const DtuTrackingStats({
    this.todayMaxSpeedKmh = 0,
    this.todayDistanceKm = 0,
    this.totalDistanceKm = 0,
    required this.statsDate,
  });
}

class DtuTrackingStatsService {
  static final DtuTrackingStatsService _instance =
      DtuTrackingStatsService._internal();
  factory DtuTrackingStatsService() => _instance;
  DtuTrackingStatsService._internal();

  final StorageService _storage = StorageService();
  final Distance _distance = const Distance();

  String _dayKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<DtuTrackingStats> load(String imei) async {
    await _storage.init();
    final today = DateTime.now();
    final day = _dayKey(today);
    final prefix = 'dtu_stats_${imei}_';
    final savedDay = _storage.getString('${prefix}day') ?? '';
    if (savedDay != day) {
      return DtuTrackingStats(
        totalDistanceKm: _storage.getDouble('${prefix}total_km', 0),
        statsDate: today,
      );
    }
    return DtuTrackingStats(
      todayMaxSpeedKmh: _storage.getDouble('${prefix}today_max_kmh', 0),
      todayDistanceKm: _storage.getDouble('${prefix}today_km', 0),
      totalDistanceKm: _storage.getDouble('${prefix}total_km', 0),
      statsDate: today,
    );
  }

  Future<DtuTrackingStats> updateFromFix({
    required String imei,
    required double lat,
    required double lon,
    required DateTime at,
    double? speedKmh,
  }) async {
    await _storage.init();
    final prefix = 'dtu_stats_${imei}_';
    final day = _dayKey(at);
    final savedDay = _storage.getString('${prefix}day') ?? '';
    var todayMax = _storage.getDouble('${prefix}today_max_kmh', 0);
    var todayKm = _storage.getDouble('${prefix}today_km', 0);
    var totalKm = _storage.getDouble('${prefix}total_km', 0);

    if (savedDay != day) {
      todayMax = 0;
      todayKm = 0;
      await _storage.setString('${prefix}day', day);
    }

    final prevLat = _storage.getDouble('${prefix}last_lat', double.nan);
    final prevLon = _storage.getDouble('${prefix}last_lon', double.nan);
    if (!prevLat.isNaN && !prevLon.isNaN) {
      final meters = _distance.as(
        LengthUnit.Meter,
        LatLng(prevLat, prevLon),
        LatLng(lat, lon),
      );
      if (meters >= 5 && meters < 5000) {
        final km = meters / 1000.0;
        todayKm += km;
        totalKm += km;
      }
    }
    await _storage.setDouble('${prefix}last_lat', lat);
    await _storage.setDouble('${prefix}last_lon', lon);

    if (speedKmh != null && speedKmh.isFinite && speedKmh > todayMax) {
      todayMax = speedKmh;
    }
    await _storage.setDouble('${prefix}today_max_kmh', todayMax);
    await _updateAllTimeMax(prefix, todayMax);
    await _storage.setDouble('${prefix}today_km', todayKm);
    await _storage.setDouble('${prefix}total_km', totalKm);

    return DtuTrackingStats(
      todayMaxSpeedKmh: todayMax,
      todayDistanceKm: todayKm,
      totalDistanceKm: totalKm,
      statsDate: at,
    );
  }

  /// 将测速会话极速并入当日统计（仅当更高时更新）。
  Future<DtuTrackingStats> commitSessionMaxSpeed(
    String imei,
    double sessionMaxKmh,
  ) async {
    if (!sessionMaxKmh.isFinite || sessionMaxKmh <= 0) return load(imei);
    await _storage.init();
    final prefix = 'dtu_stats_${imei}_';
    final now = DateTime.now();
    final day = _dayKey(now);
    final savedDay = _storage.getString('${prefix}day') ?? '';
    var todayMax = savedDay == day
        ? _storage.getDouble('${prefix}today_max_kmh', 0)
        : 0.0;
    if (savedDay != day) {
      await _storage.setString('${prefix}day', day);
    }
    if (sessionMaxKmh > todayMax) {
      todayMax = sessionMaxKmh;
      await _storage.setDouble('${prefix}today_max_kmh', todayMax);
    }
    await _updateAllTimeMax(prefix, sessionMaxKmh);
    return load(imei);
  }

  Future<void> _updateAllTimeMax(String prefix, double speedKmh) async {
    if (!speedKmh.isFinite || speedKmh <= 0) return;
    final allTime = _storage.getDouble('${prefix}all_time_max_kmh', 0);
    if (speedKmh > allTime) {
      await _storage.setDouble('${prefix}all_time_max_kmh', speedKmh);
    }
  }

  /// 从云历史轨迹回填当日统计（打开追踪页时调用一次）。
  Future<DtuTrackingStats> refreshTodayFromTrack(String imei) async {
    final api = DtuCloudApiService()..init();
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day);
    try {
      final points = await api.getTrack(
        imei,
        from: start,
        to: now,
        orderAsc: true,
        limit: 5000,
      );
      if (points.length < 2) return load(imei);

      double maxKmh = 0;
      double km = 0;
      for (var i = 1; i < points.length; i++) {
        final a = points[i - 1];
        final b = points[i];
        if (shouldSkipTrackSegment(a, b)) continue;
        final meters = _distance.as(
          LengthUnit.Meter,
          LatLng(a.lat, a.lon),
          LatLng(b.lat, b.lon),
        );
        if (meters >= 5 && meters < 5000) {
          km += meters / 1000.0;
          final dt = b.recordedAt.difference(a.recordedAt).inSeconds;
          if (dt > 0) {
            final speed = (meters / dt) * 3.6;
            if (speed.isFinite && speed < 500) {
              maxKmh = math.max(maxKmh, speed);
            }
          }
        }
      }

      await _storage.init();
      final prefix = 'dtu_stats_${imei}_';
      final day = _dayKey(now);
      await _storage.setString('${prefix}day', day);
      await _storage.setDouble('${prefix}today_max_kmh', maxKmh);
      await _storage.setDouble('${prefix}today_km', km);
      await _updateAllTimeMax(prefix, maxKmh);
      if (points.isNotEmpty) {
        final last = points.last;
        await _storage.setDouble('${prefix}last_lat', last.lat);
        await _storage.setDouble('${prefix}last_lon', last.lon);
      }
      return load(imei);
    } catch (_) {
      return load(imei);
    }
  }
}
