import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../models/inav/inav_misc_models.dart';
import '../../models/inav/inav_setup_models.dart';
import '../../services/inav/inav_page_activity.dart';
import '../../providers/msp_provider.dart';
import '../../services/inav/setup_service.dart';

class InavSetupProvider with ChangeNotifier {
  final MspProvider _msp;
  late final InavSetupService _service = InavSetupService(_msp.client);

  bool _isLoading = false;
  bool _isResetting = false;
  String? _error;

  InavStatus? _status;
  InavAnalog? _analog;
  InavAttitude? _attitude;
  InavRawGps? _gps;
  int? _appliedMixerPreset;
  InavMisc? _misc;

  /// 特性位（`MSP_FEATURES`）。`PWM_OUTPUT_ENABLE` 是第 28 位
  /// （官方 `js/fc.js:668-670` 的 `isMotorOutputEnabled()`）。
  int _features = 0;
  bool _featuresKnown = false;

  /// 特性位是否读到过。老固件/读失败时为 false —— 此时不能凭 `0` 判「PWM 已禁用」。
  bool get featuresKnown => _featuresKnown;
  bool get motorOutputEnabled => (_features >> 28) & 1 == 1;

  /// 姿态单独用 ValueNotifier 广播：20Hz 更新时只让 3D 视图/仪表盘重建，
  /// 不再通过 notifyListeners() 把整页（表格、GPS 块、按钮栏）一起刷。
  final ValueNotifier<InavAttitude?> attitudeNotifier =
      ValueNotifier<InavAttitude?>(null);

  Timer? _fastTimer;
  Timer? _slowTimer;
  bool _fastBusy = false;
  bool _slowBusy = false;
  int _slowTick = 0;
  bool _disposed = false;

  InavSetupProvider({required MspProvider mspProvider, this.activity})
      : _msp = mspProvider;

  /// 页面可见性（见 [InavPageActivity]）：不可见时跳过这一拍轮询。
  final InavPageActivity? activity;
  bool get _visible => activity == null || activity!.isActive('setup');

  void _safeNotify() {
    if (_disposed) return;
    notifyListeners();
  }

  bool get isLoading => _isLoading;
  bool get isResetting => _isResetting;
  String? get error => _error;
  InavStatus? get status => _status;
  InavAnalog? get analog => _analog;
  InavAttitude? get attitude => _attitude;
  InavRawGps? get gps => _gps;
  int? get appliedMixerPreset => _appliedMixerPreset;
  InavMisc? get misc => _misc;

  /// 测试用：直接注入页面数据，绕开真机往返
  /// （对齐 `InavBlackboxProvider.debugSeed` / `InavMagnetometerProvider.debugSeed`）。
  void debugSeed({
    InavStatus? status,
    InavAnalog? analog,
    InavMisc? misc,
    InavAttitude? attitude,
    InavRawGps? gps,
    int? appliedMixerPreset,
    int? features,
  }) {
    if (status != null) _status = status;
    if (analog != null) _analog = analog;
    if (misc != null) _misc = misc;
    if (gps != null) _gps = gps;
    if (appliedMixerPreset != null) _appliedMixerPreset = appliedMixerPreset;
    if (features != null) {
      _features = features;
      _featuresKnown = true;
    }
    if (attitude != null) {
      _attitude = attitude;
      attitudeNotifier.value = attitude;
    }
    _safeNotify();
  }

  Future<void> refreshOnce() async {
    _isLoading = true;
    _error = null;
    _safeNotify();
    try {
      _msp.client.start();
      _status = await _service.readStatus();
      try {
        _features = await _service.readFeatures();
        _featuresKnown = true;
      } catch (_) {}
      _analog = await _service.readAnalog();
      try {
        _misc = await _service.readMisc();
      } catch (_) {}
      try {
        _appliedMixerPreset = await _service.readAppliedMixerPreset();
      } catch (_) {}
      // Optional/extra data; if unsupported by target, keep old value.
      try {
        final a = await _service.readAttitude();
        _attitude = a;
        attitudeNotifier.value = a;
      } catch (_) {}
      try {
        _gps = await _service.readRawGps();
      } catch (_) {}
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      _safeNotify();
    }
  }

  void startPolling({
    Duration fastInterval = const Duration(milliseconds: 50),
    Duration slowInterval = const Duration(milliseconds: 250),
  }) {
    _fastTimer?.cancel();
    _slowTimer?.cancel();
    _fastBusy = false;
    _slowBusy = false;
    _slowTick = 0;

    // 对齐官方 inav-configurator tabs/setup.js:169 —— 姿态 50ms(20Hz)，慢速 GPS 250ms。
    // 不再用 pendingRequestCount 跳过整帧：去重已在 MspClient 里保证同 code 不堆积。
    _fastTimer = Timer.periodic(fastInterval, (_) async {
      if (_fastBusy || _disposed || !_visible) return;
      if (!_msp.client.isConnected) return;
      _fastBusy = true;
      try {
        _msp.client.start();
        final a = await _service.readAttitude(
          realtime: true,
          timeout: const Duration(milliseconds: 300),
          retries: 0,
        );
        if (_disposed) return;
        _attitude = a;
        attitudeNotifier.value = a;
      } catch (_) {
        // 单帧丢失无所谓，下一帧 50ms 后就来
      } finally {
        _fastBusy = false;
      }
    });

    _slowTimer = Timer.periodic(slowInterval, (_) async {
      if (_slowBusy || _disposed || !_visible) return;
      if (!_msp.client.isConnected) return;
      _slowBusy = true;
      try {
        _msp.client.start();
        _status = await _service.readStatus();
        _analog = await _service.readAnalog();
        // misc / mixer 是静态配置，不需要 4Hz 轮询：每 8 拍（约 2s）补一次
        _slowTick++;
        final deep = _slowTick % 8 == 1;
        if (deep) {
          try {
            _misc = await _service.readMisc();
          } catch (_) {}
          // PWM 输出开关可能在「输出」页被改过，跟着深周期一起刷新。
          try {
            _features = await _service.readFeatures();
            _featuresKnown = true;
          } catch (_) {}
          try {
            _appliedMixerPreset = await _service.readAppliedMixerPreset();
          } catch (_) {}
        }
        try {
          _gps = await _service.readRawGps();
        } catch (_) {}
        _safeNotify();
      } catch (_) {
        // ignore
      } finally {
        _slowBusy = false;
      }
    });
  }

  void stopPolling() {
    _fastTimer?.cancel();
    _slowTimer?.cancel();
    _fastTimer = null;
    _slowTimer = null;
  }

  Future<void> resetSettingsAndReboot() async {
    if (_isResetting) return;
    _isResetting = true;
    _error = null;
    _safeNotify();
    try {
      stopPolling();
      await _service.resetConfAndReboot();
      // Align with INAV: after reboot, auto reconnect.
      await _msp.reconnectAfterReboot();
    } catch (e) {
      _error = e.toString();
    } finally {
      _isResetting = false;
      _safeNotify();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    stopPolling();
    attitudeNotifier.dispose();
    super.dispose();
  }
}
