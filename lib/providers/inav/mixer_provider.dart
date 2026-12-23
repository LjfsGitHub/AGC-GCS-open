import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../models/inav/inav_mixer_models.dart';
import '../../models/inav/inav_mixer_presets.dart';
import '../../models/inav/inav_output_mapping.dart';
import '../../models/inav/inav_outputs_models.dart';
import '../../providers/msp_provider.dart';
import '../../services/inav/inav_page_activity.dart';
import '../../services/inav/mixer_service.dart';
import '../../services/inav/output_mapping_service.dart';
import '../../services/inav/outputs_service.dart';
import '../../services/inav/pid_tuning_service.dart';
import '../../services/msp/msp_settings_service.dart';

class InavMixerProvider with ChangeNotifier {
  final MspProvider _msp;
  late final InavMixerService _service = InavMixerService(_msp.client);
  late final InavOutputMappingService _mappingService =
      InavOutputMappingService(_msp.client);
  late final MspSettingsService _settings = MspSettingsService(_msp.client);
  late final InavOutputsService _outputsService = InavOutputsService(_msp.client);
  late final InavPidTuningService _pidService = InavPidTuningService(_msp.client);

  bool _isLoading = false;
  bool _isSaving = false;
  String? _error;

  bool get isLoading => _isLoading;
  bool get isSaving => _isSaving;
  String? get error => _error;

  bool _dirty = false;
  bool get isDirty => _dirty;

  InavMixerConfigV2? _mixer;
  InavMixerConfigV2? get mixer => _mixer;

  // UI selection state
  int _selectedPlatformType = InavMixerPlatforms.multirotor;
  int get selectedPlatformType => _selectedPlatformType;

  int _selectedPresetId = 3; // Quad X default
  int get selectedPresetId => _selectedPresetId;

  int? _loadedPresetId;
  int? get loadedPresetId => _loadedPresetId;

  // Settings API values
  bool _motorDirectionInverted = false;
  bool get motorDirectionInverted => _motorDirectionInverted;

  bool _mixerControlProfileLinking = false;
  bool get mixerControlProfileLinking => _mixerControlProfileLinking;

  // Output mapping / timer output modes
  InavOutputMapping? _outputMapping;
  InavOutputMapping? get outputMapping => _outputMapping;

  Map<int, int> _timerOverrides = const {};
  Map<int, int> get timerOverrides => _timerOverrides;

  // Mixer rules (used-only, like INAV UI tables)
  List<InavMotorMixRule> _motorRules = const [];
  List<InavMotorMixRule> get motorRules => _motorRules;

  List<InavServoMixRule> _servoRules = const [];
  List<InavServoMixRule> get servoRules => _servoRules;

  /// 官方 `ServoMixerRuleCollection.getUsedServoIndexes()`
  /// （`js/servoMixerRuleCollection.js:121-129`）：去重 + 升序，只看 `rate != 0`
  /// 的规则（`ServoMixRule.isUsed()`，`js/servoMixRule.js:39-41`）。
  /// 输出映射表与 `outputs` 页的 `S<n>` 列都靠这份「被用到的舵机号」。
  List<int> get usedServoIndexes {
    final used = <int>{
      for (final r in _servoRules)
        if (r.rate != 0) r.target,
    };
    return used.toList()..sort();
  }

  /// 某个舵机号是否被混控规则实际启用（`isServoConfigured()`，
  /// `js/servoMixerRuleCollection.js:73-94`）。
  bool isServoConfigured(int servoId) =>
      _servoRules.any((r) => r.target == servoId && r.rate != 0);

  // Logic conditions
  List<InavLogicCondition> _logicConditions = const [];
  List<InavLogicCondition> get logicConditions => _logicConditions;

  /// 上次读取失败的逻辑条件槽位：保存时必须跳过，否则会用默认空条件覆盖固件里的真实配置。
  Set<int> _lcUnreadable = const {};

  /// 逻辑条件的实时值（`MSP2_INAV_LOGIC_CONDITIONS_STATUS`，每条一个 int32）。
  /// 官方 `tabs/mixer.js:1062` 以 350ms 周期刷新，弹窗状态列直接读它。
  List<int> _lcValues = const [];

  /// 单条逻辑条件的实时值；未读到时返回 null（状态列留空）。
  int? lcValueAt(int index) =>
      (index >= 0 && index < _lcValues.length) ? _lcValues[index] : null;

  Timer? _lcStatusTimer;
  bool _disposed = false;

  // ---- Motor wizard（官方 tabs/mixer.js:606-843）----
  // 状态机主体在弹窗 UI，provider 只负责「发 MSP_SET_MOTOR 脉冲」和映射落表，
  // 这样定时器和 MSP 队列的生命周期跟 provider 走，弹窗关闭也不会漏停电机。
  Timer? _wizardPulseTimer;
  DateTime? _wizardPulseStart;
  bool _wizardPulsing = false;
  int _wizardMotorIndex = -1;
  int _wizardMinCommand = 1000;
  int _wizardMaxThrottle = 2000;

  bool get isWizardPulsing => _wizardPulsing;
  int get wizardPulsingMotor => _wizardMotorIndex;

  /// 官方 `mixer.js:929-930`：向导显隐只看当前 preset 的 image 是否在
  /// `WIZARD_MOTOR_POSITIONS`（9 个机型）里，不再写死 Quad X。
  bool get isWizardSupported =>
      InavMixerWizard.isSupported(selectedPreset?.image);

  /// 当前 preset 的电机数 = 位置按钮个数（官方 `mixer.js:823 numMotors`）。
  int get wizardMotorCount =>
      InavMixerWizard.positionsFor(selectedPreset?.image).length;

  /// 当前页是否可见（`InavPageActivity`）。页面在 `IndexedStack` 里常驻，
  /// 不可见时不该继续向飞控发轮询。
  final InavPageActivity? activity;
  bool get _visible => activity == null || activity!.isActive('mixer');

  InavMixerProvider({required MspProvider mspProvider, this.activity})
      : _msp = mspProvider;

  List<InavMixerPreset> get availablePresets =>
      InavMixerPresets.byPlatform(_selectedPlatformType);

  InavMixerPreset? get selectedPreset =>
      InavMixerPresets.byId(_selectedPresetId);

  bool get isMultirotorLike =>
      _selectedPlatformType == InavMixerPlatforms.multirotor ||
      _selectedPlatformType == InavMixerPlatforms.tricopter;

  Future<void> load() async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      _msp.client.start();

      final mixer = await _service.readMixerConfigV2();
      // 固件会把「当前 profile + 下一个 profile」两套规则一起返回，必须截断，
      // 否则混控页会显示双份电机/舵机行（MAX_MIXER_PROFILE_COUNT 默认 2）。
      final motorRules = await _service.readMotorMixRules(
          maxCount: mixer.numberOfMotors);
      final servoRules = await _service.readServoMixRules(
          maxCount: mixer.numberOfServos * 2);

      InavOutputMapping? mapping;
      Map<int, int> timerOverrides = const {};
      // 两条命令各自容错：之前写在同一个 try 里，timer 读失败会把已经拿到的
      // 输出映射一起置 null，整块映射表显示「未读取」。
      try {
        mapping = await _mappingService.loadOutputMappingExt2();
      } catch (_) {
        mapping = null;
      }
      try {
        timerOverrides = await _mappingService.loadTimerOutputModes();
      } catch (_) {
        timerOverrides = const {};
      }

      List<InavLogicCondition> logic = const [];
      try {
        logic = await _service.readLogicConditions();
      } catch (_) {
        logic = const [];
      }

      // Settings API values are optional (firmware/settings may not expose them)
      bool motorDirInv = false;
      bool profileLink = false;
      try {
        final v = await _settings.getValueByName('motor_direction_inverted');
        motorDirInv = (v is num) ? (v.toInt() != 0) : (v == true);
      } catch (_) {}
      try {
        final v =
            await _settings.getValueByName('mixer_control_profile_linking');
        profileLink = (v is num) ? (v.toInt() != 0) : (v == true);
      } catch (_) {}

      _mixer = mixer;
      _motorRules = _cleanupMotorRules(motorRules);
      _servoRules = _cleanupServoRules(servoRules);
      _outputMapping = mapping;
      _timerOverrides = timerOverrides;
      _logicConditions = logic;
      _lcUnreadable = Set<int>.from(_service.failedLogicConditionIndices);

      _motorDirectionInverted = motorDirInv;
      _mixerControlProfileLinking = profileLink;

      _selectedPlatformType = mixer.platformType;
      if (!InavMixerPlatforms.list.any((e) => e.$1 == _selectedPlatformType)) {
        _selectedPlatformType = InavMixerPlatforms.multirotor;
      }

      _loadedPresetId =
          mixer.appliedMixerPreset >= 0 ? mixer.appliedMixerPreset : null;
      _selectedPresetId =
          _loadedPresetId ?? availablePresets.firstOrNull?.id ?? 3;

      _dirty = false;

      // 状态列数据：先读一拍，再交给 350ms 轮询（官方 `mixer.js:1062`）。
      try {
        _lcValues = await _service.readLogicConditionsStatus();
      } catch (_) {}
      _startLogicConditionStatusPolling();
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// 逻辑条件状态轮询（350ms）。
  ///
  /// 官方 `tabs/mixer.js:1062`：
  /// `interval.add('logic_conditions_pull', getLogicConditionsStatus, 350)`，
  /// 与编程页的 100ms（`programming.js:71`）不同，这里按官方 350ms。
  /// 队列积压时跳过一拍，避免把单队列链路堵死。
  void _startLogicConditionStatusPolling() {
    if (_disposed) return;
    _lcStatusTimer?.cancel();
    _lcStatusTimer =
        Timer.periodic(const Duration(milliseconds: 350), (_) async {
      if (_disposed || !_visible) return;
      if (_msp.client.pendingRequestCount > 8) return;
      try {
        final values = await _service.readLogicConditionsStatus();
        if (_disposed) return;
        _lcValues = values;
        notifyListeners();
      } catch (_) {}
    });
  }

  void stopPolling() {
    _lcStatusTimer?.cancel();
    _lcStatusTimer = null;
  }

  @override
  void dispose() {
    _disposed = true;
    stopPolling();
    cancelWizardPulse();
    super.dispose();
  }

  /// 供页面/单元测试注入数据，不连真机（对齐 `InavLedStripProvider.debugSeed`）。
  void debugSeed({
    required List<InavMotorMixRule> motorRules,
    required List<InavServoMixRule> servoRules,
    List<InavLogicCondition> logicConditions = const [],
    List<int> logicConditionValues = const [],
    InavMixerConfigV2? mixer,
    InavOutputMapping? outputMapping,
  }) {
    _motorRules = List<InavMotorMixRule>.of(motorRules);
    _servoRules = List<InavServoMixRule>.of(servoRules);
    _logicConditions = List<InavLogicCondition>.of(logicConditions);
    _lcValues = List<int>.of(logicConditionValues);
    if (mixer != null) {
      _mixer = mixer;
      _selectedPlatformType = mixer.platformType;
      _loadedPresetId = mixer.appliedMixerPreset >= 0 ? mixer.appliedMixerPreset : null;
      _selectedPresetId = _loadedPresetId ?? 3;
    }
    if (outputMapping != null) _outputMapping = outputMapping;
    _error = null;
    _dirty = false;
    _isLoading = false;
    notifyListeners();
  }

  // ---- UI state updates ----
  void setMotorDirectionInverted(bool v) {
    if (_motorDirectionInverted == v) return;
    _motorDirectionInverted = v;
    _dirty = true;
    notifyListeners();
  }

  void setMixerControlProfileLinking(bool v) {
    if (_mixerControlProfileLinking == v) return;
    _mixerControlProfileLinking = v;
    _dirty = true;
    notifyListeners();
  }

  /// 官方 `tabs/mixer.js:945-948`：平台不是 MULTIROTOR/TRICOPTER 时
  /// `FC.EZ_TUNE.enabled = 0; mspHelper.saveEzTune();`。
  static bool shouldClearEzTune(int platformType) =>
      platformType != InavMixerPlatforms.multirotor &&
      platformType != InavMixerPlatforms.tricopter;

  void selectPlatformType(int platformType) {
    if (_selectedPlatformType == platformType) return;
    _selectedPlatformType = platformType;
    final presets = availablePresets;
    if (presets.isNotEmpty) {
      _selectedPresetId = presets.first.id;
    }
    // Keep mixer config in sync (like INAV UI selector)
    final m = _mixer;
    if (m != null) {
      _mixer = InavMixerConfigV2(
        yawMotorDirection: m.yawMotorDirection,
        yawJumpPreventionLimit: m.yawJumpPreventionLimit,
        motorStopOnLow: m.motorStopOnLow,
        platformType: platformType,
        hasFlaps: m.hasFlaps,
        appliedMixerPreset: _selectedPresetId,
        numberOfMotors: m.numberOfMotors,
        numberOfServos: m.numberOfServos,
      );
    }
    _dirty = true;
    notifyListeners();

    // 切到固定翼/直升机/车/船时按官方立即清 EZ_TUNE（写 RAM，EEPROM 由
    // 后续 saveAndReboot 统一落盘，与官方 saveChainer 一致）。
    if (shouldClearEzTune(platformType)) {
      unawaited(disableEzTune());
    }
  }

  /// `mspHelper.saveEzTune()` 的对应实现：读回当前 EZ_TUNE，只把 enabled 置 0，
  /// 其余 10 个字段原样写回（`js/msp/MSPHelper.js:2337-2350` 的 crunch 载荷），
  /// 避免用全 0 覆盖用户的滤波/响应参数。
  Future<void> disableEzTune() async {
    try {
      final ez = await _pidService.readEzTune();
      if (!ez.enabled) return;
      await _pidService.writeEzTune(ez.copyWith(enabled: false));
    } catch (_) {
      // 老固件没有 EZ_TUNE MSP 时忽略，不能让切平台失败。
    }
  }

  void selectPresetId(int presetId) {
    if (_selectedPresetId == presetId) return;
    _selectedPresetId = presetId;

    final preset = selectedPreset;
    final m = _mixer;
    if (m != null) {
      _mixer = InavMixerConfigV2(
        yawMotorDirection: m.yawMotorDirection,
        yawJumpPreventionLimit: m.yawJumpPreventionLimit,
        motorStopOnLow: m.motorStopOnLow,
        platformType: m.platformType,
        hasFlaps: preset?.hasFlaps == true ? 1 : 0,
        appliedMixerPreset: presetId,
        numberOfMotors: m.numberOfMotors,
        numberOfServos: m.numberOfServos,
      );
    }

    _dirty = true;
    notifyListeners();
  }

  // ---- Preset actions ----

  void loadPresetRules() {
    final preset = selectedPreset;
    if (preset == null) return;

    _motorRules = List<InavMotorMixRule>.from(preset.motorMixer);
    _servoRules = List<InavServoMixRule>.from(preset.servoMixer);

    final m = _mixer;
    if (m != null) {
      _mixer = InavMixerConfigV2(
        yawMotorDirection: m.yawMotorDirection,
        yawJumpPreventionLimit: m.yawJumpPreventionLimit,
        motorStopOnLow: m.motorStopOnLow,
        platformType: preset.platformType,
        hasFlaps: preset.hasFlaps ? 1 : 0,
        appliedMixerPreset: preset.id,
        numberOfMotors: m.numberOfMotors,
        numberOfServos: m.numberOfServos,
      );
      _selectedPlatformType = preset.platformType;
      _selectedPresetId = preset.id;
      // 官方 `mixer.js:986-1000`：点「加载混控」后把 `loadedMixerPresetID`
      // 也置成当前预设，否则「混控未加载」提示与刷新按钮状态永远不消失。
      _loadedPresetId = preset.id;
    }

    _dirty = true;
    notifyListeners();
  }

  void refreshCurrentRules() {
    final loaded = _loadedPresetId;
    if (loaded == null) return;
    final preset = InavMixerPresets.byId(loaded);
    if (preset == null) return;
    _selectedPlatformType = preset.platformType;
    _selectedPresetId = preset.id;
    // do not touch rules; INAV refresh just reselects
    _dirty = false;
    notifyListeners();
  }

  /// 向导映射：`mapping[motorIndex] = 物理位置序号`。
  ///
  /// 官方 `tabs/mixer.js:823-838`：按 `currentMixerPreset.motorMixer.length`
  /// 遍历电机，第 i 个电机取 `motorMixer[motorPositions[i]]`。电机数随
  /// `WIZARD_MOTOR_POSITIONS[currentMixerPreset.image]` 变化（3/4/6/8）。
  void applyWizardMapping(List<int> mapping) {
    final preset = selectedPreset;
    if (preset == null || !InavMixerWizard.isSupported(preset.image)) return;
    final count = InavMixerWizard.positionsFor(preset.image).length;
    if (mapping.length != count) return;
    if (preset.motorMixer.length < count) return;

    final seen = <int>{};
    for (final v in mapping) {
      if (v < 0 || v >= count) return;
      if (!seen.add(v)) return;
    }

    _motorRules = [for (final position in mapping) preset.motorMixer[position]];
    _dirty = true;
    notifyListeners();
  }

  // ---- Motor wizard: MSP_SET_MOTOR 定位脉冲 ----

  /// 官方 `tabs/mixer.js:718-724`：该电机 ON 20ms / OFF 20ms / ON 20ms /
  /// OFF 20ms / ON 20ms / OFF 700ms，800ms 一周期，每 10ms 一拍。
  /// spin 值按 `mixer.js:719` 取 mincommand + 15% 油门行程。
  int get _wizardSpinValue =>
      _wizardMinCommand +
      ((0.15 * (_wizardMaxThrottle - _wizardMinCommand)).round());

  /// 单拍：给 8 路电机写值，只有当前定位电机是 spin，其余全 mincommand。
  Future<void> _sendWizardMotorFrame(bool on) async {
    final values = List<int>.filled(8, _wizardMinCommand);
    if (on && _wizardMotorIndex >= 0 && _wizardMotorIndex < 8) {
      values[_wizardMotorIndex] = _wizardSpinValue;
    }
    try {
      await _outputsService.setMotors8(values);
    } catch (_) {
      // 无串口 / 固件不支持 MSP_SET_MOTOR 时不影响向导继续走。
    }
  }

  /// 官方 `tabs/mixer.js:735-739 startMotorPulse`：先停所有电机，读油门行程
  /// （`FC.MISC.mincommand/maxthrottle`），立刻 ON 一拍，再起 10ms 周期。
  /// 必须由用户在弹窗里主动点「开始定位（会转动电机）」后才会调用。
  Future<void> startWizardPulse(int motorIndex) async {
    if (!isWizardSupported) return;
    final count = wizardMotorCount;
    if (motorIndex < 0 || motorIndex >= count) return;
    cancelWizardPulse();

    try {
      final misc = await _outputsService.readMiscV2();
      _wizardMinCommand = misc.mincommand;
      _wizardMaxThrottle = misc.maxthrottle;
    } catch (_) {
      _wizardMinCommand = 1000;
      _wizardMaxThrottle = 2000;
    }

    _wizardMotorIndex = motorIndex;
    _wizardPulsing = true;
    _wizardPulseStart = DateTime.now();
    if (!_disposed) notifyListeners();

    await _sendWizardMotorFrame(true);
    if (_disposed) return;
    _wizardPulseTimer = Timer.periodic(const Duration(milliseconds: 10), (_) {
      final start = _wizardPulseStart;
      if (start == null || _disposed) return;
      final elapsed = DateTime.now().difference(start).inMilliseconds % 800;
      final on = elapsed < 20 ||
          (elapsed >= 40 && elapsed < 60) ||
          (elapsed >= 80 && elapsed < 100);
      // 不 await：单飞 MSP 队列本身保序，重复 tick 直接丢弃，避免堆积。
      _sendWizardMotorFrame(on);
    });
  }

  /// 向导期间的 DShot 蜂鸣开关。
  ///
  /// 官方 `mixer.js:800-812` 在开始定位前把 `dshot_beeper_enabled` 写 0，
  /// `:872-876` 结束时恢复 —— DShot 蜂鸣会跟着电机的 `MSP_SET_MOTOR` 帧响，
  /// 干扰「听哪颗电机在转」的判断。老固件没有这个 setting 就跳过。
  int? _dshotBeeperBefore;

  Future<void> enterWizardMode() async {
    try {
      final v = await _settings.getValueByName('dshot_beeper_enabled');
      final n = v is num ? v.toInt() : int.tryParse('$v');
      if (n == null) return;
      _dshotBeeperBefore = n;
      if (n != 0) await _settings.setValueByName('dshot_beeper_enabled', 0);
    } catch (_) {
      // 没有该 setting（非 DShot 固件）→ 无需处理。
    }
  }

  Future<void> exitWizardMode() async {
    final before = _dshotBeeperBefore;
    _dshotBeeperBefore = null;
    if (before == null || before == 0) return;
    try {
      await _settings.setValueByName('dshot_beeper_enabled', before);
    } catch (_) {}
  }

  /// 官方 `tabs/mixer.js:659-661 stopMotors`：先清 tick，再给 8 路全 mincommand。
  /// 弹窗关闭 / 取消 / 切下一个电机 / dispose 都会走这里，保证电机一定会停。
  void cancelWizardPulse() {
    _wizardPulseTimer?.cancel();
    _wizardPulseTimer = null;
    _wizardPulseStart = null;
    _wizardPulsing = false;
    _wizardMotorIndex = -1;
    _sendWizardMotorFrame(false);
    if (!_disposed) notifyListeners();
  }

  // ---- Timer override ----

  int overrideOf(int timerId) =>
      _timerOverrides[timerId] ?? InavOutputMapping.timerOutputModeAuto;

  void setOverride(int timerId, int mode) {
    final m = Map<int, int>.from(_timerOverrides);
    m[timerId] = mode;
    _timerOverrides = m;
    _dirty = true;
    notifyListeners();
  }

  // ---- Motor mixer table editing ----

  bool get canAddMotorRule {
    final max = _mixer?.numberOfMotors ?? 0;
    return max > 0 && _motorRules.length < max;
  }

  void addMotorRule() {
    if (!canAddMotorRule) return;
    final list = List<InavMotorMixRule>.from(_motorRules)
      ..add(const InavMotorMixRule(
          throttle: 1.0, roll: 0.0, pitch: 0.0, yaw: 0.0));
    _motorRules = list;
    _dirty = true;
    notifyListeners();
  }

  void deleteMotorRule(int index) {
    if (index < 0 || index >= _motorRules.length) return;
    final list = List<InavMotorMixRule>.from(_motorRules);
    list.removeAt(index);
    _motorRules = list;
    _dirty = true;
    notifyListeners();
  }

  void updateMotorRule(int index, InavMotorMixRule rule) {
    if (index < 0 || index >= _motorRules.length) return;
    final list = List<InavMotorMixRule>.from(_motorRules);
    list[index] = rule;
    _motorRules = list;
    _dirty = true;
    notifyListeners();
  }

  // ---- Servo mixer table editing ----

  bool get canAddServoRule {
    // INAV: hasFreeSlots() based on servoCount*2
    final max = (_mixer?.numberOfServos ?? 0) * 2;
    return max > 0 && _servoRules.length < max;
  }

  int _nextServoTarget() {
    var next = 0;
    for (final r in _servoRules) {
      if (r.target >= next) next = r.target + 1;
    }
    return next;
  }

  void addServoRule() {
    if (!canAddServoRule) return;
    final list = List<InavServoMixRule>.from(_servoRules)
      ..add(InavServoMixRule(
          target: _nextServoTarget(),
          input: 0,
          rate: 100,
          speed: 0,
          conditionId: -1));
    _servoRules = list;
    _dirty = true;
    notifyListeners();
  }

  void deleteServoRule(int index) {
    if (index < 0 || index >= _servoRules.length) return;
    final list = List<InavServoMixRule>.from(_servoRules);
    list.removeAt(index);
    _servoRules = list;
    _dirty = true;
    notifyListeners();
  }

  void updateServoRule(int index, InavServoMixRule rule) {
    if (index < 0 || index >= _servoRules.length) return;
    final list = List<InavServoMixRule>.from(_servoRules);
    list[index] = rule;
    _servoRules = list;
    _dirty = true;
    notifyListeners();
  }

  // ---- Logic conditions editing ----

  void updateLogicCondition(int index, InavLogicCondition cond) {
    if (index < 0 || index >= _logicConditions.length) return;
    final list = List<InavLogicCondition>.from(_logicConditions);
    list[index] = cond;
    _logicConditions = list;
    _dirty = true;
    notifyListeners();
  }

  // ---- Save chain ----

  Future<void> saveAndReboot() async {
    final mixer = _mixer;
    if (mixer == null) return;

    _isSaving = true;
    _error = null;
    notifyListeners();

    try {
      // Align with INAV: inflate to expected counts before sending.
      final motorCount = math.max(0, mixer.numberOfMotors);
      final servoCount = math.max(0, mixer.numberOfServos);
      final servoRuleCount = servoCount * 2;

      final motorRulesInflated = _inflateMotorRules(_motorRules, motorCount);
      final servoRulesInflated =
          _inflateServoRules(_servoRules, servoRuleCount);

      // Mixer config uses selection (like INAV: preset change writes appliedMixerPreset)
      final cfg = InavMixerConfigV2(
        yawMotorDirection: mixer.yawMotorDirection,
        yawJumpPreventionLimit: mixer.yawJumpPreventionLimit,
        motorStopOnLow: mixer.motorStopOnLow,
        platformType: _selectedPlatformType,
        hasFlaps: (selectedPreset?.hasFlaps ?? false) ? 1 : 0,
        appliedMixerPreset: _selectedPresetId,
        numberOfMotors: mixer.numberOfMotors,
        numberOfServos: mixer.numberOfServos,
      );

      await _service.writeMixerConfigV2(cfg);

      for (var i = 0; i < servoRulesInflated.length; i++) {
        await _service.writeServoMixRule(index: i, rule: servoRulesInflated[i]);
      }

      for (var i = 0; i < motorRulesInflated.length; i++) {
        await _service.writeMotorMixRule(index: i, rule: motorRulesInflated[i]);
      }

      final mapping = _outputMapping;
      if (mapping != null) {
        final usedTimers = mapping.getUsedTimerIds();
        for (final timerId in usedTimers) {
          final mode = overrideOf(timerId);
          await _mappingService.setTimerOutputMode(
              timerId: timerId, mode: mode);
        }
      }

      if (_logicConditions.isNotEmpty) {
        for (var i = 0; i < _logicConditions.length; i++) {
          // 跳过读取失败的槽位：本地是默认空条件，写回去等于清空用户配置。
          if (_lcUnreadable.contains(i)) continue;
          await _service.writeLogicCondition(
              index: i, condition: _logicConditions[i]);
        }
      }

      // Setting API writes (best-effort)
      try {
        await _settings.setValueByName(
            'motor_direction_inverted', _motorDirectionInverted ? 1 : 0);
      } catch (_) {}
      try {
        await _settings.setValueByName('mixer_control_profile_linking',
            _mixerControlProfileLinking ? 1 : 0);
      } catch (_) {}

      await _service.commitToEeprom();
      await _service.reboot();
      await _msp.reconnectAfterReboot();

      _loadedPresetId = _selectedPresetId;
      _dirty = false;
    } catch (e) {
      _error = e.toString();
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  /// INAV Logic Conditions overlay uses its own Save (no reboot).
  Future<void> saveLogicConditionsOnly() async {
    if (_logicConditions.isEmpty) return;
    _isSaving = true;
    _error = null;
    notifyListeners();
    try {
      _msp.client.start();
      for (var i = 0; i < _logicConditions.length; i++) {
        // 同上：读取失败的槽位不写回，避免把固件里的真实条件清成默认值。
        if (_lcUnreadable.contains(i)) continue;
        await _service.writeLogicCondition(
            index: i, condition: _logicConditions[i]);
      }
      await _service.commitToEeprom();
    } catch (e) {
      _error = e.toString();
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  // ---- Helpers ----

  static List<InavMotorMixRule> _cleanupMotorRules(
      List<InavMotorMixRule> rules) {
    return rules.where((r) => r.isUsed).toList(growable: false);
  }

  static List<InavServoMixRule> _cleanupServoRules(
      List<InavServoMixRule> rules) {
    return rules.where((r) => r.isUsed).toList(growable: false);
  }

  static List<InavMotorMixRule> _inflateMotorRules(
      List<InavMotorMixRule> used, int count) {
    final out = List<InavMotorMixRule>.from(used);
    while (out.length < count) {
      out.add(const InavMotorMixRule(
          throttle: 0.0, roll: 0.0, pitch: 0.0, yaw: 0.0));
    }
    if (out.length > count) out.removeRange(count, out.length);
    return out;
  }

  static List<InavServoMixRule> _inflateServoRules(
      List<InavServoMixRule> used, int count) {
    final out = List<InavServoMixRule>.from(used);
    while (out.length < count) {
      out.add(const InavServoMixRule(
          target: 0, input: 0, rate: 0, speed: 0, conditionId: -1));
    }
    if (out.length > count) out.removeRange(count, out.length);
    return out;
  }
}

extension<T> on List<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
