import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../models/alert_info.dart';
import '../../protocol/mavlink_data_decoder.dart';
import '../../providers/telemetry_provider.dart';
import '../../services/alert_service.dart';
import 'haptic_capabilities.dart';
import '../../services/physical_joystick_service.dart';
import '../gamepad_manager.dart';
import '../playstation_profile.dart';
import 'haptic_config.dart';
import 'haptic_effect.dart';
import 'haptic_pattern_engine.dart';
import 'physical_joystick_haptic_platform.dart';
import 'physical_joystick_haptic_platform_io.dart'
    if (dart.library.html) 'physical_joystick_haptic_platform_stub.dart';
import 'telemetry_ffb_mapper.dart';
import 'telemetry_haptic_fusion.dart';

/// MAVLink 事件与遥测 → 物理手柄力反馈/震动的编排服务。
class HapticOrchestratorService {
  HapticOrchestratorService._();
  static final HapticOrchestratorService instance = HapticOrchestratorService._();

  final HapticConfigStorage storage = HapticConfigStorage();
  final HapticPatternEngine patternEngine = HapticPatternEngine();
  final TelemetryFfbMapper telemetryMapper = TelemetryFfbMapper();
  final TelemetryHapticFusion telemetryFusion = TelemetryHapticFusion();

  PhysicalJoystickHapticPlatform _platform =
      createPhysicalJoystickHapticPlatform();
  GamepadManager? _gamepadManager;

  HapticConfig _config = const HapticConfig();
  bool _running = false;
  bool _platformSupported = false;

  VoidCallback? _alertListener;
  VoidCallback? _vibrationListener;

  Timer? _telemetryTimer;
  Timer? _rcLossTimer;
  Timer? _lowVoltageTimer;

  bool? _lastArmed;
  FlyMode? _lastFlyMode;
  int _lastClipSum = 0;
  bool _rcLossActive = false;
  bool _lowVoltageActive = false;

  HapticPriority? _activePriority;
  final Map<String, DateTime> _alertDedup = {};
  double _lastContinuousLeft = -1;
  double _lastContinuousRight = -1;
  double _lastContinuousX = -1;
  double _lastContinuousY = -1;
  double _lastContinuousZ = -1;
  DateTime? _lastClippingPulseAt;

  List<String>? _cachedTargetDeviceIds;
  final Map<String, HapticCapabilities> _capabilitiesCache = {};

  HapticConfig get config => _config;
  bool get isRunning => _running;

  set platform(PhysicalJoystickHapticPlatform value) => _platform = value;

  Future<void> init() async {
    await storage.init();
    _config = storage.load();
    _platformSupported = await _platform.isSupported();
    _gamepadManager = PhysicalJoystickService.instance.gamepadManager;
  }

  Future<void> reloadConfig() async {
    _config = storage.load();
  }

  Future<void> saveConfig(HapticConfig config) async {
    _config = config;
    await storage.save(config);
  }

  Future<void> start() async {
    if (_running || !_config.enabled || !_platformSupported) return;
    _running = true;
    _bindAlertService();
    _startTelemetryLoop();
  }

  void invalidateDeviceCache() {
    _cachedTargetDeviceIds = null;
    _capabilitiesCache.clear();
  }

  Future<void> stop() async {
    if (!_running) return;
    _running = false;
    _unbindAlertService();
    _telemetryTimer?.cancel();
    _telemetryTimer = null;
    _rcLossTimer?.cancel();
    _rcLossTimer = null;
    _lowVoltageTimer?.cancel();
    _lowVoltageTimer = null;
    _rcLossActive = false;
    _lowVoltageActive = false;
    _activePriority = null;
    _lastArmed = null;
    _lastFlyMode = null;
    _lastContinuousLeft = -1;
    _lastContinuousRight = -1;
    _lastContinuousX = -1;
    _lastContinuousY = -1;
    _lastContinuousZ = -1;
    _lastClippingPulseAt = null;
    telemetryMapper.reset();
    telemetryFusion.reset();
    await _platform.stopAllDevices();
  }

  /// 由 Bootstrap 在 TelemetryProvider 更新时调用。
  void onTelemetryUpdate(TelemetryProvider telemetry) {
    if (!_running || !_config.enabled) return;

    final armed = telemetry.isArmedForDisplay;
    if (_lastArmed != null && _lastArmed != armed) {
      if (_config.eventAlertsEnabled) {
        final psKind = _resolvePrimaryPsKind();
        final req = armed
            ? patternEngine.armed(
                gain: _config.intensityGain,
                psKind: psKind,
              )
            : patternEngine.disarmed(
                gain: _config.intensityGain,
                psKind: psKind,
              );
        unawaited(_dispatchRumble(req));
      }
    }
    _lastArmed = armed;

    final mode = telemetry.telemetryData.currentFlyMode;
    if (_lastFlyMode != null && _lastFlyMode != mode && mode != null) {
      if (_config.eventAlertsEnabled) {
        unawaited(_dispatchRumble(
          patternEngine.flyModeChanged(
            gain: _config.intensityGain,
            psKind: _resolvePrimaryPsKind(),
          ),
        ));
      }
    }
    _lastFlyMode = mode;

    if (_config.eventAlertsEnabled) {
      final voltage = telemetry.telemetryData.voltage;
      final low = voltage > 0 && voltage < _config.lowVoltageThresholdV;
      if (low && !_lowVoltageActive) {
        _lowVoltageActive = true;
        _startLowVoltagePulse();
      } else if (!low && _lowVoltageActive) {
        _lowVoltageActive = false;
        _lowVoltageTimer?.cancel();
        _lowVoltageTimer = null;
      }
    }
  }

  void _bindAlertService() {
    final alertService = AlertService();
    _alertListener = () => _onAlertsChanged(alertService);
    alertService.addListener(_alertListener!);
  }

  void _unbindAlertService() {
    if (_alertListener != null) {
      AlertService().removeListener(_alertListener!);
      _alertListener = null;
    }
    if (_vibrationListener != null) {
      // vibration listener attached per tick via telemetry provider
      _vibrationListener = null;
    }
  }

  void _onAlertsChanged(AlertService alertService) {
    if (!_running || !_config.enabled || !_config.eventAlertsEnabled) return;
    if (alertService.alertHistory.isEmpty) return;

    final latest = alertService.alertHistory.last;
    _handleAlert(latest);
  }

  void _handleAlert(AlertInfo alert) {
    final dedupKey = '${alert.source}:${alert.text}';
    final now = DateTime.now();
    final last = _alertDedup[dedupKey];
    if (last != null && now.difference(last) < const Duration(seconds: 3)) {
      return;
    }
    _alertDedup[dedupKey] = now;

    if (patternEngine.isRcLossAlert(alert.text, alert.source)) {
      _rcLossActive = true;
      _startRcLossContinuous();
      return;
    }

    if (alert.source == 'STATUSTEXT' && alert.severity <= 4) {
      final req = patternEngine.alertFromStatustext(
        severity: alert.severity,
        gain: _config.intensityGain,
        psKind: _resolvePrimaryPsKind(),
      );
      if (req != null) {
        unawaited(_dispatchRumble(req));
      }
    }
  }

  void _startRcLossContinuous() {
    if (!_rcLossActive) return;
    _rcLossTimer?.cancel();
    final req = patternEngine.rcLoss(
      gain: _config.intensityGain,
      psKind: _resolvePrimaryPsKind(),
    );
    unawaited(_dispatchContinuous(HapticContinuousRequest(
      left: req.left,
      right: req.right,
    )));
    _rcLossTimer = Timer(
      Duration(seconds: _config.rcLossTimeoutSec),
      () {
        _rcLossActive = false;
        unawaited(_platform.stopAllDevices());
        _activePriority = null;
      },
    );
  }

  void _startLowVoltagePulse() {
    _lowVoltageTimer?.cancel();
    _lowVoltageTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_lowVoltageActive || !_running) return;
      if (_activePriority != null &&
          _activePriority!.level < HapticPriority.safetyEvent.level) {
        return;
      }
      unawaited(_dispatchRumble(
        patternEngine.lowVoltage(
          gain: _config.intensityGain,
          psKind: _resolvePrimaryPsKind(),
        ),
      ));
    });
  }

  void _startTelemetryLoop() {
    _telemetryTimer?.cancel();
    _telemetryTimer = Timer.periodic(const Duration(milliseconds: 25), (_) {
      _tickTelemetryFfb();
    });
  }

  void _tickTelemetryFfb() {
    if (!_running || !_config.enabled) return;
    if (!_config.telemetryRumbleEnabled &&
        !_config.attitudeSpringEnabled &&
        !_config.attitudeRumbleEnabled &&
        !_config.imuFallbackEnabled) {
      return;
    }
    if (_activePriority != null &&
        _activePriority!.level <= HapticPriority.safetyEvent.level) {
      return;
    }

    final telemetry = _resolveTelemetryProvider();
    if (telemetry == null) return;

    final vib = telemetry.vibrationProvider;
    if (_config.telemetryRumbleEnabled) {
      if (vib.hasData) {
        telemetryMapper.ingestVibration(vib);
      }

      if (telemetryMapper.clippingSpike(
        provider: vib,
        prevClipSum: _lastClipSum,
        config: _config,
      )) {
        final now = DateTime.now();
        final canPulse = _lastClippingPulseAt == null ||
            now.difference(_lastClippingPulseAt!) >
                const Duration(seconds: 2);
        if (canPulse &&
            telemetryMapper.currentPeak(config: _config) >
                _config.telemetryDeadband + 5) {
          _lastClippingPulseAt = now;
          unawaited(_dispatchRumble(
            patternEngine.clippingSpike(
              gain: _config.intensityGain * 0.6,
              psKind: _resolvePrimaryPsKind(),
            ),
          ));
        }
      }
      _lastClipSum = vib.clipping0 + vib.clipping1 + vib.clipping2;

      final psKind = _resolvePrimaryPsKind();
      var cont = telemetryMapper.rumbleTick(
        config: _config,
        psKind: psKind,
      );
      if (_config.attitudeRumbleEnabled || _config.imuFallbackEnabled) {
        cont = telemetryFusion.fuse(
          base: cont,
          config: _config,
          telemetry: telemetry.telemetryData,
          vibration: vib,
        );
      }
      _applyContinuousIfChanged(cont);
    } else if (_config.attitudeRumbleEnabled ||
        _config.imuFallbackEnabled) {
      var cont = const HapticContinuousRequest(left: 0, right: 0);
      cont = telemetryFusion.fuse(
        base: cont,
        config: _config,
        telemetry: telemetry.telemetryData,
        vibration: telemetry.vibrationProvider,
      );
      if (cont.left > 0.001 ||
          cont.right > 0.001 ||
          (cont.axisX ?? 0) > 0.001) {
        _applyContinuousIfChanged(cont);
      }
    }

    if (_config.attitudeSpringEnabled) {
      final spring = telemetryMapper.springFromAttitude(
        rollRad: telemetry.telemetryData.roll,
        pitchRad: telemetry.telemetryData.pitch,
        config: _config,
      );
      if (spring != null) {
        unawaited(_dispatchSpring(spring));
      }
    }
  }

  TelemetryProvider? _resolveTelemetryProvider() {
    // Bootstrap passes updates via onTelemetryUpdate; for FFB tick we rely on
    // cached state updated externally.
    return _cachedTelemetry;
  }

  TelemetryProvider? _cachedTelemetry;

  void bindTelemetryProvider(TelemetryProvider? provider) {
    _cachedTelemetry = provider;
  }

  PlayStationProfileKind _resolvePrimaryPsKind() {
    final manager = _gamepadManager;
    if (manager != null) {
      for (final d in manager.devices) {
        if (d.isGamepad) {
          return PlayStationProfile.fromDevice(d);
        }
      }
    }
    for (final caps in _capabilitiesCache.values) {
      if (caps.isPlayStation) {
        return PlayStationProfile.detect(
          name: '',
          controllerProfile: caps.controllerProfile,
        );
      }
    }
    return PlayStationProfileKind.generic;
  }

  double _deviceHapticGain(String deviceId) {
    if (!_config.optimizeForPlayStation) return 1.0;

    final manager = _gamepadManager;
    if (manager != null) {
      for (final d in manager.devices) {
        if (d.id == deviceId) {
          return PlayStationProfile.hapticGainMultiplier(
            PlayStationProfile.fromDevice(d),
            optimizeEnabled: _config.optimizeForPlayStation,
            configuredBoost: _config.playstationHapticBoost,
          );
        }
      }
    }

    final caps = _capabilitiesCache[deviceId];
    if (caps != null && caps.isPlayStation) {
      return PlayStationProfile.hapticGainMultiplier(
        PlayStationProfile.detect(
          name: '',
          controllerProfile: caps.controllerProfile,
        ),
        optimizeEnabled: _config.optimizeForPlayStation,
        configuredBoost: _config.playstationHapticBoost,
      );
    }
    return 1.0;
  }

  double _applyGain(double value, double gain) =>
      PlayStationProfile.applyGain(value, gain);

  Future<void> _dispatchRumble(HapticRumbleRequest req) async {
    if (req.priority.level <= (_activePriority?.level ?? 999)) {
      _activePriority = req.priority;
    } else if (_activePriority != null &&
        req.priority.level > _activePriority!.level) {
      return;
    }

    final devices = await _targetDevices();
    for (final id in devices) {
      final gain = _deviceHapticGain(id);
      await _platform.playRumble(
        deviceId: id,
        left: _applyGain(req.left, gain),
        right: _applyGain(req.right, gain),
        durationMs: req.durationMs,
        pattern: req.pattern,
      );
    }

    if (req.durationMs > 0) {
      Future.delayed(Duration(milliseconds: req.durationMs), () {
        if (_activePriority == req.priority) {
          _activePriority = null;
        }
      });
    }
  }

  Future<void> _dispatchContinuous(HapticContinuousRequest req) async {
    if (_activePriority != null &&
        _activePriority!.level < HapticPriority.telemetryFfb.level) {
      return;
    }
    _activePriority = HapticPriority.telemetryFfb;
    final devices = await _targetDevices();
    for (final id in devices) {
      final gain = _deviceHapticGain(id);
      await _platform.setContinuousRumble(
        deviceId: id,
        left: _applyGain(req.left, gain),
        right: _applyGain(req.right, gain),
        axisX: req.axisX != null ? _applyGain(req.axisX!, gain) : null,
        axisY: req.axisY != null ? _applyGain(req.axisY!, gain) : null,
        axisZ: req.axisZ != null ? _applyGain(req.axisZ!, gain) : null,
        triAxis: req.triAxis,
      );
    }
  }

  void _applyContinuousIfChanged(HapticContinuousRequest req) {
    const epsilon = 0.012;
    final leftChanged = (_lastContinuousLeft - req.left).abs() > epsilon;
    final rightChanged = (_lastContinuousRight - req.right).abs() > epsilon;
    final xChanged = req.triAxis &&
        (_lastContinuousX - (req.axisX ?? 0)).abs() > epsilon;
    final yChanged = req.triAxis &&
        (_lastContinuousY - (req.axisY ?? 0)).abs() > epsilon;
    final zChanged = req.triAxis &&
        (_lastContinuousZ - (req.axisZ ?? 0)).abs() > epsilon;
    if (!leftChanged &&
        !rightChanged &&
        !xChanged &&
        !yChanged &&
        !zChanged) {
      return;
    }

    final anyActive = req.left > 0.001 ||
        req.right > 0.001 ||
        (req.axisX ?? 0) > 0.001 ||
        (req.axisY ?? 0) > 0.001 ||
        (req.axisZ ?? 0) > 0.001;
    if (!anyActive) {
      if (_lastContinuousLeft <= 0.001 &&
          _lastContinuousRight <= 0.001 &&
          _lastContinuousX <= 0.001 &&
          _lastContinuousY <= 0.001 &&
          _lastContinuousZ <= 0.001) {
        return;
      }
    }

    _lastContinuousLeft = req.left;
    _lastContinuousRight = req.right;
    _lastContinuousX = req.axisX ?? 0;
    _lastContinuousY = req.axisY ?? 0;
    _lastContinuousZ = req.axisZ ?? 0;
    unawaited(_dispatchContinuous(req));
  }

  Future<void> _dispatchSpring(HapticForceRequest req) async {
    final devices = await _targetDevices();
    for (final id in devices) {
      final caps = await _capabilitiesFor(id);
      if (!caps.supportsForceFeedback) continue;
      await _platform.setForceEffect(
        deviceId: id,
        type: req.type,
        magnitude: req.magnitude * _deviceHapticGain(id),
        directionX: req.directionX,
        directionY: req.directionY,
      );
    }
  }

  Future<HapticCapabilities> _capabilitiesFor(String deviceId) async {
    final cached = _capabilitiesCache[deviceId];
    if (cached != null) return cached;
    final caps = await _platform.queryCapabilities(deviceId);
    _capabilitiesCache[deviceId] = caps;
    return caps;
  }

  Future<List<String>> _targetDevices({bool forceRefresh = false}) async {
    if (!forceRefresh && _cachedTargetDeviceIds != null) {
      return _cachedTargetDeviceIds!;
    }

    final manager = _gamepadManager;
    if (manager == null) return [];

    var list = manager.devices;
    if (list.isEmpty) {
      list = await manager.refreshDevices();
    }

    final rumbleIds = <String>[];
    for (final d in list) {
      final caps = await _capabilitiesFor(d.id);
      if (caps.supportsRumble) rumbleIds.add(d.id);
    }

    _cachedTargetDeviceIds = rumbleIds.isNotEmpty
        ? rumbleIds
        : list.where((d) => d.isGamepad).map((d) => d.id).toList();
    return _cachedTargetDeviceIds!;
  }

  Future<void> testRumble() async {
    await testRumbleBoth();
  }

  Future<bool> _playTestRumble({
    required double left,
    required double right,
    HapticPatternKind pattern = HapticPatternKind.heavyPulse,
    int durationMs = 500,
  }) async {
    if (_gamepadManager == null) {
      await init();
    }
    if (!_platformSupported) return false;
    invalidateDeviceCache();
    final devices = await _targetDevices(forceRefresh: true);
    if (devices.isEmpty) return false;

    var anyRumble = false;
    for (final id in devices) {
      final caps = await _capabilitiesFor(id);
      if (caps.supportsRumble) anyRumble = true;
    }
    if (!anyRumble) return false;

    _activePriority = null;
    for (final id in devices) {
      final gain = _deviceHapticGain(id);
      await _platform.playRumble(
        deviceId: id,
        left: _applyGain(left * _config.intensityGain, gain),
        right: _applyGain(right * _config.intensityGain, gain),
        durationMs: durationMs,
        pattern: pattern,
      );
    }
    return true;
  }

  Future<bool> testRumbleLeft() async {
    return _playTestRumble(left: 0.85, right: 0.06);
  }

  Future<bool> testRumbleRight() async {
    return _playTestRumble(left: 0.06, right: 0.85);
  }

  Future<bool> testRumbleBoth() async {
    return _playTestRumble(left: 0.8, right: 0.8);
  }

  Future<Map<String, HapticCapabilities>> queryAllCapabilities() async {
    final manager = _gamepadManager;
    if (manager == null) return {};

    var list = manager.devices;
    if (list.isEmpty) {
      list = await manager.refreshDevices();
    }

    final out = <String, HapticCapabilities>{};
    for (final d in list.where((e) => e.isGamepad)) {
      out[d.id] = await _capabilitiesFor(d.id);
    }
    return out;
  }
}
