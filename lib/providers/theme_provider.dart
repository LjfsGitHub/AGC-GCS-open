import 'dart:io' show Platform;

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/app_performance_hints.dart';

class ThemeProvider with ChangeNotifier {
  ThemeMode _themeMode = ThemeMode.system;
  final String _themeKey = 'theme_mode';

  // 玻璃强度（用于毛玻璃/半透明面板的透明度与模糊强度）
  // 取值范围建议 0.30 ~ 0.70（更符合旧版“透明感”且避免黑块）
  static const double minGlassStrength = 0.30;
  static const double maxGlassStrength = 0.70;
  static const double defaultGlassStrength = 0.70;
  double _glassStrength = defaultGlassStrength;
  final String _glassStrengthKey = 'glass_strength';

  bool _lowPerformanceMode = false;
  final String _lowPerformanceModeKey = 'low_performance_mode';

  // 性能优化控制
  bool _useVirtualScroll = true;
  double _scrollThrottleMs = 16.0; // ~60fps
  bool _reduceTelemetryRebuilds = false;

  final String _useVirtualScrollKey = 'use_virtual_scroll';
  final String _scrollThrottleMsKey = 'scroll_throttle_ms';
  final String _reduceTelemetryRebuildsKey = 'reduce_telemetry_rebuilds';

  ThemeMode get themeMode => _themeMode;
  double get glassStrength => _glassStrength;
  bool get lowPerformanceMode => _lowPerformanceMode;
  bool get useVirtualScroll => _useVirtualScroll;
  double get scrollThrottleMs => _scrollThrottleMs;
  bool get reduceTelemetryRebuilds => _reduceTelemetryRebuilds;

  ThemeProvider() {
    _loadTheme();
  }

  Future<void> _loadTheme() async {
    final prefs = await SharedPreferences.getInstance();
    final savedTheme = prefs.getString(_themeKey);
    final savedGlass = prefs.getDouble(_glassStrengthKey);
    if (savedGlass != null) {
      _glassStrength =
          savedGlass.clamp(minGlassStrength, maxGlassStrength).toDouble();
    }

    if (prefs.containsKey(_lowPerformanceModeKey)) {
      _lowPerformanceMode = prefs.getBool(_lowPerformanceModeKey)!;
    } else {
      _lowPerformanceMode = await _defaultLowPerformanceMode();
      // 首次按平台默认开启低性能时，与手动开启一致（遥测节流等）
      if (_lowPerformanceMode) {
        _useVirtualScroll = true;
        _reduceTelemetryRebuilds = true;
        _scrollThrottleMs = 32.0;
      }
    }

    // 性能设置
    if (prefs.containsKey(_useVirtualScrollKey)) {
      _useVirtualScroll = prefs.getBool(_useVirtualScrollKey)!;
    }
    final savedThrottle = prefs.getDouble(_scrollThrottleMsKey);
    if (savedThrottle != null) {
      _scrollThrottleMs = savedThrottle;
    }
    if (prefs.containsKey(_reduceTelemetryRebuildsKey)) {
      _reduceTelemetryRebuilds = prefs.getBool(_reduceTelemetryRebuildsKey)!;
    }

    _syncPerformanceHints();

    if (savedTheme == null) {
      notifyListeners();
      return;
    }

    // 兼容旧值：仅有 dark/light；新值支持 system/light/dark
    switch (savedTheme) {
      case 'system':
        _themeMode = ThemeMode.system;
        break;
      case 'dark':
        _themeMode = ThemeMode.dark;
        break;
      case 'light':
        _themeMode = ThemeMode.light;
        break;
      default:
        // 未知值：回退到跟随系统，避免卡死在不可预期状态
        _themeMode = ThemeMode.system;
        break;
    }
    notifyListeners();
  }

  void _syncPerformanceHints() {
    AppPerformanceHints.syncFromPreferences(
      lowPerformanceMode: _lowPerformanceMode,
      reduceTelemetryRebuilds: _reduceTelemetryRebuilds,
      scrollThrottleMs: _scrollThrottleMs,
    );
  }

  /// 无用户记录时：弱设备 / Android 11 / DJI 控等默认开启低性能模式。
  static Future<bool> _defaultLowPerformanceMode() async {
    if (kIsWeb) return false;
    try {
      if (Platform.isAndroid) {
        final android = await DeviceInfoPlugin().androidInfo;
        final manufacturer = android.manufacturer.toLowerCase();
        final brand = android.brand.toLowerCase();
        final model = android.model.toLowerCase();
        final product = android.product.toLowerCase();
        final device = android.device.toLowerCase();
        final isHuaweiLike = manufacturer.contains('huawei') ||
            brand.contains('huawei') ||
            manufacturer.contains('honor') ||
            brand.contains('honor') ||
            model.contains('huawei') ||
            model.contains('honor');
        final isDjiLike = manufacturer.contains('dji') ||
            brand.contains('dji') ||
            model.contains('dji') ||
            model.contains('rc plus') ||
            model.contains('rc_pro') ||
            model.contains('smart controller') ||
            product.contains('dji') ||
            device.contains('dji');
        final lowRam = android.isLowRamDevice;
        final sdk = android.version.sdkInt;
        return sdk <= 28 ||
            lowRam ||
            (isHuaweiLike && sdk <= 31) ||
            sdk <= 30 ||
            isDjiLike;
      }
    } catch (_) {
      // 设备信息失败时保持关闭，避免误伤
    }
    return false;
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    final v = switch (mode) {
      ThemeMode.system => 'system',
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
    };
    await prefs.setString(_themeKey, v);
  }

  Future<void> setGlassStrength(double strength) async {
    final next = strength.clamp(minGlassStrength, maxGlassStrength).toDouble();
    if (next != _glassStrength) {
      _glassStrength = next;
      notifyListeners();
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_glassStrengthKey, next);
  }

  void previewGlassStrength(double strength) {
    final next = strength.clamp(minGlassStrength, maxGlassStrength).toDouble();
    if (next == _glassStrength) return;
    _glassStrength = next;
    notifyListeners();
  }

  Future<void> setLowPerformanceMode(bool enabled) async {
    if (enabled == _lowPerformanceMode) return;
    _lowPerformanceMode = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_lowPerformanceModeKey, enabled);

    if (enabled) {
      _useVirtualScroll = true;
      _reduceTelemetryRebuilds = true;
      _scrollThrottleMs = 32.0;
      await prefs.setBool(_useVirtualScrollKey, true);
      await prefs.setBool(_reduceTelemetryRebuildsKey, true);
      await prefs.setDouble(_scrollThrottleMsKey, 32.0);
    } else {
      _useVirtualScroll = true;
      _reduceTelemetryRebuilds = false;
      _scrollThrottleMs = 16.0;
      await prefs.remove(_useVirtualScrollKey);
      await prefs.remove(_reduceTelemetryRebuildsKey);
      await prefs.remove(_scrollThrottleMsKey);
    }
    _syncPerformanceHints();
    notifyListeners();
  }

  Future<void> setUseVirtualScroll(bool enabled) async {
    if (enabled == _useVirtualScroll) return;
    _useVirtualScroll = enabled;
    _syncPerformanceHints();
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_useVirtualScrollKey, enabled);
  }

  Future<void> setScrollThrottleMs(double ms) async {
    final next = ms.clamp(8.0, 100.0);
    if (next == _scrollThrottleMs) return;
    _scrollThrottleMs = next;
    _syncPerformanceHints();
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_scrollThrottleMsKey, next);
  }

  void toggleTheme() {
    // 保持原有行为：在 light/dark 间切换；若当前为 system，则切到 dark
    final next =
        _themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    setThemeMode(next);
  }
}
