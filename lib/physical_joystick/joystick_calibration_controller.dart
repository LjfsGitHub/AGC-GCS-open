import 'models/axis_button_mapping.dart';
import 'models/physical_input_device.dart';
import 'models/rc_function.dart';
import '../utils/app_text.dart';

/// QGC [JoystickConfigController] 风格校准向导（适配多设备轴映射）。
class JoystickCalibrationController {
  JoystickCalibrationController({
    required this.localeIsZh,
    this.enableExtensions = false,
  });

  final bool localeIsZh;
  bool enableExtensions;

  static const _moveDelta = 0.12;
  static const _settleMs = 800;
  static const _calCenter = 0.0;

  int _step = -1;
  String _status = '';
  Map<RcFunction, List<double>> _savedAxis = {};
  int? _detectAxis;
  String? _detectDeviceId;
  double _detectValue = 0;
  bool _settleStarted = false;
  DateTime? _settleStart;

  bool get isIdle => _step < 0;
  bool get isCalibrating => _step >= 0;
  int get step => _step;
  String get statusText => _status;

  bool get nextEnabled {
    if (_step < 0) return true;
    final s = _steps[_step];
    return s.manualNext;
  }

  bool get skipEnabled {
    if (_step < 0 || _step >= _steps.length) return false;
    return _steps[_step].skippable;
  }

  void reset() {
    _step = -1;
    _status = '';
    _savedAxis.clear();
    _resetDetect();
  }

  void start({required int mappedPrimaryCount}) {
    if (mappedPrimaryCount < 4) {
      _status = localeIsZh
          ? AppText.ui('请先在「轴映射」中配置横滚/俯仰/偏航/油门四个主通道。')
          : 'Map roll, pitch, yaw and throttle on the Axes tab first.';
      return;
    }
    _step = 0;
    _savedAxis.clear();
    _resetDetect();
    _status = _steps[0].instruction;
  }

  void cancel() => reset();

  void skip() {
    if (!skipEnabled) return;
    _advance();
  }

  PhysicalJoystickMappingConfig? next({
    required PhysicalJoystickMappingConfig config,
    required Map<String, DeviceInputState> states,
  }) {
    if (_step < 0) {
      start(
        mappedPrimaryCount: rcPrimaryFour
            .where((f) => config.axisMappings[f] != null)
            .length,
      );
      return null;
    }
    if (_step == 0) {
      return _saveAllCenters(config, states);
    }
    if (_steps[_step].manualNext) {
      _advance();
    }
    return null;
  }

  /// 若校准步骤更新了映射则返回新配置。
  PhysicalJoystickMappingConfig? consumeMappingUpdate() {
    final u = _pendingUpdate;
    _pendingUpdate = null;
    return u;
  }

  PhysicalJoystickMappingConfig? _pendingUpdate;

  void _setPending(PhysicalJoystickMappingConfig? c) {
    if (c != null) _pendingUpdate = c;
  }

  /// 轮询设备状态，驱动自动步骤（对齐 QGC _axisValueChanged）。
  PhysicalJoystickMappingConfig? tick({
    required PhysicalJoystickMappingConfig config,
    required Map<String, DeviceInputState> states,
    required bool deadbandEnabled,
  }) {
    if (_step < 0 || _step >= _steps.length) return null;

    if (_step == 0 && deadbandEnabled) {
      var cfg = config;
      for (final fn in rcPrimaryFour) {
        final m = cfg.axisMappings[fn];
        if (m == null) continue;
        final raw = _readRaw(states, m.deviceId, m.axisIndex);
        if (raw == null) continue;
        final db = m.calibration.deadband;
        final absRaw = raw.abs();
        if (absRaw * 1.1 > db) {
          cfg = _updateMapping(
            cfg,
            fn,
            m.copyWith(
              calibration: m.calibration.copyWith(
                deadband: (absRaw * 1.1).round().clamp(0, 32767),
              ),
            ),
          );
        }
      }
      if (cfg != config) {
        _setPending(cfg);
        return cfg;
      }
      return null;
    }
    if (_step == 0) return null;

    final stepDef = _steps[_step];
    if (stepDef.function == null) return null;

    final fn = stepDef.function!;
    final mapping = config.axisMappings[fn];
    if (mapping == null) return null;

    final raw = _readRaw(states, mapping.deviceId, mapping.axisIndex);
    if (raw == null) return null;

    switch (stepDef.phase) {
      case _CalPhase.centerWait:
        return null;
      case _CalPhase.stickDetect:
        final u = _handleStickDetect(config, fn, mapping, raw);
        _setPending(u);
        return u;
      case _CalPhase.stickMin:
        final u2 = _handleStickMin(config, fn, mapping, raw);
        _setPending(u2);
        return u2;
      case _CalPhase.saveCenters:
        return null;
    }
  }

  PhysicalJoystickMappingConfig? _saveAllCenters(
    PhysicalJoystickMappingConfig config,
    Map<String, DeviceInputState> states,
  ) {
    var next = config;
    for (final fn in rcPrimaryFour) {
      final m = next.axisMappings[fn];
      if (m == null) continue;
      final raw = _readRaw(states, m.deviceId, m.axisIndex);
      if (raw == null) continue;
      final cal = m.calibration.copyWith(center: raw.round());
      next = _updateMapping(next, fn, m.copyWith(calibration: cal));
    }
    _advance();
    return next;
  }

  PhysicalJoystickMappingConfig? _handleStickDetect(
    PhysicalJoystickMappingConfig config,
    RcFunction fn,
    AxisSourceMapping mapping,
    double raw,
  ) {
    final saved = _savedAxis[fn];
    final base = saved != null && saved.isNotEmpty ? saved.first : _calCenter;

    if (_detectAxis == null) {
      if ((raw - base).abs() > _moveDelta * 32767) {
        _detectAxis = mapping.axisIndex;
        _detectDeviceId = mapping.deviceId;
        _detectValue = raw;
        _settleStarted = false;
      }
      return null;
    }

    if (_detectDeviceId != mapping.deviceId || _detectAxis != mapping.axisIndex) {
      return null;
    }

    if (!_stickSettled(raw)) return null;

    final reversed = raw < base;
    var cal = mapping.calibration;
    if (reversed) {
      cal = cal.copyWith(min: raw.round(), reversed: true);
    } else {
      cal = cal.copyWith(max: raw.round(), reversed: false);
    }
    _resetDetect();
    _advance();
    return _updateMapping(config, fn, mapping.copyWith(calibration: cal));
  }

  PhysicalJoystickMappingConfig? _handleStickMin(
    PhysicalJoystickMappingConfig config,
    RcFunction fn,
    AxisSourceMapping mapping,
    double raw,
  ) {
    if (_detectAxis == null) {
      final cal = mapping.calibration;
      final threshold = _calCenter + (cal.reversed ? _moveDelta : -_moveDelta) * 32767;
      final triggered = cal.reversed ? raw > threshold : raw < threshold;
      if (triggered) {
        _detectAxis = mapping.axisIndex;
        _detectDeviceId = mapping.deviceId;
        _detectValue = raw;
        _settleStarted = false;
      }
      return null;
    }

    if (_detectDeviceId != mapping.deviceId || _detectAxis != mapping.axisIndex) {
      return null;
    }

    if (!_stickSettled(raw)) return null;

    var cal = mapping.calibration;
    if (cal.reversed) {
      cal = cal.copyWith(max: raw.round());
    } else {
      cal = cal.copyWith(min: raw.round());
    }
    _resetDetect();
    _advance();
    return _updateMapping(config, fn, mapping.copyWith(calibration: cal));
  }

  bool _stickSettled(double value) {
    if ((value - _detectValue).abs() > _moveDelta * 32767) {
      _detectValue = value;
      _settleStarted = false;
      return false;
    }
    if (!_settleStarted) {
      _settleStarted = true;
      _settleStart = DateTime.now();
      return false;
    }
    final elapsed = DateTime.now().difference(_settleStart!);
    return elapsed.inMilliseconds >= _settleMs;
  }

  void _advance() {
    _resetDetect();
    _step++;
    while (_step < _steps.length) {
      final s = _steps[_step];
      if (s.function == RcFunction.gimbalPitch ||
          s.function == RcFunction.gimbalYaw) {
        if (!enableExtensions) {
          _step++;
          continue;
        }
      }
      break;
    }
    if (_step >= _steps.length) {
      _step = -1;
      _status = localeIsZh ? '校准完成，已保存映射。' : 'Calibration complete.';
    } else {
      _status = _steps[_step].instruction;
      if (_steps[_step].phase == _CalPhase.stickDetect ||
          _steps[_step].phase == _CalPhase.stickMin) {
        final fn = _steps[_step].function;
        if (fn != null) _savedAxis[fn] = [_calCenter];
      }
    }
  }

  void _resetDetect() {
    _detectAxis = null;
    _detectDeviceId = null;
    _detectValue = 0;
    _settleStarted = false;
    _settleStart = null;
  }

  PhysicalJoystickMappingConfig _updateMapping(
    PhysicalJoystickMappingConfig config,
    RcFunction fn,
    AxisSourceMapping mapping,
  ) {
    final map = Map<RcFunction, AxisSourceMapping?>.from(config.axisMappings);
    map[fn] = mapping;
    return config.copyWith(axisMappings: map);
  }

  double? _readRaw(
    Map<String, DeviceInputState> states,
    String deviceId,
    int axisIndex,
  ) {
    final state = states[deviceId];
    if (state == null || axisIndex < 0 || axisIndex >= state.axes.length) {
      return null;
    }
    var v = state.axes[axisIndex];
    if (v.abs() <= 1.01) v *= 32767.0;
    return v;
  }

  List<_CalStepDef> get _steps => [
        _CalStepDef(
          instruction: localeIsZh
              ? AppText.ui('请将各摇杆回中（见示意图），然后点击「下一步」。')
              : 'Center all sticks as shown, then click Next.',
          phase: _CalPhase.centerWait,
          manualNext: true,
        ),
        _CalStepDef(
          function: RcFunction.throttle,
          instruction: localeIsZh
              ? AppText.ui('将油门推至最大并保持…')
              : 'Move throttle to maximum and hold…',
          phase: _CalPhase.stickDetect,
        ),
        _CalStepDef(
          function: RcFunction.throttle,
          instruction: localeIsZh
              ? AppText.ui('将油门推至最小并保持…')
              : 'Move throttle to minimum and hold…',
          phase: _CalPhase.stickMin,
        ),
        _CalStepDef(
          function: RcFunction.yaw,
          instruction: localeIsZh
              ? AppText.ui('将偏航推至右满并保持…')
              : 'Move yaw fully right and hold…',
          phase: _CalPhase.stickDetect,
        ),
        _CalStepDef(
          function: RcFunction.yaw,
          instruction: localeIsZh
              ? AppText.ui('将偏航推至左满并保持…')
              : 'Move yaw fully left and hold…',
          phase: _CalPhase.stickMin,
        ),
        _CalStepDef(
          function: RcFunction.roll,
          instruction: localeIsZh
              ? AppText.ui('将横滚推至右满并保持…')
              : 'Move roll fully right and hold…',
          phase: _CalPhase.stickDetect,
        ),
        _CalStepDef(
          function: RcFunction.roll,
          instruction: localeIsZh
              ? AppText.ui('将横滚推至左满并保持…')
              : 'Move roll fully left and hold…',
          phase: _CalPhase.stickMin,
        ),
        _CalStepDef(
          function: RcFunction.pitch,
          instruction: localeIsZh
              ? AppText.ui('将俯仰推至最大并保持…')
              : 'Move pitch to maximum and hold…',
          phase: _CalPhase.stickDetect,
        ),
        _CalStepDef(
          function: RcFunction.pitch,
          instruction: localeIsZh
              ? AppText.ui('将俯仰推至最小并保持…')
              : 'Move pitch to minimum and hold…',
          phase: _CalPhase.stickMin,
        ),
        _CalStepDef(
          function: RcFunction.pitch,
          instruction: localeIsZh
              ? AppText.ui('将俯仰回中…')
              : 'Allow pitch to return to center…',
          phase: _CalPhase.centerWait,
          manualNext: true,
          skippable: true,
        ),
        _CalStepDef(
          function: RcFunction.gimbalPitch,
          instruction: localeIsZh
              ? AppText.ui('将云台俯仰推至最大并保持…')
              : 'Move gimbal pitch up and hold…',
          phase: _CalPhase.stickDetect,
          skippable: true,
        ),
        _CalStepDef(
          function: RcFunction.gimbalPitch,
          instruction: localeIsZh
              ? AppText.ui('将云台俯仰推至最小并保持…')
              : 'Move gimbal pitch down and hold…',
          phase: _CalPhase.stickMin,
          skippable: true,
        ),
        _CalStepDef(
          function: RcFunction.gimbalYaw,
          instruction: localeIsZh
              ? AppText.ui('将云台偏航推至最大并保持…')
              : 'Move gimbal yaw up and hold…',
          phase: _CalPhase.stickDetect,
          skippable: true,
        ),
        _CalStepDef(
          function: RcFunction.gimbalYaw,
          instruction: localeIsZh
              ? AppText.ui('将云台偏航推至最小并保持…')
              : 'Move gimbal yaw down and hold…',
          phase: _CalPhase.stickMin,
          skippable: true,
        ),
        _CalStepDef(
          instruction: localeIsZh
              ? AppText.ui('所有设置已采集。点击「下一步」完成。')
              : 'All settings captured. Click Next to finish.',
          phase: _CalPhase.centerWait,
          manualNext: true,
        ),
      ];
}

enum _CalPhase { saveCenters, stickDetect, stickMin, centerWait }

class _CalStepDef {
  const _CalStepDef({
    required this.instruction,
    required this.phase,
    this.function,
    this.manualNext = false,
    this.skippable = false,
  });

  final String instruction;
  final _CalPhase phase;
  final RcFunction? function;
  final bool manualNext;
  final bool skippable;
}
