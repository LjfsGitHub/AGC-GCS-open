import 'dart:async';
import 'dart:math' as math;
import 'dart:io' show Platform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../elrs/elrs_rc_pipeline.dart';
import '../elrs/joystick_hand_mode.dart';
import '../elrs/model/elrs_channel_models.dart';
import '../l10n/app_localizations.dart';
import '../protocol/mavlink_command_builder.dart';
import '../protocol/mavlink_data_decoder.dart';
import '../providers/telemetry_provider.dart';
import '../services/connection_service.dart'
    show ConnectionService, ConnectionType, ProtocolType;
import '../services/storage_service.dart';
import '../services/virtual_joystick_rc_preview.dart';
import '../utils/keyboard_state_recovery.dart';
import '../utils/rc_crsf_channels.dart';
import 'elrs/elrs_aux_channel_slider.dart';
import 'rc_primary_channels_around_sticks.dart';
import 'shared_stick_ui.dart';
import '../services/physical_joystick_service.dart';
import 'virtual_joystick_stick.dart';
import 'virtual_joystick_strip.dart';
import '../utils/app_text.dart';
import '../theme/agc_tokens.dart';

/// 虚拟双摇杆 UI；默认 25Hz 发送，4G 数传链路降为 2Hz 以减轻带宽与延迟压力。
/// 默认仅在触摸/键盘时发 MANUAL_CONTROL（不持续占用物理 RC）。
/// 「无接收机直接控制」时对所有机型（多旋翼/固定翼/车/船等）持续发 RC_CHANNELS_OVERRIDE，与 MP 摇杆一致。
/// 由 VirtualJoystickOverlayManager 放入 MaterialApp.builder 的 Stack，不返回 Positioned（由管理器包一层）。
/// [telemetryProvider] 由管理器传入，不在 build 内 context.watch。
class VirtualJoystickOverlay extends StatefulWidget {
  final ConnectionService connectionService;
  final TelemetryProvider? telemetryProvider;
  final double overlayHeight;
  final double joystickHeight;
  final void Function(double dx, double dy)? onPositionChanged;

  const VirtualJoystickOverlay({
    super.key,
    required this.connectionService,
    this.telemetryProvider,
    required this.overlayHeight,
    required this.joystickHeight,
    this.onPositionChanged,
  });

  @override
  State<VirtualJoystickOverlay> createState() => _VirtualJoystickOverlayState();
}

class _VirtualJoystickOverlayState extends State<VirtualJoystickOverlay> {
  static const double _kMavSideVertBarToStickGap = 2.0 + 10.0;
  static const double _kMavStickInnerGap = 10.0;
  static const double _kMavOuterPaddingH = 18.0;
  static const double _kMavAuxControlCellWidth = 46.0;
  static const double _kMavAuxControlCellCompactWidth = 40.0;
  static const double _kMavAuxChannelCellWidth = 40.0;
  static const double _kMavAuxChannelCellCompactWidth = 36.0;
  static const double _kMavAuxCellGap = 3.0;
  static const double _kMavAuxCellCompactGap = 2.0;
  static const String _kPadOffsetLeftKey = 'virtual_overlay_pad_left';
  static const String _kPadOffsetRightKey = 'virtual_overlay_pad_right';
  static const String _kGlobalOffsetDxKey = 'virtual_joystick_offset_dx';
  static const String _kGlobalOffsetDyKey = 'virtual_joystick_offset_dy';
  static const String _kDirectControlKey = 'virtual_joystick_direct_control';
  static const Duration _kRcSendPeriodDefault =
      Duration(milliseconds: 40); // 25Hz
  static const Duration _kRcSendPeriodDtuCloud =
      Duration(milliseconds: 500); // 2Hz

  final StorageService _storage = StorageService();
  Timer? _timer;
  VoidCallback? _connectionUiEpochListener;
  bool _enabled = false;

  /// 无接收机直接控制：开启后持续发送 RC_CHANNELS_OVERRIDE，无需触摸摇杆或连接物理接收机。
  bool _directControl = false;
  VirtualJoystickHandMode _handMode = VirtualJoystickHandMode.american;
  bool _throttleCenter = true;
  bool _keyboardControlEnabled = false; // 键盘控制开关
  bool _keyboardHideUi = false; // 键盘控制时隐藏摇杆 UI（仅电脑端）
  bool _keyboardHandlerRegistered = false;
  bool _joystickPro = true; // UI 模式：pro / simple(车船)

  bool get _isRoverBoatMode => !_joystickPro;

  double _leftX = 0.0, _leftY = 0.0;
  double _rightX = 0.0, _rightY = 0.0;

  bool _leftActive = false;
  bool _rightActive = false;

  double _padOffsetLeft = 0.0;
  double _padOffsetRight = 0.0;
  double _globalOffsetDx = 0.0;
  double _globalOffsetDy = 0.0;

  // 键盘控制状态
  final Set<LogicalKeyboardKey> _pressedKeys = <LogicalKeyboardKey>{};
  bool _keyboardActive = false; // 是否有键盘按键被按下
  bool _ch5High = false;
  int _ch6Pos = 1;
  int _ch7Pos = 1;
  int _ch8Pos = 1;
  double _ch9Norm = 0.5;
  double _ch10Norm = 0.5;
  bool _rcOverrideSent = false;

  /// 车船模式：用户曾拨动过摇杆；自动回中松手后需持续发 1500，不能立刻 RC 释放。
  bool _roverStickTouched = false;

  bool get _isDtuCloudTelemetryLink =>
      widget.connectionService.currentType == ConnectionType.dtuCloud;

  Duration get _rcSendPeriod =>
      _isDtuCloudTelemetryLink ? _kRcSendPeriodDtuCloud : _kRcSendPeriodDefault;

  @override
  void initState() {
    super.initState();
    _loadSettings();
    _connectionUiEpochListener = () {
      if (_timer == null) return;
      final telemetry = widget.telemetryProvider;
      if (telemetry != null) {
        _startTimer(telemetry);
      }
    };
    widget.connectionService.connectionUiEpoch
        .addListener(_connectionUiEpochListener!);
  }

  void _syncKeyboardHandlerRegistration() {
    if (!_isDesktopPlatform()) return;
    final shouldListen = _keyboardControlEnabled && _enabled;
    if (shouldListen && !_keyboardHandlerRegistered) {
      HardwareKeyboard.instance.addHandler(_handleKeyEvent);
      _keyboardHandlerRegistered = true;
    } else if (!shouldListen && _keyboardHandlerRegistered) {
      HardwareKeyboard.instance.removeHandler(_handleKeyEvent);
      _keyboardHandlerRegistered = false;
    }
  }

  Future<void> _loadSettings() async {
    if (!_storage.isInitialized) await _storage.init();
    if (!mounted) return;
    setState(() {
      _enabled = _storage.getVirtualJoystickEnabled();
      _directControl = _storage.getBool(_kDirectControlKey, false);
      final idx = _storage.getInt('virtual_joystick_hand_mode', 0);
      if (idx >= 0 && idx < VirtualJoystickHandMode.values.length) {
        _handMode = VirtualJoystickHandMode.values[idx];
      }
      _throttleCenter =
          _storage.getBool('virtual_joystick_throttle_center', true);
      _keyboardControlEnabled = _storage.getBool(
          StorageService.keyVirtualJoystickKeyboardEnabled, false);
      _keyboardHideUi = _storage.getVirtualJoystickKeyboardHideUi();
      _joystickPro =
          (_storage.getString('virtual_joystick_ui_mode') ?? 'pro') != 'simple';
      _applyDefaultStickNeutral();
      _globalOffsetDx = _storage.getDouble(_kGlobalOffsetDxKey, 0.0);
      _globalOffsetDy = _storage.getDouble(_kGlobalOffsetDyKey, 0.0);
      final hasPadOffsets = _storage.containsKey(_kPadOffsetLeftKey) ||
          _storage.containsKey(_kPadOffsetRightKey);
      if (hasPadOffsets) {
        _padOffsetLeft =
            double.tryParse(_storage.getString(_kPadOffsetLeftKey) ?? '0') ?? 0;
        _padOffsetRight =
            double.tryParse(_storage.getString(_kPadOffsetRightKey) ?? '0') ??
                0;
      } else {
        final legacyDx = _storage.getDouble('virtual_joystick_offset_dx', 0.0);
        _padOffsetLeft = legacyDx.clamp(-140.0, 140.0);
        _padOffsetRight = legacyDx.clamp(-140.0, 140.0);
        unawaited(_savePadOffsets());
      }
    });
    _syncKeyboardHandlerRegistration();
  }

  Future<void> _savePadOffsets() async {
    if (!_storage.isInitialized) return;
    await _storage.setString(
        _kPadOffsetLeftKey, _padOffsetLeft.toStringAsFixed(1));
    await _storage.setString(
        _kPadOffsetRightKey, _padOffsetRight.toStringAsFixed(1));
  }

  void _onLeftPadDrag(DragUpdateDetails details) {
    if (mounted) {
      setState(() {
        _padOffsetLeft =
            (_padOffsetLeft + details.delta.dx).clamp(-140.0, 140.0);
      });
    }
  }

  void _onRightPadDrag(DragUpdateDetails details) {
    if (mounted) {
      setState(() {
        _padOffsetRight =
            (_padOffsetRight + details.delta.dx).clamp(-140.0, 140.0);
      });
    }
  }

  void _onGlobalDragStart() {
    _globalOffsetDx = _storage.getDouble(_kGlobalOffsetDxKey, 0.0);
    _globalOffsetDy = _storage.getDouble(_kGlobalOffsetDyKey, 0.0);
  }

  void _onGlobalDragUpdate(DragUpdateDetails details, Size screenSize) {
    final nextDx = (_globalOffsetDx + details.delta.dx)
        .clamp(-screenSize.width * 0.5, screenSize.width * 0.5);
    final nextDy = (_globalOffsetDy - details.delta.dy)
        .clamp(-screenSize.height * 0.35, screenSize.height * 0.5);
    _globalOffsetDx = nextDx;
    _globalOffsetDy = nextDy;
    if (mounted) {
      widget.onPositionChanged?.call(_globalOffsetDx, _globalOffsetDy);
    }
  }

  Future<void> _onGlobalDragEnd() async {
    if (!_storage.isInitialized) return;
    await _storage.setDouble(_kGlobalOffsetDxKey, _globalOffsetDx);
    await _storage.setDouble(_kGlobalOffsetDyKey, _globalOffsetDy);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadSettings();
  }

  bool get _holdRoverBoatNeutral =>
      _isRoverBoatMode && _enabled && _throttleCenter && _roverStickTouched;

  void _clearRoverStickSession() {
    _roverStickTouched = false;
  }

  /// 车船条带松手：同步回中并立即发一帧 1500，避免等 40ms 定时器或误发 RC 释放。
  void _sendRoverOverrideNow(TelemetryProvider telemetry) {
    if (!widget.connectionService.isConnected) return;
    final proto = widget.connectionService.detectedProtocol;
    if (proto != ProtocolType.mavlink && proto != ProtocolType.mavlink2) return;
    final fcT = telemetry.resolveMavlinkAutopilotCommandTarget();
    _sendFullRcOverride(telemetry, fcT.$1, fcT.$2);
  }

  void _onStripActiveChanged({
    required bool isThrottleStrip,
    required bool active,
    required TelemetryProvider telemetry,
  }) {
    if (active && _isRoverBoatMode) {
      _roverStickTouched = true;
    }
    final released = !active;
    setState(() {
      if (isThrottleStrip) {
        _leftActive = active;
        if (released && _isRoverBoatMode && _throttleCenter) {
          _leftX = 0.0;
          _leftY = 0.5;
        }
      } else {
        _rightActive = active;
        if (released && _isRoverBoatMode) {
          _rightX = 0.0;
          _rightY = 0.0;
        }
      }
    });
    if (released && _isRoverBoatMode && _throttleCenter && _roverStickTouched) {
      _sendRoverOverrideNow(telemetry);
    }
    _publishLocalRcPreview();
    _updateTimerState(telemetry);
  }

  void _updateTimerState(TelemetryProvider telemetry) {
    // 直连模式也仅在用户实际拨杆/按键时发送 RC；空闲时不启动定时器。
    final holdRoverBoatNeutral = _holdRoverBoatNeutral;
    final hasInput = _leftActive ||
        _rightActive ||
        _keyboardActive ||
        _hasAuxOverride ||
        holdRoverBoatNeutral;
    if (hasInput && _timer == null) {
      _startTimer(telemetry);
    } else if (!hasInput && _timer != null) {
      _timer?.cancel();
      _timer = null;
      // 发送 RC_CHANNELS_OVERRIDE 全通道 65535 以立即释放覆盖，否则需等待 RC_OVERRIDE_TIME 秒
      _sendRcRelease(telemetry);
    }
  }

  /// 发送 RC_CHANNELS_OVERRIDE 全通道 65535，释放 MAVLink 覆盖、恢复飞控/SITL 内部 RC。
  void _sendRcRelease(TelemetryProvider telemetry) {
    if (!widget.connectionService.isConnected) return;
    final proto = widget.connectionService.detectedProtocol;
    if (proto != ProtocolType.mavlink && proto != ProtocolType.mavlink2) return;
    final fcT = telemetry.resolveMavlinkAutopilotCommandTarget();
    final targetSystem = fcT.$1;
    final targetComponent = fcT.$2;
    final releaseChannels =
        List<int>.filled(18, 65535); // UINT16_MAX = 忽略，释放回飞控/SITL 内部 RC
    MavlinkCommandBuilder.sendRcChannelsOverride(
      widget.connectionService,
      targetSystem,
      targetComponent,
      releaseChannels,
    );
    VirtualJoystickRcPreview.instance.clear();
  }

  void _startTimer(TelemetryProvider telemetry) {
    _timer?.cancel();
    _timer = Timer.periodic(_rcSendPeriod, (_) {
      if (PhysicalJoystickService.isActive) return;
      final hasPrimaryInput = _leftActive || _rightActive || _keyboardActive;
      final holdRoverBoatNeutral = _holdRoverBoatNeutral;
      // 默认仅在触摸/键盘活跃时发送，避免意外覆盖物理 RC；无接收机直接控制模式则持续发送。
      // 车船模式的油门中位是“停止/中立”，松手后需要继续覆盖 1500，否则飞控会回到物理接收机低油门。
      if (!hasPrimaryInput &&
          !_hasAuxOverride &&
          !_directControl &&
          !holdRoverBoatNeutral) {
        _timer?.cancel();
        _timer = null;
        if (_rcOverrideSent) {
          _sendRcRelease(telemetry);
          _rcOverrideSent = false;
        }
        return;
      }
      if (!widget.connectionService.isConnected) return;
      final proto = widget.connectionService.detectedProtocol;
      if (proto != ProtocolType.mavlink && proto != ProtocolType.mavlink2) {
        return;
      }
      final fcT = telemetry.resolveMavlinkAutopilotCommandTarget();
      final targetSystem = fcT.$1;
      final targetComponent = fcT.$2;

      if (_directControl) {
        // 直连：仅在实际拨杆时发 RC；空闲必须释放，否则 QLOITER/AUTO 会被锁死油门。
        // 车船自动回中松手后仍需保持 1500 覆盖。
        if (!hasPrimaryInput && !_hasAuxOverride && !holdRoverBoatNeutral) {
          if (_rcOverrideSent) {
            _sendRcRelease(telemetry);
            _rcOverrideSent = false;
          }
        } else {
          _sendFullRcOverride(telemetry, targetSystem, targetComponent);
        }
      } else if (hasPrimaryInput || holdRoverBoatNeutral) {
        if (_isRoverBoatMode) {
          _sendFullRcOverride(telemetry, targetSystem, targetComponent);
          return;
        }
        // ArduPlane/垂起不响应 MANUAL_CONTROL，需走 RC 通道覆盖。
        if (_prefersRcChannelsOverride(telemetry)) {
          _sendFullRcOverride(telemetry, targetSystem, targetComponent);
          return;
        }
        final eff = _effectiveStickValues();
        int xSend;
        int ySend;
        int zSend;
        int rSend;
        if (_isRoverBoatMode) {
          // 车船模式：左 Y 油门、右 X 转向
          final steerNorm = eff.rightX.clamp(-1.0, 1.0);
          final throttleNorm = eff.leftY.clamp(0.0, 1.0);
          xSend = 0;
          ySend = (steerNorm * 1000).round().clamp(-1000, 1000);
          zSend = (throttleNorm * 1000).round().clamp(0, 1000);
          rSend = 0;
        } else {
          // ArduRover GCS_MAVLINK_Rover::handle_manual_control_axes 仅：
          //   packet.y → channel_steer，packet.z → channel_throttle；x、r 不使用。
          // 多旋翼美国手把「转向」放在左横杆(偏航→r)，Rover 上无效；RCIN1 等直通则仍跟 RC1。
          final american = _handMode == VirtualJoystickHandMode.american;
          final roll = american ? eff.rightX : eff.leftX;
          final pitch = american ? eff.rightY : eff.leftY;
          final yaw = american ? eff.leftX : eff.rightX;
          final thrust = american ? eff.leftY : eff.rightY;
          final pitchInt = (pitch * 1000).round().clamp(-1000, 1000);
          final rollInt = (roll * 1000).round().clamp(-1000, 1000);
          final thrustInt = (thrust * 1000).round().clamp(0, 1000);
          final yawInt = (yaw * 1000).round().clamp(-1000, 1000);
          xSend = pitchInt;
          ySend = rollInt;
          zSend = thrustInt;
          rSend = yawInt;
          final mt = telemetry.telemetryData.mavType;
          final roverLike = _isRoverLike(mt);
          if (roverLike) {
            final steerNorm = (roll + yaw).clamp(-1.0, 1.0);
            ySend = (steerNorm * 1000).round().clamp(-1000, 1000);
            zSend = thrustInt;
            xSend = 0;
            rSend = 0;
          }
        }

        MavlinkCommandBuilder.sendManualControl(
          widget.connectionService,
          targetSystem,
          targetComponent,
          xSend,
          ySend,
          zSend,
          rSend,
          0,
        );
      }

      if (!_directControl && _hasAuxOverride) {
        final preview = _previewChannelsPwm();
        final channels = List<int>.filled(18, 65535);
        channels[4] = preview[4];
        channels[5] = preview[5];
        channels[6] = preview[6];
        channels[7] = preview[7];
        channels[8] = preview[8];
        channels[9] = preview[9];
        MavlinkCommandBuilder.sendRcChannelsOverride(
          widget.connectionService,
          targetSystem,
          targetComponent,
          channels,
        );
        _rcOverrideSent = true;
      } else if (!_directControl && _rcOverrideSent) {
        _sendRcRelease(telemetry);
        _rcOverrideSent = false;
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    if (_connectionUiEpochListener != null) {
      widget.connectionService.connectionUiEpoch
          .removeListener(_connectionUiEpochListener!);
    }
    if (_keyboardHandlerRegistered) {
      HardwareKeyboard.instance.removeHandler(_handleKeyEvent);
      _keyboardHandlerRegistered = false;
    }
    super.dispose();
  }

  /// 处理键盘事件
  bool _handleKeyEvent(KeyEvent event) {
    if (!_keyboardControlEnabled || !_enabled) return false;
    if (primaryFocusIsTextInput()) return false;

    // 只处理桌面平台
    if (!_isDesktopPlatform()) return false;

    if (event is KeyDownEvent) {
      if (_isMovementKey(event.logicalKey)) {
        setState(() {
          _pressedKeys.add(event.logicalKey);
          _keyboardActive = true;
        });
        _updateJoystickFromKeyboard();
        return true;
      }
    } else if (event is KeyUpEvent) {
      if (_isMovementKey(event.logicalKey)) {
        setState(() {
          _pressedKeys.remove(event.logicalKey);
          if (_pressedKeys.isEmpty) {
            _keyboardActive = false;
          }
        });
        _updateJoystickFromKeyboard();
        return true;
      }
    }
    return false;
  }

  static (double, double) _clampUnitDisk(double x, double y) {
    final d = math.sqrt(x * x + y * y);
    if (d <= 1.0 || d == 0) return (x, y);
    final s = 1.0 / d;
    return (x * s, y * s);
  }

  /// 判断是否为移动控制按键
  bool _isMovementKey(LogicalKeyboardKey key) {
    return key == LogicalKeyboardKey.keyW ||
        key == LogicalKeyboardKey.keyS ||
        key == LogicalKeyboardKey.keyA ||
        key == LogicalKeyboardKey.keyD ||
        key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight;
  }

  /// 根据键盘输入更新摇杆值
  void _updateJoystickFromKeyboard() {
    double leftX = 0.0;
    double leftY = 0.0;
    double rightX = 0.0;
    double rightY = 0.0;

    if (_isRoverBoatMode) {
      if (_pressedKeys.contains(LogicalKeyboardKey.keyW) ||
          _pressedKeys.contains(LogicalKeyboardKey.arrowUp)) {
        leftY = 1.0;
      } else if (_pressedKeys.contains(LogicalKeyboardKey.keyS) ||
          _pressedKeys.contains(LogicalKeyboardKey.arrowDown)) {
        leftY = -1.0;
      }
      if (_pressedKeys.contains(LogicalKeyboardKey.keyA) ||
          _pressedKeys.contains(LogicalKeyboardKey.arrowLeft)) {
        rightX = -1.0;
      } else if (_pressedKeys.contains(LogicalKeyboardKey.keyD) ||
          _pressedKeys.contains(LogicalKeyboardKey.arrowRight)) {
        rightX = 1.0;
      }
    } else {
      // WASD 控制左摇杆（偏航和油门/俯仰）
      if (_pressedKeys.contains(LogicalKeyboardKey.keyA)) {
        leftX = -1.0;
      } else if (_pressedKeys.contains(LogicalKeyboardKey.keyD)) {
        leftX = 1.0;
      }

      if (_pressedKeys.contains(LogicalKeyboardKey.keyW)) {
        leftY = 1.0;
      } else if (_pressedKeys.contains(LogicalKeyboardKey.keyS)) {
        leftY = -1.0;
      }

      // 方向键控制右摇杆（横滚和俯仰）
      if (_pressedKeys.contains(LogicalKeyboardKey.arrowLeft)) {
        rightX = -1.0;
      } else if (_pressedKeys.contains(LogicalKeyboardKey.arrowRight)) {
        rightX = 1.0;
      }

      if (_pressedKeys.contains(LogicalKeyboardKey.arrowUp)) {
        rightY = 1.0;
      } else if (_pressedKeys.contains(LogicalKeyboardKey.arrowDown)) {
        rightY = -1.0;
      }

      final leftClamped = _clampUnitDisk(leftX, leftY);
      leftX = leftClamped.$1;
      leftY = leftClamped.$2;
      final rightClamped = _clampUnitDisk(rightX, rightY);
      rightX = rightClamped.$1;
      rightY = rightClamped.$2;
    }

    final hasKeys = _pressedKeys.isNotEmpty;
    final wasKeyboardActive = _keyboardActive;
    setState(() {
      _leftX = leftX;
      _leftY = leftY;
      _rightX = rightX;
      _rightY = rightY;
      _keyboardActive = hasKeys;
      _leftActive = leftX != 0 || leftY != 0;
      _rightActive = rightX != 0 || rightY != 0;
      if (hasKeys && _isRoverBoatMode) {
        _roverStickTouched = true;
      }
      if (!hasKeys && wasKeyboardActive && _isRoverBoatMode) {
        if (_throttleCenter) {
          _leftY = 0.5;
          _leftX = 0.0;
        }
        _rightX = 0.0;
        _rightY = 0.0;
        _leftActive = false;
        _rightActive = false;
      }
    });
    _publishLocalRcPreview();
    final t = widget.telemetryProvider;
    if (t != null) {
      if (!hasKeys &&
          wasKeyboardActive &&
          _isRoverBoatMode &&
          _throttleCenter &&
          _roverStickTouched) {
        _sendRoverOverrideNow(t);
      }
      _publishLocalRcPreview();
      _updateTimerState(t);
    }
  }

  /// 判断是否为桌面平台
  bool _isDesktopPlatform() {
    try {
      return Platform.isWindows || Platform.isMacOS || Platform.isLinux;
    } catch (e) {
      return false;
    }
  }

  bool get _keyboardOnlyUiHidden =>
      _isDesktopPlatform() && _keyboardControlEnabled && _keyboardHideUi;

  void _syncSettingsFromStorage() {
    if (!_storage.isInitialized) return;
    final enabled = _storage.getVirtualJoystickEnabled();
    final directControl = _storage.getBool(_kDirectControlKey, false);
    final idx = _storage.getInt('virtual_joystick_hand_mode', 0);
    final handMode = idx >= 0 && idx < VirtualJoystickHandMode.values.length
        ? VirtualJoystickHandMode.values[idx]
        : VirtualJoystickHandMode.american;
    final throttleCenter =
        _storage.getBool('virtual_joystick_throttle_center', true);
    final keyboardEnabled = _storage.getBool(
        StorageService.keyVirtualJoystickKeyboardEnabled, false);
    final keyboardHideUi = _storage.getVirtualJoystickKeyboardHideUi();
    final joystickPro =
        (_storage.getString('virtual_joystick_ui_mode') ?? 'pro') != 'simple';
    if (_enabled != enabled ||
        _directControl != directControl ||
        _handMode != handMode ||
        _throttleCenter != throttleCenter ||
        _keyboardControlEnabled != keyboardEnabled ||
        _keyboardHideUi != keyboardHideUi ||
        _joystickPro != joystickPro) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() {
          _enabled = enabled;
          _directControl = directControl;
          _handMode = handMode;
          _throttleCenter = throttleCenter;
          _keyboardControlEnabled = keyboardEnabled;
          _keyboardHideUi = keyboardHideUi;
          _joystickPro = joystickPro;
          _applyDefaultStickNeutral();
        });
        _syncKeyboardHandlerRegistration();
        final t = widget.telemetryProvider;
        if (t != null) _updateTimerState(t);
      });
    }
  }

  Future<void> _setDirectControl(
      bool value, TelemetryProvider telemetry) async {
    if (!_storage.isInitialized) await _storage.init();
    await _storage.setBool(_kDirectControlKey, value);
    if (!mounted) return;
    setState(() => _directControl = value);
    _updateTimerState(telemetry);
  }

  ElrsRcConfigBundle _bundle() {
    return ElrsRcConfigBundle.fromStorageStrings(
      inputJson: _storage.getString(ElrsRcStorageKeys.input),
      mixJson: _storage.getString(ElrsRcStorageKeys.mix),
      outputJson: _storage.getString(ElrsRcStorageKeys.output),
      trimJson: _storage.getString(ElrsRcStorageKeys.trim),
    );
  }

  static bool _isRoverLike(int? mavType) {
    return mavType == MAVLinkDataDecoder.MAV_TYPE_ROVER ||
        mavType == MAVLinkDataDecoder.MAV_TYPE_GROUND_ROVER ||
        mavType == MAVLinkDataDecoder.MAV_TYPE_SURFACE_BOAT;
  }

  static int _mapAxisNormToMicros(double v01Signed, ElrsChannelOutputRow row) {
    var t = (v01Signed.clamp(-1.0, 1.0) + 1.0) * 0.5;
    if (row.reverse) t = 1.0 - t;
    final lo = row.minUs.clamp(172, 1810);
    final hi = row.maxUs.clamp(lo + 1, 1811);
    return (lo + t * (hi - lo)).round().clamp(172, 1811);
  }

  /// 全通道 RC 覆盖：多旋翼/固定翼/车/船等均通过 RCIN 驱动，不依赖 MANUAL_CONTROL。
  /// 脉宽使用 ArduPilot 标准 PWM 1000–2000（中位 1500），非 CRSF 172–1811。
  List<int> _buildRcOverrideChannels(TelemetryProvider telemetry) {
    final preview = _previewChannels();
    final channels = List<int>.filled(18, 65535);
    for (var i = 0; i < preview.length && i < 18; i++) {
      channels[i] = crsfMicrosToMavlinkPwm(preview[i]);
    }
    if (_isRoverBoatMode) {
      final eff = _effectiveStickValues();
      final steerNorm = eff.rightX.clamp(-1.0, 1.0);
      final throttleNorm = eff.leftY.clamp(0.0, 1.0);
      final out = _bundle().output;
      final steerRow = out.rows[0] ?? const ElrsChannelOutputRow();
      final thrRow = out.rows[2] ?? const ElrsChannelOutputRow();
      channels[0] =
          crsfMicrosToMavlinkPwm(_mapAxisNormToMicros(steerNorm, steerRow));
      channels[2] = crsfMicrosToMavlinkPwm(
          _mapThrottleNormToMicros(throttleNorm, thrRow));
      return channels;
    }
    final mt = telemetry.telemetryData.mavType;
    if (_isRoverLike(mt)) {
      // 与 MANUAL_CONTROL 车船逻辑一致：转向 = 横滚 + 偏航 合并到 CH1（默认 steering）
      final eff = _effectiveStickValues();
      final american = _handMode == VirtualJoystickHandMode.american;
      final roll = american ? eff.rightX : eff.leftX;
      final yaw = american ? eff.leftX : eff.rightX;
      final steerNorm = (roll + yaw).clamp(-1.0, 1.0);
      final row = _bundle().output.rows[0] ?? const ElrsChannelOutputRow();
      channels[0] =
          crsfMicrosToMavlinkPwm(_mapAxisNormToMicros(steerNorm, row));
    }
    return channels;
  }

  static int _mapThrottleNormToMicros(double thr01, ElrsChannelOutputRow row) {
    var t = thr01.clamp(0.0, 1.0);
    if (row.reverse) t = 1.0 - t;
    final lo = row.minUs.clamp(172, 1810);
    final hi = row.maxUs.clamp(lo + 1, 1811);
    return (lo + t * (hi - lo)).round().clamp(172, 1811);
  }

  /// 校准页等场景：本地预览通道条，不等待飞控 RC_CHANNELS 回传。
  void _publishLocalRcPreview() {
    if (!_enabled) return;
    VirtualJoystickRcPreview.instance.update(_previewChannelsPwm());
  }

  /// 校准/主界面通道条与 ArduPilot RC 一致，显示 PWM 1000–2000。
  List<int> _previewChannelsPwm() =>
      crsfChannelsToMavlinkPwm(_previewChannels());

  void _sendFullRcOverride(
    TelemetryProvider telemetry,
    int targetSystem,
    int targetComponent,
  ) {
    final channels = _buildRcOverrideChannels(telemetry);
    MavlinkCommandBuilder.sendRcChannelsOverride(
      widget.connectionService,
      targetSystem,
      targetComponent,
      channels,
    );
    VirtualJoystickRcPreview.instance.update(_previewChannelsPwm());
    _rcOverrideSent = true;
  }

  bool _prefersRcChannelsOverride(TelemetryProvider telemetry) {
    if (_directControl) return true;
    return telemetry.telemetryData.mavType == 1;
  }

  /// 未触摸时：Roll/Pitch/Yaw 回中（0）；直连模式油门回最低，手动模式可按「自动回中」回 50%。
  ({double leftX, double leftY, double rightX, double rightY})
      _effectiveStickValues() {
    final kb = _keyboardActive;

    double centerIfIdle(double v, bool active) => (!active && !kb) ? 0.0 : v;

    double throttleEffective(bool active) {
      if (active || kb) return _leftY.clamp(0.0, 1.0);
      if (_isRoverBoatMode && _throttleCenter) return 0.5;
      if (_directControl) return 0.0;
      if (_throttleCenter) return 0.5;
      return _leftY.clamp(0.0, 1.0);
    }

    if (_isRoverBoatMode) {
      return (
        leftX: 0.0,
        leftY: throttleEffective(_leftActive),
        rightX: centerIfIdle(_rightX, _rightActive),
        rightY: 0.0,
      );
    }

    final american = _handMode == VirtualJoystickHandMode.american;

    double throttleOnStick(bool onLeftStick, bool active) {
      final stored = onLeftStick ? _leftY : _rightY;
      if (active || kb) return stored.clamp(0.0, 1.0);
      if (_directControl) return 0.0;
      if (_throttleCenter) return 0.5;
      return stored.clamp(0.0, 1.0);
    }

    if (american) {
      return (
        leftX: centerIfIdle(_leftX, _leftActive),
        leftY: throttleOnStick(true, _leftActive),
        rightX: centerIfIdle(_rightX, _rightActive),
        rightY: centerIfIdle(_rightY, _rightActive),
      );
    }
    return (
      leftX: centerIfIdle(_leftX, _leftActive),
      leftY: centerIfIdle(_leftY, _leftActive),
      rightX: centerIfIdle(_rightX, _rightActive),
      rightY: throttleOnStick(false, _rightActive),
    );
  }

  void _applyDefaultStickNeutral() {
    _rightX = 0.0;
    _rightY = 0.0;
    if (_isRoverBoatMode) {
      _leftX = 0.0;
      _leftY = _throttleCenter ? 0.5 : 0.0;
      return;
    }
    _leftX = 0.0;
    if (_handMode == VirtualJoystickHandMode.american) {
      _leftY = _throttleCenter ? 0.5 : 0.0;
    } else {
      _leftY = 0.0;
      _rightY = _throttleCenter ? 0.5 : 0.0;
    }
  }

  /// 油门轴 VirtualJoystickStick 输出 [0,1]，elrs 管道期望 [-1,1]。
  (double lx, double ly, double rx, double ry) _stickAxesForRcPipeline() {
    final s = _effectiveStickValues();
    if (_isRoverBoatMode) {
      final lySigned = (s.leftY * 2.0 - 1.0).clamp(-1.0, 1.0);
      return (0.0, lySigned, s.rightX.clamp(-1.0, 1.0), 0.0);
    }
    final american = _handMode == VirtualJoystickHandMode.american;
    var lx = s.leftX;
    var rx = s.rightX;
    double lySigned;
    double rySigned;
    if (american) {
      lySigned = (s.leftY * 2.0 - 1.0).clamp(-1.0, 1.0);
      rySigned = s.rightY;
    } else {
      lySigned = s.leftY;
      rySigned = (s.rightY * 2.0 - 1.0).clamp(-1.0, 1.0);
    }
    final cl = clampUnitDisk(lx, lySigned);
    final cr = clampUnitDisk(rx, rySigned);
    return (cl.$1, cl.$2, cr.$1, cr.$2);
  }

  List<int> _previewChannels() {
    final s = _stickAxesForRcPipeline();
    return elrsBuildChannels(
      leftX: s.$1,
      leftY: s.$2,
      rightX: s.$3,
      rightY: s.$4,
      americanHand:
          _isRoverBoatMode || _handMode == VirtualJoystickHandMode.american,
      auxCh5to9: _auxCh5to10Micros(),
      config: _bundle(),
    );
  }

  bool get _hasAuxOverride {
    return _ch5High ||
        _ch6Pos != 1 ||
        _ch7Pos != 1 ||
        _ch8Pos != 1 ||
        (_ch9Norm - 0.5).abs() > 1e-3 ||
        (_ch10Norm - 0.5).abs() > 1e-3;
  }

  static int _threePos(int p) {
    switch (p.clamp(0, 2)) {
      case 0:
        return 172;
      case 2:
        return 1811;
      default:
        return 992;
    }
  }

  static int _microsFromAuxNorm(double n) {
    return (172.0 + n.clamp(0.0, 1.0) * (1811.0 - 172.0))
        .round()
        .clamp(172, 1811);
  }

  List<int> _auxCh5to10Micros() => [
        _ch5High ? 1811 : 172,
        _threePos(_ch6Pos),
        _threePos(_ch7Pos),
        _threePos(_ch8Pos),
        _microsFromAuxNorm(_ch9Norm),
        _microsFromAuxNorm(_ch10Norm),
      ];

  Widget _mavAuxRailCard(Widget child,
      {EdgeInsetsGeometry padding = const EdgeInsets.fromLTRB(6, 6, 6, 6)}) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.48),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: Padding(
        padding: padding,
        child: child,
      ),
    );
  }

  Widget _mavAuxValueChip({
    required String chLabel,
    required int value,
    required String subLabel,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          chLabel,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.92),
            fontSize: AgcType.micro,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          '$value',
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.75),
            fontSize: 9,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          subLabel,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.7),
            fontSize: 8,
          ),
        ),
      ],
    );
  }

  Widget _mavAuxBoolColumn({
    required bool current,
    required ValueChanged<bool> onPick,
  }) {
    Widget row(String label, bool value) {
      final on = current == value;
      return DecoratedBox(
        decoration: BoxDecoration(
          color: on
              ? Theme.of(context).colorScheme.primary
              : Colors.black.withValues(alpha: 0.42),
          borderRadius: BorderRadius.circular(AgcRadius.xs),
        ),
        child: InkWell(
          onTap: () => onPick(value),
          borderRadius: BorderRadius.circular(AgcRadius.xs),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4.0),
            child: Center(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w600,
                  color: Colors.white.withValues(alpha: 0.88),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        row(AppText.ui('低'), false),
        const SizedBox(height: 3),
        row(AppText.ui('高'), true),
      ],
    );
  }

  Widget _mavAuxTriColumn({
    required int current,
    required ValueChanged<int> onPick,
  }) {
    Widget row(String label, int value) {
      final on = current == value;
      return DecoratedBox(
        decoration: BoxDecoration(
          color: on
              ? Theme.of(context).colorScheme.primary
              : Colors.black.withValues(alpha: 0.42),
          borderRadius: BorderRadius.circular(AgcRadius.xs),
        ),
        child: InkWell(
          onTap: () => onPick(value),
          borderRadius: BorderRadius.circular(AgcRadius.xs),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 3.5),
            child: Center(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w600,
                  color: Colors.white.withValues(alpha: 0.88),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        row(AppText.ui('低'), 0),
        const SizedBox(height: 2),
        row(AppText.ui('中'), 1),
        const SizedBox(height: 2),
        row(AppText.ui('高'), 2),
      ],
    );
  }

  Widget _mavLinkControlCell(
    AppLocalizations l10n,
    TelemetryProvider telemetry,
    Size screenSize,
    double width,
  ) {
    return SizedBox(
      width: width,
      child: _mavAuxRailCard(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanStart: (_) => _onGlobalDragStart(),
              onPanUpdate: (d) => _onGlobalDragUpdate(d, screenSize),
              onPanEnd: (_) => unawaited(_onGlobalDragEnd()),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.sensors,
                    size: 11,
                    color: Colors.white.withValues(alpha: 0.85),
                  ),
                  Icon(
                    Icons.drag_indicator,
                    size: 10,
                    color: Colors.white.withValues(alpha: 0.45),
                  ),
                ],
              ),
            ),
            Text(
              'MAVLink',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.9),
                fontSize: 8,
                fontWeight: FontWeight.w600,
                height: 1.05,
              ),
            ),
            Transform.scale(
              scale: 0.58,
              child: Switch(
                value: _directControl,
                onChanged: (v) => unawaited(_setDirectControl(v, telemetry)),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
            Text(
              l10n.virtualJoystickDirectControl,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.72),
                fontSize: 7,
                height: 1.05,
              ),
            ),
          ],
        ),
        padding: const EdgeInsets.fromLTRB(2, 3, 2, 3),
      ),
    );
  }

  Widget _mavAuxCenterRow(
    List<int> chPreview,
    TelemetryProvider telemetry,
    AppLocalizations l10n,
    Size screenSize,
  ) {
    Widget cell(int chNumber, int value, Widget body, double width) {
      return SizedBox(
        width: width,
        child: _mavAuxRailCard(
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _mavAuxValueChip(
                chLabel: 'CH$chNumber',
                value: value,
                subLabel: 'AUX',
              ),
              const SizedBox(height: 3),
              body,
            ],
          ),
          padding: const EdgeInsets.fromLTRB(2, 4, 2, 4),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : double.infinity;
        const defaultWidth = _kMavAuxControlCellWidth +
            _kMavAuxChannelCellWidth * 4 +
            _kMavAuxCellGap * 4;
        final compact = maxWidth < defaultWidth;
        final gap = compact ? _kMavAuxCellCompactGap : _kMavAuxCellGap;
        final controlWidth = compact
            ? _kMavAuxControlCellCompactWidth
            : _kMavAuxControlCellWidth;
        var channelWidth = compact
            ? _kMavAuxChannelCellCompactWidth
            : _kMavAuxChannelCellWidth;
        if (maxWidth.isFinite) {
          final availableForChannels = maxWidth - controlWidth - gap * 4;
          channelWidth = math.min(
            channelWidth,
            math.max(30.0, availableForChannels / 4),
          );
        }
        final rowWidth = controlWidth + channelWidth * 4 + gap * 4;

        return SizedBox(
          width: maxWidth.isFinite ? math.min(rowWidth, maxWidth) : rowWidth,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _mavLinkControlCell(l10n, telemetry, screenSize, controlWidth),
              SizedBox(width: gap),
              cell(
                5,
                chPreview[4],
                _mavAuxBoolColumn(
                  current: _ch5High,
                  onPick: (v) {
                    setState(() => _ch5High = v);
                    _updateTimerState(telemetry);
                  },
                ),
                channelWidth,
              ),
              SizedBox(width: gap),
              cell(
                6,
                chPreview[5],
                _mavAuxTriColumn(
                  current: _ch6Pos,
                  onPick: (v) {
                    setState(() => _ch6Pos = v);
                    _updateTimerState(telemetry);
                  },
                ),
                channelWidth,
              ),
              SizedBox(width: gap),
              cell(
                7,
                chPreview[6],
                _mavAuxTriColumn(
                  current: _ch7Pos,
                  onPick: (v) {
                    setState(() => _ch7Pos = v);
                    _updateTimerState(telemetry);
                  },
                ),
                channelWidth,
              ),
              SizedBox(width: gap),
              cell(
                8,
                chPreview[7],
                _mavAuxTriColumn(
                  current: _ch8Pos,
                  onPick: (v) {
                    setState(() => _ch8Pos = v);
                    _updateTimerState(telemetry);
                  },
                ),
                channelWidth,
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    _syncSettingsFromStorage();
    final telemetry = widget.telemetryProvider;
    if (telemetry == null) return const SizedBox.shrink();
    final proto = widget.connectionService.detectedProtocol;
    final isMavlink =
        proto == ProtocolType.mavlink || proto == ProtocolType.mavlink2;
    final visible = _enabled && widget.connectionService.isConnected;

    if (visible) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _updateTimerState(telemetry);
      });
    } else if (_timer != null) {
      _timer?.cancel();
      _timer = null;
      if (_rcOverrideSent) {
        _sendRcRelease(telemetry);
        _rcOverrideSent = false;
      }
      _clearRoverStickSession();
    }

    if (!visible) return const SizedBox.shrink();

    if (_keyboardOnlyUiHidden) return const SizedBox.shrink();

    final screenSize = MediaQuery.sizeOf(context);
    final bottomPad = MediaQuery.paddingOf(context).bottom;
    final isPortrait = screenSize.height > screenSize.width;
    final maxStickHeight = isPortrait
        ? math.min(widget.joystickHeight, screenSize.height * 0.18)
        : widget.joystickHeight;
    final stickH = _isRoverBoatMode
        ? math
            .max(48.0, widget.overlayHeight - (isPortrait ? 132 : 96))
            .clamp(48.0, maxStickHeight)
        : math
            .max(48.0, widget.overlayHeight - (isPortrait ? 148 : 108))
            .clamp(48.0, maxStickHeight);
    const stripThickness = 44.0;
    final l10n = AppLocalizations.of(context)!;
    final chPreview = _previewChannelsPwm();
    final steerValue = chPreview.isNotEmpty ? chPreview[0] : 1500;
    final throttleValue = chPreview.length > 2 ? chPreview[2] : 1500;
    final american = _handMode == VirtualJoystickHandMode.american;
    final leftHorizChLabel = american ? 'CH4' : 'CH1';
    final leftHorizAxisLabel = american ? l10n.yaw : l10n.roll;
    final leftHorizValue = chPreview[american ? 3 : 0];
    final rightHorizChLabel = american ? 'CH1' : 'CH4';
    final rightHorizAxisLabel = american ? l10n.roll : l10n.yaw;
    final rightHorizValue = chPreview[american ? 0 : 3];
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: Opacity(
            opacity: isMavlink ? 1.0 : 0.65,
            child: AbsorbPointer(
              absorbing: !isMavlink,
              child: _isRoverBoatMode
                  ? Material(
                      type: MaterialType.transparency,
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          _kMavOuterPaddingH,
                          isPortrait ? 4 : 0,
                          _kMavOuterPaddingH,
                          (isPortrait ? 2 : 6) + bottomPad,
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Transform.translate(
                              offset: Offset(_padOffsetLeft, 0),
                              child: SizedBox(
                                width: stripThickness,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    SizedBox(
                                      width: stripThickness + 8,
                                      child: Column(
                                        children: [
                                          Text(
                                            'CH3 ${l10n.throttle}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: Colors.white
                                                  .withValues(alpha: 0.92),
                                              fontSize: 9,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          Text(
                                            '$throttleValue',
                                            style: TextStyle(
                                              color: Colors.white
                                                  .withValues(alpha: 0.72),
                                              fontSize: 8,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onPanUpdate: _onLeftPadDrag,
                                      onPanEnd: (_) =>
                                          unawaited(_savePadOffsets()),
                                      child: Icon(Icons.drag_indicator,
                                          size: 10,
                                          color: Colors.white
                                              .withValues(alpha: 0.45)),
                                    ),
                                    VirtualJoystickStrip(
                                      orientation:
                                          VirtualJoystickStripOrientation
                                              .vertical,
                                      span: stickH,
                                      thickness: stripThickness,
                                      yAxisPositiveRangeOnly: true,
                                      yAxisReCenter: _throttleCenter,
                                      externalX: _keyboardActive || !_leftActive
                                          ? _leftX
                                          : null,
                                      externalY: _keyboardActive || !_leftActive
                                          ? _leftY
                                          : null,
                                      onValuesChanged: (x, y) {
                                        setState(() {
                                          _leftX = x;
                                          _leftY = y;
                                        });
                                        _publishLocalRcPreview();
                                      },
                                      onActiveChanged: (active) {
                                        _onStripActiveChanged(
                                          isThrottleStrip: true,
                                          active: active,
                                          telemetry: telemetry,
                                        );
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            Expanded(
                              child: Align(
                                alignment: Alignment.bottomCenter,
                                child: Padding(
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 4),
                                  child: _mavAuxCenterRow(
                                    chPreview,
                                    telemetry,
                                    l10n,
                                    screenSize,
                                  ),
                                ),
                              ),
                            ),
                            Transform.translate(
                              offset: Offset(_padOffsetRight, 0),
                              child: SizedBox(
                                width: stickH,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    SizedBox(
                                      width: stickH,
                                      child: Column(
                                        children: [
                                          Text(
                                            'CH1 ${l10n.elrsDirection}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              color: Colors.white
                                                  .withValues(alpha: 0.92),
                                              fontSize: 9,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          Text(
                                            '$steerValue',
                                            style: TextStyle(
                                              color: Colors.white
                                                  .withValues(alpha: 0.72),
                                              fontSize: 8,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onPanUpdate: _onRightPadDrag,
                                      onPanEnd: (_) =>
                                          unawaited(_savePadOffsets()),
                                      child: Icon(Icons.drag_indicator,
                                          size: 10,
                                          color: Colors.white
                                              .withValues(alpha: 0.45)),
                                    ),
                                    VirtualJoystickStrip(
                                      orientation:
                                          VirtualJoystickStripOrientation
                                              .horizontal,
                                      span: stickH,
                                      thickness: stripThickness,
                                      externalX:
                                          _keyboardActive || !_rightActive
                                              ? _rightX
                                              : null,
                                      externalY:
                                          _keyboardActive || !_rightActive
                                              ? _rightY
                                              : null,
                                      onValuesChanged: (x, y) {
                                        setState(() {
                                          _rightX = x;
                                          _rightY = y;
                                        });
                                        _publishLocalRcPreview();
                                      },
                                      onActiveChanged: (active) {
                                        _onStripActiveChanged(
                                          isThrottleStrip: false,
                                          active: active,
                                          telemetry: telemetry,
                                        );
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : SharedStickChannelsPanel(
                      chMicros: chPreview,
                      stickHeight: stickH,
                      mavlinkPwmScale: true,
                      contentPadding: EdgeInsets.fromLTRB(
                          _kMavOuterPaddingH,
                          isPortrait ? 4 : 0,
                          _kMavOuterPaddingH,
                          (isPortrait ? 2 : 6) + bottomPad),
                      sideGap: _kMavStickInnerGap,
                      sideSpacingToSticks: _kMavSideVertBarToStickGap,
                      sideVertBarTranslateXLeft: _padOffsetLeft,
                      sideVertBarTranslateXRight: _padOffsetRight,
                      swapCh2Ch3Sides: american,
                      leftColumn: Transform.translate(
                        offset: Offset(_padOffsetLeft, 0),
                        child: SizedBox(
                          width: stickH,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                width: stickH,
                                child: _mavAuxRailCard(
                                  ElrsAuxChannelSlider(
                                    title: 'CH9 (AUX 3)',
                                    valueMicros: chPreview.length > 8
                                        ? chPreview[8]
                                        : 1500,
                                    width: math.max(40.0, stickH - 10),
                                    value: _ch9Norm,
                                    onChanged: (v) {
                                      setState(
                                          () => _ch9Norm = v.clamp(0.0, 1.0));
                                      _updateTimerState(telemetry);
                                    },
                                  ),
                                  padding:
                                      const EdgeInsets.fromLTRB(5, 6, 5, 6),
                                ),
                              ),
                              const SizedBox(height: 2),
                              RcPrimaryCompactHorizontalBar(
                                barWidth: stickH,
                                chLabel: leftHorizChLabel,
                                axisLabel: leftHorizAxisLabel,
                                value: leftHorizValue,
                                barThickness: 8,
                                darkTranslucentMapOverlay: true,
                                mavlinkPwmScale: true,
                              ),
                              const SizedBox(height: 2),
                              GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onPanUpdate: _onLeftPadDrag,
                                onPanEnd: (_) => unawaited(_savePadOffsets()),
                                child: Icon(Icons.drag_indicator,
                                    size: 10,
                                    color:
                                        Colors.white.withValues(alpha: 0.45)),
                              ),
                              SizedBox(
                                width: stickH,
                                height: stickH,
                                child: VirtualJoystickStick(
                                  yAxisPositiveRangeOnly: _handMode ==
                                      VirtualJoystickHandMode.american,
                                  yAxisReCenter: _handMode ==
                                          VirtualJoystickHandMode.american
                                      ? _throttleCenter
                                      : true,
                                  externalX: _keyboardActive ? _leftX : null,
                                  externalY: _keyboardActive ? _leftY : null,
                                  onValuesChanged: (x, y) {
                                    setState(() {
                                      _leftX = x;
                                      _leftY = y;
                                    });
                                    _publishLocalRcPreview();
                                  },
                                  onActiveChanged: (active) {
                                    setState(() {
                                      _leftActive = active;
                                      _updateTimerState(telemetry);
                                    });
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      centerColumn: Padding(
                        padding: const EdgeInsets.fromLTRB(4, 0, 4, 0),
                        child: Center(
                          child: _mavAuxCenterRow(
                            chPreview,
                            telemetry,
                            l10n,
                            screenSize,
                          ),
                        ),
                      ),
                      rightColumn: Transform.translate(
                        offset: Offset(_padOffsetRight, 0),
                        child: SizedBox(
                          width: stickH,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              SizedBox(
                                width: stickH,
                                child: _mavAuxRailCard(
                                  ElrsAuxChannelSlider(
                                    title: 'CH10 (AUX 4)',
                                    valueMicros: chPreview.length > 9
                                        ? chPreview[9]
                                        : 1500,
                                    width: math.max(40.0, stickH - 10),
                                    value: _ch10Norm,
                                    onChanged: (v) {
                                      setState(
                                          () => _ch10Norm = v.clamp(0.0, 1.0));
                                      _updateTimerState(telemetry);
                                    },
                                  ),
                                  padding:
                                      const EdgeInsets.fromLTRB(5, 6, 5, 6),
                                ),
                              ),
                              const SizedBox(height: 2),
                              RcPrimaryCompactHorizontalBar(
                                barWidth: stickH,
                                chLabel: rightHorizChLabel,
                                axisLabel: rightHorizAxisLabel,
                                value: rightHorizValue,
                                barThickness: 8,
                                darkTranslucentMapOverlay: true,
                                mavlinkPwmScale: true,
                              ),
                              const SizedBox(height: 2),
                              GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onPanUpdate: _onRightPadDrag,
                                onPanEnd: (_) => unawaited(_savePadOffsets()),
                                child: Icon(Icons.drag_indicator,
                                    size: 10,
                                    color:
                                        Colors.white.withValues(alpha: 0.45)),
                              ),
                              SizedBox(
                                width: stickH,
                                height: stickH,
                                child: VirtualJoystickStick(
                                  yAxisPositiveRangeOnly: _handMode ==
                                      VirtualJoystickHandMode.japanese,
                                  yAxisReCenter: _handMode ==
                                          VirtualJoystickHandMode.japanese
                                      ? _throttleCenter
                                      : true,
                                  externalX: _keyboardActive ? _rightX : null,
                                  externalY: _keyboardActive ? _rightY : null,
                                  onValuesChanged: (x, y) {
                                    setState(() {
                                      _rightX = x;
                                      _rightY = y;
                                    });
                                    _publishLocalRcPreview();
                                  },
                                  onActiveChanged: (active) {
                                    setState(() {
                                      _rightActive = active;
                                      _updateTimerState(telemetry);
                                    });
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
            ),
          ),
        ),
        if (!isMavlink)
          Positioned(
            top: 6,
            left: 16,
            right: 16,
            child: _mavAuxRailCard(
              Row(
                children: [
                  Icon(
                    Icons.info_outline,
                    size: 14,
                    color: Colors.white.withValues(alpha: 0.9),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l10n.virtualJoystickRequiresMavlink,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.9),
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
            ),
          ),
      ],
    );
  }
}
