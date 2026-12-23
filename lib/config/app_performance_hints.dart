import 'package:flutter/painting.dart';

import '../services/map_tile_cache_service.dart';
import '../utils/performance_monitor.dart';

/// 全局性能提示：由 [ThemeProvider] 根据低性能模式等更新，供 [TelemetryProvider] 等读取。
/// 避免 Telemetry 与 Theme 之间循环依赖。
class AppPerformanceHints {
  AppPerformanceHints._();

  static Duration criticalTelemetryThrottle = const Duration(milliseconds: 16);
  static Duration uiTelemetryThrottle = const Duration(milliseconds: 100);
  static Duration mapMoveThrottle = const Duration(milliseconds: 200);
  static Duration videoEnabledPollInterval = const Duration(milliseconds: 500);
  static Duration groundStationAutoConnectDelay =
      const Duration(milliseconds: 500);
  static Duration connectionPageFirstSettleDelay =
      const Duration(milliseconds: 280);
  static Duration connectionPageBluetoothSettleDelay =
      const Duration(milliseconds: 200);
  static Duration connectionPageUsbSettleDelay =
      const Duration(milliseconds: 420);
  static Duration verboseVideoLogInterval = const Duration(seconds: 2);

  /// 飞控设置页打开时的非关键 UI 节流（较 [uiTelemetryThrottle] 更保守）。
  static Duration fcSettingsUiTelemetryThrottle =
      const Duration(milliseconds: 650);
  static Duration fcSettingsUiTelemetryThrottleDtu =
      const Duration(milliseconds: 350);

  static bool _lowPerformanceMode = false;
  static bool _reduceTelemetryRebuilds = false;

  /// [MavlinkCommandBuilder.requestDataStream] 的 message_rate（Hz）。
  /// 按链路区分：BLE 在低性能模式下更保守，USB/有线链路尽量维持高频。
  static int mavlinkRequestDataStreamHzUsb = 50;
  static int mavlinkRequestDataStreamHzBle = 50;

  static bool _videoPlaybackActive = false;
  static bool _remoteGuestLinkActive = false;
  static Duration _userCriticalTelemetryThrottle =
      const Duration(milliseconds: 16);
  static Duration _userUiTelemetryThrottle = const Duration(milliseconds: 100);
  static int _userMavlinkRequestDataStreamHzUsb = 50;
  static int _userMavlinkRequestDataStreamHzBle = 50;

  /// 视频播放状态变化时通知 [TelemetryProvider] 重新限频 MAVLink 数据流。
  static void Function(bool active)? onVideoPlaybackActiveChanged;

  static bool get videoPlaybackActive => _videoPlaybackActive;
  static bool get remoteGuestLinkActive => _remoteGuestLinkActive;
  static bool get lowPerformanceMode => _lowPerformanceMode;
  static bool get reduceTelemetryRebuilds => _reduceTelemetryRebuilds;

  // --- 地图 / 内存档位：所有档位有硬上限，低性能模式进一步收紧 ---

  static int get imageCacheMaxBytes =>
      _lowPerformanceMode ? 32 * 1024 * 1024 : 100 * 1024 * 1024;

  static int get imageCacheMaxCount => _lowPerformanceMode ? 80 : 200;

  static int get tileMemoryLruMax => _lowPerformanceMode ? 40 : 140;

  static int get tileMemoryMaxBytes =>
      _lowPerformanceMode ? 8 * 1024 * 1024 : 48 * 1024 * 1024;

  static int get tileMaxConcurrentDownloads => _lowPerformanceMode ? 3 : 8;

  static int get tilePanBuffer => _lowPerformanceMode ? 1 : 2;

  static int get tileKeepBuffer => _lowPerformanceMode ? 1 : 3;

  /// 天地图注记层（cia）；低性能时关闭以减半瓦片解码量。
  static bool get tiandituLabelLayerEnabled => !_lowPerformanceMode;

  /// 解锁飞行时航迹轮询间隔。
  static Duration get flightPathPollArmed => _lowPerformanceMode
      ? const Duration(milliseconds: 500)
      : const Duration(milliseconds: 200);

  /// 地图上绘制的航迹折线最大点数。
  static int get maxFlightPathMapPoints => _lowPerformanceMode ? 200 : 500;

  /// 任务地图上的盘旋半径圈与方向箭头始终绘制（低性能只减少圆周点数）。
  static bool get missionLoiterMapDecorationsEnabled => true;

  /// 将 [imageCache] 上限与当前档位对齐；Theme 加载/切换低性能模式后调用。
  static void applyImageCacheLimits() {
    final cache = PaintingBinding.instance.imageCache;
    cache.maximumSizeBytes = imageCacheMaxBytes;
    cache.maximumSize = imageCacheMaxCount;
    if (cache.currentSizeBytes > imageCacheMaxBytes ||
        cache.currentSize > imageCacheMaxCount) {
      cache.clear();
    }
  }

  /// 系统低内存回调：所有档位都主动释放解码位图与瓦片内存 LRU。
  static void trimCachesOnMemoryPressure() {
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
    MapTileCacheService().clearMemoryCacheOnly();
  }

  /// 远程协助 Guest（:5003/:5004）连接期间临时拉低 UI/地图刷新档位。
  static void setRemoteGuestLinkActive(bool active) {
    if (_remoteGuestLinkActive == active) return;
    _remoteGuestLinkActive = active;
    _applyEffectiveThrottles();
  }

  /// 视频流启动/停止时调用：临时降低遥测 UI 刷新与 MAVLink 请求频率，为解码让路。
  static void setVideoPlaybackActive(bool active) {
    if (_videoPlaybackActive == active) return;
    final stopwatch = PerformanceMonitor().startOperation();
    _videoPlaybackActive = active;
    _applyEffectiveThrottles();
    if (active) {
      PerformanceMonitor()
          .startScenario(PerformanceMonitor.scenarioMainMapVideo);
      PerformanceMonitor().recordScenarioEvent(
        PerformanceMonitor.scenarioMainMapVideo,
        'video_active',
      );
    } else {
      PerformanceMonitor().recordScenarioEvent(
        PerformanceMonitor.scenarioMainMapVideo,
        'video_inactive',
      );
      PerformanceMonitor()
          .stopScenario(PerformanceMonitor.scenarioMainMapVideo);
    }
    PerformanceMonitor().stopOperation(
      'app_performance_hints.video_playback_active',
      stopwatch,
    );
    onVideoPlaybackActiveChanged?.call(active);
  }

  /// 与界面设置中的低性能模式、遥测降频开关对齐。
  static void syncFromPreferences({
    required bool lowPerformanceMode,
    required bool reduceTelemetryRebuilds,
    required double scrollThrottleMs,
  }) {
    _lowPerformanceMode = lowPerformanceMode;
    _reduceTelemetryRebuilds = reduceTelemetryRebuilds;
    if (lowPerformanceMode && reduceTelemetryRebuilds) {
      final criticalMs = (scrollThrottleMs * 2).round().clamp(33, 80);
      _userCriticalTelemetryThrottle = Duration(milliseconds: criticalMs);
      final uiMs = (criticalMs * 3).round().clamp(100, 250);
      _userUiTelemetryThrottle = Duration(milliseconds: uiMs);
      _userMavlinkRequestDataStreamHzUsb = 40;
      _userMavlinkRequestDataStreamHzBle = 15;
    } else {
      _userCriticalTelemetryThrottle = const Duration(milliseconds: 16);
      _userUiTelemetryThrottle = const Duration(milliseconds: 100);
      _userMavlinkRequestDataStreamHzUsb = 50;
      _userMavlinkRequestDataStreamHzBle = 50;
    }
    _applyEffectiveThrottles();
    MapTileCacheService.memoryCacheLimit = tileMemoryLruMax;
    MapTileCacheService.memoryCacheMaxBytes = tileMemoryMaxBytes;
    applyImageCacheLimits();
    MapTileCacheService().trimMemoryCacheToLimit(
      tileMemoryLruMax,
      maxBytes: tileMemoryMaxBytes,
    );
  }

  static void _applyEffectiveThrottles() {
    if (_videoPlaybackActive && _lowPerformanceMode) {
      criticalTelemetryThrottle = _maxDuration(
        _userCriticalTelemetryThrottle,
        const Duration(milliseconds: 50),
      );
      uiTelemetryThrottle = _maxDuration(
        _userUiTelemetryThrottle,
        const Duration(milliseconds: 220),
      );
      mapMoveThrottle = const Duration(milliseconds: 600);
      mavlinkRequestDataStreamHzUsb =
          (_userMavlinkRequestDataStreamHzUsb * 0.55).round().clamp(15, 40);
      mavlinkRequestDataStreamHzBle =
          (_userMavlinkRequestDataStreamHzBle * 0.5).round().clamp(8, 25);
      return;
    }

    if (_videoPlaybackActive) {
      criticalTelemetryThrottle = _maxDuration(
        _userCriticalTelemetryThrottle,
        const Duration(milliseconds: 33),
      );
      uiTelemetryThrottle = _maxDuration(
        _userUiTelemetryThrottle,
        const Duration(milliseconds: 150),
      );
      mavlinkRequestDataStreamHzUsb =
          (_userMavlinkRequestDataStreamHzUsb * 0.7).round().clamp(20, 50);
      mavlinkRequestDataStreamHzBle =
          (_userMavlinkRequestDataStreamHzBle * 0.6).round().clamp(10, 50);
      mapMoveThrottle = const Duration(milliseconds: 400);
      return;
    }

    criticalTelemetryThrottle = _userCriticalTelemetryThrottle;
    uiTelemetryThrottle = _userUiTelemetryThrottle;
    mavlinkRequestDataStreamHzUsb = _userMavlinkRequestDataStreamHzUsb;
    mavlinkRequestDataStreamHzBle = _userMavlinkRequestDataStreamHzBle;
    mapMoveThrottle = _lowPerformanceMode
        ? const Duration(milliseconds: 400)
        : const Duration(milliseconds: 200);
    videoEnabledPollInterval = _lowPerformanceMode
        ? const Duration(milliseconds: 1000)
        : const Duration(milliseconds: 500);
    groundStationAutoConnectDelay = _lowPerformanceMode
        ? const Duration(milliseconds: 1500)
        : const Duration(milliseconds: 500);
    connectionPageFirstSettleDelay = _lowPerformanceMode
        ? const Duration(milliseconds: 700)
        : const Duration(milliseconds: 280);
    connectionPageBluetoothSettleDelay = _lowPerformanceMode
        ? const Duration(milliseconds: 600)
        : const Duration(milliseconds: 200);
    connectionPageUsbSettleDelay = _lowPerformanceMode
        ? const Duration(milliseconds: 1100)
        : const Duration(milliseconds: 420);
    verboseVideoLogInterval = _lowPerformanceMode
        ? const Duration(seconds: 5)
        : const Duration(seconds: 2);

    if (_remoteGuestLinkActive) {
      criticalTelemetryThrottle = _maxDuration(
        criticalTelemetryThrottle,
        const Duration(milliseconds: 33),
      );
      uiTelemetryThrottle = _maxDuration(
        uiTelemetryThrottle,
        const Duration(milliseconds: 100),
      );
      mapMoveThrottle = _maxDuration(
        mapMoveThrottle,
        const Duration(milliseconds: 300),
      );
    }
  }

  static Duration _maxDuration(Duration a, Duration b) => a >= b ? a : b;

  static int requestDataStreamHzFor({required bool isBle}) {
    return isBle
        ? mavlinkRequestDataStreamHzBle
        : mavlinkRequestDataStreamHzUsb;
  }

  static Duration videoRestartBackoff(int attempt) {
    final clamped = attempt.clamp(1, 4).toInt();
    if (_lowPerformanceMode) {
      const delays = [
        Duration(seconds: 2),
        Duration(seconds: 5),
        Duration(seconds: 10),
        Duration(seconds: 15),
      ];
      return delays[clamped - 1];
    }
    const delays = [
      Duration(milliseconds: 700),
      Duration(seconds: 2),
      Duration(seconds: 5),
      Duration(seconds: 8),
    ];
    return delays[clamped - 1];
  }
}
