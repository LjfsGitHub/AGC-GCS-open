import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../models/inav/inav_output_mapping.dart';
import '../../models/inav/inav_mixer_models.dart';
import '../../models/inav/inav_outputs_models.dart';
import '../../models/inav/inav_setup_models.dart';
import '../../providers/msp_provider.dart';
import '../../services/inav/inav_page_activity.dart';
import '../../services/inav/output_mapping_service.dart';
import '../../services/inav/outputs_service.dart';
import '../../services/inav/mixer_service.dart';
import '../../services/msp/msp_codes.dart';
import '../../services/msp/msp_settings_service.dart';
import '../../protocol/msp/msp_frame.dart';

class InavOutputsProvider with ChangeNotifier {
  final MspProvider _msp;
  late final InavOutputsService _service = InavOutputsService(_msp.client);
  late final InavMixerService _mixerService = InavMixerService(_msp.client);
  late final InavOutputMappingService _mappingService =
      InavOutputMappingService(_msp.client);
  late final MspSettingsService _settingsService =
      MspSettingsService(_msp.client);

  bool _isLoading = false;
  bool _isSaving = false;
  String? _error;

  bool get isLoading => _isLoading;
  bool get isSaving => _isSaving;
  String? get error => _error;

  // Loaded state
  InavMiscV2? _misc;
  InavMiscV2? get misc => _misc;

  int _features = 0;
  int get features => _features;

  Inav3dConfig? _cfg3d;
  Inav3dConfig? get cfg3d => _cfg3d;

  InavMixerConfigV2? _mixer;
  InavMixerConfigV2? get mixer => _mixer;

  List<InavMotorMixRule> _motorMixRules = const [];
  List<InavMotorMixRule> get motorMixRules => _motorMixRules;

  /// 舵机混控规则。`outputs.js:316` 用 `FC.SERVO_RULES.isServoConfigured(obj)`
  /// 过滤舵机配置表 —— 只有「被某条混控规则实际用到」的舵机才显示。
  /// 判定依据是 `ServoMixRule.isUsed()`（`js/servoMixRule.js:39-41`，即 rate != 0）。
  List<InavServoMixRule> _servoMixRules = const [];
  List<InavServoMixRule> get servoMixRules => _servoMixRules;

  /// 已配置（有非零 rate 混控规则指向）的舵机号集合。
  Set<int> get configuredServoIds => {
        for (final r in _servoMixRules)
          if (r.rate != 0) r.target,
      };

  List<InavServoConfigEntry> _servoConfig = const [];
  List<InavServoConfigEntry> get servoConfig => _servoConfig;

  // Output mapping / timer modes (used for servo output column and preview)
  Map<int, int> _timerOverrides = const {};
  Map<int, int> get timerOverrides => _timerOverrides;

  InavOutputMapping? _outputMapping;
  InavOutputMapping? get outputMapping => _outputMapping;

  // Real-time data
  List<int> _motorOutputs = const [];
  List<int> get motorOutputs => _motorOutputs;

  List<int> _servoOutputs = const [];
  List<int> get servoOutputs => _servoOutputs;

  InavAnalog? _analog;
  InavAnalog? get analog => _analog;

  double _accRms = 0.0;
  double get accRms => _accRms;

  bool _armed = false;
  bool get armed => _armed;

  bool _failsafe = false;
  bool get failsafe => _failsafe;

  bool _testMode = false;
  bool get testMode => _testMode;

  bool _allowTestMode = true;
  bool get allowTestMode => _allowTestMode;

  bool _feature3dEnabled = false;
  bool get feature3dEnabled => _feature3dEnabled;

  bool _featurePwmOutputEnabled = false;
  bool get featurePwmOutputEnabled => _featurePwmOutputEnabled;

  bool _motorDirectionInverted = false;
  bool get motorDirectionInverted => _motorDirectionInverted;

  // Advanced config fields via Setting API (fallback) or not supported
  dynamic _escProtocolValue;
  dynamic get escProtocolValue => _escProtocolValue;
  int? _escProtocolIndex;
  int? get escProtocolIndex => _escProtocolIndex;
  List<String> _escProtocolChoices = const [];
  List<String> get escProtocolChoices => _escProtocolChoices;

  dynamic _servoRateValue;
  dynamic get servoRateValue => _servoRateValue;
  int? _servoRateIndex;
  int? get servoRateIndex => _servoRateIndex;
  List<String> _servoRateChoices = const [];
  List<String> get servoRateChoices => _servoRateChoices;

  double? _throttleIdle;
  double? get throttleIdle => _throttleIdle;

  double? _throttleScale;
  double? get throttleScale => _throttleScale;

  int? _motorPoles;
  int? get motorPoles => _motorPoles;

  bool? _motorStopOnLowSetting;
  bool? get motorStopOnLowSetting => _motorStopOnLowSetting;

  // polling
  Timer? _fast25ms;
  bool _disposed = false;
  Timer? _fast100ms;
  Timer? _analog100ms;
  bool _pollingBusy = false;
  bool _accelBusy = false;
  bool _analogBusy = false;

  // RMS computation state (match INAV: 40 samples, offsets established once)
  final List<List<double>> _accSamples = [[], [], []];
  final List<double> _accOffset = [0, 0, 0];
  bool _accOffsetEstablished = false;
  static const int _accWindow = 40;

  // motor set debounce
  Timer? _motorSendDebounce;
  List<int>? _pendingMotorSet;

  // UI-local mutable values (servo table edit buffer)
  List<InavServoConfigEntry> _servoEdit = const [];
  List<InavServoConfigEntry> get servoEdit => _servoEdit;

  bool _liveMode = false;
  bool get liveMode => _liveMode;

  Timer? _liveUpdateDebounce;

  InavOutputsProvider({required MspProvider mspProvider, this.activity})
      : _msp = mspProvider;

  /// 页面可见性（见 [InavPageActivity]）：三条实时轮询不可见时全部跳拍。
  final InavPageActivity? activity;
  bool get _visible => activity == null || activity!.isActive('outputs');

  Future<void> load() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      _msp.client.start();

      // Load chain (aligned with INAV configurator outputs.js)
      _misc = await _service.readMiscV2();
      _features = await _service.readFeatures();
      _feature3dEnabled = _bitCheck(_features, 12);
      _featurePwmOutputEnabled = _bitCheck(_features, 28);
      _cfg3d = await _service.read3dConfig();

      // prime motor outputs
      _motorOutputs = await _service.readMotorOutputs();
      _servoOutputs = await _service.readServoOutputs();

      // motor mix rules (used for motor number overlay on quad_x preview)
      try {
        _motorMixRules = await _mixerService.readMotorMixRules();
      } catch (_) {
        _motorMixRules = const [];
      }

      // servo mix rules (used to filter the servo config table, outputs.js:316)
      try {
        _servoMixRules = await _mixerService.readServoMixRules();
      } catch (_) {
        _servoMixRules = const [];
      }

      // mixer config (for applied preset + motor/servo counts)
      try {
        _mixer = await _service.readMixerConfigV2();
      } catch (_) {
        _mixer = null;
      }

      // servo config
      try {
        _servoConfig = await _service.readServoConfig();
      } catch (_) {
        _servoConfig = const [];
      }
      _servoEdit = List<InavServoConfigEntry>.from(_servoConfig);

      // output mapping ext2 + timer modes —— 各自容错，避免 timer 失败把映射表一起清掉
      try {
        _outputMapping = await _mappingService.loadOutputMappingExt2();
      } catch (_) {
        _outputMapping = null;
      }
      try {
        _timerOverrides = await _mappingService.loadTimerOutputModes();
      } catch (_) {
        _timerOverrides = const {};
      }

      // RC/boxes state (armed/failsafe)
      await _refreshBoxes();

      // settings values (motor_direction_inverted + output settings fields)
      await _loadOutputsSettings();

      // allowTestMode: 3D enabled but config not supported check in reference; here assume supported when MSP_3D ok
      _allowTestMode = true;

      // auto-enable test mode if motors are already spinning (align with INAV configurator behavior)
      final motorsRunning = _areMotorsRunning();
      if (motorsRunning && !_armed && _allowTestMode) {
        _applyTestMode(true, notify: false);
      } else {
        // reset test mode to safe state
        _applyTestMode(false, notify: false);
      }
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void startPolling() {
    if (_disposed) return;
    stopPolling();
    // 100ms: accel sampling（原 25ms 导致约 40 次/秒重建，连接时界面卡顿）
    _fast25ms =
        Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (!_visible) return;
      _tickAccel();
    });
    // 150ms: motor->servo->boxes
    _fast100ms = Timer.periodic(const Duration(milliseconds: 150), (_) {
      if (!_visible) return;
      _tickRealtime();
    });
    // 200ms: analog
    _analog100ms = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (!_visible) return;
      _tickAnalog();
    });
  }

  void stopPolling() {
    _fast25ms?.cancel();
    _fast100ms?.cancel();
    _analog100ms?.cancel();
    _fast25ms = null;
    _fast100ms = null;
    _analog100ms = null;
    _motorSendDebounce?.cancel();
    _motorSendDebounce = null;
    _pendingMotorSet = null;
    _liveUpdateDebounce?.cancel();
    _liveUpdateDebounce = null;
  }

  // Output mapping entries cache (for servo output column)
  List<InavOutputMappingEntry> get outputMappingEntries =>
      _outputMapping?.entries ?? const [];

  bool _bitCheck(int flags, int bit) => ((flags >> bit) & 1) != 0;

  Future<void> _loadOutputsSettings() async {
    // motor_direction_inverted (bool/enum)
    try {
      final v =
          await _settingsService.getValueByName('motor_direction_inverted');
      _motorDirectionInverted = (v is num)
          ? (v.toInt() != 0)
          : (v?.toString() == '1' || v?.toString().toLowerCase() == 'true');
    } catch (_) {
      _motorDirectionInverted = false;
    }

    // ESC protocol and servo rate: use setting lookup if available (most accurate per firmware)
    await _loadLookupSetting('motor_pwm_protocol',
        onValue: (val, idx, choices) {
      _escProtocolValue = val;
      _escProtocolIndex = idx;
      _escProtocolChoices = choices;
    });
    await _loadLookupSetting('servo_pwm_rate', onValue: (val, idx, choices) {
      _servoRateValue = val;
      _servoRateIndex = idx;
      _servoRateChoices = choices;
    });
    // `servo_pwm_rate` 在固件里是普通整数 setting（settings.yaml，50..498），
    // **没有 lookup 表**，所以上面的 _loadLookupSetting 只会返回空 choices，
    // 界面就成了一个永远空着、且禁用的下拉框（官方 outputs.js:150 是固定候选 50/60/100/160/330，
    // 当前值不在表里就动态补一项）。
    if (_servoRateChoices.isEmpty) {
      const preset = [50, 60, 100, 160, 330];
      final cur = _servoRateValue;
      final curStr = cur == null ? null : cur.toString();
      final list = preset.map((e) => e.toString()).toList();
      if (curStr != null && !list.contains(curStr)) list.add(curStr);
      _servoRateChoices = list;
    }

    // Numbers
    try {
      final v = await _settingsService.getValueByName('throttle_idle');
      _throttleIdle =
          (v is num) ? v.toDouble() : double.tryParse(v?.toString() ?? '');
    } catch (_) {}
    try {
      final v = await _settingsService.getValueByName('throttle_scale');
      _throttleScale =
          (v is num) ? v.toDouble() : double.tryParse(v?.toString() ?? '');
    } catch (_) {}
    try {
      final v = await _settingsService.getValueByName('motor_poles');
      _motorPoles = (v is num) ? v.toInt() : int.tryParse(v?.toString() ?? '');
    } catch (_) {}
    try {
      final v = await _settingsService.getValueByName('motorstop_on_low');
      _motorStopOnLowSetting = (v is num)
          ? (v.toInt() != 0)
          : (v?.toString() == '1' || v?.toString().toLowerCase() == 'true');
    } catch (_) {}
  }

  Future<void> _loadLookupSetting(
    String name, {
    required void Function(
            dynamic val, int? indexIfLookup, List<String> choices)
        onValue,
  }) async {
    try {
      final info = await _settingsService.getSettingInfoByName(name);
      if (info == null) return;
      final raw = await _settingsService.getSettingValue(info);
      if (info.isLookup && raw is num) {
        final idx = raw.toInt();
        final label = (idx >= 0 && idx < (info.lookupValues?.length ?? 0))
            ? info.lookupValues![idx]
            : idx.toString();
        onValue(label, idx, info.lookupValues ?? const []);
        return;
      }
      onValue(raw, null, info.lookupValues ?? const []);
    } catch (_) {
      // ignore
    }
  }

  void setEscProtocol(dynamic value) {
    _escProtocolValue = value;
    notifyListeners();
  }

  void setServoRate(dynamic value) {
    // 下拉给回来的是字符串，但保存时 setSettingValue 会 `value as num`，
    // 所以这里必须存成数字。
    final n = int.tryParse(value?.toString() ?? '');
    _servoRateValue = n ?? value;
    notifyListeners();
  }

  void setThrottleIdle(double v) {
    _throttleIdle = v;
    notifyListeners();
  }

  void setThrottleScale(double v) {
    _throttleScale = v;
    notifyListeners();
  }

  void setMotorPoles(int v) {
    _motorPoles = v;
    notifyListeners();
  }

  void setMotorStopOnLow(bool v) {
    _motorStopOnLowSetting = v;
    notifyListeners();
  }

  Future<void> _tickRealtime() async {
    if (_pollingBusy) return;
    _pollingBusy = true;
    try {
      _msp.client.start();
      _motorOutputs = await _service.readMotorOutputs();
      _servoOutputs = await _service.readServoOutputs();
      await _refreshBoxes();
      // armed state change affects test mode availability
      if (_armed && _testMode) {
        _applyTestMode(false, notify: false);
      }
      notifyListeners();
    } catch (_) {
      // ignore periodic errors
    } finally {
      _pollingBusy = false;
    }
  }

  Future<void> _tickAnalog() async {
    if (_analogBusy) return;
    _analogBusy = true;
    try {
      _msp.client.start();
      _analog = await _service.readAnalog();
      notifyListeners();
    } catch (_) {
      // ignore
    } finally {
      _analogBusy = false;
    }
  }

  Future<void> _tickAccel() async {
    if (_accelBusy) return;
    _accelBusy = true;
    try {
      _msp.client.start();
      final acc = await _service.readAccelG();
      if (!_accOffsetEstablished) {
        _accOffset[0] = -acc[0];
        _accOffset[1] = -acc[1];
        _accOffset[2] = -acc[2];
        _accOffsetEstablished = true;
      }

      final ax = _accOffset[0] + acc[0];
      final ay = _accOffset[1] + acc[1];
      final az = _accOffset[2] + acc[2];

      _pushSample(0, ax);
      _pushSample(1, ay);
      _pushSample(2, az);

      var sum = 0.0;
      var count = 0;
      for (final ch in _accSamples) {
        for (final v in ch) {
          sum += v * v;
          count++;
        }
      }
      _accRms = count == 0 ? 0.0 : math.sqrt(sum / count);
      notifyListeners();
    } catch (_) {
      // ignore
    } finally {
      _accelBusy = false;
    }
  }

  void _pushSample(int axis, double v) {
    final list = _accSamples[axis];
    list.add(v);
    while (list.length > _accWindow) {
      list.removeAt(0);
    }
  }

  Future<void> _refreshBoxes() async {
    // Determine armed/failsafe from BOXIDS + ACTIVEBOXES.
    // In reference: FC.CONFIG.mode gets words from MSP_ACTIVEBOXES.
    // ARM permanentId = 0, FAILSAFE permanentId = 27. In MSP_BOXIDS list, each byte is permanentId.
    try {
      final boxIds = await _msp.client.request(
          code: MspCodes.mspBoxIds,
          version: MspProtocolVersion.v2,
          timeout: const Duration(milliseconds: 800),
          retries: 1);
      final ids = boxIds.payload;
      final words = await _service.readActiveBoxes();
      final armIndex = ids.indexOf(0);
      final failsafeIndex = ids.indexOf(27);
      _armed = armIndex >= 0 ? _isModeBitSet(words, armIndex) : false;
      _failsafe =
          failsafeIndex >= 0 ? _isModeBitSet(words, failsafeIndex) : false;
    } catch (_) {
      _armed = false;
      _failsafe = false;
    }
  }

  bool _isModeBitSet(List<int> words, int bitIndex) {
    final word = bitIndex ~/ 32;
    final bit = bitIndex % 32;
    if (word < 0 || word >= words.length) return false;
    return ((words[word] >> bit) & 1) != 0;
  }

  void setFeaturePwmOutputEnabled(bool enabled) {
    final before = _features;
    _features = _setBit(before, 28, enabled);
    _featurePwmOutputEnabled = enabled;
    notifyListeners();
  }

  void setFeatureReversibleMotors(bool enabled) {
    final before = _features;
    _features = _setBit(before, 12, enabled);
    _feature3dEnabled = enabled;
    notifyListeners();
  }

  int _setBit(int flags, int bit, bool enabled) {
    if (enabled) return flags | (1 << bit);
    return flags & ~(1 << bit);
  }

  void update3dConfig({int? deadbandLow, int? deadbandHigh, int? neutral}) {
    final cur = _cfg3d ??
        const Inav3dConfig(
            deadbandLow: 1425, deadbandHigh: 1575, neutral: 1500);
    _cfg3d = Inav3dConfig(
      deadbandLow: deadbandLow ?? cur.deadbandLow,
      deadbandHigh: deadbandHigh ?? cur.deadbandHigh,
      neutral: neutral ?? cur.neutral,
    );
    notifyListeners();
  }

  void setTestMode(bool enabled) {
    if (!_allowTestMode) return;
    if (_armed && enabled) return;
    _applyTestMode(enabled, notify: true);
  }

  void _applyTestMode(bool enabled, {required bool notify}) {
    _testMode = enabled;
    if (!enabled) {
      // reset motor sliders to safe baseline
      final base = _feature3dEnabled
          ? (_cfg3d?.neutral ?? 1500)
          : (_misc?.mincommand ?? 1000);
      _pendingMotorSet = null;
      _motorSendDebounce?.cancel();
      _motorSendDebounce = null;
      // also reset local motor outputs view if we have motors
      if (_motorOutputs.isNotEmpty) {
        _motorOutputs = List<int>.from(_motorOutputs);
        for (var i = 0; i < _motorOutputs.length; i++) {
          _motorOutputs[i] = base;
        }
      }
      // send zeros/neutral to FC once for safety
      _service.setMotors8(List<int>.filled(8, base));
    } else {
      // enable: do nothing; UI will drive via sliders
    }
    if (notify) notifyListeners();
  }

  bool _areMotorsRunning() {
    if (_motorOutputs.isEmpty) return false;
    final mincommand = _misc?.mincommand ?? 1000;
    if (!_feature3dEnabled) {
      for (final v in _motorOutputs) {
        if (v > mincommand) return true;
      }
      return false;
    }

    final low = _cfg3d?.deadbandLow ?? 1425;
    final high = _cfg3d?.deadbandHigh ?? 1575;
    for (final v in _motorOutputs) {
      if (v < low || v > high) return true;
    }
    return false;
  }

  void setMotorValue(int motorIndex, int value) {
    if (!_testMode || _armed) return;
    final baseMin = _misc?.mincommand ?? 1000;
    final baseMax = _misc?.maxthrottle ?? 2000;
    final v = value.clamp(baseMin, baseMax);
    final out = List<int>.from(_motorOutputs);
    if (motorIndex < 0 || motorIndex >= out.length) return;
    out[motorIndex] = v;
    _motorOutputs = out;
    notifyListeners();

    final toSend = List<int>.filled(
        8, _feature3dEnabled ? (_cfg3d?.neutral ?? 1500) : baseMin);
    for (var i = 0; i < math.min(8, out.length); i++) {
      toSend[i] = out[i];
    }
    _debounceSetMotors(toSend);
  }

  void setMotorMaster(int value) {
    if (!_testMode || _armed) return;
    final baseMin = _misc?.mincommand ?? 1000;
    final baseMax = _misc?.maxthrottle ?? 2000;
    final v = value.clamp(baseMin, baseMax);
    final out = List<int>.from(_motorOutputs);
    for (var i = 0; i < out.length; i++) {
      out[i] = v;
    }
    _motorOutputs = out;
    notifyListeners();

    final toSend = List<int>.filled(8, v);
    _debounceSetMotors(toSend);
  }

  void _debounceSetMotors(List<int> values8) {
    _pendingMotorSet = values8;
    _motorSendDebounce?.cancel();
    _motorSendDebounce = Timer(const Duration(milliseconds: 100), () async {
      final data = _pendingMotorSet;
      if (data == null) return;
      _pendingMotorSet = null;
      try {
        await _service.setMotors8(data);
      } catch (_) {}
    });
  }

  void setLiveMode(bool enabled) {
    _liveMode = enabled;
    notifyListeners();
  }

  /// 供页面/单元测试注入数据，不连真机（对齐 `InavLedStripProvider.debugSeed`）。
  void debugSeed({
    List<InavServoConfigEntry> servoConfig = const [],
    List<InavServoMixRule> servoMixRules = const [],
    InavOutputMapping? outputMapping,
    List<int> motorOutputs = const [],
    InavMixerConfigV2? mixer,
  }) {
    _servoConfig = List<InavServoConfigEntry>.of(servoConfig);
    _servoEdit = List<InavServoConfigEntry>.of(servoConfig);
    _servoMixRules = List<InavServoMixRule>.of(servoMixRules);
    if (motorOutputs.isNotEmpty) {
      _motorOutputs = List<int>.of(motorOutputs);
    }
    if (mixer != null) _mixer = mixer;
    if (outputMapping != null) _outputMapping = outputMapping;
    _error = null;
    _isLoading = false;
    notifyListeners();
  }

  void updateServoEntry(int index, InavServoConfigEntry entry) {
    if (index < 0 || index >= _servoEdit.length) return;
    final list = List<InavServoConfigEntry>.from(_servoEdit);
    list[index] = entry;
    _servoEdit = list;
    notifyListeners();

    if (_liveMode) {
      _liveUpdateDebounce?.cancel();
      _liveUpdateDebounce = Timer(const Duration(milliseconds: 10), () {
        updateToFc(reboot: false);
      });
    }
  }

  Future<void> updateToFc({required bool reboot}) async {
    if (_isSaving) return;
    _isSaving = true;
    _error = null;
    notifyListeners();

    // Stop test mode for safety during write
    if (_testMode) _applyTestMode(false, notify: false);

    try {
      _msp.client.start();

      // 0) setting API values used by Outputs UI
      // (align with INAV Settings.saveInputs() behavior)
      if (_escProtocolValue != null) {
        await _settingsService.setValueByName(
            'motor_pwm_protocol', _escProtocolValue);
      }
      if (_servoRateValue != null) {
        await _settingsService.setValueByName(
            'servo_pwm_rate', _servoRateValue);
      }
      if (_throttleIdle != null) {
        await _settingsService.setValueByName('throttle_idle', _throttleIdle);
      }
      if (_throttleScale != null) {
        await _settingsService.setValueByName('throttle_scale', _throttleScale);
      }
      if (_motorPoles != null) {
        await _settingsService.setValueByName('motor_poles', _motorPoles);
      }
      if (_motorStopOnLowSetting != null) {
        await _settingsService.setValueByName(
            'motorstop_on_low', _motorStopOnLowSetting! ? 1 : 0);
      }

      // 1) features (bit 28 / bit 12)
      await _service.writeFeatures(_features);

      // 2) 3D config
      if (_cfg3d != null) {
        await _service.write3dConfig(_cfg3d!);
      }

      // 3) servo config: send one by one like INAV chainer
      for (var i = 0; i < _servoEdit.length; i++) {
        await _service.writeServoConfigEntry(index: i, entry: _servoEdit[i]);
      }

      // 4) commit + optional reboot
      await _service.commit();
      if (reboot) {
        await _service.reboot();
        await _msp.reconnectAfterReboot();
      }
    } catch (e) {
      _error = e.toString();
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    stopPolling();
    super.dispose();
  }
}
