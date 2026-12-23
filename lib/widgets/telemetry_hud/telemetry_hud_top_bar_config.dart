import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../services/storage_service.dart';

/// 遥测顶栏可显示的指标项。
enum TelemetryHudMetric {
  mode,
  battery,
  gps,
  altitudeRel,
  altitudeAbs,
  groundSpeed,
  airSpeed,
  heading,
  voltage,
  current,
  throttle,
  verticalSpeed,
  homeDistance,
  waypoint,
  gpsHdop,
  consumedMah,
  pitch,
  roll,
  rangefinder,
  xtrack,
  cpuLoad,
}

/// 顶栏指标元数据（图标 + 中英文名称），供设置开关与顶栏共用。
class TelemetryHudMetricMeta {
  const TelemetryHudMetricMeta._();

  static bool _zh(BuildContext context) => Localizations.localeOf(context)
      .languageCode
      .toLowerCase()
      .startsWith('zh');

  static IconData icon(TelemetryHudMetric m) {
    switch (m) {
      case TelemetryHudMetric.mode:
        return Icons.flight;
      case TelemetryHudMetric.battery:
        return Icons.battery_full;
      case TelemetryHudMetric.gps:
        return Icons.satellite_alt;
      case TelemetryHudMetric.altitudeRel:
        return Icons.terrain;
      case TelemetryHudMetric.altitudeAbs:
        return Icons.height;
      case TelemetryHudMetric.groundSpeed:
        return Icons.speed;
      case TelemetryHudMetric.airSpeed:
        return Icons.air;
      case TelemetryHudMetric.heading:
        return Icons.explore;
      case TelemetryHudMetric.voltage:
        return Icons.bolt;
      case TelemetryHudMetric.current:
        return Icons.electrical_services;
      case TelemetryHudMetric.throttle:
        return Icons.speed;
      case TelemetryHudMetric.verticalSpeed:
        return Icons.swap_vert;
      case TelemetryHudMetric.homeDistance:
        return Icons.home;
      case TelemetryHudMetric.waypoint:
        return Icons.flag;
      case TelemetryHudMetric.gpsHdop:
        return Icons.gps_fixed;
      case TelemetryHudMetric.consumedMah:
        return Icons.battery_charging_full;
      case TelemetryHudMetric.pitch:
        return Icons.flight_takeoff;
      case TelemetryHudMetric.roll:
        return Icons.rotate_90_degrees_ccw;
      case TelemetryHudMetric.rangefinder:
        return Icons.straighten;
      case TelemetryHudMetric.xtrack:
        return Icons.alt_route;
      case TelemetryHudMetric.cpuLoad:
        return Icons.memory;
    }
  }

  static String label(BuildContext context, TelemetryHudMetric m) {
    final l10n = AppLocalizations.of(context)!;
    switch (m) {
      case TelemetryHudMetric.mode:
        return l10n.flightMode;
      case TelemetryHudMetric.battery:
        return l10n.battery;
      case TelemetryHudMetric.gps:
        return l10n.telemetryHudMetricGpsSatellite;
      case TelemetryHudMetric.altitudeRel:
        return l10n.relativeAltitude;
      case TelemetryHudMetric.altitudeAbs:
        return l10n.absoluteAltitude;
      case TelemetryHudMetric.groundSpeed:
        return l10n.groundSpeed;
      case TelemetryHudMetric.airSpeed:
        return l10n.telemetryHudMetricAirSpeed;
      case TelemetryHudMetric.heading:
        return l10n.telemetryHudMetricHeading;
      case TelemetryHudMetric.voltage:
        final zh = Localizations.localeOf(context)
            .languageCode
            .toLowerCase()
            .startsWith('zh');
        return zh ? '单节电压' : 'Cell voltage';
      case TelemetryHudMetric.current:
        return l10n.telemetryHudCurrent;
      case TelemetryHudMetric.throttle:
        return l10n.throttle;
      case TelemetryHudMetric.verticalSpeed:
        return _zh(context) ? '垂直速度' : 'Climb';
      case TelemetryHudMetric.homeDistance:
        return _zh(context) ? '返航距离' : 'Home distance';
      case TelemetryHudMetric.waypoint:
        return l10n.moreDataNavWpDist;
      case TelemetryHudMetric.gpsHdop:
        return l10n.telemetryHudGpsEph;
      case TelemetryHudMetric.consumedMah:
        return _zh(context) ? '已用电量' : 'Consumed';
      case TelemetryHudMetric.pitch:
        return l10n.pitch;
      case TelemetryHudMetric.roll:
        return l10n.roll;
      case TelemetryHudMetric.rangefinder:
        return l10n.moreDataDistanceSensor;
      case TelemetryHudMetric.xtrack:
        return l10n.moreDataNavXtrackError;
      case TelemetryHudMetric.cpuLoad:
        return l10n.moreDataCpuLoad;
    }
  }
}

/// 电池串联节数：0 = 自动推断，其余为手动 S。
class BatterySHelper {
  /// 0 = 自动推断；1–8S、10S、12S、14S、18S 为手动节数。
  static const List<int> options = [0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 12, 14, 18];

  static const List<int> inferCandidates = [
    1,
    2,
    3,
    4,
    5,
    6,
    7,
    8,
    10,
    12,
    14,
    16,
    18,
  ];

  static String label(int s, {required bool zh}) {
    if (s <= 0) return zh ? '自动' : 'Auto';
    return '${s}S';
  }

  /// 用总压反推最可能的 S（单节落在 2.8–4.4V，靠近 3.7V）。
  static int? inferS(double totalVolts) {
    if (totalVolts < 5.5) return null;
    int? best;
    var bestScore = 999.0;
    for (final s in inferCandidates) {
      final cell = totalVolts / s;
      if (cell < 2.8 || cell > 4.4) continue;
      final score = (cell - 3.7).abs();
      if (score < bestScore) {
        bestScore = score;
        best = s;
      }
    }
    return best;
  }

  static int? resolvedS(double totalVolts, int selectedS) {
    if (selectedS > 0) return selectedS;
    return inferS(totalVolts);
  }

  static double? cellVoltage(double totalVolts, int selectedS) {
    final s = resolvedS(totalVolts, selectedS);
    if (s == null || s <= 0) return null;
    return totalVolts / s;
  }

  /// LiPo 单节 3.5V（空）–4.2V（满）线性估算 SOC，与常见 GCS 粗算一致。
  static int estimateSocPercent(double totalVolts, int s) {
    if (s <= 0 || totalVolts <= 0) return 0;
    const emptyCell = 3.5;
    const fullCell = 4.2;
    final cell = totalVolts / s;
    if (cell >= fullCell) return 100;
    if (cell <= emptyCell) return 0;
    return ((cell - emptyCell) / (fullCell - emptyCell) * 100)
        .round()
        .clamp(0, 100);
  }

  /// 顶栏电量百分比：手动 S 时按电压估算；自动时优先飞控 SOC，缺失/不可信时再估算。
  static int displayRemainingPercent({
    required double totalVolts,
    required int selectedS,
    required int fcRemaining,
  }) {
    if (totalVolts >= 5.0) {
      if (selectedS > 0) {
        return estimateSocPercent(totalVolts, selectedS);
      }
      final inferred = inferS(totalVolts);
      if (inferred != null) {
        final est = estimateSocPercent(totalVolts, inferred);
        if (fcRemaining < 0 || fcRemaining > 100) return est;
        // 飞控常误报 100%（仅电压监测或未配置库仑计）；电压明显偏低时以估算为准。
        if (fcRemaining >= 95 && est <= 50) return est;
        if (fcRemaining == 0 && est > 0) return est;
      }
    }
    if (fcRemaining >= 0 && fcRemaining <= 100) return fcRemaining;
    final s = resolvedS(totalVolts, selectedS);
    if (s != null && totalVolts >= 5.0) {
      return estimateSocPercent(totalVolts, s);
    }
    return fcRemaining.clamp(0, 100);
  }
}

/// 遥测顶栏自定义配置：开关、顺序、电压几 S。
class TelemetryHudTopBarConfig extends ChangeNotifier {
  TelemetryHudTopBarConfig({StorageService? storage})
      : _storage = storage ?? StorageService();

  static const String _storageKey = 'hud_topbar_metrics';
  static const String _orderKey = 'hud_topbar_order';
  static const String _batterySKey = 'hud_battery_s';

  /// 默认显示项（与旧版顶栏一致）。
  static const List<TelemetryHudMetric> defaults = [
    TelemetryHudMetric.mode,
    TelemetryHudMetric.battery,
    TelemetryHudMetric.gps,
    TelemetryHudMetric.altitudeRel,
    TelemetryHudMetric.groundSpeed,
  ];

  final StorageService _storage;
  final Set<TelemetryHudMetric> _enabled = {...defaults};
  List<TelemetryHudMetric> _order = List<TelemetryHudMetric>.from(
    TelemetryHudMetric.values,
  );
  int _batteryS = 0;
  bool _loaded = false;
  Timer? _persistTimer;

  bool get isLoaded => _loaded;

  /// 设置页完整顺序（含未开启项）。
  List<TelemetryHudMetric> get allOrdered => List.unmodifiable(_order);

  /// 主界面顶栏：按用户顺序只取已开启项。
  List<TelemetryHudMetric> get enabledOrdered =>
      _order.where(_enabled.contains).toList();

  /// 仅顶栏可见内容变化时改变。重排未开启项不会带动 HUD 重建。
  String get hudSignature {
    final buf = StringBuffer();
    for (final m in _order) {
      if (_enabled.contains(m)) {
        buf.write(m.name);
        buf.write(',');
      }
    }
    buf.write(_batteryS);
    return buf.toString();
  }

  bool isEnabled(TelemetryHudMetric m) => _enabled.contains(m);

  /// 0 = 自动推断 S；1–8、10、12、14、18 = 手动节数。
  int get batteryS => _batteryS;

  static Future<void> ensureLoaded(BuildContext context) {
    return context.read<TelemetryHudTopBarConfig>().load();
  }

  Future<void> load() async {
    try {
      if (!_storage.isInitialized) {
        await _storage.init();
      }
      final raw = _storage.getString(_storageKey);
      if (raw != null && raw.isNotEmpty) {
        final parsed = <TelemetryHudMetric>[];
        final seen = <TelemetryHudMetric>{};
        for (final part in raw.split(',')) {
          final m = _fromName(part.trim());
          if (m == null || seen.contains(m)) continue;
          parsed.add(m);
          seen.add(m);
        }
        _enabled
          ..clear()
          ..addAll(parsed);
      }

      final orderRaw = _storage.getString(_orderKey);
      final ordered = <TelemetryHudMetric>[];
      final seenOrder = <TelemetryHudMetric>{};
      if (orderRaw != null && orderRaw.isNotEmpty) {
        for (final part in orderRaw.split(',')) {
          final m = _fromName(part.trim());
          if (m == null || seenOrder.contains(m)) continue;
          ordered.add(m);
          seenOrder.add(m);
        }
      } else if (_enabled.isNotEmpty) {
        ordered.addAll(
          TelemetryHudMetric.values.where(_enabled.contains),
        );
        seenOrder.addAll(ordered);
      }
      for (final m in TelemetryHudMetric.values) {
        if (seenOrder.add(m)) ordered.add(m);
      }
      _order = ordered;

      final s = _storage.getInt(_batterySKey, 0);
      _batteryS = BatterySHelper.options.contains(s) ? s : 0;
    } catch (e) {
      debugPrint('loadHudTopBarConfigFailed: $e');
    } finally {
      _loaded = true;
      notifyListeners();
    }
  }

  Future<void> setEnabled(TelemetryHudMetric m, bool enabled) async {
    if (enabled) {
      _enabled.add(m);
    } else {
      if (_enabled.length <= 1 && _enabled.contains(m)) return;
      _enabled.remove(m);
    }
    notifyListeners();
    _schedulePersist();
  }

  Future<void> reorder(int oldIndex, int newIndex) async {
    if (oldIndex < 0 || oldIndex >= _order.length) return;
    var target = newIndex;
    if (target > oldIndex) target -= 1;
    if (target < 0 || target >= _order.length) return;
    final before = hudSignature;
    final item = _order.removeAt(oldIndex);
    _order.insert(target, item);
    _schedulePersist();
    _notifyIfHudChanged(before);
  }

  /// 仅重排已开启项（顶栏长按拖动）。未开启项相对位置保持不变。
  Future<void> reorderEnabled(int oldIndex, int newIndex) async {
    final enabled = enabledOrdered;
    if (oldIndex < 0 || oldIndex >= enabled.length) return;
    var target = newIndex;
    if (target > oldIndex) target -= 1;
    if (target < 0 || target >= enabled.length) return;
    if (oldIndex == target) return;

    final item = enabled.removeAt(oldIndex);
    enabled.insert(target, item);

    final queue = List<TelemetryHudMetric>.from(enabled);
    _order = [
      for (final m in _order)
        if (_enabled.contains(m) && queue.isNotEmpty) queue.removeAt(0) else m,
    ];
    _schedulePersist();
    notifyListeners();
  }

  Future<void> replaceOrder(List<TelemetryHudMetric> order) async {
    if (order.isEmpty) return;
    final before = hudSignature;
    _order = List<TelemetryHudMetric>.from(order);
    _schedulePersist();
    _notifyIfHudChanged(before);
  }

  Future<void> moveBy(int index, int delta) async {
    if (delta == 0) return;
    final target = index + delta;
    if (target < 0 || target >= _order.length) return;
    await reorder(index, delta > 0 ? target + 1 : target);
  }

  void _notifyIfHudChanged(String before) {
    if (hudSignature != before) notifyListeners();
  }

  Future<void> setBatteryS(int s) async {
    final next = BatterySHelper.options.contains(s) ? s : 0;
    if (_batteryS == next) return;
    _batteryS = next;
    notifyListeners();
    _schedulePersist();
  }

  Future<void> resetToDefaults() async {
    _enabled
      ..clear()
      ..addAll(defaults);
    _order = List<TelemetryHudMetric>.from(TelemetryHudMetric.values);
    _batteryS = 0;
    notifyListeners();
    _schedulePersist();
  }

  void _schedulePersist() {
    _persistTimer?.cancel();
    _persistTimer = Timer(const Duration(milliseconds: 400), () {
      _persist();
    });
  }

  Future<void> _persist() async {
    try {
      if (!_storage.isInitialized) {
        await _storage.init();
      }
      await _storage.setString(
        _storageKey,
        enabledOrdered.map((m) => m.name).join(','),
      );
      await _storage.setString(
        _orderKey,
        _order.map((m) => m.name).join(','),
      );
      await _storage.setInt(_batterySKey, _batteryS);
    } catch (e) {
      debugPrint('saveHudTopBarConfigFailed: $e');
    }
  }

  static TelemetryHudMetric? _fromName(String name) {
    for (final m in TelemetryHudMetric.values) {
      if (m.name == name) return m;
    }
    return null;
  }
}
