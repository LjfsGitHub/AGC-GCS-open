import 'package:flutter/foundation.dart';

import '../../models/inav/inav_outputs_models.dart';
import '../../services/inav/outputs_service.dart';
import '../../services/inav/configuration_service.dart';
import '../../services/msp/msp_settings_models.dart';
import '../../services/msp/msp_settings_service.dart';
import '../msp_provider.dart';

class _SettingField {
  final String name;
  final MspSettingInfo info;
  dynamic originalValue;
  dynamic value;

  _SettingField({
    required this.name,
    required this.info,
    required this.originalValue,
    required this.value,
  });

  bool get isDirty => value != originalValue;
}

class InavAdvancedTuningProvider with ChangeNotifier {
  final MspProvider _msp;
  late final MspSettingsService _settings = MspSettingsService(_msp.client);
  late final InavOutputsService _outputs = InavOutputsService(_msp.client);
  late final InavConfigurationService _cfg =
      InavConfigurationService(_msp.client);

  bool _isLoading = false;
  bool _isSaving = false;
  String? _error;
  int _loadEpoch = 0;

  /// 上次加载失败的 setting 名（超时/队列忙），仅用于诊断提示。
  final Set<String> _failed = <String>{};
  Set<String> get failedSettingNames => Set.unmodifiable(_failed);

  bool get isLoading => _isLoading;
  bool get isSaving => _isSaving;
  String? get error => _error;
  int get loadEpoch => _loadEpoch;

  // platform/features
  InavMixerConfigV2? _mixer;
  InavMixerConfigV2? get mixer => _mixer;

  int _features = 0;
  int get features => _features;

  bool get isAirplane => _mixer?.platformType == 1;
  bool get isMultirotor => _mixer?.platformType == 0;
  bool get showAirplaneTuning => isAirplane || (!isAirplane && !isMultirotor);
  bool get showMultirotorTuning =>
      isMultirotor || (!isAirplane && !isMultirotor);

  bool get geoZoneEnabled =>
      ((_features >> 4) & 1) != 0; // GEOZONE bit=4 (match configuration page)

  final Map<String, _SettingField> _fields = {};

  InavAdvancedTuningProvider({required MspProvider mspProvider})
      : _msp = mspProvider;

  bool hasSetting(String name) => _fields.containsKey(name);
  MspSettingInfo? settingInfo(String name) => _fields[name]?.info;
  dynamic settingValue(String name) => _fields[name]?.value;

  bool get isDirty => _fields.values.any((f) => f.isDirty);

  void setSettingValueByName(String name, dynamic value) {
    final f = _fields[name];
    if (f == null) return;
    f.value = value;
    notifyListeners();
  }

  Future<void> load() async {
    if (_isLoading) return;
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      _msp.client.start();

      // platform + features (for conditional blocks)
      try {
        _mixer = await _outputs.readMixerConfigV2();
      } catch (_) {
        _mixer = null;
      }
      try {
        _features = await _cfg.readFeatures();
      } catch (_) {
        _features = 0;
      }

      // Load all settings used by INAV `advanced_tuning.html`.
      //
      // 并发度必须远小于 MspClient 的单飞队列上限（maxQueuedRequests = 12）：
      // 之前用 35 条并发，超出 12 的直接在背压 1.5s 后抛「MSP 队列繁忙」，
      // 又被下面的 catch 静默吞掉，于是那几十个输入框**永远是空白**
      // （页面渲染时 info == null 就 SizedBox.shrink）。这就是「进阶调整页加载不全」。
      //
      // 6 条并发 × 每条 1 次在途请求 = 6，留足余量；配合 setting 元信息缓存，
      // 第二次进入时每项只剩 1 次往返。
      _fields.clear();
      _failed.clear();
      const batchSize = 6;
      final names = inavAdvancedTuningSettingNames;
      for (var i = 0; i < names.length; i += batchSize) {
        final batch = names.skip(i).take(batchSize).toList();
        await Future.wait(batch.map((name) => _loadSettingIfExists(name)));
        notifyListeners(); // Progressive update: UI shows loaded sections sooner
      }
      if (_failed.isNotEmpty && kDebugMode) {
        debugPrint('⚠️ [进阶调整] ${_failed.length}/${names.length} 项读取失败: '
            '${_failed.take(8).join(", ")}${_failed.length > 8 ? " …" : ""}');
      }

      _loadEpoch++;
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> _loadSettingIfExists(String name) async {
    try {
      // 用别名查询兼容固件改名（如 INAV 10 的 nav_fw_wp_turn_smoothing →
      // nav_fw_wp_turn_mode）。_fields 仍以页面里的稳定名做 key，
      // 但 info 是固件上的真实 setting，读写都走 info，保存无需额外改动。
      final info = await _settings.getSettingInfoByNameAnyOf(
          _settings.candidatesFor(name));
      if (info == null) return;
      dynamic val = await _settings.getSettingValue(info);
      // Normalize lookup values to String (align with INAV Web).
      if (info.isLookup) {
        final idx = (val is num)
            ? val.toInt()
            : int.tryParse(val?.toString() ?? '') ?? 0;
        if (info.lookupValues != null && info.lookupValues!.isNotEmpty) {
          val = info.lookupValues![idx.clamp(0, info.lookupValues!.length - 1)];
        } else {
          val = '';
        }
      }
      _fields[name] =
          _SettingField(name: name, info: info, originalValue: val, value: val);
    } catch (e) {
      // 固件上确实没有这个 setting 时 info == null，上面已 return；
      // 走到这里基本是超时/队列忙，记下来便于诊断，避免「输入框空白但无任何线索」。
      _failed.add(name);
      if (kDebugMode) debugPrint('⚠️ [进阶调整] 读取 $name 失败: $e');
    }
  }

  /// 测试用：直接灌注 platform / features / 每个 setting 的元信息与值，
  /// 绕开真机往返（对齐 `InavBlackboxProvider.debugSeed` / `InavMagnetometerProvider.debugSeed`）。
  ///
  /// [platformType] 传 0=多旋翼、1=固定翼、其它=未知平台（两套都渲染）。
  void debugSeed({
    required Map<String, MspSettingInfo> infos,
    Map<String, dynamic>? values,
    int? platformType,
    int features = 0,
  }) {
    if (platformType != null) {
      _mixer = InavMixerConfigV2(
        yawMotorDirection: 1,
        yawJumpPreventionLimit: 0,
        motorStopOnLow: 0,
        platformType: platformType,
        hasFlaps: 0,
        appliedMixerPreset: 0,
        numberOfMotors: 4,
        numberOfServos: 0,
      );
    }
    _features = features;
    _fields.clear();
    _failed.clear();
    infos.forEach((name, info) {
      final v = values?[name];
      _fields[name] =
          _SettingField(name: name, info: info, originalValue: v, value: v);
    });
    _loadEpoch++;
    notifyListeners();
  }

  Future<void> saveAndReboot() async {
    if (_isSaving) return;
    _isSaving = true;
    _error = null;
    notifyListeners();

    try {
      _msp.client.start();

      // Write only dirty settings (faster, closer to INAV behavior).
      for (final f in _fields.values) {
        if (!f.isDirty) continue;
        await _settings.setSettingValue(f.info, f.value);
      }

      await _settings.commitToEeprom();
      await _settings.reboot();
      await _msp.reconnectAfterReboot();

      // Mark as clean (UI state). User can refresh to reload values from FC after reboot.
      for (final f in _fields.values) {
        f.originalValue = f.value;
      }
    } catch (e) {
      _error = e.toString();
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  // --- INAV required-field warnings (ported from advanced_tuning.js) ---
  bool get idleThrottleRequiredWarning {
    final idleDelay =
        _asInt(settingValue('nav_fw_launch_idle_motor_delay')) ?? 0;
    final wiggle =
        _asInt(settingValue('nav_fw_launch_wiggle_to_wake_idle')) ?? 0;
    final idleThr = _asInt(settingValue('nav_fw_launch_idle_thr'));
    if ((idleDelay > 0 || wiggle > 0) && (idleThr == null || idleThr < 1150))
      return true;
    return false;
  }

  bool get linearDescentHomeAltRequiredWarning {
    final enabled = _asBool(settingValue('nav_rth_use_linear_descent'));
    if (!enabled) return false;
    final homeAlt = _asDouble(settingValue('nav_rth_home_altitude')) ?? 0.0;
    // INAV UI recommends >= 10m (1000cm) for safety.
    return homeAlt < 1000.0;
  }

  static int? _asInt(dynamic v) {
    if (v == null) return null;
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse(v.toString());
  }

  static double? _asDouble(dynamic v) {
    if (v == null) return null;
    if (v is double) return v;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString());
  }

  static bool _asBool(dynamic v) {
    if (v == null) return false;
    if (v is bool) return v;
    if (v is num) return v != 0;
    final s = v.toString().toLowerCase().trim();
    return s == '1' || s == 'true' || s == 'yes' || s == 'on';
  }
}

// Curated from INAV Configurator `tabs/advanced_tuning.html` (data-setting list).
//
// 公开（不是私有）是因为全站搜索页要把这些 `data-setting` 名建进索引——
// 官方 `js/search.js:100-140` 正是逐个 tab 扫 HTML 里的 `data-setting` 属性。
const List<String> inavAdvancedTuningSettingNames = <String>[
  // Airplane: launch
  'nav_fw_launch_idle_thr',
  'nav_fw_launch_idle_motor_delay',
  'nav_fw_launch_wiggle_to_wake_idle',
  'nav_fw_launch_max_angle',
  'nav_fw_launch_motor_delay',
  'nav_fw_launch_min_time',
  'nav_fw_launch_spinup_time',
  'nav_fw_launch_thr',
  'nav_fw_launch_climb_angle',
  'nav_fw_launch_timeout',
  'nav_fw_launch_max_altitude',
  'nav_fw_launch_end_time',

  // Airplane: landing
  'nav_fw_land_approach_length',
  'nav_fw_land_final_approach_pitch2throttle_mod',
  'nav_fw_land_glide_alt',
  'nav_fw_land_flare_alt',
  'nav_fw_land_glide_pitch',
  'nav_fw_land_flare_pitch',
  'nav_fw_land_max_tailwind',

  // Airplane: power
  'idle_power',
  'cruise_power',
  'nav_fw_cruise_speed',
  'rth_energy_margin',

  // Airplane: navigation/soaring
  'nav_fw_min_thr',
  'nav_fw_max_thr',
  'nav_fw_cruise_thr',
  'nav_fw_allow_manual_thr_increase',
  'fw_min_throttle_down_pitch',
  'nav_fw_pitch2thr',
  'nav_fw_pitch2thr_smoothing',
  'nav_fw_pitch2thr_threshold',
  'nav_fw_bank_angle',
  'nav_fw_manual_climb_rate',
  'nav_fw_climb_angle',
  'nav_fw_dive_angle',
  'nav_cruise_yaw_rate',
  'nav_fw_loiter_radius',
  'fw_loiter_direction',
  'nav_fw_control_smoothness',
  'nav_fw_soaring_motor_stop',
  'nav_fw_soaring_pitch_deadband',
  'nav_fw_alt_control_response',

  // Multirotor: navigation
  'nav_user_control_mode',
  'nav_auto_speed',
  'nav_max_auto_speed',
  'nav_manual_speed',
  'nav_mc_auto_climb_rate',
  'nav_mc_manual_climb_rate',
  'nav_mc_bank_angle',
  'nav_mc_althold_throttle',
  'nav_mc_hover_thr',
  'nav_mc_wp_slowdown',

  // Multirotor: braking
  'nav_mc_braking_speed_threshold',
  'nav_mc_braking_disengage_speed',
  'nav_mc_braking_timeout',
  'nav_mc_braking_boost_factor',
  'nav_mc_braking_boost_timeout',
  'nav_mc_braking_boost_speed_threshold',
  'nav_mc_braking_boost_disengage_speed',
  'nav_mc_braking_bank_angle',

  // Common: RTH
  'nav_rth_alt_mode',
  'nav_rth_altitude',
  'nav_rth_home_altitude',
  'nav_rth_climb_first',
  'nav_rth_climb_first_stage_mode',
  'nav_rth_climb_first_stage_altitude',
  'nav_rth_use_linear_descent',
  'nav_rth_linear_descent_start_distance',
  'nav_rth_climb_ignore_emerg',
  'nav_rth_alt_control_override',
  'nav_rth_trackback_mode',
  'nav_rth_trackback_distance',
  'safehome_usage_mode',
  'safehome_max_distance',
  'nav_rth_tail_first',
  'nav_rth_allow_landing',
  'nav_min_rth_distance',
  'nav_rth_abort_threshold',
  'failsafe_mission_delay',

  // Common: Geozone
  'geozone_detection_distance',
  'geozone_avoid_altitude_range',
  'geozone_safe_altitude_distance',
  'geozone_safehome_as_inclusive',
  'geozone_safehome_zone_action',
  'geozone_mr_stop_distance',
  'geozone_no_way_home_action',

  // Common: general navigation
  'nav_max_altitude',
  'nav_overrides_motor_stop',

  // Common: waypoint
  'nav_wp_radius',
  'nav_wp_max_safe_distance',
  'nav_wp_load_on_boot',
  'nav_wp_enforce_altitude',
  'nav_fw_wp_tracking_accuracy',
  'nav_fw_wp_tracking_max_angle',
  'nav_fw_wp_turn_smoothing',
  'nav_wp_mission_restart',

  // Common: auto landing
  'nav_land_maxalt_vspd',
  'nav_land_slowdown_maxalt',
  'nav_land_slowdown_minalt',
  'nav_land_minalt_vspd',
  'nav_emerg_landing_speed',
];
