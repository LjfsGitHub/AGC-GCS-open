import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../models/inav/inav_calibration_data.dart';
import '../../providers/msp_provider.dart';
import '../../services/inav/calibration_service.dart';

class InavCalibrationProvider with ChangeNotifier {
  final MspProvider _msp;
  late final InavCalibrationService _service =
      InavCalibrationService(_msp.client);

  bool _isLoading = false;
  String? _error;

  InavCalibrationData? _data;
  InavCalibrationData? get data => _data;

  int? _activeSensors;
  int? get activeSensors => _activeSensors;

  /// `armingFlags`（MSPV2_INAV_STATUS），bit13 = 加速度计未校准。
  int? _armingFlags;
  int? get armingFlags => _armingFlags;

  /// 本地「本次校准进行到第几步」的显示覆盖值。
  ///
  /// 官方 `calibration.js:139-145` 在**重新开始**校准时会先把 6 个 Pos 位在本地清成 0
  /// （不写固件），让 6 张图立刻变灰；下一次读回 `MSP_CALIBRATION_DATA` 又被固件值覆盖。
  /// 用 null 表示「跟随固件返回的 mask」。
  int? _accDisplayMask;

  /// 6 张步骤图用的位掩码（优先本地覆盖值）。
  int get accPanelMask => _accDisplayMask ?? _data?.accPosMask ?? 0;

  /// 固件口径的「6 个方向都校准过」：`accGetCalibrationAxisFlags()` 全 1
  /// （官方镜像 `inav/src/main/sensors/acceleration.c:337-341` 在校准完成态直接返回 0x3F）。
  bool get isAccFullyCalibrated => (accPanelMask & 0x3F) == 0x3F;

  /// 官方 `FC.getAccelerometerCalibrated()`（`js/fc.js:843-861`）的等价判断，
  /// 决定按钮显示「校准加速度计」还是「重置加速度计校准」：
  /// 1) 增益/零偏仍是出厂默认（4096 / 0）→ 未校准；
  /// 2) 有 armingFlags 时，bit13（`ARMING_DISABLED_ACCELEROMETER_NOT_CALIBRATED`，
  ///    见 `inav/src/main/fc/runtime_config.h:33`）置位 → 未校准。
  bool get isAccCalibrated {
    final d = _data;
    if (d == null) return false;
    final isDefault = d.accGainX == 4096 &&
        d.accGainY == 4096 &&
        d.accGainZ == 4096 &&
        d.accZeroX == 0 &&
        d.accZeroY == 0 &&
        d.accZeroZ == 0;
    if (isDefault) return false;
    final flags = _armingFlags;
    if (flags != null && (flags & (1 << 13)) != 0) return false;
    return true;
  }

  bool _dirty = false;
  bool get isDirty => _dirty;

  bool get isLoading => _isLoading;
  String? get error => _error;

  int? _magCountdownSeconds;
  int? get magCountdownSeconds => _magCountdownSeconds;
  Timer? _magCountdownTimer;

  int? _opflowCountdownSeconds;
  int? get opflowCountdownSeconds => _opflowCountdownSeconds;
  Timer? _opflowCountdownTimer;

  bool _accStepBusy = false;
  bool get isAccStepBusy => _accStepBusy;

  InavCalibrationProvider({required MspProvider mspProvider})
      : _msp = mspProvider;

  @override
  void dispose() {
    _magCountdownTimer?.cancel();
    _opflowCountdownTimer?.cancel();
    super.dispose();
  }

  Future<void> load() async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      _msp.client.start();
      try {
        final status = await _service.readStatus();
        _activeSensors = status.activeSensors;
        _armingFlags = status.armingFlags;
      } catch (_) {}
      _data = await _service.loadCalibrationData();
      _accDisplayMask = null;
      _dirty = false;
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> save({bool reboot = false}) async {
    final d = _data;
    if (d == null) return;
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      await _service.saveCalibrationData(d);
      await _service.commit();
      if (reboot) {
        await _service.reboot();
        // 与 setup/mixer/ports 一致：重启后主动重连，别等 USB 掉线兜底。
        await _msp.reconnectAfterReboot();
      }
      _dirty = false;
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void updateOpflowScale(double value) {
    final d = _data;
    if (d == null) return;
    _data = d.copyWith(opflowScale: value);
    _dirty = true;
    notifyListeners();
  }

  /// Reset ACC gain/zero to defaults like INAV configurator.
  Future<void> resetAccCalibration({bool reboot = false}) async {
    final d = _data;
    if (d == null) return;
    _data = d.copyWith(
      // 同时清掉「已校准」位掩码：否则页面一直认为已校准，重置按钮不再变成「校准」，
      // 用户也没法重新走一次加速度计校准（calibration_page 里 _isAccFullyCalibrated
      // 直接读这个 mask）。
      accPosMask: 0,
      accGainX: 4096,
      accGainY: 4096,
      accGainZ: 4096,
      accZeroX: 0,
      accZeroY: 0,
      accZeroZ: 0,
    );
    _accDisplayMask = null;
    _dirty = true;
    notifyListeners();
    await save(reboot: reboot);
  }

  /// 开始一次全新的加速度计校准（官方 `calibration.js:139-153`）：
  /// 只在本地把 6 个步骤位清 0 让图变灰，**不**下发任何 MSP。
  void beginAccCalibration() {
    _accDisplayMask = 0;
    notifyListeners();
  }

  /// Execute one ACC calibration step. INAV sends MSP_ACC_CALIBRATION then waits ~2s, then reads MSP_CALIBRATION_DATA.
  Future<void> doAccStep() async {
    if (_accStepBusy) return;
    _accStepBusy = true;
    _error = null;
    notifyListeners();
    try {
      await _service.startAccCalibration();
      await Future<void>.delayed(const Duration(milliseconds: 2000));
      _data = await _service.loadCalibrationData();
      // 官方 `timeout.add(..., 2000)` 回调里就是重读 MSP_CALIBRATION_DATA 并 updateSensorData()；
      // 读回后步骤位改由固件为准，撤掉本地覆盖。
      _accDisplayMask = null;
      _dirty = false;
    } catch (e) {
      _error = e.toString();
    } finally {
      _accStepBusy = false;
      notifyListeners();
    }
  }

  /// 只重读 `MSP_CALIBRATION_DATA`（官方 `calibration.js:267`、`:308` 在倒计时结束时发的
  /// 就是这一条 + `updateSensorData()`），不重读 status、不置 `_isLoading`（否则保存条会闪一下）。
  Future<void> refreshCalibrationData() async {
    try {
      _data = await _service.loadCalibrationData();
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      notifyListeners();
    }
  }

  /// 官方 `calibration.js:239-279`：发 `MSP_MAG_CALIBRATION` → 弹窗 → 每秒 -1 →
  /// 到 0 时**再等 1 秒**（`:261` 的 `setTimeout(…, 1000)`）才关窗并重读校准数据，
  /// 且归零那拍不刷新数字（`:274-276` 的 else 分支），界面最后停在 1。
  Future<void> startMagCalibration({int seconds = 30}) async {
    _error = null;
    _magCountdownSeconds = seconds;
    notifyListeners();
    try {
      await _service.startMagCalibration();
    } catch (e) {
      _error = e.toString();
      _magCountdownSeconds = null;
      notifyListeners();
      return;
    }

    _magCountdownTimer?.cancel();
    _magCountdownTimer = Timer.periodic(const Duration(seconds: 1), (t) async {
      final next = (_magCountdownSeconds ?? 1) - 1;
      _magCountdownSeconds = next <= 1 ? 1 : next;
      notifyListeners();
      if (next > 0) return;
      t.cancel();
      _magCountdownTimer = null;
      await Future<void>.delayed(const Duration(seconds: 1));
      _magCountdownSeconds = null;
      notifyListeners();
      await refreshCalibrationData();
    });
  }

  /// 官方 `calibration.js:281-311`：光流这条不额外等 1 秒，归零那拍直接关窗 + 重读。
  Future<void> startOpflowCalibration({int seconds = 30}) async {
    _error = null;
    _opflowCountdownSeconds = seconds;
    notifyListeners();
    try {
      await _service.startOpflowCalibration();
    } catch (e) {
      _error = e.toString();
      _opflowCountdownSeconds = null;
      notifyListeners();
      return;
    }

    _opflowCountdownTimer?.cancel();
    _opflowCountdownTimer =
        Timer.periodic(const Duration(seconds: 1), (t) async {
      final left = (_opflowCountdownSeconds ?? 0) - 1;
      _opflowCountdownSeconds = left <= 0 ? 0 : left;
      notifyListeners();
      if ((_opflowCountdownSeconds ?? 0) <= 0) {
        t.cancel();
        _opflowCountdownTimer = null;
        _opflowCountdownSeconds = null;
        notifyListeners();
        await refreshCalibrationData();
      }
    });
  }

  void cancelMagCountdown() {
    _magCountdownTimer?.cancel();
    _magCountdownTimer = null;
    _magCountdownSeconds = null;
    notifyListeners();
  }

  void cancelOpflowCountdown() {
    _opflowCountdownTimer?.cancel();
    _opflowCountdownTimer = null;
    _opflowCountdownSeconds = null;
    notifyListeners();
  }

  /// 测试专用：跳过串口直接铺状态（无串口环境下 `load()` 必然全失败）。
  @visibleForTesting
  void debugSeed({
    InavCalibrationData? data,
    int? activeSensors,
    int? armingFlags,
    bool notify = true,
  }) {
    if (data != null) _data = data;
    if (activeSensors != null) _activeSensors = activeSensors;
    if (armingFlags != null) _armingFlags = armingFlags;
    _accDisplayMask = null;
    _error = null;
    if (notify) notifyListeners();
  }
}
