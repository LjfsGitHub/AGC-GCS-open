import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/crsf_usb_provider.dart';
import '../providers/telemetry_provider.dart';
import '../services/physical_joystick_service.dart';
import '../services/rc_input_auto_start_service.dart';
import '../widgets/agc/agc.dart';
import '../physical_joystick/joystick_calibration_controller.dart';
import '../physical_joystick/widgets/physical_joystick_axis_monitor.dart';
import '../physical_joystick/widgets/physical_joystick_stick_panel.dart';
import '../physical_joystick/axis_math.dart';
import '../physical_joystick/mapping_storage.dart';
import '../physical_joystick/models/axis_button_mapping.dart';
import '../physical_joystick/models/axis_calibration.dart';
import '../physical_joystick/models/physical_input_device.dart';
import '../physical_joystick/models/rc_function.dart';
import '../physical_joystick/rc_pwm_util.dart';
import '../physical_joystick/haptic/haptic_capabilities.dart';
import '../physical_joystick/haptic/haptic_config.dart';
import '../physical_joystick/haptic/haptic_orchestrator_service.dart';
import '../physical_joystick/playstation_profile.dart';
import '../utils/app_text.dart';
import '../theme/agc_tokens.dart';

/// 物理手柄设置：基本配置 / 轴映射 / 按钮 / 校准 / 高级。
class PhysicalJoystickSettingsScreen extends StatefulWidget {
  const PhysicalJoystickSettingsScreen({super.key, this.onBack});

  final VoidCallback? onBack;

  @override
  State<PhysicalJoystickSettingsScreen> createState() =>
      _PhysicalJoystickSettingsScreenState();
}

class _PhysicalJoystickSettingsScreenState
    extends State<PhysicalJoystickSettingsScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final _svc = PhysicalJoystickService.instance;
  final _storage = PhysicalJoystickMappingStorage();
  final _haptic = HapticOrchestratorService.instance;
  final _hapticStorage = HapticConfigStorage();
  late TabController _tabs;

  bool _enabled = false;
  bool _directControl = false;
  PhysicalJoystickMappingConfig _mapping =
      PhysicalJoystickMappingConfig.defaults();
  List<PhysicalInputDevice> _devices = [];
  TxStickMode _txMode = TxStickMode.mode2;

  StreamSubscription<List<PhysicalInputDevice>>? _devSub;
  StreamSubscription<Map<String, DeviceInputState>>? _previewPollSub;
  Map<String, DeviceInputState> _previewStates = {};
  Timer? _liveTimer;
  RcFunction? _detectingAxisFor;
  Map<String, List<double>>? _detectBaseline;
  int? _detectingButtonIndex;
  Map<String, List<int>>? _detectButtonBaseline;
  late JoystickCalibrationController _calController;
  bool _advancedExpanded = false;
  HapticConfig _hapticConfig = const HapticConfig();
  Map<String, HapticCapabilities> _hapticCaps = {};
  bool _hapticCapsLoaded = false;
  DateTime? _lastPreviewUiUpdate;
  final ValueNotifier<ComposedRcAxes> _previewAxesNotifier =
      ValueNotifier<ComposedRcAxes>(const ComposedRcAxes());

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _calController = JoystickCalibrationController(
      localeIsZh: WidgetsBinding.instance.platformDispatcher.locale.languageCode
          .startsWith('zh'),
    );
    _tabs = TabController(length: 6, vsync: this);
    _tabs.addListener(_onTabChanged);
    _load();
    _devices = _svc.gamepadManager.devices;
    _devSub = _svc.gamepadManager.devicesStream.listen((list) {
      if (mounted) {
        setState(() => _devices = list);
        _haptic.invalidateDeviceCache();
      }
    });
    unawaited(_svc.gamepadManager.refreshDevices().then((list) {
      if (mounted) setState(() => _devices = list);
    }));
    _svc.gamepadManager.startAutoDiscover(interval: const Duration(seconds: 3));
    if (!_svc.isRunning) {
      unawaited(_startPreviewPolling());
    }
    _liveTimer = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (!mounted) return;
      var needsRebuild = false;
      if (_detectingAxisFor != null) {
        _tickAxisDetection();
        needsRebuild = true;
      }
      if (_detectingButtonIndex != null) {
        _tickButtonDetection();
        needsRebuild = true;
      }
      if (_calController.isCalibrating) {
        _tickCalibrationWizard();
        needsRebuild = true;
      }
      // 仅在识别/校准中重建，避免高级页 TextField 丢焦点
      if (needsRebuild) {
        setState(() {});
      }
    });
  }

  void _tickCalibrationWizard() {
    final updated = _calController.tick(
      config: _mapping,
      states: _deviceStates,
      deadbandEnabled: _mapping.deadbandEnabled,
    );
    if (updated != null) {
      _mapping = updated;
      unawaited(_saveMapping());
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _calController.enableExtensions = _mapping.enableManualControlExtensions;
  }

  void _onTabChanged() {
    if (_tabs.indexIsChanging || _tabs.index != 5 || _hapticCapsLoaded) {
      return;
    }
    _hapticCapsLoaded = true;
    unawaited(_refreshHapticCapabilities().then((_) {
      if (mounted) setState(() {});
    }));
  }

  Future<void> _stopPreviewPolling() async {
    await _previewPollSub?.cancel();
    _previewPollSub = null;
    if (!_svc.isRunning) {
      await _svc.gamepadManager.platform.stopPolling();
    }
  }

  Future<void> _startPreviewPolling() async {
    if (_svc.isRunning) return;
    if (!await _svc.gamepadManager.isSupported()) return;
    await _previewPollSub?.cancel();
    _previewPollSub =
        _svc.gamepadManager.platform.startPolling().listen((states) {
      _previewStates = states;
      _previewAxesNotifier.value = _svc.composer.compose(
        states,
        buttonRcTracker: _svc.buttonRcTracker,
      );
      if (!mounted) return;
      final now = DateTime.now();
      if (_lastPreviewUiUpdate != null &&
          now.difference(_lastPreviewUiUpdate!) <
              const Duration(milliseconds: 100)) {
        return;
      }
      _lastPreviewUiUpdate = now;
      setState(() {});
    });
  }

  Map<String, DeviceInputState> get _deviceStates =>
      _svc.isRunning ? _svc.latestDeviceStates : _previewStates;

  PhysicalInputDevice? _deviceById(String id) {
    for (final d in _devices) {
      if (d.id == id) return d;
    }
    return null;
  }

  String? _safeDeviceDropdownValue(String? deviceId) {
    if (deviceId == null) return null;
    return _devices.any((d) => d.id == deviceId) ? deviceId : null;
  }

  double _liveAxisValue(String deviceId, int axisIndex) {
    final state = _deviceStates[deviceId];
    if (state == null || axisIndex < 0 || axisIndex >= state.axes.length) {
      return 0;
    }
    return state.axes[axisIndex];
  }

  /// 与 [VirtualInputComposer] 一致的 RC 通道归一化值（用于映射行实时显示）。
  double _liveRcChannelValue(RcFunction fn, AxisSourceMapping mapping) {
    final state = _deviceStates[mapping.deviceId];
    if (state == null ||
        mapping.axisIndex < 0 ||
        mapping.axisIndex >= state.axes.length) {
      return 0;
    }
    var cal = mapping.calibration;
    if (fn == RcFunction.throttle && _mapping.exponential > 0) {
      cal = cal.copyWith(
        expo: (_mapping.exponential + cal.expo).clamp(0.0, 1.0),
      );
    }
    return normalizeAxisRaw(state.axes[mapping.axisIndex], cal);
  }

  String _axisOptionLabel(int index, String deviceId) {
    final v = _liveAxisValue(deviceId, index);
    final dev = _deviceById(deviceId);
    final label = dev?.axisLabel(index, localeIsZh: _localeIsZh()) ??
        (_localeIsZh() ? '轴 $index' : 'Axis $index');
    return '$label · ${v.toStringAsFixed(2)}';
  }

  bool _localeIsZh() =>
      Localizations.localeOf(context).languageCode.startsWith('zh');

  void _beginAxisDetection(RcFunction fn, AxisSourceMapping current) {
    final state = _deviceStates[current.deviceId];
    if (state == null) return;
    setState(() {
      _detectingButtonIndex = null;
      _detectButtonBaseline = null;
      _detectingAxisFor = fn;
      _detectBaseline = {
        current.deviceId: List<double>.from(state.axes),
      };
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(_t(
          zh: '${AppText.ui('请推动 ')}${fn.labelZh()}${AppText.ui(' 对应的摇杆/轴…')}',
          en: 'Move the stick/axis for ${fn.labelEn()}…',
        )),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  void _tickAxisDetection() {
    final fn = _detectingAxisFor;
    final baseline = _detectBaseline;
    if (fn == null || baseline == null) return;

    final current = _mapping.axisMappings[fn];
    if (current == null) {
      _detectingAxisFor = null;
      _detectBaseline = null;
      return;
    }

    final state = _deviceStates[current.deviceId];
    final base = baseline[current.deviceId];
    if (state == null || base == null) return;

    var bestIdx = current.axisIndex;
    var bestDelta = 0.0;
    final n = state.axes.length < base.length ? state.axes.length : base.length;
    for (var i = 0; i < n; i++) {
      final delta = (state.axes[i] - base[i]).abs();
      if (delta > bestDelta) {
        bestDelta = delta;
        bestIdx = i;
      }
    }

    if (bestDelta < 0.15) return;

    final map = Map<RcFunction, AxisSourceMapping?>.from(_mapping.axisMappings);
    map[fn] = current.copyWith(axisIndex: bestIdx);
    setState(() {
      _mapping = _mapping.copyWith(axisMappings: map);
      _detectingAxisFor = null;
      _detectBaseline = null;
    });
    _saveMapping();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(_t(
          zh: '${fn.labelZh()}${AppText.ui(' → 轴 ')}${bestIdx}',
          en: '${fn.labelEn()} → axis $bestIdx',
        )),
      ),
    );
  }

  void _beginButtonDetection(int index, ButtonSourceMapping bm) {
    final state = _deviceStates[bm.deviceId];
    if (state == null) return;
    setState(() {
      _detectingAxisFor = null;
      _detectBaseline = null;
      _detectingButtonIndex = index;
      _detectButtonBaseline = {
        bm.deviceId: List<int>.from(state.buttons),
      };
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(_t(
          zh: '${AppText.ui('请按下映射 ')}${index + 1}${AppText.ui(' 对应的按键…')}',
          en: 'Press the button for mapping ${index + 1}…',
        )),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  void _tickButtonDetection() {
    final idx = _detectingButtonIndex;
    final baseline = _detectButtonBaseline;
    if (idx == null || baseline == null) return;

    if (idx < 0 || idx >= _mapping.buttonMappings.length) {
      _detectingButtonIndex = null;
      _detectButtonBaseline = null;
      return;
    }

    final bm = _mapping.buttonMappings[idx];
    final state = _deviceStates[bm.deviceId];
    final base = baseline[bm.deviceId];
    if (state == null || base == null) return;

    final n =
        state.buttons.length < base.length ? state.buttons.length : base.length;

    int? pressedIdx;
    for (var i = 0; i < n; i++) {
      if (base[i] == 0 && state.buttons[i] != 0) {
        pressedIdx = i;
        break;
      }
    }
    pressedIdx ??= () {
      for (var i = 0; i < n; i++) {
        if (state.buttons[i] != base[i]) return i;
      }
      return null;
    }();

    if (pressedIdx == null) return;

    unawaited(_updateButtonMapping(idx, bm.copyWith(buttonIndex: pressedIdx)));
    setState(() {
      _detectingButtonIndex = null;
      _detectButtonBaseline = null;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(_t(
          zh: '${AppText.ui('映射 ')}${idx + 1}${AppText.ui(' → 键 ')}${pressedIdx}',
          en: 'Mapping ${idx + 1} → btn $pressedIdx',
        )),
      ),
    );
  }

  Future<void> _load() async {
    await _storage.init();
    await _hapticStorage.init();
    _enabled = _storage.enabled;
    _directControl = _storage.directControl;
    _mapping = _storage.loadMapping();
    _txMode = _mapping.txMode;
    _hapticConfig = _hapticStorage.load();
    if (mounted) setState(() {});
  }

  Future<void> _refreshHapticCapabilities() async {
    _hapticCaps = await _haptic.queryAllCapabilities();
  }

  void _showHapticTestFailedSnack() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _t(
            zh: AppText.ui('未找到可震动的手柄。PS4/PS5 蓝牙若仍无震动，请查看下方「设备能力」是否显示 Rumble；部分机型只能通过平板震动（android_fallback）。Windows 上请确认未禁用 DirectInput 力反馈。'),
            en: 'No rumble-capable controller found. For PS4/PS5 BT, check device capabilities show Rumble; some devices only support tablet fallback (android_fallback). On Windows, ensure DirectInput force feedback is available.',
          ),
        ),
      ),
    );
  }

  Future<void> _setEnabled(bool v) async {
    if (v) {
      await _stopPreviewPolling();
    }
    if (!mounted) return;
    setState(() => _enabled = v);
    await _svc.setEnabled(v);
    if (!v && mounted) {
      await _startPreviewPolling();
    }
  }

  Future<void> _setDirectControl(bool v) async {
    setState(() => _directControl = v);
    await _storage.setDirectControl(v);
  }

  Future<void> _saveMapping() async {
    _mapping = _mapping.copyWith(txMode: _txMode);
    await _storage.saveMapping(_mapping);
    _svc.composer.config = _mapping;
    if (_svc.isRunning) {
      _svc.updateAxisFrequency(_mapping.axisFrequencyHz);
    }
  }

  String _t({required String zh, required String en}) =>
      AppText.pick(context, zh: zh, en: en);

  bool _isPlayStationDevice(PhysicalInputDevice device) {
    return PlayStationProfile.isPlayStation(
        PlayStationProfile.fromDevice(device));
  }

  Future<void> _applyPlayStationPreset(PhysicalInputDevice device) async {
    final preset = PlayStationProfile.mode2PresetForDevice(device);
    setState(() {
      _mapping = preset;
      _txMode = preset.txMode;
    });
    await _saveMapping();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _t(
            zh: AppText.ui('已应用 PlayStation Mode2 轴映射（左杆：偏航/油门，右杆：横滚/俯仰）'),
            en: 'Applied PlayStation Mode2 mapping (left: yaw/throttle, right: roll/pitch)',
          ),
        ),
      ),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    unawaited(_svc.gamepadManager.refreshDevices().then((list) {
      if (mounted) setState(() => _devices = list);
    }));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tabs.removeListener(_onTabChanged);
    _liveTimer?.cancel();
    _devSub?.cancel();
    _svc.gamepadManager.stopAutoDiscover();
    _previewAxesNotifier.dispose();
    unawaited(_stopPreviewPolling());
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final cs = Theme.of(context).colorScheme;

    return Material(
      // 原来是实色 surface：把 App 层/路由层的背景光斑整个盖死，
      // 这页看起来就是一块平色板，和其余设置页不是一套。
      color: Colors.transparent,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(glass, cs),
            Material(
              color: glass.surface.withValues(alpha: 0.35),
              child: TabBar(
                controller: _tabs,
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                labelColor: cs.primary,
                unselectedLabelColor: glass.onSurfaceVariant,
                indicatorColor: cs.primary,
                dividerColor: glass.outlineVariant.withValues(alpha: 0.25),
                tabs: [
                  Tab(text: _t(zh: '基本配置', en: 'General')),
                  Tab(text: _t(zh: '轴映射', en: 'Axes')),
                  Tab(text: _t(zh: '按钮', en: 'Buttons')),
                  Tab(text: _t(zh: '校准', en: 'Calibrate')),
                  Tab(text: _t(zh: '高级', en: 'Advanced')),
                  Tab(text: _t(zh: '力反馈', en: 'Haptic')),
                ],
              ),
            ),
            Expanded(
              child: TabBarView(
                controller: _tabs,
                children: [
                  _tabBasic(glass),
                  _tabAxes(glass),
                  _tabButtons(glass),
                  _tabCalibrate(glass, cs),
                  _tabAdvanced(glass, cs),
                  _tabHaptic(glass, cs),
                ],
              ),
            ),
            AgcFlatContainer(
              borderRadius: BorderRadius.zero,
              showBorder: true,
              borderColor: glass.outlineVariant.withValues(alpha: 0.35),
              backgroundColor: glass.surface.withValues(alpha: 0.45),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: ValueListenableBuilder<ComposedRcAxes>(
                valueListenable:
                    _svc.isRunning ? _svc.axesNotifier : _previewAxesNotifier,
                builder: (context, axes, _) {
                  return Text(
                    '${_t(zh: '实时', en: 'Live')}: '
                    'R ${axes.roll.toStringAsFixed(2)} '
                    'P ${axes.pitch.toStringAsFixed(2)} '
                    'Y ${axes.yaw.toStringAsFixed(2)} '
                    'T ${axes.throttle.toStringAsFixed(2)}',
                    style:
                        TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
                    textAlign: TextAlign.center,
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(ColorScheme glass, ColorScheme cs) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 16, 8),
      child: Row(
        children: [
          IconButton(
            icon: Icon(Icons.arrow_back, color: glass.onSurface),
            onPressed: widget.onBack,
          ),
          Expanded(
            child: Text(
              _t(zh: '物理手柄', en: 'Physical Gamepad'),
              style: TextStyle(
                color: glass.onSurface,
                fontSize: 20,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tabBasic(ColorScheme glass) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= _layoutWide;
        final gridWidth = wide
            ? (constraints.maxWidth - 12) * 3 / 5 - 24
            : constraints.maxWidth - 32;

        final settingsColumn = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _settingsCard(
              glass,
              title: _t(zh: '输入控制', en: 'Input control'),
              children: [
                _responsiveTileGrid(
                  maxWidth: gridWidth,
                  children: [
                    _compactSwitchTile(
                      glass,
                      title: _t(zh: '启用游戏手柄输入', en: 'Enable gamepad input'),
                      value: _enabled,
                      onChanged: _setEnabled,
                    ),
                    _compactSwitchTile(
                      glass,
                      title: _t(zh: '无接收机直接控制', en: 'Direct RC override'),
                      subtitle: _t(
                        zh: AppText.ui('持续发送 RC_CHANNELS_OVERRIDE'),
                        en: 'Send RC_CHANNELS_OVERRIDE',
                      ),
                      value: _directControl,
                      onChanged: _setDirectControl,
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            _settingsCard(
              glass,
              title: _t(zh: '摇杆模式', en: 'TX mode'),
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: TxStickMode.values.map((m) {
                    return ChoiceChip(
                      label: Text('${m.number}'),
                      selected: _txMode == m,
                      onSelected: (_) {
                        setState(() => _txMode = m);
                        _saveMapping();
                      },
                    );
                  }).toList(),
                ),
                _buildTxModeLegend(glass),
                const SizedBox(height: 10),
                Text(
                  _t(
                    zh: AppText.ui('支持 Xbox、DirectInput / winmm、HOTAS、方向盘、PlayStation 及 Android USB/蓝牙手柄；可同时映射多个设备。'),
                    en: 'Supports Xbox, DirectInput / winmm, HOTAS, wheels, PlayStation, and Android USB/BT gamepads; multiple devices can be mapped together.',
                  ),
                  style: TextStyle(
                      color: glass.onSurfaceVariant,
                      fontSize: 11,
                      height: 1.35),
                ),
                if (_devices.any(_isPlayStationDevice)) ...[
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: () {
                      final ps = _devices.firstWhere(_isPlayStationDevice);
                      unawaited(_applyPlayStationPreset(ps));
                    },
                    icon: const Icon(Icons.sports_esports_outlined, size: 18),
                    label: Text(_t(
                        zh: AppText.ui('应用 PlayStation 预设'),
                        en: 'Apply PlayStation preset')),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),
            _settingsCard(
              glass,
              title: _t(zh: '已连接设备', en: 'Connected devices'),
              children: [
                if (_devices.isEmpty)
                  Text(
                    _t(zh: '未检测到手柄', en: 'No controllers found'),
                    style:
                        TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
                  )
                else
                  _responsiveTileGrid(
                    maxWidth: gridWidth,
                    children: _devices
                        .map((d) => _buildBasicDeviceTile(glass, d))
                        .toList(),
                  ),
              ],
            ),
          ],
        );

        if (!wide) {
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                settingsColumn,
                const SizedBox(height: 12),
                _previewPanel(glass),
              ],
            ),
          );
        }

        return Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 3,
                child: SingleChildScrollView(child: settingsColumn),
              ),
              const SizedBox(width: 12),
              Expanded(flex: 2, child: _previewPanel(glass)),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBasicDeviceTile(ColorScheme glass, PhysicalInputDevice d) {
    final psKind = PlayStationProfile.fromDevice(d);
    final isPs = PlayStationProfile.isPlayStation(psKind);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: glass.surfaceContainerHighest.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(color: glass.outlineVariant.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  d.name,
                  style: TextStyle(color: glass.onSurface, fontSize: 13),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (isPs)
                _hapticCapabilityChip(
                  glass,
                  PlayStationProfile.displayLabel(
                    psKind,
                    zh: Localizations.localeOf(context)
                        .languageCode
                        .startsWith('zh'),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${d.axisCount} axes / ${d.buttonCount} btn',
            style: TextStyle(color: glass.onSurfaceVariant, fontSize: 11),
          ),
        ],
      ),
    );
  }

  Widget _buildTxModeLegend(ColorScheme glass) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        // Colors.black26 在浅色下就是一块实心灰，看着像没上色的占位块。
        // 用「文字色低透明度」做内嵌底色，明暗两套都成立。
        color: cs.onSurface.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(color: glass.outlineVariant.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _t(
              zh: AppText.ui('模式说明（与实体遥控器一致）'),
              en: 'TX mode reference (match your transmitter)',
            ),
            style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
          ),
          const SizedBox(height: 8),
          ...TxStickMode.values.map((m) {
            final selected = m == _txMode;
            return Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 18,
                    child: Text(
                      '${m.number}',
                      style: TextStyle(
                        color: selected ? cs.primary : glass.onSurfaceVariant,
                        fontWeight:
                            selected ? FontWeight.w600 : FontWeight.normal,
                        fontSize: AgcType.bodySmall,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      _t(zh: m.layoutZh(), en: m.layoutEn()),
                      style: TextStyle(
                        color:
                            selected ? glass.onSurface : glass.onSurfaceVariant,
                        fontSize: 11,
                        height: 1.35,
                        fontWeight:
                            selected ? FontWeight.w500 : FontWeight.normal,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _previewPanel(ColorScheme glass) {
    return AgcFlatContainer(
      borderRadius: BorderRadius.circular(10),
      showBorder: true,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _t(zh: '合成输出', en: 'Composed output'),
            style: TextStyle(
              color: glass.onSurfaceVariant,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          _previewBars(glass),
        ],
      ),
    );
  }

  Widget _previewBars(ColorScheme glass) {
    final listenable =
        _svc.isRunning ? _svc.axesNotifier : _previewAxesNotifier;
    return ValueListenableBuilder<ComposedRcAxes>(
      valueListenable: listenable,
      builder: (context, axes, _) {
        return Column(
          children: [
            _axisBar(glass, _t(zh: '横滚', en: 'Roll'), axes.roll),
            _axisBar(glass, _t(zh: '俯仰', en: 'Pitch'), axes.pitch),
            _axisBar(glass, _t(zh: '偏航', en: 'Yaw'), axes.yaw),
            _axisBar(glass, _t(zh: '油门', en: 'Throttle'), axes.throttle),
          ],
        );
      },
    );
  }

  Widget _axisBar(ColorScheme glass, String label, double v) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 48,
            child: Text(label,
                style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall)),
          ),
          Expanded(
            child: LinearProgressIndicator(
              value: ((v + 1) * 0.5).clamp(0.0, 1.0),
              backgroundColor: glass.onSurfaceVariant.withValues(alpha: 0.2),
            ),
          ),
          // 光有条看不出量级：加一个右对齐读数，调试时能直接报数
          SizedBox(
            width: 40,
            child: Text(
              v.toStringAsFixed(2),
              textAlign: TextAlign.right,
              style: TextStyle(
                color: glass.onSurfaceVariant,
                fontSize: AgcType.micro,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tabAxes(ColorScheme glass) {
    final cs = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 720;
        final primaryRows = rcPrimaryFour
            .map((fn) => _buildAxisMappingRow(glass, cs, fn, wide))
            .toList();
        final auxRows = rcAuxChannelsCh5to16
            .map((fn) =>
                _buildAxisMappingRow(glass, cs, fn, wide, isAuxRc: true))
            .toList();

        final hint = Text(
          _t(
            zh: AppText.ui('主通道控制姿态；下方 CH5–16 可将轴映射为辅助 PWM（比例或三档）。'),
            en: 'Primary sticks for attitude; map axes to CH5–16 as aux PWM (proportional or 3-position).',
          ),
          style: TextStyle(
              color: glass.onSurfaceVariant, fontSize: 11, height: 1.3),
        );

        final auxHeader = Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 4),
          child: Text(
            _t(zh: 'RC 辅助通道 CH5–16', en: 'RC aux channels CH5–16'),
            style: TextStyle(
              color: glass.onSurfaceVariant,
              fontSize: AgcType.bodySmall,
              fontWeight: FontWeight.w600,
            ),
          ),
        );

        final allRows = [
          ...primaryRows,
          auxHeader,
          ...auxRows,
        ];

        if (wide) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      hint,
                      const SizedBox(height: 6),
                      _buildAxisTableHeader(glass),
                      const SizedBox(height: 4),
                      Expanded(
                        child: ListView(
                          padding: EdgeInsets.zero,
                          children: allRows,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                SizedBox(
                  width: 168,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        _t(zh: '合成输出', en: 'Composed output'),
                        style: TextStyle(
                          color: glass.onSurfaceVariant,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _previewPanel(glass),
                    ],
                  ),
                ),
              ],
            ),
          );
        }

        return ListView(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          children: [
            hint,
            const SizedBox(height: 8),
            ...allRows,
          ],
        );
      },
    );
  }

  Widget _buildAxisTableHeader(ColorScheme glass) {
    TextStyle h = TextStyle(
      color: glass.onSurfaceVariant,
      fontSize: AgcType.micro,
      fontWeight: FontWeight.w600,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(
        children: [
          SizedBox(width: 52, child: Text(_t(zh: '通道', en: 'Ch'), style: h)),
          Expanded(
            flex: 5,
            child: Text(_t(zh: '设备', en: 'Device'), style: h),
          ),
          const SizedBox(width: 6),
          Expanded(
            flex: 3,
            child: Text(_t(zh: '轴', en: 'Axis'), style: h),
          ),
          const SizedBox(width: 88 + 40),
        ],
      ),
    );
  }

  Widget _buildAxisMappingRow(
    ColorScheme glass,
    ColorScheme cs,
    RcFunction fn,
    bool wide, {
    bool isAuxRc = false,
  }) {
    final current = _mapping.axisMappings[fn];
    final detecting = _detectingAxisFor == fn;
    final deviceResolved =
        current != null && _deviceById(current.deviceId) != null;
    final mapped = deviceResolved;
    final liveVal = deviceResolved ? _liveRcChannelValue(fn, current) : 0.0;

    final borderColor = detecting
        ? cs.primary.withValues(alpha: 0.45)
        : glass.outlineVariant.withValues(alpha: 0.22);
    final bgColor = detecting
        ? cs.primary.withValues(alpha: 0.07)
        : glass.surface.withValues(alpha: 0.35);

    Widget channelLabel = SizedBox(
      width: wide ? 52 : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            fn.labelZh(),
            style: TextStyle(
              color: glass.onSurface,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (detecting)
            Text(
              _t(zh: '识别中', en: 'Detecting'),
              style: TextStyle(color: cs.primary, fontSize: AgcType.micro),
            ),
        ],
      ),
    );

    Widget deviceField = _compactDeviceDropdown(glass, fn, current);
    Widget? axisField =
        mapped ? _compactAxisDropdown(glass, fn, current) : null;
    Widget liveMeter = mapped
        ? _compactLiveMeter(glass, cs, liveVal, detecting)
        : Text(
            '—',
            style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
          );
    Widget detectBtn = IconButton(
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
      tooltip: _t(zh: '识别轴', en: 'Detect axis'),
      onPressed: (!deviceResolved || detecting)
          ? null
          : () => _beginAxisDetection(fn, current),
      icon: Icon(
        detecting ? Icons.radar : Icons.sensors,
        size: 20,
        color: detecting ? cs.primary : glass.onSurfaceVariant,
      ),
    );

    Widget? outputStyleField;
    if (isAuxRc && mapped) {
      outputStyleField = DropdownButtonHideUnderline(
        child: DropdownButton<AxisRcOutputStyle>(
          isExpanded: true,
          isDense: true,
          value: current.rcOutputStyle,
          style: TextStyle(color: glass.onSurface, fontSize: AgcType.bodySmall),
          dropdownColor: cs.surfaceContainerHighest,
          items: AxisRcOutputStyle.values
              .map((s) => DropdownMenuItem(
                    value: s,
                    child: Text(_t(zh: s.labelZh(), en: s.labelEn())),
                  ))
              .toList(),
          onChanged: (s) async {
            if (s == null) return;
            final map =
                Map<RcFunction, AxisSourceMapping?>.from(_mapping.axisMappings);
            map[fn] = current.copyWith(rcOutputStyle: s);
            setState(() => _mapping = _mapping.copyWith(axisMappings: map));
            await _saveMapping();
          },
        ),
      );
    }

    if (wide) {
      return Container(
        margin: const EdgeInsets.only(bottom: 4),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: borderColor),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            channelLabel,
            Expanded(flex: 5, child: deviceField),
            const SizedBox(width: 6),
            Expanded(
              flex: 3,
              child: axisField ??
                  Text(
                    _t(zh: '—', en: '—'),
                    style:
                        TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
                  ),
            ),
            const SizedBox(width: 8),
            SizedBox(width: 88, child: liveMeter),
            if (outputStyleField != null) ...[
              const SizedBox(width: 6),
              SizedBox(width: 72, child: outputStyleField),
            ],
            detectBtn,
          ],
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: channelLabel),
              detectBtn,
            ],
          ),
          const SizedBox(height: 6),
          deviceField,
          if (axisField != null) ...[
            const SizedBox(height: 4),
            axisField,
            if (outputStyleField != null) ...[
              const SizedBox(height: 4),
              outputStyleField,
            ],
            const SizedBox(height: 6),
            liveMeter,
          ],
        ],
      ),
    );
  }

  Widget _compactDeviceDropdown(
    ColorScheme glass,
    RcFunction fn,
    AxisSourceMapping? current,
  ) {
    return DropdownButtonHideUnderline(
      child: DropdownButton<String?>(
        isExpanded: true,
        isDense: true,
        value: _safeDeviceDropdownValue(current?.deviceId),
        hint: Text(
          _t(zh: '未映射', en: 'Unmapped'),
          style: TextStyle(color: glass.onSurfaceVariant, fontSize: 13),
        ),
        style: TextStyle(color: glass.onSurface, fontSize: 13),
        dropdownColor: Theme.of(context).colorScheme.surfaceContainerHighest,
        items: [
          DropdownMenuItem<String?>(
            value: null,
            child: Text(_t(zh: '未映射', en: 'Unmapped')),
          ),
          ..._devices.map(
            (d) => DropdownMenuItem(
                value: d.id,
                child: Text(d.name, overflow: TextOverflow.ellipsis)),
          ),
        ],
        onChanged: (devId) async {
          final map =
              Map<RcFunction, AxisSourceMapping?>.from(_mapping.axisMappings);
          if (devId == null) {
            map[fn] = null;
          } else {
            final dev = _devices.firstWhere((d) => d.id == devId);
            map[fn] = AxisSourceMapping(
              deviceId: devId,
              axisIndex: 0,
              calibration: dev.isGamepad
                  ? AxisCalibration.gamepadDefault()
                  : const AxisCalibration(),
              pwmLow: _mapping.defaultPwmLow,
              pwmMid: _mapping.defaultPwmMid,
              pwmHigh: _mapping.defaultPwmHigh,
            );
          }
          setState(() => _mapping = _mapping.copyWith(axisMappings: map));
          await _saveMapping();
        },
      ),
    );
  }

  Widget _compactAxisDropdown(
    ColorScheme glass,
    RcFunction fn,
    AxisSourceMapping current,
  ) {
    final axisCount =
        (_deviceById(current.deviceId)?.axisCount ?? 8).clamp(1, 32);
    final axisIndex = current.axisIndex.clamp(0, axisCount - 1);
    return DropdownButtonHideUnderline(
      child: DropdownButton<int>(
        isExpanded: true,
        isDense: true,
        value: axisIndex,
        style: TextStyle(color: glass.onSurface, fontSize: 13),
        dropdownColor: Theme.of(context).colorScheme.surfaceContainerHighest,
        items: List.generate(
          axisCount,
          (i) => DropdownMenuItem(
            value: i,
            child: Text(_axisOptionLabel(i, current.deviceId)),
          ),
        ),
        onChanged: (idx) async {
          if (idx == null) return;
          final map =
              Map<RcFunction, AxisSourceMapping?>.from(_mapping.axisMappings);
          map[fn] = current.copyWith(axisIndex: idx);
          setState(() => _mapping = _mapping.copyWith(axisMappings: map));
          await _saveMapping();
        },
      ),
    );
  }

  Widget _compactLiveMeter(
    ColorScheme glass,
    ColorScheme cs,
    double liveVal,
    bool detecting,
  ) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: LinearProgressIndicator(
            minHeight: 4,
            value: ((liveVal + 1) * 0.5).clamp(0.0, 1.0),
            backgroundColor: glass.onSurfaceVariant.withValues(alpha: 0.15),
            color: detecting ? cs.primary : cs.primary.withValues(alpha: 0.75),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          liveVal.toStringAsFixed(2),
          textAlign: TextAlign.center,
          style: TextStyle(
            color: detecting ? cs.primary : glass.onSurfaceVariant,
            fontSize: 11,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }

  bool _liveButtonPressed(String deviceId, int buttonIndex) {
    final state = _deviceStates[deviceId];
    if (state == null ||
        buttonIndex < 0 ||
        buttonIndex >= state.buttons.length) {
      return false;
    }
    return state.buttons[buttonIndex] != 0;
  }

  int _deviceButtonCount(String deviceId) {
    return (_deviceById(deviceId)?.buttonCount ?? 16).clamp(1, 128);
  }

  Future<void> _updateButtonMapping(int index, ButtonSourceMapping bm) async {
    final list = List<ButtonSourceMapping>.from(_mapping.buttonMappings);
    while (list.length <= index) {
      final devId = _devices.isNotEmpty ? _devices.first.id : '';
      list.add(ButtonSourceMapping(deviceId: devId, buttonIndex: list.length));
    }
    list[index] = bm;
    setState(() => _mapping = _mapping.copyWith(buttonMappings: list));
    await _saveMapping();
  }

  Future<void> _addButtonMapping() async {
    if (_devices.isEmpty) return;
    final list = List<ButtonSourceMapping>.from(_mapping.buttonMappings);
    list.add(ButtonSourceMapping(
      deviceId: _devices.first.id,
      buttonIndex: 0,
      pwmReleased: _mapping.defaultPwmLow,
      pwmMid: _mapping.defaultPwmMid,
      pwmPressed: _mapping.defaultPwmHigh,
    ));
    setState(() => _mapping = _mapping.copyWith(buttonMappings: list));
    await _saveMapping();
  }

  Future<void> _removeButtonMapping(int index) async {
    final list = List<ButtonSourceMapping>.from(_mapping.buttonMappings);
    if (index < 0 || index >= list.length) return;
    list.removeAt(index);
    setState(() => _mapping = _mapping.copyWith(buttonMappings: list));
    await _saveMapping();
  }

  Widget _tabButtons(ColorScheme glass) {
    final cs = Theme.of(context).colorScheme;
    final mappings = _mapping.buttonMappings;

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 720;
        final hint = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _t(
                zh: AppText.ui('按键可映射飞控动作或 RC 通道 5–16；RC 通道支持按住 / 开关切换 / 三档循环（1100·1500·1900）。点传感器图标可自动识别按键。'),
                en: 'Buttons: FC actions or RC CH5–16; momentary, toggle, or 3-way cycle. Tap the sensor icon to detect a button.',
              ),
              style: TextStyle(
                  color: glass.onSurfaceVariant, fontSize: 11, height: 1.3),
            ),
            const SizedBox(height: 4),
            Text(
              _t(
                zh: AppText.ui('RC 通道映射建议在「基本配置」中开启「无接收机直接控制」。'),
                en: 'RC channel mapping works best with Direct RC override enabled.',
              ),
              style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.micro),
            ),
          ],
        );

        final listContent = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (wide) _buildButtonTableHeader(glass),
            if (mappings.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  _t(
                      zh: AppText.ui('暂无按键映射，点击下方添加'),
                      en: 'No button mappings — tap Add below'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
                ),
              )
            else
              ...List.generate(
                mappings.length,
                (i) => _buildButtonMappingRow(glass, cs, i, mappings[i], wide),
              ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _devices.isEmpty ? null : _addButtonMapping,
                icon: const Icon(Icons.add, size: 18),
                label: Text(_t(zh: '添加按键映射', en: 'Add button mapping')),
              ),
            ),
          ],
        );

        return Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              hint,
              const SizedBox(height: 8),
              Expanded(child: ListView(children: [listContent])),
            ],
          ),
        );
      },
    );
  }

  Widget _buildButtonTableHeader(ColorScheme glass) {
    TextStyle h = TextStyle(
      color: glass.onSurfaceVariant,
      fontSize: AgcType.micro,
      fontWeight: FontWeight.w600,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 36, 4),
      child: Row(
        children: [
          Expanded(flex: 4, child: Text(_t(zh: '设备', en: 'Device'), style: h)),
          const SizedBox(width: 4),
          Expanded(flex: 2, child: Text(_t(zh: '按键', en: 'Btn'), style: h)),
          const SizedBox(width: 4),
          Expanded(flex: 2, child: Text(_t(zh: '类型', en: 'Type'), style: h)),
          Expanded(flex: 3, child: Text(_t(zh: '目标', en: 'Target'), style: h)),
        ],
      ),
    );
  }

  Widget _buildButtonMappingRow(
    ColorScheme glass,
    ColorScheme cs,
    int index,
    ButtonSourceMapping bm,
    bool wide,
  ) {
    final pressed = _liveButtonPressed(bm.deviceId, bm.buttonIndex);
    final btnCount = _deviceButtonCount(bm.deviceId);
    final btnIndex = bm.buttonIndex.clamp(0, btnCount - 1);
    final detecting = _detectingButtonIndex == index;

    Widget deviceField = _compactButtonDeviceDropdown(glass, index, bm);
    Widget buttonField = DropdownButtonHideUnderline(
      child: DropdownButton<int>(
        isExpanded: true,
        isDense: true,
        value: btnIndex,
        style: TextStyle(
          color: pressed ? cs.primary : glass.onSurface,
          fontSize: 13,
        ),
        dropdownColor: cs.surfaceContainerHighest,
        items: List.generate(
          btnCount,
          (i) => DropdownMenuItem(
            value: i,
            child: Text(
              _t(
                zh: '${AppText.ui('键 ')}${i}${_liveButtonPressed(bm.deviceId, i) ? ' ●' : ''}',
                en: 'Btn $i${_liveButtonPressed(bm.deviceId, i) ? ' ●' : ''}',
              ),
            ),
          ),
        ),
        onChanged: (v) async {
          if (v == null) return;
          await _updateButtonMapping(index, bm.copyWith(buttonIndex: v));
        },
      ),
    );

    Widget detectBtn = IconButton(
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
      tooltip: _t(zh: '识别按键', en: 'Detect button'),
      onPressed: detecting ? null : () => _beginButtonDetection(index, bm),
      icon: Icon(
        detecting ? Icons.radar : Icons.sensors,
        size: 20,
        color: detecting ? cs.primary : glass.onSurfaceVariant,
      ),
    );

    Widget kindField = DropdownButtonHideUnderline(
      child: DropdownButton<PhysicalButtonMappingKind>(
        isExpanded: true,
        isDense: true,
        value: bm.kind,
        style: TextStyle(color: glass.onSurface, fontSize: 13),
        dropdownColor: cs.surfaceContainerHighest,
        items: PhysicalButtonMappingKind.values
            .map((k) => DropdownMenuItem(
                  value: k,
                  child: Text(_t(zh: k.labelZh(), en: k.labelEn())),
                ))
            .toList(),
        onChanged: (k) async {
          if (k == null) return;
          var next = bm.copyWith(kind: k);
          if (k == PhysicalButtonMappingKind.action &&
              next.action == PhysicalButtonAction.none) {
            next = next.copyWith(action: PhysicalButtonAction.arm);
          }
          await _updateButtonMapping(index, next);
        },
      ),
    );

    Widget targetField;
    switch (bm.kind) {
      case PhysicalButtonMappingKind.action:
        final actionVal = bm.action == PhysicalButtonAction.none
            ? PhysicalButtonAction.arm
            : bm.action;
        targetField = DropdownButtonHideUnderline(
          child: DropdownButton<PhysicalButtonAction>(
            isExpanded: true,
            isDense: true,
            value: actionVal,
            style: TextStyle(color: glass.onSurface, fontSize: 13),
            dropdownColor: cs.surfaceContainerHighest,
            items: PhysicalButtonAction.values
                .where((a) => a != PhysicalButtonAction.none)
                .map((a) => DropdownMenuItem(
                      value: a,
                      child: Text(_t(zh: a.labelZh(), en: a.labelEn())),
                    ))
                .toList(),
            onChanged: (a) async {
              if (a == null) return;
              await _updateButtonMapping(
                index,
                bm.copyWith(kind: PhysicalButtonMappingKind.action, action: a),
              );
            },
          ),
        );
        break;
      case PhysicalButtonMappingKind.rcChannel:
        targetField = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonHideUnderline(
              child: DropdownButton<int>(
                isExpanded: true,
                isDense: true,
                value: bm.rcChannel.clamp(
                    kPhysicalButtonRcChannelMin, kPhysicalButtonRcChannelMax),
                style: TextStyle(color: glass.onSurface, fontSize: 13),
                dropdownColor: cs.surfaceContainerHighest,
                items: List.generate(
                  kPhysicalButtonRcChannelMax - kPhysicalButtonRcChannelMin + 1,
                  (i) {
                    final ch = kPhysicalButtonRcChannelMin + i;
                    return DropdownMenuItem(value: ch, child: Text('CH$ch'));
                  },
                ),
                onChanged: (ch) async {
                  if (ch == null) return;
                  await _updateButtonMapping(
                    index,
                    bm.copyWith(
                        kind: PhysicalButtonMappingKind.rcChannel,
                        rcChannel: ch),
                  );
                },
              ),
            ),
            DropdownButtonHideUnderline(
              child: DropdownButton<ButtonRcOutputStyle>(
                isExpanded: true,
                isDense: true,
                value: bm.outputStyle,
                style: TextStyle(color: glass.onSurfaceVariant, fontSize: 11),
                dropdownColor: cs.surfaceContainerHighest,
                items: ButtonRcOutputStyle.values
                    .map((s) => DropdownMenuItem(
                          value: s,
                          child: Text(_t(zh: s.labelZh(), en: s.labelEn())),
                        ))
                    .toList(),
                onChanged: (s) async {
                  if (s == null) return;
                  await _updateButtonMapping(
                      index, bm.copyWith(outputStyle: s));
                },
              ),
            ),
          ],
        );
        break;
      case PhysicalButtonMappingKind.none:
        targetField = Text(
          '—',
          style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
        );
        break;
    }

    final deleteBtn = IconButton(
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
      tooltip: _t(zh: '删除', en: 'Remove'),
      onPressed: () => _removeButtonMapping(index),
      icon: Icon(Icons.close, size: 18, color: glass.onSurfaceVariant),
    );

    if (wide) {
      return Container(
        margin: const EdgeInsets.only(bottom: 4),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: detecting
              ? cs.primary.withValues(alpha: 0.07)
              : pressed
                  ? cs.primary.withValues(alpha: 0.07)
                  : glass.surface.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: detecting
                ? cs.primary.withValues(alpha: 0.45)
                : pressed
                    ? cs.primary.withValues(alpha: 0.35)
                    : glass.outlineVariant.withValues(alpha: 0.22),
          ),
        ),
        child: Row(
          children: [
            Expanded(flex: 4, child: deviceField),
            const SizedBox(width: 4),
            Expanded(flex: 2, child: buttonField),
            detectBtn,
            const SizedBox(width: 4),
            Expanded(flex: 2, child: kindField),
            const SizedBox(width: 4),
            Expanded(flex: 3, child: targetField),
            deleteBtn,
          ],
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
      decoration: BoxDecoration(
        color: detecting
            ? cs.primary.withValues(alpha: 0.07)
            : glass.surface.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(
          color: detecting
              ? cs.primary.withValues(alpha: 0.45)
              : glass.outlineVariant.withValues(alpha: 0.22),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                _t(zh: '映射 ${index + 1}', en: 'Mapping ${index + 1}'),
                style: TextStyle(
                  color: glass.onSurface,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
              if (detecting)
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Text(
                    _t(zh: '识别中', en: 'Detecting'),
                    style: TextStyle(color: cs.primary, fontSize: AgcType.micro),
                  ),
                )
              else if (pressed)
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Icon(Icons.circle, size: 8, color: cs.primary),
                ),
              const Spacer(),
              detectBtn,
              deleteBtn,
            ],
          ),
          const SizedBox(height: 6),
          deviceField,
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(child: buttonField),
              const SizedBox(width: 8),
              Expanded(child: kindField),
            ],
          ),
          const SizedBox(height: 4),
          targetField,
        ],
      ),
    );
  }

  Widget _compactButtonDeviceDropdown(
    ColorScheme glass,
    int index,
    ButtonSourceMapping bm,
  ) {
    return DropdownButtonHideUnderline(
      child: DropdownButton<String>(
        isExpanded: true,
        isDense: true,
        value: _safeDeviceDropdownValue(bm.deviceId) ??
            (_devices.isNotEmpty ? _devices.first.id : null),
        hint: Text(_t(zh: '选择设备', en: 'Select device')),
        style: TextStyle(color: glass.onSurface, fontSize: 13),
        dropdownColor: Theme.of(context).colorScheme.surfaceContainerHighest,
        items: _devices
            .map((d) => DropdownMenuItem(
                  value: d.id,
                  child: Text(d.name, overflow: TextOverflow.ellipsis),
                ))
            .toList(),
        onChanged: (devId) async {
          if (devId == null) return;
          await _updateButtonMapping(index, bm.copyWith(deviceId: devId));
        },
      ),
    );
  }

  Widget _tabCalibrate(ColorScheme glass, ColorScheme cs) {
    final axes = _svc.latestAxes;
    final calibrating = _calController.isCalibrating;

    final axisMonitors = <Widget>[];
    for (final dev in _devices) {
      final state = _deviceStates[dev.id];
      if (state == null) continue;
      for (var i = 0; i < state.axes.length; i++) {
        final mapping = _mappingForDeviceAxis(dev.id, i);
        axisMonitors.add(
          PhysicalJoystickAxisMonitor(
            key: ValueKey('${dev.id}_$i'),
            label:
                '${dev.name.length > 8 ? dev.name.substring(0, 8) : dev.name}·$i',
            rawValue: state.axes[i],
            deadband: mapping?.$2.calibration.deadband ?? 0,
            showDeadband: _mapping.deadbandEnabled,
            mapped: mapping != null,
            onDeadbandChanged: mapping == null
                ? null
                : (v) => _setAxisDeadband(mapping.$1, mapping.$2, v),
          ),
        );
      }
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 640;
        final vizRow = wide
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 3,
                    child: PhysicalJoystickStickPanel(
                      txMode: _txMode,
                      roll: axes.roll,
                      pitch: axes.pitch,
                      yaw: axes.yaw,
                      throttle: axes.throttle,
                      highlightLeft: calibrating,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    flex: 2,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          _t(zh: '轴监视', en: 'Axis monitors'),
                          style: TextStyle(
                            color: glass.onSurfaceVariant,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 6),
                        ...axisMonitors.take(12),
                      ],
                    ),
                  ),
                ],
              )
            : Column(
                children: [
                  PhysicalJoystickStickPanel(
                    txMode: _txMode,
                    roll: axes.roll,
                    pitch: axes.pitch,
                    yaw: axes.yaw,
                    throttle: axes.throttle,
                    highlightLeft: calibrating,
                  ),
                  const SizedBox(height: 12),
                  ...axisMonitors.take(8),
                ],
              );

        return SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              vizRow,
              const SizedBox(height: 16),
              if (_calController.statusText.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    _calController.statusText,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: glass.onSurface,
                      fontSize: 13,
                      height: 1.35,
                    ),
                  ),
                ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (calibrating) ...[
                    OutlinedButton(
                      onPressed: _calController.skipEnabled
                          ? () {
                              _calController.skip();
                              setState(() {});
                            }
                          : null,
                      child: Text(_t(zh: '跳过', en: 'Skip')),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton(
                      onPressed: () {
                        _calController.cancel();
                        setState(() {});
                      },
                      child: Text(_t(zh: '取消', en: 'Cancel')),
                    ),
                    const SizedBox(width: 8),
                  ],
                  FilledButton(
                    onPressed: () async {
                      _calController.enableExtensions =
                          _mapping.enableManualControlExtensions;
                      final updated = _calController.next(
                        config: _mapping,
                        states: _deviceStates,
                      );
                      if (updated != null) {
                        setState(() => _mapping = updated);
                        await _saveMapping();
                      } else {
                        setState(() {});
                      }
                    },
                    child: Text(
                      calibrating
                          ? _t(zh: '下一步', en: 'Next')
                          : _t(zh: '开始', en: 'Start'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                _t(
                  zh: AppText.ui('飞行摇杆请先完成轴映射；校准将记录各轴最小/最大/中位与反向。'),
                  en: 'Map axes first for flight sticks; calibration captures min/max/center and reverse.',
                ),
                textAlign: TextAlign.center,
                style: TextStyle(color: glass.onSurfaceVariant, fontSize: 11),
              ),
              const SizedBox(height: 12),
              _buildCalibrateFineTune(glass, cs),
            ],
          ),
        );
      },
    );
  }

  (RcFunction, AxisSourceMapping)? _mappingForDeviceAxis(
      String deviceId, int axis) {
    for (final e in _mapping.axisMappings.entries) {
      final m = e.value;
      if (m != null && m.deviceId == deviceId && m.axisIndex == axis) {
        return (e.key, m);
      }
    }
    return null;
  }

  Future<void> _setAxisDeadband(
      RcFunction fn, AxisSourceMapping m, int v) async {
    final map = Map<RcFunction, AxisSourceMapping?>.from(_mapping.axisMappings);
    map[fn] = m.copyWith(
      calibration: m.calibration.copyWith(deadband: v),
    );
    setState(() => _mapping = _mapping.copyWith(axisMappings: map));
    await _saveMapping();
  }

  Widget _buildCalibrateFineTune(ColorScheme glass, ColorScheme cs) {
    final mappedAxes = RcFunction.values
        .where((fn) => _mapping.axisMappings[fn] != null)
        .toList();
    final hasRcButtons = _mapping.buttonMappings
        .any((b) => b.kind == PhysicalButtonMappingKind.rcChannel);

    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: Text(
        _t(zh: 'PWM 与精细校准', en: 'PWM & fine tuning'),
        style: TextStyle(
          color: glass.onSurface,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Text(
        _t(zh: '默认 PWM、反向、死区、辅助通道', en: 'Default PWM, reverse, deadzone, aux'),
        style: TextStyle(color: glass.onSurfaceVariant, fontSize: 11),
      ),
      children: [
        _calSectionTitle(glass, _t(zh: '默认 PWM', en: 'Default PWM')),
        _pwmIntSlider(
          glass,
          label: _t(zh: '低', en: 'Low'),
          value: _mapping.defaultPwmLow,
          onChanged: (v) async {
            setState(() => _mapping = _mapping.copyWith(defaultPwmLow: v));
            await _saveMapping();
          },
        ),
        _pwmIntSlider(
          glass,
          label: _t(zh: '中', en: 'Mid'),
          value: _mapping.defaultPwmMid,
          onChanged: (v) async {
            setState(() => _mapping = _mapping.copyWith(defaultPwmMid: v));
            await _saveMapping();
          },
        ),
        _pwmIntSlider(
          glass,
          label: _t(zh: '高', en: 'High'),
          value: _mapping.defaultPwmHigh,
          onChanged: (v) async {
            setState(() => _mapping = _mapping.copyWith(defaultPwmHigh: v));
            await _saveMapping();
          },
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () async {
              await _applyDefaultPwmToAllMappings();
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(_t(
                      zh: AppText.ui('已应用到全部轴/按键映射'),
                      en: 'Applied to all axis/button mappings',
                    )),
                  ),
                );
              }
            },
            child: Text(_t(zh: '应用到全部映射', en: 'Apply to all mappings')),
          ),
        ),
        const SizedBox(height: 4),
        OutlinedButton(
          onPressed: () async {
            final map =
                Map<RcFunction, AxisSourceMapping?>.from(_mapping.axisMappings);
            for (final fn in rcPrimaryFour) {
              final m = map[fn];
              if (m != null) {
                map[fn] =
                    m.copyWith(calibration: AxisCalibration.gamepadDefault());
              }
            }
            setState(() => _mapping = _mapping.copyWith(axisMappings: map));
            await _saveMapping();
          },
          child: Text(_t(zh: 'Gamepad 默认校准', en: 'Gamepad defaults')),
        ),
        if (mappedAxes.isNotEmpty) ...[
          const SizedBox(height: 12),
          _calSectionTitle(glass, _t(zh: '已映射轴', en: 'Mapped axes')),
          ...mappedAxes.map((fn) => _buildAxisCalibrateCard(glass, cs, fn)),
        ],
        if (hasRcButtons) ...[
          const SizedBox(height: 12),
          _calSectionTitle(glass, _t(zh: '按键 RC 通道 PWM', en: 'Button RC PWM')),
          ..._mapping.buttonMappings
              .asMap()
              .entries
              .where((e) => e.value.kind == PhysicalButtonMappingKind.rcChannel)
              .map((e) => _buildButtonPwmCard(glass, e.key, e.value)),
        ],
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _tabAdvanced(ColorScheme glass, ColorScheme cs) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= _layoutWide;
        final colWidth =
            wide ? (constraints.maxWidth - 12) / 2 : constraints.maxWidth;

        final throttleCard = _settingsCard(
          glass,
          title: _t(zh: '油门模式', en: 'Throttle mode'),
          children: [
            RadioListTile<bool>(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(
                _t(zh: '摇杆最低位为零油门', en: 'Full down stick is zero throttle'),
                style: TextStyle(color: glass.onSurface, fontSize: 13),
              ),
              value: false,
              groupValue: _mapping.throttleCenterZero,
              onChanged: (v) async {
                if (v == null) return;
                setState(
                    () => _mapping = _mapping.copyWith(throttleCenterZero: v));
                await _saveMapping();
              },
            ),
            RadioListTile<bool>(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(
                _t(zh: '摇杆中位为零油门', en: 'Center stick is zero throttle'),
                style: TextStyle(color: glass.onSurface, fontSize: 13),
              ),
              value: true,
              groupValue: _mapping.throttleCenterZero,
              onChanged: (v) async {
                if (v == null) return;
                setState(
                    () => _mapping = _mapping.copyWith(throttleCenterZero: v));
                await _saveMapping();
              },
            ),
            if (_mapping.throttleCenterZero)
              _compactSwitchTile(
                glass,
                title: _t(zh: '弹簧油门平滑', en: 'Spring-loaded throttle smoothing'),
                value: _mapping.throttleAccumulator,
                onChanged: (v) async {
                  setState(() =>
                      _mapping = _mapping.copyWith(throttleAccumulator: v));
                  await _saveMapping();
                },
              ),
          ],
        );

        final tuningCard = _settingsCard(
          glass,
          title: _t(zh: '曲线与扩展', en: 'Curve & extensions'),
          children: [
            _settingsSliderTile(
              glass,
              label: _t(zh: '指数', en: 'Exponential'),
              value: _mapping.exponential,
              min: 0,
              max: 0.75,
              labelBuilder: (v) => v.toStringAsFixed(2),
              onChanged: (v) async {
                setState(() => _mapping = _mapping.copyWith(exponential: v));
                await _saveMapping();
              },
            ),
            const SizedBox(height: 4),
            _compactSwitchTile(
              glass,
              title: _t(
                zh: AppText.ui('启用手动控制扩展（云台轴校准）'),
                en: 'Manual control extensions (gimbal calibration)',
              ),
              value: _mapping.enableManualControlExtensions,
              onChanged: (v) async {
                setState(() => _mapping =
                    _mapping.copyWith(enableManualControlExtensions: v));
                await _saveMapping();
              },
            ),
          ],
        );

        final expertCard = _settingsCard(
          glass,
          title: _t(zh: '专家选项', en: 'Expert options'),
          children: [
            _compactSwitchTile(
              glass,
              title: _t(zh: '启用更多高级设置', en: 'Enable further advanced settings'),
              value: _advancedExpanded,
              onChanged: (v) => setState(() => _advancedExpanded = v),
            ),
            if (_advancedExpanded) ...[
              const SizedBox(height: 8),
              _responsiveTileGrid(
                maxWidth: wide ? constraints.maxWidth - 24 : colWidth,
                children: [
                  _AdvancedIntField(
                    glass: glass,
                    label: _t(zh: '轴频率 (Hz)', en: 'Axis frequency (Hz)'),
                    value: _mapping.axisFrequencyHz,
                    min: 10,
                    max: 50,
                    onSubmitted: (v) async {
                      setState(() =>
                          _mapping = _mapping.copyWith(axisFrequencyHz: v));
                      await _saveMapping();
                    },
                  ),
                  _AdvancedIntField(
                    glass: glass,
                    label: _t(zh: '按钮重复率 (Hz)', en: 'Button repeat (Hz)'),
                    value: _mapping.buttonFrequencyHz,
                    min: 1,
                    max: 20,
                    onSubmitted: (v) async {
                      setState(() =>
                          _mapping = _mapping.copyWith(buttonFrequencyHz: v));
                      await _saveMapping();
                    },
                  ),
                  _compactSwitchTile(
                    glass,
                    title: _t(zh: '启用圆形校正', en: 'Enable circle correction'),
                    value: _mapping.circleCorrection,
                    onChanged: (v) async {
                      setState(() =>
                          _mapping = _mapping.copyWith(circleCorrection: v));
                      await _saveMapping();
                    },
                  ),
                  _compactSwitchTile(
                    glass,
                    title: _t(zh: '死区', en: 'Deadbands'),
                    value: _mapping.deadbandEnabled,
                    onChanged: (v) async {
                      setState(() =>
                          _mapping = _mapping.copyWith(deadbandEnabled: v));
                      await _saveMapping();
                    },
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _t(
                    zh: AppText.ui('开启死区后，校准第一步可轻推各轴自动采集；亦可在校准页轴监视条上拖动调整。'),
                    en: 'With deadbands enabled, wiggle axes during step 1 or drag on axis monitors to adjust.',
                  ),
                  style: TextStyle(
                      color: glass.onSurfaceVariant,
                      fontSize: 11,
                      height: 1.35),
                ),
              ),
            ],
          ],
        );

        return SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (wide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: throttleCard),
                    const SizedBox(width: 12),
                    Expanded(child: tuningCard),
                  ],
                )
              else ...[
                throttleCard,
                const SizedBox(height: 12),
                tuningCard,
              ],
              const SizedBox(height: 12),
              expertCard,
            ],
          ),
        );
      },
    );
  }

  static const _layoutWide = 720.0;
  static const _layoutMultiCol = 520.0;

  Widget _settingsCard(
    ColorScheme glass, {
    String? title,
    String? subtitle,
    required List<Widget> children,
  }) {
    return AgcFlatContainer(
      borderRadius: BorderRadius.circular(10),
      showBorder: true,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null) ...[
            Text(
              title,
              style: TextStyle(
                color: glass.onSurface,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (subtitle != null)
              Padding(
                padding: const EdgeInsets.only(top: 2, bottom: 8),
                child: Text(
                  subtitle,
                  style: TextStyle(
                      color: glass.onSurfaceVariant,
                      fontSize: 11,
                      height: 1.35),
                ),
              )
            else
              const SizedBox(height: 8),
          ],
          ...children,
        ],
      ),
    );
  }

  int _responsiveColumnCount(double width) {
    if (width >= _layoutMultiCol) return 2;
    return 1;
  }

  Widget _responsiveTileGrid({
    required double maxWidth,
    required List<Widget> children,
    int maxColumns = 2,
  }) {
    final cols = _responsiveColumnCount(maxWidth).clamp(1, maxColumns);
    const gap = 8.0;
    if (cols <= 1) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(height: gap),
            children[i],
          ],
        ],
      );
    }
    final itemWidth = (maxWidth - gap * (cols - 1)) / cols;
    return Wrap(
      spacing: gap,
      runSpacing: gap,
      children:
          children.map((c) => SizedBox(width: itemWidth, child: c)).toList(),
    );
  }

  Widget _compactSwitchTile(
    ColorScheme glass, {
    required String title,
    String? subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: glass.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(color: glass.outlineVariant.withValues(alpha: 0.2)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(color: glass.onSurface, fontSize: 13),
                ),
                if (subtitle != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      subtitle,
                      style: TextStyle(
                        color: glass.onSurfaceVariant,
                        fontSize: AgcType.micro,
                        height: 1.3,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ],
      ),
    );
  }

  Widget _settingsSliderTile(
    ColorScheme glass, {
    required String label,
    required double value,
    required double min,
    required double max,
    int? divisions,
    required String Function(double) labelBuilder,
    required ValueChanged<double> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(color: glass.onSurface, fontSize: 13),
                ),
              ),
              Text(
                labelBuilder(value),
                style: TextStyle(
                  color: glass.onSurfaceVariant,
                  fontSize: AgcType.bodySmall,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            divisions: divisions,
            label: labelBuilder(value),
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }

  Widget _hapticCapabilityChip(
    ColorScheme glass,
    String label, {
    bool active = true,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: active
            ? cs.primary.withValues(alpha: 0.12)
            : glass.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(AgcRadius.xs),
        border: Border.all(
          color: active
              ? cs.primary.withValues(alpha: 0.35)
              : glass.outlineVariant.withValues(alpha: 0.25),
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: active ? cs.primary : glass.onSurfaceVariant,
          fontSize: AgcType.micro,
        ),
      ),
    );
  }

  Widget _buildHapticDeviceTile(ColorScheme glass, PhysicalInputDevice d) {
    final caps = _hapticCaps[d.id] ?? const HapticCapabilities.none();
    final psKind = PlayStationProfile.fromDevice(d);
    final isPs = PlayStationProfile.isPlayStation(psKind);
    final backendNote = caps.backend == 'android_fallback'
        ? _t(zh: '平板震动', en: 'device vibrator')
        : caps.backend;
    final chips = <Widget>[
      _hapticCapabilityChip(
        glass,
        caps.supportsRumble
            ? _t(zh: 'Rumble', en: 'Rumble')
            : _t(zh: '无 Rumble', en: 'No rumble'),
        active: caps.supportsRumble,
      ),
      _hapticCapabilityChip(
        glass,
        _t(zh: '${caps.motorCount} 马达', en: '${caps.motorCount} motors'),
      ),
      if (caps.supportsTriAxisRumble)
        _hapticCapabilityChip(glass, _t(zh: 'XYZ', en: 'XYZ')),
      if (isPs || caps.isPlayStation)
        _hapticCapabilityChip(glass, _t(zh: 'PS', en: 'PS')),
      if (d.controllerProfile != 'generic')
        _hapticCapabilityChip(glass, d.controllerProfile),
      _hapticCapabilityChip(
        glass,
        caps.supportsForceFeedback ? 'FFB' : _t(zh: '无 FFB', en: 'No FFB'),
        active: caps.supportsForceFeedback,
      ),
      _hapticCapabilityChip(glass, backendNote, active: false),
    ];
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: glass.surfaceContainerHighest.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(color: glass.outlineVariant.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(d.name, style: TextStyle(color: glass.onSurface, fontSize: 13)),
          const SizedBox(height: 6),
          Wrap(spacing: 4, runSpacing: 4, children: chips),
        ],
      ),
    );
  }

  Widget _calSectionTitle(ColorScheme glass, String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        title,
        style: TextStyle(
          color: glass.onSurface,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _pwmIntSlider(
    ColorScheme glass, {
    required String label,
    required int value,
    required ValueChanged<int> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          SizedBox(
            width: 36,
            child: Text(label,
                style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall)),
          ),
          Expanded(
            child: Slider(
              min: 1000,
              max: 2000,
              divisions: 100,
              value: value.clamp(1000, 2000).toDouble(),
              label: '$value',
              onChanged: (v) => onChanged(v.round()),
            ),
          ),
          SizedBox(
            width: 44,
            child: Text(
              '$value',
              style: TextStyle(
                color: glass.onSurface,
                fontSize: AgcType.bodySmall,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _applyDefaultPwmToAllMappings() async {
    final map = Map<RcFunction, AxisSourceMapping?>.from(_mapping.axisMappings);
    for (final entry in map.entries.toList()) {
      final m = entry.value;
      if (m == null) continue;
      map[entry.key] = m.copyWith(
        pwmLow: _mapping.defaultPwmLow,
        pwmMid: _mapping.defaultPwmMid,
        pwmHigh: _mapping.defaultPwmHigh,
      );
    }
    final buttons = _mapping.buttonMappings
        .map((b) => b.copyWith(
              pwmReleased: _mapping.defaultPwmLow,
              pwmMid: _mapping.defaultPwmMid,
              pwmPressed: _mapping.defaultPwmHigh,
            ))
        .toList();
    setState(() => _mapping = _mapping.copyWith(
          axisMappings: map,
          buttonMappings: buttons,
        ));
    await _saveMapping();
  }

  Widget _buildAxisCalibrateCard(
      ColorScheme glass, ColorScheme cs, RcFunction fn) {
    final m = _mapping.axisMappings[fn]!;
    final liveNorm = _liveAxisValue(m.deviceId, m.axisIndex);
    final isAux = rcAuxChannelsCh5to16.contains(fn);
    int? livePwm;
    if (isAux) {
      livePwm = axisMappingToPwm(liveNorm, m);
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      color: glass.surface.withValues(alpha: 0.35),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  fn.labelZh(),
                  style: TextStyle(
                    color: glass.onSurface,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
                if (livePwm != null) ...[
                  const Spacer(),
                  Text(
                    'PWM $livePwm',
                    style: TextStyle(color: cs.primary, fontSize: AgcType.bodySmall),
                  ),
                ],
              ],
            ),
            SwitchListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(
                _t(zh: '反向', en: 'Reverse'),
                style: TextStyle(color: glass.onSurface, fontSize: 13),
              ),
              value: m.calibration.reversed,
              onChanged: (v) async {
                final map = Map<RcFunction, AxisSourceMapping?>.from(
                    _mapping.axisMappings);
                map[fn] = m.copyWith(
                  calibration: m.calibration.copyWith(reversed: v),
                );
                setState(() => _mapping = _mapping.copyWith(axisMappings: map));
                await _saveMapping();
              },
            ),
            Text(
              _t(
                  zh: '${AppText.ui('死区 ')}${(m.calibration.deadzone * 100).toStringAsFixed(0)}${'%'}',
                  en: 'Deadzone ${(m.calibration.deadzone * 100).toStringAsFixed(0)}%'),
              style: TextStyle(color: glass.onSurfaceVariant, fontSize: 11),
            ),
            Slider(
              min: 0,
              max: 0.45,
              divisions: 9,
              value: m.calibration.deadzone.clamp(0, 0.45),
              onChanged: (v) async {
                final map = Map<RcFunction, AxisSourceMapping?>.from(
                    _mapping.axisMappings);
                map[fn] = m.copyWith(
                  calibration: m.calibration.copyWith(deadzone: v),
                );
                setState(() => _mapping = _mapping.copyWith(axisMappings: map));
                await _saveMapping();
              },
            ),
            if (isAux) ...[
              const Divider(height: 12),
              Text(
                _t(zh: '通道 PWM', en: 'Channel PWM'),
                style: TextStyle(color: glass.onSurfaceVariant, fontSize: 11),
              ),
              _pwmIntSlider(
                glass,
                label: _t(zh: '低', en: 'Low'),
                value: m.pwmLow,
                onChanged: (v) => _updateAxisPwm(fn, m, pwmLow: v),
              ),
              _pwmIntSlider(
                glass,
                label: _t(zh: '中', en: 'Mid'),
                value: m.pwmMid,
                onChanged: (v) => _updateAxisPwm(fn, m, pwmMid: v),
              ),
              _pwmIntSlider(
                glass,
                label: _t(zh: '高', en: 'High'),
                value: m.pwmHigh,
                onChanged: (v) => _updateAxisPwm(fn, m, pwmHigh: v),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _updateAxisPwm(
    RcFunction fn,
    AxisSourceMapping m, {
    int? pwmLow,
    int? pwmMid,
    int? pwmHigh,
  }) async {
    final map = Map<RcFunction, AxisSourceMapping?>.from(_mapping.axisMappings);
    map[fn] = m.copyWith(pwmLow: pwmLow, pwmMid: pwmMid, pwmHigh: pwmHigh);
    setState(() => _mapping = _mapping.copyWith(axisMappings: map));
    await _saveMapping();
  }

  Widget _buildButtonPwmCard(
      ColorScheme glass, int index, ButtonSourceMapping bm) {
    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      color: glass.surface.withValues(alpha: 0.35),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'CH${bm.rcChannel} · ${_t(zh: bm.outputStyle.labelZh(), en: bm.outputStyle.labelEn())}',
              style: TextStyle(
                color: glass.onSurface,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
            _pwmIntSlider(
              glass,
              label: _t(zh: '低', en: 'Low'),
              value: bm.pwmReleased,
              onChanged: (v) =>
                  _updateButtonMapping(index, bm.copyWith(pwmReleased: v)),
            ),
            if (bm.outputStyle == ButtonRcOutputStyle.threeWayCycle)
              _pwmIntSlider(
                glass,
                label: _t(zh: '中', en: 'Mid'),
                value: bm.pwmMid,
                onChanged: (v) =>
                    _updateButtonMapping(index, bm.copyWith(pwmMid: v)),
              ),
            _pwmIntSlider(
              glass,
              label: _t(zh: '高', en: 'High'),
              value: bm.pwmPressed,
              onChanged: (v) =>
                  _updateButtonMapping(index, bm.copyWith(pwmPressed: v)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _saveHapticConfig(HapticConfig config) async {
    setState(() => _hapticConfig = config);
    await _haptic.saveConfig(config);
    if (_hapticConfig.enabled && _svc.isRunning) {
      await _haptic.start();
    } else {
      await _haptic.stop();
    }
  }

  Widget _tabHaptic(ColorScheme glass, ColorScheme cs) {
    final hasDiFfb = _hapticCaps.values.any((c) => c.supportsForceFeedback);
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= _layoutWide;
        final settingsColumn =
            _buildHapticSettingsColumn(glass, hasDiFfb, constraints.maxWidth);
        final sideColumn = _buildHapticSideColumn(glass);

        if (!wide) {
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                settingsColumn,
                const SizedBox(height: 12),
                sideColumn,
              ],
            ),
          );
        }

        return Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 3,
                child: SingleChildScrollView(child: settingsColumn),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: SingleChildScrollView(child: sideColumn),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildHapticSettingsColumn(
    ColorScheme glass,
    bool hasDiFfb,
    double maxWidth,
  ) {
    final gridWidth =
        maxWidth >= _layoutWide ? (maxWidth - 12) * 3 / 5 - 24 : maxWidth - 32;

    final mappingTiles = <Widget>[
      _compactSwitchTile(
        glass,
        title: _t(zh: 'XYZ 分轴驱动', en: 'Per-axis XYZ mapping'),
        subtitle: _t(
          zh: AppText.ui('双马达：X→左、Y→右、Z 叠加；三马达及以上：X/Y/Z 各驱一马达'),
          en: '2 motors: X→left, Y→right, Z blended; 3+ motors: one axis per motor',
        ),
        value: _hapticConfig.telemetryTriAxisMapping,
        onChanged: (v) => _saveHapticConfig(
            _hapticConfig.copyWith(telemetryTriAxisMapping: v)),
      ),
      _compactSwitchTile(
        glass,
        title: _t(zh: 'PlayStation 震动优化', en: 'PlayStation haptic boost'),
        subtitle: _t(
          zh: AppText.ui('识别 DS4/DualSense 时增强低幅震动（推荐开启）'),
          en: 'Boost low-level rumble when DS4/DualSense is detected',
        ),
        value: _hapticConfig.optimizeForPlayStation,
        onChanged: (v) => _saveHapticConfig(
            _hapticConfig.copyWith(optimizeForPlayStation: v)),
      ),
      _compactSwitchTile(
        glass,
        title: _t(zh: '姿态方向震动', en: 'Attitude directional rumble'),
        subtitle: _t(
          zh: AppText.ui('roll→左马达、pitch→右马达，低权重与 241 混合'),
          en: 'Blend roll→left and pitch→right at low weight with VIBRATION 241',
        ),
        value: _hapticConfig.attitudeRumbleEnabled,
        onChanged: (v) =>
            _saveHapticConfig(_hapticConfig.copyWith(attitudeRumbleEnabled: v)),
      ),
      _compactSwitchTile(
        glass,
        title: _t(zh: 'IMU 兜底（241 中断时）', en: 'IMU fallback (no VIBRATION)'),
        subtitle: _t(
          zh: AppText.ui('241 流中断 >2s 时用加速度高通补充'),
          en: 'High-pass accel fallback when VIBRATION stale >2s',
        ),
        value: _hapticConfig.imuFallbackEnabled,
        onChanged: (v) =>
            _saveHapticConfig(_hapticConfig.copyWith(imuFallbackEnabled: v)),
      ),
    ];
    if (hasDiFfb) {
      mappingTiles.add(
        _compactSwitchTile(
          glass,
          title:
              _t(zh: '姿态弹簧 (DirectInput)', en: 'Attitude spring (DirectInput)'),
          value: _hapticConfig.attitudeSpringEnabled,
          onChanged: (v) => _saveHapticConfig(
              _hapticConfig.copyWith(attitudeSpringEnabled: v)),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _settingsCard(
          glass,
          title: _t(zh: '总开关', en: 'Master'),
          subtitle: _t(
            zh: AppText.ui('连接飞控后，根据 MAVLink 告警与遥测驱动手柄震动'),
            en: 'Drive controller rumble from MAVLink alerts and telemetry when connected',
          ),
          children: [
            _compactSwitchTile(
              glass,
              title: _t(zh: '启用力反馈/震动', en: 'Enable haptic feedback'),
              value: _hapticConfig.enabled,
              onChanged: (v) =>
                  _saveHapticConfig(_hapticConfig.copyWith(enabled: v)),
            ),
            const SizedBox(height: 4),
            _settingsSliderTile(
              glass,
              label: _t(zh: '强度', en: 'Intensity'),
              value: _hapticConfig.intensityGain,
              min: 0.1,
              max: 1.0,
              divisions: 9,
              labelBuilder: (v) => '${(v * 100).round()}%',
              onChanged: (v) =>
                  _saveHapticConfig(_hapticConfig.copyWith(intensityGain: v)),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _settingsCard(
          glass,
          title: _t(zh: '数据源', en: 'Data sources'),
          children: [
            _responsiveTileGrid(
              maxWidth: gridWidth,
              children: [
                _compactSwitchTile(
                  glass,
                  title: _t(zh: '事件告警震动', en: 'Event alert rumble'),
                  value: _hapticConfig.eventAlertsEnabled,
                  onChanged: (v) => _saveHapticConfig(
                    _hapticConfig.copyWith(eventAlertsEnabled: v),
                  ),
                ),
                _compactSwitchTile(
                  glass,
                  title: _t(zh: '遥测震动 (241)', en: 'Telemetry rumble (241)'),
                  value: _hapticConfig.telemetryRumbleEnabled,
                  onChanged: (v) => _saveHapticConfig(
                    _hapticConfig.copyWith(telemetryRumbleEnabled: v),
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),
        _settingsCard(
          glass,
          title: _t(zh: '映射与增强', en: 'Mapping & enhancement'),
          children: [
            _responsiveTileGrid(maxWidth: gridWidth, children: mappingTiles),
            if (_hapticConfig.optimizeForPlayStation) ...[
              const SizedBox(height: 8),
              _settingsSliderTile(
                glass,
                label: _t(zh: 'PS 震动增益', en: 'PS haptic gain'),
                value: _hapticConfig.playstationHapticBoost,
                min: 1.0,
                max: 2.0,
                divisions: 10,
                labelBuilder: (v) => '${(v * 100).round()}%',
                onChanged: (v) => _saveHapticConfig(
                  _hapticConfig.copyWith(playstationHapticBoost: v),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _buildHapticSideColumn(ColorScheme glass) {
    final gamepads = _devices.where((d) => d.isGamepad).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _settingsCard(
          glass,
          title: _t(zh: '设备能力', en: 'Device capabilities'),
          children: [
            if (gamepads.isEmpty)
              Text(
                _t(zh: '未检测到手柄', en: 'No controllers found'),
                style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
              )
            else
              Column(
                children: [
                  for (var i = 0; i < gamepads.length; i++) ...[
                    if (i > 0) const SizedBox(height: 8),
                    _buildHapticDeviceTile(glass, gamepads[i]),
                  ],
                ],
              ),
          ],
        ),
        const SizedBox(height: 12),
        _settingsCard(
          glass,
          title: _t(zh: '马达测试', en: 'Motor test'),
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () async {
                    await _refreshHapticCapabilities();
                    final ok = await _haptic.testRumbleLeft();
                    if (!mounted) return;
                    setState(() {});
                    if (!ok) {
                      _showHapticTestFailedSnack();
                    }
                  },
                  icon: const Icon(Icons.vibration, size: 18),
                  label: Text(_t(zh: '左马达', en: 'Left')),
                ),
                OutlinedButton.icon(
                  onPressed: () async {
                    await _refreshHapticCapabilities();
                    final ok = await _haptic.testRumbleRight();
                    if (!mounted) return;
                    setState(() {});
                    if (!ok) _showHapticTestFailedSnack();
                  },
                  icon: const Icon(Icons.vibration, size: 18),
                  label: Text(_t(zh: '右马达', en: 'Right')),
                ),
                OutlinedButton.icon(
                  onPressed: () async {
                    await _refreshHapticCapabilities();
                    final ok = await _haptic.testRumbleBoth();
                    if (!mounted) return;
                    setState(() {});
                    if (!ok) _showHapticTestFailedSnack();
                  },
                  icon: const Icon(Icons.vibration, size: 18),
                  label: Text(_t(zh: '双马达', en: 'Both')),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              _t(
                zh: AppText.ui('Android 12+ 优先通过 VibratorManager 驱动手柄马达。Xbox 360 等老款手柄若系统未暴露马达，会改用本机震动（android_fallback / 平板震动）。PS 显示 android_ps。'),
                en: 'Android 12+ prefers VibratorManager for controller motors. Legacy pads like Xbox 360 fall back to the device vibrator (android_fallback) when the OS exposes no rumble. PS shows android_ps.',
              ),
              style: TextStyle(
                  color: glass.onSurfaceVariant, fontSize: 11, height: 1.35),
            ),
          ],
        ),
      ],
    );
  }
}

/// 高级设置整数输入：独立 State 持有 Controller，避免父级 setState 导致无法输入。
class _AdvancedIntField extends StatefulWidget {
  const _AdvancedIntField({
    required this.glass,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onSubmitted,
  });

  final ColorScheme glass;
  final String label;
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onSubmitted;

  @override
  State<_AdvancedIntField> createState() => _AdvancedIntFieldState();
}

class _AdvancedIntFieldState extends State<_AdvancedIntField> {
  late final TextEditingController _ctrl;
  late final FocusNode _focus;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: '${widget.value}');
    _focus = FocusNode();
  }

  @override
  void didUpdateWidget(_AdvancedIntField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value && !_focus.hasFocus) {
      _ctrl.text = '${widget.value}';
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _commit() {
    final parsed = int.tryParse(_ctrl.text.trim());
    final v = (parsed ?? widget.value).clamp(widget.min, widget.max);
    _ctrl.text = '$v';
    widget.onSubmitted(v);
  }

  @override
  Widget build(BuildContext context) {
    final glass = widget.glass;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: Text(
              widget.label,
              style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
            ),
          ),
          SizedBox(
            width: 72,
            child: TextField(
              controller: _ctrl,
              focusNode: _focus,
              keyboardType: TextInputType.number,
              style: TextStyle(color: glass.onSurface, fontSize: 13),
              decoration: InputDecoration(
                isDense: true,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              onSubmitted: (_) => _commit(),
              onEditingComplete: _commit,
              onTapOutside: (_) {
                if (_focus.hasFocus) _commit();
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// 启动物理手柄服务并绑定 ELRS Provider。
class PhysicalJoystickBootstrap extends StatefulWidget {
  const PhysicalJoystickBootstrap({super.key, required this.child});

  final Widget child;

  @override
  State<PhysicalJoystickBootstrap> createState() =>
      _PhysicalJoystickBootstrapState();
}

class _PhysicalJoystickBootstrapState extends State<PhysicalJoystickBootstrap> {
  final _haptic = HapticOrchestratorService.instance;
  bool? _lastConnected;
  bool? _lastJoystickEnabled;
  bool? _lastHapticEnabled;
  bool? _lastServiceRunning;
  bool _frameSyncQueued = false;
  TelemetryProvider? _pendingTelemetry;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    await RcInputAutoStartService.ensureLaunchResetDone();
    await PhysicalJoystickService.instance.init();
    await _haptic.init();
    final enabled = PhysicalJoystickService.instance.storage.enabled;
    if (enabled) {
      await PhysicalJoystickService.instance.start();
    }
  }

  void _queueTelemetrySync(TelemetryProvider telemetry) {
    _pendingTelemetry = telemetry;
    if (_frameSyncQueued) return;
    _frameSyncQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _frameSyncQueued = false;
      if (!mounted) return;
      final pending = _pendingTelemetry;
      if (pending == null) return;
      _handleTelemetry(pending);
    });
  }

  void _handleTelemetry(TelemetryProvider telemetry) {
    _haptic.bindTelemetryProvider(telemetry);
    _haptic.onTelemetryUpdate(telemetry);

    final connected = telemetry.isConnected;
    final joystickEnabled = PhysicalJoystickService.instance.storage.enabled;
    final hapticEnabled = _haptic.config.enabled;
    final serviceRunning = PhysicalJoystickService.instance.isRunning;

    if (connected && joystickEnabled && !serviceRunning) {
      unawaited(PhysicalJoystickService.instance.start().then((_) {
        if (!mounted) return;
        _syncHapticLifecycle(connected, joystickEnabled, hapticEnabled, true);
      }));
      return;
    }

    if (!connected && serviceRunning) {
      unawaited(PhysicalJoystickService.instance.stop().then((_) async {
        await _haptic.stop();
        if (!mounted) return;
        _lastServiceRunning = false;
      }));
      return;
    }

    _syncHapticLifecycle(
      connected,
      joystickEnabled,
      hapticEnabled,
      serviceRunning,
    );
  }

  void _syncHapticLifecycle(
    bool connected,
    bool joystickEnabled,
    bool hapticEnabled,
    bool serviceRunning,
  ) {
    if (_lastConnected == connected &&
        _lastJoystickEnabled == joystickEnabled &&
        _lastHapticEnabled == hapticEnabled &&
        _lastServiceRunning == serviceRunning) {
      return;
    }
    _lastConnected = connected;
    _lastJoystickEnabled = joystickEnabled;
    _lastHapticEnabled = hapticEnabled;
    _lastServiceRunning = serviceRunning;

    if (connected && joystickEnabled && hapticEnabled && serviceRunning) {
      if (!_haptic.isRunning) {
        unawaited(_haptic.start());
      }
    } else if (_haptic.isRunning) {
      unawaited(_haptic.stop());
    }
  }

  @override
  Widget build(BuildContext context) {
    final crsf = context.watch<CrsfUsbProvider>();
    PhysicalJoystickService.instance.bindCrsfProvider(crsf);

    return Consumer<TelemetryProvider>(
      builder: (context, telemetry, child) {
        _queueTelemetrySync(telemetry);
        return widget.child;
      },
    );
  }
}
