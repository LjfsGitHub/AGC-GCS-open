import 'package:flutter/foundation.dart';

import '../services/storage_service.dart';

/// 主界面速度显示单位（地速 / 空速等）。
enum SpeedUnit {
  metersPerSecond,
  kilometersPerHour,
}

/// 遥测速度单位偏好：持久化，供设置页与主界面 HUD 共用。
class TelemetrySpeedUnitProvider extends ChangeNotifier {
  TelemetrySpeedUnitProvider({StorageService? storage})
      : _storage = storage ?? StorageService();

  static const String storageKey = 'speed_unit';

  final StorageService _storage;
  SpeedUnit _unit = SpeedUnit.metersPerSecond;
  bool _loaded = false;

  SpeedUnit get unit => _unit;
  bool get isLoaded => _loaded;

  bool get isKmh => _unit == SpeedUnit.kilometersPerHour;

  String get unitLabel => unitLabelOf(_unit);

  static String unitLabelOf(SpeedUnit unit) =>
      unit == SpeedUnit.kilometersPerHour ? 'km/h' : 'm/s';

  /// 将 m/s 转为当前单位数值。
  static double convertFromMs(double metersPerSecond, SpeedUnit unit) {
    if (!metersPerSecond.isFinite) return 0;
    return unit == SpeedUnit.kilometersPerHour
        ? metersPerSecond * 3.6
        : metersPerSecond;
  }

  double fromMs(double metersPerSecond) => convertFromMs(metersPerSecond, _unit);

  /// 格式化：`31.7 m/s` / `114.1 km/h`
  static String formatMs(
    double metersPerSecond,
    SpeedUnit unit, {
    int fractionDigits = 1,
    bool spaced = true,
  }) {
    final value = convertFromMs(metersPerSecond, unit);
    final label = unitLabelOf(unit);
    final num = value.toStringAsFixed(fractionDigits);
    return spaced ? '$num $label' : '$num$label';
  }

  String format(
    double metersPerSecond, {
    int fractionDigits = 1,
    bool spaced = true,
  }) =>
      formatMs(
        metersPerSecond,
        _unit,
        fractionDigits: fractionDigits,
        spaced: spaced,
      );

  Future<void> load() async {
    try {
      if (!_storage.isInitialized) {
        await _storage.init();
      }
      final index = _storage.getInt(storageKey, SpeedUnit.metersPerSecond.index);
      final safe = index.clamp(0, SpeedUnit.values.length - 1);
      _unit = SpeedUnit.values[safe];
    } catch (e) {
      debugPrint('加载速度单位失败: $e');
      _unit = SpeedUnit.metersPerSecond;
    } finally {
      _loaded = true;
      notifyListeners();
    }
  }

  Future<void> setUnit(SpeedUnit unit) async {
    if (_unit == unit) return;
    _unit = unit;
    notifyListeners();
    try {
      if (!_storage.isInitialized) {
        await _storage.init();
      }
      await _storage.setInt(storageKey, unit.index);
    } catch (e) {
      debugPrint('保存速度单位失败: $e');
    }
  }
}
