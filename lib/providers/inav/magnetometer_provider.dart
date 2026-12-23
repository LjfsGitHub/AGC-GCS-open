import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:vector_math/vector_math_64.dart' as vm;

import '../../models/inav/inav_calibration_data.dart';
import '../../models/inav/inav_setup_models.dart';
import '../../services/inav/inav_page_activity.dart';
import '../../providers/msp_provider.dart';
import '../../services/inav/magnetometer_service.dart'
    show InavBoardAlignment, InavMagnetometerService;
import '../../services/inav/setup_service.dart';
import '../../services/msp/msp_settings_service.dart';

class InavMagnetometerProvider with ChangeNotifier {
  final MspProvider _msp;
  late final InavMagnetometerService _service =
      InavMagnetometerService(_msp.client);
  late final InavSetupService _setupService = InavSetupService(_msp.client);
  late final MspSettingsService _settings = MspSettingsService(_msp.client);

  bool _isLoading = false;
  bool _isSaving = false;
  String? _error;
  InavBoardAlignment? _alignment;
  InavCalibrationData? _calibration;
  InavAttitude? _attitude;
  Timer? _pollTimer;
  bool _busy = false;
  bool _disposed = false;

  /// 当前混控预设 id（-1/未知时 3D 用 `fallback`）。
  ///
  /// 官方 `magnetometer.js:721-737` 从 `FC.MIXER_CONFIG.appliedMixerPreset`
  /// 反查机型；之前我方固定传 `twin_plane`，四轴用户看到的是固定翼模型。
  int? _appliedMixerPreset;
  int? get appliedMixerPreset => _appliedMixerPreset;

  /// 板对齐可编辑值（度），与参考 align_board_* 一致，保存时乘 10 写入
  int _boardRollDeg = 0;
  int _boardPitchDeg = 0;
  int _boardYawDeg = 0;

  bool get isLoading => _isLoading;
  bool get isSaving => _isSaving;
  String? get error => _error;
  InavBoardAlignment? get alignment => _alignment;
  InavCalibrationData? get calibration => _calibration;
  InavAttitude? get attitude => _attitude;
  /// 罗盘对齐预设（固件 `sensor_align_e`，0=ALIGN_DEFAULT … 8=CW270_DEG_FLIP）。
  /// 官方 `tabs/magnetometer.js:200` 的 `getAxisDegreeWithPreset` 与之一一对应。
  int _alignMagPreset = 0;

  /// `align_mag_roll/pitch/yaw`（0.1° 存储，这里按整度编辑，与官方滑块一致）。
  int _magRollDeg = 0;
  int _magPitchDeg = 0;
  int _magYawDeg = 0;

  /// true = 用预设（align_mag），false = 用三个自定义角度。
  /// 官方语义：动一下滑块就切到自定义；选预设则把三个角度写 0。
  bool _magUsePreset = true;

  /// 该链路是否读到了自定义角度设置（老固件可能没有）。
  bool _magAnglesSupported = false;

  /// 3D 里要显示的磁力计型号 / 芯片 / 轴（官方 `#element_to_show`，0..29）。
  /// 官方 `tabs/magnetometer.js:492-497` 只改 `self.elementToShow` 后重渲染，
  /// **不写固件**，所以这里也只做本地状态。
  int _elementToShow = 0;

  int get alignMagPreset => _alignMagPreset;
  int get magRollDeg => _magRollDeg;
  int get magPitchDeg => _magPitchDeg;
  int get magYawDeg => _magYawDeg;
  bool get magUsePreset => _magUsePreset;
  bool get magAnglesSupported => _magAnglesSupported;
  int get elementToShow => _elementToShow;

  /// 与官方 `comment_sensor_mag_*` 同义的 CLI 预览串。
  ///
  /// 注意 yaw 的 `+1` 占位：官方 `updateMagCliString`（`magnetometer.js:296-308`）
  /// 只在**三个角度全为 0** 时给 yaw 加 1（0.1°），用于强制固件走角度模式
  /// 而不是回落到预设。之前这里写成「yaw 为 0 就加 1」，在 roll/pitch 非 0 时
  /// 会多算 0.1°，与固件实际写入值不一致。
  String get cliMagString {
    if (_magUsePreset) return 'align_mag=$_alignMagPreset';
    final allZero = _magRollDeg == 0 && _magPitchDeg == 0 && _magYawDeg == 0;
    return 'align_mag_roll=${_magRollDeg * 10} '
        'align_mag_pitch=${_magPitchDeg * 10} '
        'align_mag_yaw=${_magYawDeg * 10 + (allZero ? 1 : 0)}';
  }

  int get boardRollDeg => _boardRollDeg;
  int get boardPitchDeg => _boardPitchDeg;
  int get boardYawDeg => _boardYawDeg;
  String get cliBoardString =>
      'align_board_roll=${_boardRollDeg * 10} align_board_pitch=${_boardPitchDeg * 10} align_board_yaw=${_boardYawDeg * 10}';

  InavMagnetometerProvider({required MspProvider mspProvider, this.activity})
      : _msp = mspProvider;

  /// 页面可见性（见 [InavPageActivity]）：不可见时跳过这一拍姿态轮询。
  final InavPageActivity? activity;
  bool get _visible =>
      activity == null || activity!.isActive('magnetometer');

  Future<void> load() async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      _msp.client.start();
      try {
        _alignment = await _service.readBoardAlignment();
        _boardRollDeg = (_alignment!.alignRoll / 10).round();
        _boardPitchDeg = (_alignment!.alignPitch / 10).round();
        _boardYawDeg = (_alignment!.alignYaw / 10).round();
      } catch (_) {
        // 部分固件可能不支持 MSP_BOARD_ALIGNMENT
      }
      _calibration = await _service.loadCalibrationData();
      _attitude = await _setupService.readAttitude();
      try {
        _appliedMixerPreset = await _setupService.readAppliedMixerPreset();
      } catch (_) {
        // 老固件没有 MSP2_INAV_MIXER 时保持 null（3D 走 fallback 模型）。
      }
      await _loadMagAlignment();
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// 读 `align_mag` + `align_mag_roll/pitch/yaw`。
  ///
  /// 官方 `tabs/magnetometer.js:60-92` 就是这三条 + 预设序号。角度非 0 时
  /// 固件会忽略 `align_mag`，所以用「角度是否全 0」来还原预设/自定义模式。
  Future<void> _loadMagAlignment() async {
    try {
      final preset = await _settings.getValueByName('align_mag');
      if (preset is num) _alignMagPreset = preset.toInt();
    } catch (_) {
      // 老固件 / 无磁力计：保持默认
    }
    int? roll, pitch, yaw;
    try {
      final v = await _settings.getValueByName('align_mag_roll');
      if (v is num) roll = v.toInt();
      final v2 = await _settings.getValueByName('align_mag_pitch');
      if (v2 is num) pitch = v2.toInt();
      final v3 = await _settings.getValueByName('align_mag_yaw');
      if (v3 is num) yaw = v3.toInt();
    } catch (_) {
      roll = null;
    }
    if (roll != null && pitch != null && yaw != null) {
      _magAnglesSupported = true;
      _magRollDeg = (roll / 10).round();
      _magPitchDeg = (pitch / 10).round();
      _magYawDeg = (yaw / 10).round();
      // 官方：yaw 会写 +1 的"占位值"来强制走角度模式，这里按非零判定
      _magUsePreset = roll == 0 && pitch == 0 && yaw == 0;
      // 预设模式下显示值要叠加飞控朝向（官方 process_html 末尾的
      // updateMagOrientationWithPreset），否则飞控有对齐时滑杆值会偏。
      if (_magUsePreset) _applyPresetDegrees();
    } else {
      _magAnglesSupported = false;
      _magUsePreset = true;
    }
  }

  void setAlignMagPreset(int preset) {
    _alignMagPreset = preset.clamp(0, 8);
    _magUsePreset = true;
    // 官方选预设时会把三个角度显示成预设对应的值（叠加飞控朝向后），保存写 0。
    _applyPresetDegrees();
    notifyListeners();
  }

  /// 把当前预设换算成滑杆显示用的三个角度。
  ///
  /// 官方 `updateMagOrientationWithPreset`（`magnetometer.js:265-270`）只在
  /// `isSavePreset` 为真时执行，并且用 `getAxisDegreeWithPresetAndBoardOrientation`：
  /// 预设角度是**相对飞控**的，飞控自身有 board 对齐时必须先合成，否则滑杆显示的
  /// 角度与 3D 里看到的不一致。
  void _applyPresetDegrees() {
    final d = _presetDegrees(_alignMagPreset);
    final boardZero =
        _boardRollDeg == 0 && _boardPitchDeg == 0 && _boardYawDeg == 0;
    final r = boardZero
        ? (d.$1, d.$2, d.$3)
        : _presetDegreesWithBoard(pitch: d.$1, roll: d.$2, yaw: d.$3);
    _magPitchDeg = r.$1;
    _magRollDeg = r.$2;
    _magYawDeg = r.$3;
  }

  /// 官方 `getAxisDegreeWithPresetAndBoardOrientation`（`magnetometer.js:224-263`）。
  ///
  /// 用 THREE.js 的 `Euler(x, y, z, 'YXZ')`（即 R = Ry·Rx·Rz）构造两个旋转，
  /// `matrix.premultiply(matrix1)` 后按 **YXZ 顺序**回读欧拉角。
  (int, int, int) _presetDegreesWithBoard({
    required int pitch,
    required int roll,
    required int yaw,
  }) {
    final mag = _rotYxz(
      -_toRad(pitch - 180),
      _toRad(-180 - yaw),
      _toRad(roll.toDouble()),
    );
    final board = _rotYxz(
      _toRad(_boardPitchDeg.toDouble()),
      _toRad(-_boardYawDeg.toDouble()),
      _toRad(_boardRollDeg.toDouble()),
    );
    // premultiply(matrix1) 等价于 matrix = matrix1 · matrix
    final m = board.multiplied(mag);
    final s = m.storage;
    // vector_math 列主序：storage[col*4 + row]
    final m11 = s[0], m13 = s[8];
    final m21 = s[1], m22 = s[5], m23 = s[9];
    final m31 = s[2], m33 = s[10];

    final yRad = math.asin((-m23).clamp(-1.0, 1.0));
    double xRad;
    double zRad;
    if (m23.abs() < 0.9999999) {
      xRad = math.atan2(m13, m33);
      zRad = math.atan2(m21, m22);
    } else {
      xRad = math.atan2(-m31, m11);
      zRad = 0;
    }

    final outPitch = _toUpperRange((-xRad * 180 / math.pi).round() + 180, 180);
    final outYaw =
        _toUpperRange((-180 - yRad * 180 / math.pi).round(), 359);
    final outRoll = _toUpperRange((zRad * 180 / math.pi).round(), 180);
    return (outPitch, outRoll, outYaw);
  }

  static vm.Matrix4 _rotYxz(double xRad, double yRad, double zRad) =>
      vm.Matrix4.rotationY(yRad) *
      vm.Matrix4.rotationX(xRad) *
      vm.Matrix4.rotationZ(zRad);

  static double _toRad(num deg) => deg * math.pi / 180.0;

  /// 官方 `toUpperRange`（`magnetometer.js:187-192`）。
  static int _toUpperRange(int input, int max) {
    var v = input;
    while (v > max) {
      v -= 360;
    }
    while (v + 360 <= max) {
      v += 360;
    }
    return v;
  }

  /// 官方 `getAxisDegreeWithPreset`：返回 (pitch, roll, yaw)。
  static (int, int, int) _presetDegrees(int preset) {
    switch (preset) {
      case 1:
        return (0, 0, 0);
      case 2:
        return (0, 0, 90);
      case 3:
        return (0, 0, 180);
      case 4:
        return (0, 0, 270);
      case 5:
        return (180, 0, 0);
      case 6:
        return (180, 0, 90);
      case 7:
        return (180, 0, 180);
      case 8:
        return (180, 0, 270);
      default:
        return (180, 0, 270);
    }
  }

  void updateMagRoll(int deg) {
    _magRollDeg = deg.clamp(-180, 360);
    _magUsePreset = false;
    notifyListeners();
  }

  void updateMagPitch(int deg) {
    _magPitchDeg = deg.clamp(-180, 360);
    _magUsePreset = false;
    notifyListeners();
  }

  void updateMagYaw(int deg) {
    _magYawDeg = deg.clamp(-180, 360);
    _magUsePreset = false;
    notifyListeners();
  }

  void startPolling({Duration interval = const Duration(milliseconds: 40)}) {
    _pollTimer?.cancel();
    // 对齐官方 tabs/magnetometer.js:610 —— 40ms，罗盘球体才跟手
    _pollTimer = Timer.periodic(interval, (_) async {
      if (_busy || _disposed || !_visible) return;
      _busy = true;
      try {
        _msp.client.start();
        final a = await _setupService.readAttitude(
          realtime: true,
          timeout: const Duration(milliseconds: 300),
          retries: 0,
        );
        if (_disposed) return;
        _attitude = a;
        notifyListeners();
      } catch (_) {
      } finally {
        _busy = false;
      }
    });
  }

  void stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  void updateBoardRoll(int deg) {
    _boardRollDeg = deg.clamp(-180, 360);
    // 官方 `updateBoardRollAxis` 末尾会调 `updateMagOrientationWithPreset()`：
    // 飞控朝向变了，预设模式的滑杆显示值也要跟着变。
    if (_magUsePreset) _applyPresetDegrees();
    notifyListeners();
  }

  void updateBoardPitch(int deg) {
    _boardPitchDeg = deg.clamp(-180, 360);
    if (_magUsePreset) _applyPresetDegrees();
    notifyListeners();
  }

  void updateBoardYaw(int deg) {
    _boardYawDeg = deg.clamp(-180, 360);
    if (_magUsePreset) _applyPresetDegrees();
    notifyListeners();
  }

  /// 切换 3D 里要显示的磁力计型号（官方 `#element_to_show`，`magnetometer.js:492-497`）。
  /// 只影响预览，不写固件。
  void setElementToShow(int value) {
    final v = value.clamp(0, 29);
    if (v == _elementToShow) return;
    _elementToShow = v;
    notifyListeners();
  }

  Future<void> saveBoardAndCommit() async {
    if (_alignment == null) return;
    _isSaving = true;
    _error = null;
    notifyListeners();
    try {
      _msp.client.start();
      await _service.saveBoardAlignment(InavBoardAlignment(
        alignRoll: _boardRollDeg * 10,
        alignPitch: _boardPitchDeg * 10,
        alignYaw: _boardYawDeg * 10,
      ));
      await _saveMagAlignmentSettings();
      await _service.commit();
      // 官方 `tabs/magnetometer.js:112-168`：saveChain 末端 saveToEeprom 后
      // setExitPoint(reboot) → MSP_SET_REBOOT → GUI.handleReconnect 重连。
      // 飞控常在回 ACK 前就重启，reboot/reconnect 失败不能把「保存成功」翻车。
      try {
        await _service.reboot();
        await _msp.reconnectAfterReboot();
      } catch (_) {}
      _alignment = InavBoardAlignment(
        alignRoll: _boardRollDeg * 10,
        alignPitch: _boardPitchDeg * 10,
        alignYaw: _boardYawDeg * 10,
      );
    } catch (e) {
      _error = e.toString();
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  /// 保存 `align_mag` / 三个角度，语义逐条对齐官方
  /// `tabs/magnetometer.js:130-155`：
  /// - 预设模式：角度全部写 0；
  /// - 自定义模式：角度 ×10，且三个都为 0 时 yaw 写 1（强制走角度模式）。
  Future<void> _saveMagAlignmentSettings() async {
    try {
      await _settings.setValueByName('align_mag', _alignMagPreset);
    } catch (_) {
      // 没有该设置（无磁力计固件）就跳过
    }
    if (!_magAnglesSupported) return;
    try {
      if (_magUsePreset) {
        await _settings.setValueByName('align_mag_roll', 0);
        await _settings.setValueByName('align_mag_pitch', 0);
        await _settings.setValueByName('align_mag_yaw', 0);
      } else {
        final allZero = _magRollDeg == 0 && _magPitchDeg == 0 && _magYawDeg == 0;
        await _settings.setValueByName('align_mag_roll', _magRollDeg * 10);
        await _settings.setValueByName('align_mag_pitch', _magPitchDeg * 10);
        await _settings
            .setValueByName('align_mag_yaw', _magYawDeg * 10 + (allZero ? 1 : 0));
      }
    } catch (e) {
      _error = e.toString();
    }
  }

  /// 测试注入：不走 MSP，直接把状态摆成「已连上且有数据」。
  @visibleForTesting
  void debugSeed({
    InavAttitude? attitude,
    int boardRoll = 0,
    int boardPitch = 0,
    int boardYaw = 0,
    int alignMagPreset = 0,
    int magRoll = 0,
    int magPitch = 0,
    int magYaw = 0,
    bool magUsePreset = true,
    bool magAnglesSupported = true,
  }) {
    _alignment = InavBoardAlignment(
      alignRoll: boardRoll * 10,
      alignPitch: boardPitch * 10,
      alignYaw: boardYaw * 10,
    );
    _attitude = attitude;
    _boardRollDeg = boardRoll;
    _boardPitchDeg = boardPitch;
    _boardYawDeg = boardYaw;
    _alignMagPreset = alignMagPreset;
    _magAnglesSupported = magAnglesSupported;
    _magUsePreset = magUsePreset;
    if (magUsePreset) {
      _applyPresetDegrees();
    } else {
      _magRollDeg = magRoll;
      _magPitchDeg = magPitch;
      _magYawDeg = magYaw;
    }
    notifyListeners();
  }

  Future<void> startMagCalibration() async {    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      _msp.client.start();
      await _service.startMagCalibration();
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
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
