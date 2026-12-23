import 'package:flutter/foundation.dart';

import '../../models/inav/inav_pid_tuning_models.dart';
import '../../models/inav/inav_outputs_models.dart';
import '../../services/inav/mixer_service.dart';
import '../../services/inav/pid_tuning_service.dart';
import '../../services/msp/msp_settings_models.dart';
import '../../services/msp/msp_settings_service.dart';
import '../msp_provider.dart';

class _SettingField {
  final String name;
  final MspSettingInfo info;
  dynamic value; // lookup => String; otherwise num/bool-ish
  _SettingField({required this.name, required this.info, required this.value});
}

class InavPidTuningProvider with ChangeNotifier {
  final MspProvider _msp;
  late final InavPidTuningService _service = InavPidTuningService(_msp.client);
  late final MspSettingsService _settings = MspSettingsService(_msp.client);
  late final InavMixerService _mixer = InavMixerService(_msp.client);

  bool _isLoading = false;
  bool _isSaving = false;
  String? _error;
  bool _dirty = false;
  int _loadEpoch = 0;

  bool get isLoading => _isLoading;
  bool get isSaving => _isSaving;
  String? get error => _error;
  bool get isDirty => _dirty;
  int get loadEpoch => _loadEpoch;

  /// 加载过程中非致命失败（单条超时 / 固件没这项），页面用小字提示即可。
  final List<String> _softErrors = <String>[];
  List<String> get softErrors => List<String>.unmodifiable(_softErrors);

  Duration _lastProgressNotify = Duration.zero;

  /// 单块容错执行 + 通知节流（≥160ms 一次），让页面边读边填而不是最后一次性刷出。
  Future<void> _step(
      String label, Stopwatch watch, Future<void> Function() fn) async {
    try {
      await fn();
    } catch (e) {
      if (_softErrors.length < 12) _softErrors.add('$label: $e');
      debugPrint('[INAV PID 页] $label 读取失败：$e');
    }
    if (watch.elapsed - _lastProgressNotify >=
        const Duration(milliseconds: 160)) {
      _lastProgressNotify = watch.elapsed;
      notifyListeners();
    }
  }

  InavMixerConfigV2? _mixerCfg;
  InavMixerConfigV2? get mixerCfg => _mixerCfg;

  bool get isMultirotor {
    final t = _mixerCfg?.platformType;
    // INAV: MULTIROTOR=0, TRICOPTER=3
    return (t == 0) || (t == 3);
  }

  InavPidData? _pid;
  InavPidData? get pid => _pid;

  InavRateProfile? _rate;
  InavRateProfile? get rate => _rate;

  InavRateDynamics? _rateDynamics;
  InavRateDynamics? get rateDynamics => _rateDynamics;

  InavEzTune? _ez;
  InavEzTune? get ezTune => _ez;

  final Map<String, _SettingField> _settingFields = {};

  InavPidTuningProvider({required MspProvider mspProvider})
      : _msp = mspProvider;

  /// 测试专用：直接注入 PID 数据，跳过 MSP（未连飞控时 `pid == null`，
  /// 子页只会渲染「无数据」，布局回归测不出真结构）。
  @visibleForTesting
  void debugSeedPid(InavPidData data, {InavRateProfile? rate}) {
    _pid = data;
    if (rate != null) _rate = rate;
    _isLoading = false;
    notifyListeners();
  }

  bool hasSetting(String name) => _settingFields.containsKey(name);
  dynamic settingValue(String name) => _settingFields[name]?.value;
  MspSettingInfo? settingInfo(String name) => _settingFields[name]?.info;

  /// 测试专用：注入一条 setting 的元信息与当前值，跳过 MSP 读取。
  ///
  /// `Mechanics` 子页的表格、单位后缀、小数位都依赖 `MspSettingInfo`，
  /// 不注入就只能渲染「不支持」，结构与三端布局都无法回归。
  @visibleForTesting
  void debugSeedSetting(MspSettingInfo info, dynamic value) {
    _settingFields[info.name] = _SettingField(
      name: info.name,
      info: info,
      value: value,
    );
    notifyListeners();
  }

  Future<void> load() async {
    _isLoading = true;
    _error = null;
    _softErrors.clear();
    _lastProgressNotify = Duration.zero;
    notifyListeners();
    final watch = Stopwatch()..start();
    try {
      _msp.client.start();

      // 分块读取 + 到货即通知：不再等 30 多次往返全部走完才显示，
      // 单块失败也不再把整页变成一条红字错误。
      await _step('mixer', watch, () async {
        _mixerCfg = await _mixer.readMixerConfigV2();
      });

      await _step('pid', watch, () async {
        _pid = await _service.readPid();
      });
      await _step('rate', watch, () async {
        _rate = await _service.readRateProfile();
      });
      await _step('rateDynamics', watch, () async {
        _rateDynamics = await _service.readRateDynamics();
      });
      await _step('ezTune', watch, () async {
        _ez = await _service.readEzTune();
      });

      // Curated settings used in pid_tuning.html (filters/mechanics/limits etc).
      const settingNames = <String>[
        // Rates (other/limits)
        'heading_hold_rate_limit',
        'max_angle_inclination_rll',
        'max_angle_inclination_pit',
        // Filters
        'gyro_main_lpf_hz',
        'gyro_dyn_lpf_min_hz',
        'gyro_dyn_lpf_max_hz',
        'gyro_dyn_lpf_curve_expo',
        'dynamic_gyro_notch_mode',
        'dynamic_gyro_notch_min_hz',
        'dynamic_gyro_notch_q',
        'setpoint_kalman_q',
        'dterm_lpf_hz',
        'rpm_gyro_filter_enabled',
        'rpm_gyro_min_hz',
        // Mechanics / TPA / FW trim
        'mc_iterm_relax_cutoff',
        'antigravity_gain',
        'antigravity_accelerator',
        'antigravity_cutoff_lpf_hz',
        'd_boost_min',
        'd_boost_max',
        'd_boost_max_at_acceleration',
        'd_boost_gyro_delta_lpf_hz',
        'tpa_rate',
        'tpa_breakpoint',
        'fw_tpa_time_constant',
        'fw_level_pitch_trim',
        'fw_yaw_iterm_freeze_bank_angle',
      ];

      for (final n in settingNames) {
        await _step('setting:$n', watch, () => _loadSettingIfExists(n));
      }

      _loadEpoch++;
      _dirty = false;
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> _loadSettingIfExists(String name) async {
    if (_settingFields.containsKey(name)) return;
    try {
      final info = await _settings.getSettingInfoByName(name);
      if (info == null) return;
      dynamic val = await _settings.getSettingValue(info);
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
      _settingFields[name] = _SettingField(name: name, info: info, value: val);
    } catch (_) {}
  }

  void _markDirty() {
    _dirty = true;
    notifyListeners();
  }

  void setPidValue(int bankIndex, {int? p, int? i, int? d, int? ff}) {
    final data = _pid;
    if (data == null) return;
    if (bankIndex < 0 || bankIndex >= data.banks.length) return;
    final list = List<InavPidRow>.from(data.banks);
    list[bankIndex] = list[bankIndex].copyWith(p: p, i: i, d: d, ff: ff);
    _pid = InavPidData(banks: list);
    _markDirty();
  }

  void setRate(InavRateProfile r) {
    _rate = r;
    _markDirty();
  }

  void setRateDynamics(InavRateDynamics d) {
    _rateDynamics = d;
    _markDirty();
  }

  void setEzTune(InavEzTune ez) {
    _ez = ez;
    _markDirty();
  }

  void setSettingValueByName(String name, dynamic value) {
    final f = _settingFields[name];
    if (f == null) return;
    f.value = value;
    _markDirty();
  }

  Future<void> save() async {
    if (_isSaving) return;
    _isSaving = true;
    _error = null;
    notifyListeners();
    try {
      final pid = _pid;
      final rate = _rate;
      if (pid == null || rate == null) {
        throw StateError('PID/Rate 未加载');
      }

      await _service.writePid(pid);
      await _service.writeRateProfile(rate);

      final rd = _rateDynamics;
      if (rd != null) {
        await _service.writeRateDynamics(rd);
      }

      final ez = _ez;
      if (ez != null) {
        await _service.writeEzTune(ez);
      }

      // Settings.saveInputs equivalent (for curated settings)
      for (final f in _settingFields.values) {
        try {
          await _settings.setSettingValue(f.info, f.value);
        } catch (_) {}
      }

      await _service.commitToEeprom();
      _dirty = false;
    } catch (e) {
      _error = e.toString();
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  Future<void> resetPids() async {
    _isSaving = true;
    _error = null;
    notifyListeners();
    try {
      await _service.resetCurrentPidProfile();
      await load();
    } catch (e) {
      _error = e.toString();
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  /// Align with INAV "Select new defaults" button:
  /// set setting `applied_defaults` to 0, save to EEPROM, reboot and reconnect.
  Future<void> selectNewDefaults() async {
    _isSaving = true;
    _error = null;
    notifyListeners();
    try {
      _msp.client.start();
      await _settings.setValueByName('applied_defaults', 0);
      await _service.commitToEeprom();
      await _service.reboot();
      await _msp.reconnectAfterReboot();
      await load();
    } catch (e) {
      _error = e.toString();
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }
}
