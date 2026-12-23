import 'package:flutter/foundation.dart';

/// 虚拟摇杆当前输出的 PWM 预览（CH1–CH16，1000–2000）。
/// 校准页等依赖飞控 RC_CHANNELS 回传的场景，用本地预览消除「等几秒才动」的体感延迟。
class VirtualJoystickRcPreview {
  VirtualJoystickRcPreview._();

  static final VirtualJoystickRcPreview instance = VirtualJoystickRcPreview._();

  final ValueNotifier<DateTime?> _lastUpdate = ValueNotifier(null);
  List<int> _channels = const [];

  ValueListenable<DateTime?> get lastUpdate => _lastUpdate;

  void update(List<int> channelsPwm) {
    if (channelsPwm.isEmpty) return;
    _channels = List<int>.from(channelsPwm);
    _lastUpdate.value = DateTime.now();
  }

  void clear() {
    _channels = const [];
    _lastUpdate.value = null;
  }

  bool get isActive {
    final t = _lastUpdate.value;
    if (t == null || _channels.isEmpty) return false;
    return DateTime.now().difference(t) < const Duration(milliseconds: 600);
  }

  /// 将本地预览覆盖到遥测 RC 通道（仅覆盖有效 PWM 值）。
  List<int> mergeWithTelemetry(List<int> telemetryRc) {
    if (!isActive) return telemetryRc;
    final preview = _channels;
    final len = telemetryRc.length >= preview.length
        ? telemetryRc.length
        : (preview.length > telemetryRc.length ? preview.length : telemetryRc.length);
    final out = len <= telemetryRc.length
        ? List<int>.from(telemetryRc)
        : [...telemetryRc, ...List.filled(len - telemetryRc.length, 1500)];
    for (var i = 0; i < preview.length && i < out.length; i++) {
      final v = preview[i];
      if (v >= 800 && v <= 2200) {
        out[i] = v;
      }
    }
    return out;
  }
}
