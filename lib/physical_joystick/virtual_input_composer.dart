import 'dart:math' as math;

import 'button_rc_state_tracker.dart';
import 'axis_math.dart';
import 'models/axis_button_mapping.dart';
import 'models/physical_input_device.dart';
import 'models/rc_function.dart';
import 'rc_pwm_util.dart';

/// 多设备轴合成器：将多个 HID 设备的轴/按钮合并为统一 RC 输出。
class VirtualInputComposer {
  VirtualInputComposer({PhysicalJoystickMappingConfig? config})
      : _config = config ?? PhysicalJoystickMappingConfig.defaults();

  PhysicalJoystickMappingConfig _config;
  double _throttleAccumulator = 0.0;

  PhysicalJoystickMappingConfig get config => _config;

  set config(PhysicalJoystickMappingConfig value) {
    _config = value;
    _throttleAccumulator = 0.0;
  }

  /// 根据 TX 模式重排四主通道（存储始终以 Mode2 语义，输出前 remap）。
  ComposedRcAxes compose(
    Map<String, DeviceInputState> deviceStates, {
    ButtonRcStateTracker? buttonRcTracker,
  }) {
    final raw = <RcFunction, double>{};
    for (final entry in _config.axisMappings.entries) {
      final mapping = entry.value;
      if (mapping == null) continue;
      final state = deviceStates[mapping.deviceId];
      if (state == null) continue;
      if (mapping.axisIndex < 0 || mapping.axisIndex >= state.axes.length) {
        continue;
      }
      final axisVal = state.axes[mapping.axisIndex];
      var cal = mapping.calibration;
      if (entry.key == RcFunction.throttle && _config.exponential > 0) {
        cal = cal.copyWith(
          expo: (_config.exponential + cal.expo).clamp(0.0, 1.0),
        );
      }
      raw[entry.key] = normalizeAxisRaw(axisVal, cal);
    }

    var roll = raw[RcFunction.roll] ?? 0.0;
    var pitch = raw[RcFunction.pitch] ?? 0.0;
    var yaw = raw[RcFunction.yaw] ?? 0.0;
    var throttle = raw[RcFunction.throttle] ?? 0.0;

    if (_config.circleCorrection) {
      final corrected = _applyCircleCorrection(roll, pitch, yaw);
      roll = corrected.$1;
      pitch = corrected.$2;
      yaw = corrected.$3;
    }

    if (_config.throttleCenterZero && _config.throttleAccumulator) {
      _throttleAccumulator += throttle * 0.04;
      _throttleAccumulator = _throttleAccumulator.clamp(-1.0, 1.0);
      throttle = _throttleAccumulator;
    }

    // 轴映射已按 RcFunction 绑定到物理轴，输出即 RC 通道值，无需再按 TX 模式重排。
    final aux = <int, double>{};
    for (final fn in rcAuxChannelsCh5to16) {
      final ch = rcFunctionToChannel(fn);
      if (ch > 0) {
        aux[ch] = raw[fn] ?? 0.0;
      }
    }

    final rcChannels = <int, int>{};

    for (final fn in rcAuxChannelsCh5to16) {
      final mapping = _config.axisMappings[fn];
      if (mapping == null) continue;
      final norm = raw[fn];
      if (norm == null) continue;
      final ch = rcFunctionToChannel(fn);
      if (ch >= kPhysicalButtonRcChannelMin && ch <= kPhysicalButtonRcChannelMax) {
        rcChannels[ch] = axisMappingToPwm(norm, mapping);
      }
    }

    var buttonMask = 0;
    for (var i = 0; i < _config.buttonMappings.length; i++) {
      final bm = _config.buttonMappings[i];
      final state = deviceStates[bm.deviceId];
      if (state == null) continue;
      if (bm.buttonIndex < 0 || bm.buttonIndex >= state.buttons.length) {
        continue;
      }
      final pressed = state.buttons[bm.buttonIndex] != 0;
      if (bm.kind == PhysicalButtonMappingKind.rcChannel) {
        final ch = bm.rcChannel.clamp(
          kPhysicalButtonRcChannelMin,
          kPhysicalButtonRcChannelMax,
        );
        rcChannels[ch] = buttonRcTracker != null
            ? buttonRcTracker.resolvePwm(
                mappingIndex: i,
                mapping: bm,
                pressed: pressed,
              )
            : (pressed ? bm.pwmPressed : bm.pwmReleased);
      }
      if (pressed) {
        buttonMask |= 1 << bm.buttonIndex.clamp(0, 15);
      }
    }

    return ComposedRcAxes(
      roll: roll,
      pitch: pitch,
      yaw: yaw,
      throttle: throttle,
      gimbalPitch: raw[RcFunction.gimbalPitch] ?? 0,
      gimbalYaw: raw[RcFunction.gimbalYaw] ?? 0,
      aux: aux,
      buttonMask: buttonMask,
      rcChannels: rcChannels,
    );
  }

  /// (roll, pitch, yaw) circle correction（对齐 QGC Joystick.cc）。
  (double, double, double) _applyCircleCorrection(
    double roll,
    double pitch,
    double yaw,
  ) {
    const lim = 0.785398; // π/4
    final rollL = roll.clamp(-lim, lim);
    final pitchL = pitch.clamp(-lim, lim);
    final yawL = yaw.clamp(-lim, lim);
    final mag = math.sqrt(rollL * rollL + pitchL * pitchL + yawL * yawL);
    if (mag < 1e-6) return (roll, pitch, yaw);
    final scale = lim / mag;
    return (rollL * scale, pitchL * scale, yawL * scale);
  }

  /// 检测映射冲突（同一 RC 功能被多个设备轴绑定）。
  List<String> findMappingConflicts() {
    final seen = <RcFunction, String>{};
    final conflicts = <String>[];
    for (final entry in _config.axisMappings.entries) {
      final m = entry.value;
      if (m == null) continue;
      final prev = seen[entry.key];
      if (prev != null) {
        conflicts.add('${entry.key.name}: $prev vs ${m.deviceId}');
      } else {
        seen[entry.key] = m.deviceId;
      }
    }
    return conflicts;
  }
}
