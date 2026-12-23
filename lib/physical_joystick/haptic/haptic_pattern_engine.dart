import '../playstation_profile.dart';
import 'haptic_effect.dart';

/// 将 MAVLink 事件映射为震动请求。
class HapticPatternEngine {
  HapticRumbleRequest? alertFromStatustext({
    required int severity,
    required double gain,
    PlayStationProfileKind psKind = PlayStationProfileKind.generic,
  }) {
    final ps = PlayStationProfile.isPlayStation(psKind);
    if (severity <= 1) {
      return HapticRumbleRequest(
        priority: HapticPriority.emergencyAlert,
        left: 1.0 * gain,
        right: (ps ? 0.55 : 1.0) * gain,
        durationMs: ps ? 520 : 600,
        pattern: HapticPatternKind.tripleHeavy,
      );
    }
    if (severity <= 4) {
      return HapticRumbleRequest(
        priority: HapticPriority.emergencyAlert,
        left: 0.6 * gain,
        right: (ps ? 0.35 : 0.6) * gain,
        durationMs: 200,
        pattern: HapticPatternKind.mediumPulse,
      );
    }
    return null;
  }

  HapticRumbleRequest rcLoss({
    required double gain,
    PlayStationProfileKind psKind = PlayStationProfileKind.generic,
  }) {
    final ps = PlayStationProfile.isPlayStation(psKind);
    return HapticRumbleRequest(
      priority: HapticPriority.safetyEvent,
      left: 0.9 * gain,
      right: ps ? 0.0 : 0.9 * gain,
      durationMs: 0,
      pattern: HapticPatternKind.continuousStrong,
    );
  }

  HapticRumbleRequest lowVoltage({
    required double gain,
    PlayStationProfileKind psKind = PlayStationProfileKind.generic,
  }) {
    return HapticRumbleRequest(
      priority: HapticPriority.safetyEvent,
      left: 0.5 * gain,
      right: 0.5 * gain,
      durationMs: 150,
      pattern: HapticPatternKind.periodicMedium,
    );
  }

  HapticRumbleRequest armed({
    required double gain,
    PlayStationProfileKind psKind = PlayStationProfileKind.generic,
  }) {
    final ps = PlayStationProfile.isPlayStation(psKind);
    return HapticRumbleRequest(
      priority: HapticPriority.statusHint,
      left: ps ? 0.08 * gain : 0.25 * gain,
      right: 0.25 * gain,
      durationMs: 100,
      pattern: HapticPatternKind.lightPulse,
    );
  }

  HapticRumbleRequest disarmed({
    required double gain,
    PlayStationProfileKind psKind = PlayStationProfileKind.generic,
  }) {
    final ps = PlayStationProfile.isPlayStation(psKind);
    return HapticRumbleRequest(
      priority: HapticPriority.statusHint,
      left: ps ? 0.05 * gain : 0.3 * gain,
      right: 0.3 * gain,
      durationMs: 200,
      pattern: HapticPatternKind.doubleLight,
    );
  }

  HapticRumbleRequest flyModeChanged({
    required double gain,
    PlayStationProfileKind psKind = PlayStationProfileKind.generic,
  }) {
    final ps = PlayStationProfile.isPlayStation(psKind);
    return HapticRumbleRequest(
      priority: HapticPriority.statusHint,
      left: ps ? 0.05 * gain : 0.2 * gain,
      right: 0.2 * gain,
      durationMs: 80,
      pattern: HapticPatternKind.lightPulse,
    );
  }

  HapticRumbleRequest clippingSpike({
    required double gain,
    PlayStationProfileKind psKind = PlayStationProfileKind.generic,
  }) {
    return HapticRumbleRequest(
      priority: HapticPriority.safetyEvent,
      left: 0.7 * gain,
      right: 0.7 * gain,
      durationMs: 250,
      pattern: HapticPatternKind.heavyPulse,
    );
  }

  bool isRcLossAlert(String text, String source) {
    if (source != 'SYSTEM') return false;
    final t = text.toLowerCase();
    return t.contains('rc') &&
        (t.contains('丢失') ||
            t.contains('loss') ||
            t.contains('failsafe') ||
            t.contains('失控'));
  }
}
