import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../models/inav/inav_configuration_models.dart';
import '../../models/inav/inav_setup_models.dart';
import '../../services/inav/configuration_service.dart';
import '../../services/inav/inav_page_activity.dart';
import '../../services/msp/msp_settings_models.dart';
import '../../services/msp/msp_settings_service.dart';
import '../msp_provider.dart';

class InavFeatureDef {
  final int bit;
  final String group; // batteryVoltage/batteryCurrent/other
  final String name;
  final bool haveTip;
  final bool showNameInTip;

  const InavFeatureDef({
    required this.bit,
    required this.group,
    required this.name,
    this.haveTip = false,
    this.showNameInTip = false,
  });
}

/// Ported from INAV Configurator `FC.getFeatures()` (already reversed).
const List<InavFeatureDef> inavConfigFeatures = <InavFeatureDef>[
  InavFeatureDef(
      bit: 4,
      group: 'other',
      name: 'GEOZONE',
      haveTip: true,
      showNameInTip: true),
  InavFeatureDef(
      bit: 31,
      group: 'other',
      name: 'FW_AUTOTRIM',
      haveTip: true,
      showNameInTip: true),
  InavFeatureDef(
      bit: 3,
      group: 'other',
      name: 'BAT_PROFILE_AUTOSWITCH',
      haveTip: true,
      showNameInTip: true),
  InavFeatureDef(
      bit: 0,
      group: 'other',
      name: 'THR_VBAT_COMP',
      haveTip: true,
      showNameInTip: true),
  InavFeatureDef(bit: 2, group: 'other', name: 'TX_PROF_SEL'),
  InavFeatureDef(bit: 30, group: 'other', name: 'FW_LAUNCH'),
  InavFeatureDef(bit: 22, group: 'other', name: 'AIRMODE'),
  InavFeatureDef(bit: 29, group: 'other', name: 'OSD'),
  InavFeatureDef(bit: 26, group: 'other', name: 'SOFTSPI'),
  InavFeatureDef(
      bit: 28, group: 'other', name: 'PWM_OUTPUT_ENABLE', haveTip: true),
  InavFeatureDef(
      bit: 19,
      group: 'other',
      name: 'BLACKBOX',
      haveTip: true,
      showNameInTip: true),
  InavFeatureDef(
      bit: 17, group: 'other', name: 'DASHBOARD', showNameInTip: true),
  InavFeatureDef(
      bit: 16, group: 'other', name: 'LED_STRIP', showNameInTip: true),
  InavFeatureDef(
      bit: 15,
      group: 'other',
      name: 'RSSI_ADC',
      haveTip: true,
      showNameInTip: true),
  InavFeatureDef(
      bit: 12, group: 'other', name: 'REVERSIBLE_MOTORS', showNameInTip: true),
  InavFeatureDef(bit: 11, group: 'batteryCurrent', name: 'CURRENT_METER'),
  InavFeatureDef(
      bit: 10, group: 'other', name: 'TELEMETRY', showNameInTip: true),
  InavFeatureDef(bit: 7, group: 'other', name: 'GPS', haveTip: true),
  InavFeatureDef(
      bit: 6,
      group: 'other',
      name: 'SOFTSERIAL',
      haveTip: true,
      showNameInTip: true),
  InavFeatureDef(bit: 1, group: 'batteryVoltage', name: 'VBAT'),
];

class _SettingField {
  final String name;
  final MspSettingInfo info;
  dynamic value;

  _SettingField({required this.name, required this.info, required this.value});
}

class InavConfigurationProvider with ChangeNotifier {
  final MspProvider _msp;
  late final InavConfigurationService _service =
      InavConfigurationService(_msp.client);
  late final MspSettingsService _settings = MspSettingsService(_msp.client);

  bool _isLoading = false;
  bool _isSaving = false;
  String? _error;
  bool _dirty = false;

  bool get isLoading => _isLoading;
  bool get isSaving => _isSaving;
  String? get error => _error;
  bool get isDirty => _dirty;

  int _features = 0;
  int get features => _features;

  InavMiscConfig? _misc;
  InavMiscConfig? get misc => _misc;

  InavCurrentMeterConfig? _current;
  InavCurrentMeterConfig? get current => _current;

  InavVtxConfig? _vtx;
  InavVtxConfig? get vtx => _vtx;

  InavAnalog? _analog;
  InavAnalog? get analog => _analog;

  Timer? _analogTimer;
  bool _disposed = false;

  final Map<String, _SettingField> _settingFields = {};

  int _loadEpoch = 0;
  int get loadEpoch => _loadEpoch;

  /// 加载过程中的「非致命」失败项。固件缺某项、单条超时都会记在这里，
  /// 页面用一行小字提示，而不是整页红字警告。
  final List<String> _softErrors = <String>[];
  List<String> get softErrors => List<String>.unmodifiable(_softErrors);

  /// 渐进通知的节流时间戳。
  Duration _lastProgressNotify = Duration.zero;

  /// 当前固件是否支持 Setting API（至少成功加载过一项 setting）。用于 UI 提示「仅部分配置可编辑」。
  bool get settingApiAvailable => _settingFields.isNotEmpty;

  bool hasSetting(String name) => _settingFields.containsKey(name);
  MspSettingInfo? settingInfo(String name) => _settingFields[name]?.info;
  dynamic settingValue(String name) => _settingFields[name]?.value;

  /// 切页保活后本 provider 仍然活着，但只有这一页可见时才值得每 250ms 读模拟量。
  final InavPageActivity? activity;

  InavConfigurationProvider({required MspProvider mspProvider, this.activity})
      : _msp = mspProvider;

  bool get _visible => activity == null || activity!.isActive('configuration');

  bool _bitCheck(int flags, int bit) => ((flags >> bit) & 1) != 0;

  void toggleFeature(int bit, bool enabled) {
    final before = _features;
    final mask = 1 << bit;
    final next = enabled ? (before | mask) : (before & ~mask);
    if (next == before) return;
    _features = next;
    _dirty = true;
    notifyListeners();
  }

  bool featureEnabled(int bit) => _bitCheck(_features, bit);

  void updateMisc(InavMiscConfig next) {
    _misc = next;
    _dirty = true;
    notifyListeners();
  }

  void updateCurrent(InavCurrentMeterConfig next) {
    _current = next;
    _dirty = true;
    notifyListeners();
  }

  void updateVtx(InavVtxConfig next) {
    _vtx = next;
    _dirty = true;
    notifyListeners();
  }

  void setSettingValueByName(String name, dynamic value) {
    final f = _settingFields[name];
    if (f == null) return;
    f.value = value;
    _dirty = true;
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

      // 每块数据独立 try/catch + 到货即通知：
      // 一块读失败不再让整页报错，页面也不会等到 30 次往返全部走完才显示。
      await _step('features', watch, () async {
        _features = await _service.readFeatures();
      });
      await _step('misc', watch, () async {
        _misc = await _service.readMisc();
      });
      await _step('currentMeter', watch, () async {
        _current = await _service.readCurrentMeterConfig();
      });
      await _step('vtx', watch, () async {
        _vtx = await _service.readVtxConfig();
      });

      // Settings API fields present in configuration.html
      for (final name in const [
        'acc_hardware',
        'mag_hardware',
        'baro_hardware',
        'pitot_hardware',
        'rangefinder_hardware',
        'opflow_hardware',
        'i2c_speed',
        'vbat_meter_type',
        'current_meter_type',
        'gimbal_sensitivity',
        'gimbal_pan_channel',
        'gimbal_tilt_channel',
        'gimbal_roll_channel',
        // 功率限制（官方 tabs/configuration.html 的 8 个 limit_* 字段）
        'limit_cont_current',
        'limit_burst_current',
        'limit_burst_current_time',
        'limit_burst_current_falldown_time',
        'limit_cont_power',
        'limit_burst_power',
        'limit_burst_power_time',
        'limit_burst_power_falldown_time',
        'headtracker_type',
        'headtracker_pan_ratio',
        'headtracker_tilt_ratio',
        'headtracker_roll_ratio',
      ]) {
        await _step('setting:$name', watch, () => _loadSettingIfExists(name));
      }

      // prime analog
      await _step('analog', watch, () async {
        _analog = await _service.readAnalog();
      });

      // Force form fields using initialValue to re-seed from latest load.
      _loadEpoch++;
      _dirty = false;

      _startAnalogPolling();
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// 单块数据的容错执行器：失败只记录，不中断整页加载。
  ///
  /// 通知做了节流（≥160ms 一次）：25 个 setting 字段每个都通知一遍会把整页
  /// 重建 25 次，反而更卡；按时间片通知既能让页面「边读边填」，又不抖。
  Future<void> _step(String label, Stopwatch watch, Future<void> Function() fn) async {
    try {
      await fn();
    } catch (e) {
      if (_softErrors.length < 12) _softErrors.add('$label: $e');
      debugPrint('[INAV 配置页] $label 读取失败：$e');
    }
    if (watch.elapsed - _lastProgressNotify >=
        const Duration(milliseconds: 160)) {
      _lastProgressNotify = watch.elapsed;
      notifyListeners();
    }
  }

  Future<void> _loadSettingIfExists(String name) async {
    if (_settingFields.containsKey(name)) return;
    try {
      final info = await _settings.getSettingInfoByName(name);
      if (info == null) return;
      dynamic val = await _settings.getSettingValue(info);
      // Normalize lookup values to String (like INAV web UI).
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
    } catch (e) {
      // 以前这里静默吞掉，导致页面只显示「不支持」，排查没有任何线索。
      if (kDebugMode) {
        debugPrint('[INAV 配置页] setting:$name 读取失败：$e');
      }
    }
  }

  void _startAnalogPolling() {
    if (_disposed) return;
    _analogTimer?.cancel();
    _analogTimer = Timer.periodic(const Duration(milliseconds: 250), (_) async {
      if (!_visible) return;
      try {
        final a = await _service.readAnalog();
        _analog = a;
        notifyListeners();
      } catch (_) {}
    });
  }

  void stopPolling() {
    _analogTimer?.cancel();
    _analogTimer = null;
  }

  Future<void> saveAndReboot() async {
    if (_isSaving) return;
    _isSaving = true;
    _error = null;
    notifyListeners();

    try {
      _msp.client.start();

      // 1) Settings.saveInputs equivalent: write supported settings fields
      for (final f in _settingFields.values) {
        try {
          await _settings.setSettingValue(f.info, f.value);
        } catch (_) {}
      }

      // 2) Features
      await _service.writeFeatures(_features);

      // 3) Current meter config (scale/offset are edited here)
      final c = _current;
      if (c != null) {
        await _service.writeCurrentMeterConfig(c);
      }

      // 4) Misc (battery / voltage)
      final m = _misc;
      if (m != null) {
        await _service.writeMisc(m);
      }

      // 5) VTX config (if supported)
      final vtx = _vtx;
      if (vtx != null) {
        await _service.writeVtxConfig(vtx);
      }

      await _service.commitToEeprom();
      await _service.reboot();
      await _msp.reconnectAfterReboot();

      _dirty = false;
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
