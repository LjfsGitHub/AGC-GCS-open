import 'dart:async';

import 'package:flutter/foundation.dart';
import '../elrs/elrs_rc_pipeline.dart';
import '../elrs/model/elrs_channel_models.dart';
import '../elrs/rc_input_mode.dart';
import '../protocol/mavlink_command_builder.dart';
import '../providers/telemetry_provider.dart';
import '../services/connection_service.dart';
import '../providers/crsf_usb_provider.dart';
import '../services/storage_service.dart';
import '../utils/rc_crsf_channels.dart';
import '../physical_joystick/button_action_engine.dart';
import '../physical_joystick/button_rc_state_tracker.dart';
import '../physical_joystick/gamepad_manager.dart';
import '../physical_joystick/mapping_storage.dart';
import '../physical_joystick/models/axis_button_mapping.dart';
import '../physical_joystick/models/physical_input_device.dart';
import '../physical_joystick/virtual_input_composer.dart';

/// 物理手柄全局服务：轮询 → 合成 → MAVLink / ELRS 输出。
class PhysicalJoystickService {
  PhysicalJoystickService._();
  static final PhysicalJoystickService instance = PhysicalJoystickService._();

  final GamepadManager gamepadManager = GamepadManager();
  final PhysicalJoystickMappingStorage storage = PhysicalJoystickMappingStorage();
  final VirtualInputComposer composer = VirtualInputComposer();
  final ButtonActionEngine buttonEngine = ButtonActionEngine();
  final ButtonRcStateTracker buttonRcTracker = ButtonRcStateTracker();

  StreamSubscription<Map<String, DeviceInputState>>? _pollSub;
  Timer? _sendTimer;
  Map<String, DeviceInputState> _latestStates = {};
  ComposedRcAxes _latestAxes = const ComposedRcAxes();
  bool _running = false;
  bool _rcOverrideSent = false;
  CrsfUsbProvider? _crsfProvider;

  /// 供设置页局部刷新合成输出，避免 25Hz 整页 setState。
  final ValueNotifier<ComposedRcAxes> axesNotifier =
      ValueNotifier<ComposedRcAxes>(const ComposedRcAxes());

  bool get isRunning => _running;

  void bindCrsfProvider(CrsfUsbProvider? provider) => _crsfProvider = provider;

  /// 物理手柄是否正在接管 RC 输出（供虚拟摇杆互斥）。
  static bool get isActive =>
      instance._running && instance.storage.enabled;

  ComposedRcAxes get latestAxes => _latestAxes;

  Map<String, DeviceInputState> get latestDeviceStates =>
      Map.unmodifiable(_latestStates);

  Future<void> init() async {
    await storage.init();
    composer.config = storage.loadMapping();
    // 总开关关闭时什么都不做（不初始化任何手柄资源）。
    //
    // 旧实现在这里无条件 `startAutoDiscover()`，而本方法由
    // PhysicalJoystickBootstrap.initState 在**每次启动**调用，于是
    // 「启用游戏手柄输入」明明关着，进程仍会每 2 秒走一遍
    //   GamepadManager → 原生 DiscoverDevices → IDirectInput8::EnumDevices，
    // 而 EnumDevices 会把每个 HID 设备的
    //   HKCU\...\DirectInput\VID_xxxx\Calibration
    // 注册表键打开一遍且不归还 —— 实测 8 个句柄/秒、约 2.8 万/小时。
    //
    // 开关打开时由 start() 做一次 refreshDevices()；之后的手柄插拔由原生
    // WM_DEVICECHANGE 驱动重扫，不再需要 Dart 侧轮询。
    // 手柄设置页需要实时列表，它在自己的 initState/dispose 里管理发现定时器。
    if (!storage.enabled) {
      return;
    }
  }

  Future<void> reloadConfig() async {
    await storage.init();
    composer.config = storage.loadMapping();
    if (_running) {
      updateAxisFrequency(composer.config.axisFrequencyHz);
    }
  }

  Future<void> setEnabled(bool enabled) async {
    await storage.setEnabled(enabled);
    if (enabled) {
      await start();
    } else {
      await stop();
      // 关掉总开关就停止一切轮询：不留后台发现定时器。
      gamepadManager.stopAutoDiscover();
    }
  }

  Future<void> start() async {
    if (_running) return;
    if (!storage.enabled) return;
    if (!await gamepadManager.isSupported()) return;

    _running = true;
    await gamepadManager.refreshDevices();
    final stream = gamepadManager.platform.startPolling();
    _pollSub = stream.listen((states) {
      _latestStates = states;
      _latestAxes = composer.compose(states, buttonRcTracker: buttonRcTracker);
      axesNotifier.value = _latestAxes;
    });

    _sendTimer?.cancel();
    _scheduleSendTimer(composer.config.axisFrequencyHz);
  }

  void _scheduleSendTimer(int hz) {
    final ms = (1000 / hz.clamp(10, 50)).round();
    _sendTimer = Timer.periodic(Duration(milliseconds: ms), (_) {
      _tickSend();
    });
  }

  void updateAxisFrequency(int hz) {
    if (!_running) return;
    _sendTimer?.cancel();
    _scheduleSendTimer(hz);
  }

  Future<void> stop() async {
    if (!_running) return;
    _running = false;
    _sendTimer?.cancel();
    _sendTimer = null;
    await _pollSub?.cancel();
    _pollSub = null;
    await gamepadManager.platform.stopPolling();
    await _releaseOverride();
    _latestStates = {};
    _latestAxes = const ComposedRcAxes();
    axesNotifier.value = _latestAxes;
    buttonRcTracker.reset();
  }

  Future<void> _releaseOverride() async {
    final conn = ConnectionService();
    if (!conn.isConnected) return;
    if (!_rcOverrideSent) return;
    final telemetry = TelemetryProvider.instance;
    if (telemetry == null) return;
    final fcT = telemetry.resolveMavlinkAutopilotCommandTarget();
    final channels = List<int>.filled(18, 65535);
    await MavlinkCommandBuilder.sendRcChannelsOverride(
      conn,
      fcT.$1,
      fcT.$2,
      channels,
    );
    _rcOverrideSent = false;
  }

  bool _axesAtNeutral(ComposedRcAxes axes) {
    const eps = 0.05;
    return axes.roll.abs() < eps &&
        axes.pitch.abs() < eps &&
        axes.yaw.abs() < eps &&
        axes.throttle.abs() < eps &&
        axes.rcChannels.isEmpty;
  }

  void _tickSend() {
    if (!_running || !storage.enabled) return;

    final conn = ConnectionService();
    if (!conn.isConnected) return;

    final rcMode = _readRcInputMode();
    if (rcMode == RcInputMode.elrs) {
      _sendElrs(conn);
      return;
    }

    _sendMavlink(conn);
  }

  RcInputMode _readRcInputMode() {
    final storageSvc = StorageService();
    final raw = storageSvc.getString('rc_input_mode') ?? 'mavlink';
    return raw == 'elrs' ? RcInputMode.elrs : RcInputMode.mavlink;
  }

  void _sendMavlink(ConnectionService conn) {
    final telemetry = TelemetryProvider.instance;
    if (telemetry == null) return;
    final proto = conn.detectedProtocol;
    if (proto != ProtocolType.mavlink && proto != ProtocolType.mavlink2) {
      return;
    }
    final fcT = telemetry.resolveMavlinkAutopilotCommandTarget();
    final axes = _latestAxes;

    buttonEngine.processButtonEdges(
      buttonMask: axes.buttonMask,
      connectionService: conn,
      targetSystem: fcT.$1,
      targetComponent: fcT.$2,
    );

    if (storage.directControl) {
      if (_axesAtNeutral(axes)) {
        if (_rcOverrideSent) {
          unawaited(_releaseOverride());
        }
      } else {
        _sendRcOverride(conn, fcT.$1, fcT.$2, axes);
      }
      return;
    }

    if (axes.rcChannels.isNotEmpty) {
      _sendRcChannelButtonsOverride(conn, fcT.$1, fcT.$2, axes);
    }

    final rollInt = (axes.roll * 1000).round().clamp(-1000, 1000);
    final pitchInt = (axes.pitch * 1000).round().clamp(-1000, 1000);
    final yawInt = (axes.yaw * 1000).round().clamp(-1000, 1000);
    final thrSigned = axes.throttle;
    final thrInt = composer.config.throttleCenterZero
        ? ((thrSigned + 1.0) * 500).round().clamp(0, 1000)
        : (thrSigned * 1000).round().clamp(0, 1000);

    final td = telemetry.telemetryData;
    final roverLike = _isRoverLike(td.mavType);
    var xSend = pitchInt;
    var ySend = rollInt;
    var zSend = thrInt;
    var rSend = yawInt;
    if (roverLike) {
      final steerNorm = (axes.roll + axes.yaw).clamp(-1.0, 1.0);
      ySend = (steerNorm * 1000).round().clamp(-1000, 1000);
      zSend = thrInt;
      xSend = 0;
      rSend = 0;
    }

    unawaited(
      MavlinkCommandBuilder.sendManualControl(
        conn,
        fcT.$1,
        fcT.$2,
        xSend,
        ySend,
        zSend,
        rSend,
        axes.buttonMask,
      ),
    );
  }

  void _sendRcOverride(
    ConnectionService conn,
    int targetSystem,
    int targetComponent,
    ComposedRcAxes axes,
  ) {
    final thr01 = composer.config.throttleCenterZero
        ? ((axes.throttle + 1.0) * 0.5).clamp(0.0, 1.0)
        : axes.throttle.clamp(0.0, 1.0);

    final crsf = buildCrsf16ChannelsUs(
      leftX: axes.yaw,
      leftY: axes.throttle,
      rightX: axes.roll,
      rightY: axes.pitch,
      americanHand: true,
    );
    crsf[2] = crsfMapThrottle01(thr01);
    crsf[0] = crsfMapAxis11(axes.roll);
    crsf[1] = crsfMapAxis11(axes.pitch);
    crsf[3] = crsfMapAxis11(axes.yaw);

    final pwm = crsfChannelsToMavlinkPwm(crsf);
    final channels = List<int>.filled(18, 65535);
    for (var i = 0; i < pwm.length && i < 18; i++) {
      channels[i] = pwm[i];
    }
    _applyRcChannelButtons(channels, axes);

    unawaited(
      MavlinkCommandBuilder.sendRcChannelsOverride(
        conn,
        targetSystem,
        targetComponent,
        channels,
      ),
    );
    _rcOverrideSent = true;
  }

  void _applyRcChannelButtons(List<int> channels, ComposedRcAxes axes) {
    for (final entry in axes.rcChannels.entries) {
      final idx = entry.key - 1;
      if (idx >= 0 && idx < channels.length) {
        channels[idx] = entry.value.clamp(1000, 2000);
      }
    }
  }

  void _sendRcChannelButtonsOverride(
    ConnectionService conn,
    int targetSystem,
    int targetComponent,
    ComposedRcAxes axes,
  ) {
    final channels = List<int>.filled(18, 65535);
    _applyRcChannelButtons(channels, axes);
    unawaited(
      MavlinkCommandBuilder.sendRcChannelsOverride(
        conn,
        targetSystem,
        targetComponent,
        channels,
      ),
    );
    _rcOverrideSent = true;
  }

  void _sendElrs(ConnectionService conn) {
    final crsf = _crsfProvider;
    if (crsf == null || !crsf.isOpen) return;

    final axes = _latestAxes;
    final thr01 = composer.config.throttleCenterZero
        ? ((axes.throttle + 1.0) * 0.5).clamp(0.0, 1.0)
        : axes.throttle.clamp(0.0, 1.0);

    final bundle = _loadElrsConfig();
    final channels = elrsBuildChannels(
      leftX: axes.yaw,
      leftY: axes.throttle,
      rightX: axes.roll,
      rightY: axes.pitch,
      americanHand: true,
      auxCh5to9: const [],
      config: bundle,
    );
    channels[2] = crsfMapThrottle01(thr01);

    unawaited(crsf.sendChannels(channels));
  }

  ElrsRcConfigBundle _loadElrsConfig() {
    final storageSvc = StorageService();
    return ElrsRcConfigBundle.fromStorageStrings(
      inputJson: storageSvc.getString(ElrsRcStorageKeys.input),
      mixJson: storageSvc.getString(ElrsRcStorageKeys.mix),
      outputJson: storageSvc.getString(ElrsRcStorageKeys.output),
      trimJson: storageSvc.getString(ElrsRcStorageKeys.trim),
    );
  }

  bool _isRoverLike(int mavType) {
    const roverTypes = {10, 11, 12};
    return roverTypes.contains(mavType);
  }
}
