import 'dart:math' as math;

import '../../providers/vibration_provider.dart';
import '../playstation_profile.dart';
import 'haptic_config.dart';
import 'haptic_effect.dart';

/// 将 MAVLink VIBRATION (241) 映射为持续 rumble，带死区/曲线/EMA 平滑。
class TelemetryFfbMapper {
  double _smoothX = 0;
  double _smoothY = 0;
  double _smoothZ = 0;
  double _targetX = 0;
  double _targetY = 0;
  double _targetZ = 0;
  DateTime? _lastSampleAt;

  /// 收到新的 241 样本时调用。
  void ingestVibration(VibrationProvider provider) {
    if (!provider.hasData) return;
    final at = provider.lastUpdateAt;
    if (at == null || at == _lastSampleAt) return;
    _lastSampleAt = at;
    _targetX = provider.vibrationX ?? 0;
    _targetY = provider.vibrationY ?? 0;
    _targetZ = provider.vibrationZ ?? 0;
  }

  void reset() {
    _smoothX = 0;
    _smoothY = 0;
    _smoothZ = 0;
    _targetX = 0;
    _targetY = 0;
    _targetZ = 0;
    _lastSampleAt = null;
  }

  /// 固定频率 tick（~25Hz），在样本稀疏时仍平滑过渡。
  HapticContinuousRequest rumbleTick({
    required HapticConfig config,
    PlayStationProfileKind psKind = PlayStationProfileKind.generic,
  }) {
    _decayTargetsIfStale();

    final alpha = 1.0 - config.telemetrySmoothing.clamp(0.0, 0.99);
    _smoothX = _lerp(_smoothX, _targetX, alpha);
    _smoothY = _lerp(_smoothY, _targetY, alpha);
    _smoothZ = _lerp(_smoothZ, _targetZ, alpha);

    final cap = config.continuousRumbleCap;
    final ix = _axisIntensity(_smoothX, config, psKind).clamp(0.0, cap);
    final iy = _axisIntensity(_smoothY, config, psKind).clamp(0.0, cap);
    final iz = _axisIntensity(_smoothZ, config, psKind).clamp(0.0, cap);

    if (config.telemetryTriAxisMapping) {
      // X→左马达、Y→右马达、Z→第三马达或叠加到双马达
      return HapticContinuousRequest(
        left: ix,
        right: iy,
        axisX: ix,
        axisY: iy,
        axisZ: iz,
        triAxis: true,
      );
    }

    // 兼容模式：左≈X/Y 合成，右≈Z
    final left = ((ix + iy) * 0.5).clamp(0.0, cap);
    final right = iz.clamp(0.0, cap);
    return HapticContinuousRequest(left: left, right: right);
  }

  /// 当前合成峰值（0–90 量纲），供 clipping 告警判定。
  double currentPeak({required HapticConfig config}) {
    return math.max(
      _smoothX,
      math.max(_smoothY, _smoothZ),
    );
  }

  HapticForceRequest? springFromAttitude({
    required double rollRad,
    required double pitchRad,
    required HapticConfig config,
  }) {
    if (!config.attitudeSpringEnabled) return null;
    final gain = config.intensityGain * 5000;
    return HapticForceRequest(
      type: ForceEffectType.spring,
      magnitude: gain,
      directionX: rollRad.clamp(-1.0, 1.0),
      directionY: pitchRad.clamp(-1.0, 1.0),
    );
  }

  bool clippingSpike({
    required VibrationProvider provider,
    required int prevClipSum,
    required HapticConfig config,
  }) {
    final sum =
        provider.clipping0 + provider.clipping1 + provider.clipping2;
    if (sum <= prevClipSum) return false;
    final peak = math.max(
      provider.vibrationX ?? 0,
      math.max(provider.vibrationY ?? 0, provider.vibrationZ ?? 0),
    );
    return peak > config.telemetryDeadband;
  }

  void _decayTargetsIfStale() {
    final at = _lastSampleAt;
    if (at == null) return;
    if (DateTime.now().difference(at) > const Duration(seconds: 2)) {
      _targetX = 0;
      _targetY = 0;
      _targetZ = 0;
    }
  }

  double _axisIntensity(
    double axisValue,
    HapticConfig config,
    PlayStationProfileKind psKind,
  ) {
    final deadband = config.telemetryDeadband;
    final maxExpected = config.telemetryMaxMagnitude;
    if (axisValue <= deadband || maxExpected <= deadband) return 0;

    final normalized =
        ((axisValue - deadband) / (maxExpected - deadband)).clamp(0.0, 1.0);
    final curved = PlayStationProfile.shapingCurve(
      math.sqrt(normalized),
      psKind,
    );
    final scaled = curved * config.intensityGain;
    final minFeel = PlayStationProfile.minFeelForProfile(psKind);
    return math.max(scaled, minFeel * config.intensityGain);
  }

  double _lerp(double from, double to, double t) => from + (to - from) * t;
}
