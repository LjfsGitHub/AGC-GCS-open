import 'dart:async';

import 'package:flutter/foundation.dart';

import 'connection_service.dart';
import 'dtu_cloud_api_service.dart';
import 'storage_service.dart';

class DtuGpsFix {
  final String imei;
  final double lat;
  final double lon;
  final DateTime updatedAt;

  const DtuGpsFix({
    required this.imei,
    required this.lat,
    required this.lon,
    required this.updatedAt,
  });
}

/// 4G 数传/定位器：轮询云服 API 获取 :5002 上报的 DTU GPS，供地图补盲。
/// 支持多个 IMEI 并行轮询（仅定位模式多台设备）。
class DtuGpsService {
  static final DtuGpsService _instance = DtuGpsService._internal();
  factory DtuGpsService() => _instance;
  DtuGpsService._internal();

  /// 全部 IMEI → 最新 fix（主地图多机标记、追踪页）。
  final ValueNotifier<Map<String, DtuGpsFix>> fixesNotifier =
      ValueNotifier(const {});

  /// 兼容旧代码：主数传 IMEI 或首个仅定位 IMEI 的 fix。
  final ValueNotifier<DtuGpsFix?> fixNotifier = ValueNotifier(null);

  final DtuCloudApiService _api = DtuCloudApiService();
  Timer? _pollTimer;
  final Map<String, Duration> _pollIntervals = {};
  final Map<String, DateTime> _lastPollAt = {};
  final Map<String, DtuGpsFix> _fixes = {};
  String? _telemetryStreamImei;

  void startPolling(
    String imei, {
    Duration interval = const Duration(seconds: 15),
    bool locatorMode = false,
  }) {
    final trimmed = imei.trim();
    if (trimmed.length != 15) return;
    _pollIntervals[trimmed] = interval;
    if (!locatorMode) {
      _telemetryStreamImei = trimmed;
    }
    _api.init();
    _lastPollAt.remove(trimmed);
    unawaited(_pollImei(trimmed));
    _ensurePollTimer();
  }

  /// 停止轮询。[imei] 为空时停止全部。
  void stopPolling([String? imei]) {
    if (imei == null) {
      _pollTimer?.cancel();
      _pollTimer = null;
      _pollIntervals.clear();
      _lastPollAt.clear();
      _fixes.clear();
      _telemetryStreamImei = null;
      fixesNotifier.value = const {};
      fixNotifier.value = null;
      return;
    }
    final trimmed = imei.trim();
    _pollIntervals.remove(trimmed);
    _lastPollAt.remove(trimmed);
    _fixes.remove(trimmed);
    if (_telemetryStreamImei == trimmed) {
      _telemetryStreamImei = null;
    }
    fixesNotifier.value = Map<String, DtuGpsFix>.unmodifiable(_fixes);
    _syncLegacyFixNotifier();
    if (_pollIntervals.isEmpty) {
      _pollTimer?.cancel();
      _pollTimer = null;
    }
  }

  DtuGpsFix? fixForImei(String imei) => _fixes[imei.trim()];

  void _ensurePollTimer() {
    if (_pollTimer != null) return;
    _pollTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      unawaited(_pollDueImeis());
    });
  }

  Future<void> _pollDueImeis() async {
    if (_pollIntervals.isEmpty) return;
    final now = DateTime.now();
    for (final entry in _pollIntervals.entries.toList()) {
      final imei = entry.key;
      if (!_connectionActiveFor(imei)) {
        stopPolling(imei);
        continue;
      }
      final last = _lastPollAt[imei];
      if (last != null && now.difference(last) < entry.value) {
        continue;
      }
      await _pollImei(imei);
    }
  }

  Future<void> _pollImei(String imei) async {
    if (imei.length != 15) return;
    if (!_connectionActiveFor(imei)) {
      stopPolling(imei);
      return;
    }
    try {
      final status = await _api.getStatus(imei);
      final lat = status.lat;
      final lon = status.lon;
      _lastPollAt[imei] = DateTime.now();
      if (lat == null || lon == null) {
        if (kDebugMode) {
          debugPrint(
              '[DtuGps] poll ok but no gps imei=$imei (dtuOnline=${status.dtuOnline}, agcOnline=${status.agcOnline})');
        }
        return;
      }
      applyFix(imei, lat, lon, source: 'poll');
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[DtuGps] poll failed imei=$imei: $e');
      }
    }
  }

  bool _connectionActiveFor(String imei) {
    final cs = ConnectionService();
    if (cs.isDtuLocatorImeiConnected(imei)) return true;
    if (!cs.isConnected || cs.currentType != ConnectionType.dtuCloud) {
      return false;
    }
    final stored =
        (StorageService().loadDtuCloudSettings()['imei'] as String?)?.trim();
    return stored == imei || _telemetryStreamImei == imei;
  }

  /// 从 :5003 文本行 `GPS lon lat ts` 更新（服务端推送时剥离 MAVLink 流后调用）。
  void applyGpsLine(String line) {
    final parts = line.trim().split(RegExp(r'\s+'));
    if (parts.length < 3 || parts[0] != 'GPS') return;
    final lon = double.tryParse(parts[1]);
    final lat = double.tryParse(parts[2]);
    if (lon == null || lat == null) return;
    final imei = _telemetryStreamImei ??
        (StorageService().loadDtuCloudSettings()['imei'] as String?)?.trim();
    if (imei == null || imei.length != 15) return;
    applyFix(imei, lat, lon, source: 'stream');
  }

  /// LBS 查询或手动补点：写入地图 fix（忽略 0,0）。
  bool applyFix(
    String imei,
    double lat,
    double lon, {
    String source = 'manual',
  }) {
    final trimmed = imei.trim();
    if (trimmed.length != 15) return false;
    if (lat.abs() < 0.000001 && lon.abs() < 0.000001) return false;
    if (lon < -180 || lon > 180 || lat < -90 || lat > 90) return false;
    final prev = _fixes[trimmed];
    final next = DtuGpsFix(
      imei: trimmed,
      lat: lat,
      lon: lon,
      updatedAt: DateTime.now(),
    );
    _fixes[trimmed] = next;
    fixesNotifier.value = Map<String, DtuGpsFix>.unmodifiable(_fixes);
    _syncLegacyFixNotifier();
    if (kDebugMode &&
        (prev == null ||
            (prev.lat - lat).abs() > 1e-6 ||
            (prev.lon - lon).abs() > 1e-6)) {
      debugPrint('[DtuGps] $source fix imei=$trimmed lat=$lat lon=$lon');
    }
    return true;
  }

  void _syncLegacyFixNotifier() {
    final cs = ConnectionService();
    DtuGpsFix? primary;
    if (cs.isDtuLocatorActive) {
      final primaryImei = cs.dtuLocatorImei;
      if (primaryImei != null) {
        primary = _fixes[primaryImei];
      }
      primary ??= _fixes.values.isEmpty ? null : _fixes.values.first;
    } else if (_telemetryStreamImei != null) {
      primary = _fixes[_telemetryStreamImei];
    } else if (_fixes.length == 1) {
      primary = _fixes.values.first;
    }
    fixNotifier.value = primary;
  }
}
