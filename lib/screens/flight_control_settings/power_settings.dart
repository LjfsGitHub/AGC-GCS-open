import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../utils/settings_input_focus_scope.dart';
import '../../providers/telemetry_provider.dart';
import '../../utils/custom_alert.dart';
import '../../firmware/param_binding.dart';
import '../../services/parameter_metadata_service.dart';
import '../../utils/fc_parameter_context.dart';
import '../../utils/px4_param_detect.dart';
import '../../protocol/mavlink_command_builder.dart';
import '../../services/parameter_translation_service.dart';
import '../../services/ap_enum_catalog_service.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../../config/app_theme.dart';
import '../../widgets/flight_control/fc_settings_scroll_page.dart';
import '../../widgets/parameter_load_circular_indicator.dart';
import '../../models/screen_context.dart';
import '../../providers/ai_context_registry_provider.dart';
import '../../widgets/battery_realtime_card.dart';
import '../../widgets/stepper_input.dart';
import '../../widgets/unit_input_field.dart';
import '../../widgets/calibration_step_card.dart';
import '../../widgets/flight_control/fc_settings_ui.dart';
import '../../widgets/agc/agc_segmented_control.dart';
import '../../theme/agc_tokens.dart';
import '../../utils/app_text.dart';

/// 电池芯数选项
const List<MapEntry<int, String>> _batteryCellOptions = [
  MapEntry(2, '2S'),
  MapEntry(3, '3S'),
  MapEntry(4, '4S'),
  MapEntry(6, '6S'),
  MapEntry(8, '8S'),
  MapEntry(12, '12S'),
  MapEntry(14, '14S'),
  MapEntry(0, 'Other'),
];

/// 电源设置Widget - 优化版（两栏布局）
/// 参考竞品布局：左侧主设置 + 右侧校准区，顶部电池切换标签
class PowerSettings extends StatefulWidget {
  final Future<bool> Function(String, double) setParameterSync;

  const PowerSettings({
    super.key,
    required this.setParameterSync,
  });

  @override
  State<PowerSettings> createState() => _PowerSettingsState();
}

/// 电池传感器预设数据
class _SensorPreset {
  final String name;
  final int voltPin;
  final int currPin;
  final double voltMult;
  final double ampPerVolt;
  final double ampOffset;

  const _SensorPreset({
    required this.name,
    required this.voltPin,
    required this.currPin,
    required this.voltMult,
    required this.ampPerVolt,
    required this.ampOffset,
  });
}

class _PowerSettingsState extends State<PowerSettings> {
  /// 在 initState 缓存：dispose 阶段 element 已停用，
  /// `context.read` 会抛「Looking up a deactivated widget's ancestor」，
  /// 被 catch 吞掉后 `unregister` 其实没执行，注册表会一直持有已销毁页面。
  AiContextRegistryProvider? _aiContextRegistry;

  String _t({required String zh, required String en}) =>
      AppText.pick(context, zh: zh, en: en);

  String _displayBatteryMonitorOption(String raw) {
    switch (raw) {
      case 'Disabled':
        return _t(zh: '禁用', en: raw);
      case 'Analog Voltage Only':
        return _t(zh: '仅模拟电压', en: raw);
      case 'Analog Voltage and Current':
        return _t(zh: '模拟电压与电流', en: raw);
      case 'SMBus-Generic':
        return _t(zh: 'SMBus 通用', en: raw);
      case 'DroneCAN-BatteryInfo':
        return _t(zh: 'DroneCAN 电池信息', en: raw);
      case 'Sum Of Selected Monitors':
        return _t(zh: '汇总所选监测器', en: raw);
      case 'FuelFlow':
        return _t(zh: '燃油流量', en: raw);
      case 'FuelLevelPWM':
        return _t(zh: '燃油液位 PWM', en: raw);
      case 'SMBUS-SUI3':
        return _t(zh: 'SMBus-SUI3 电池', en: raw);
      case 'SMBUS-SUI6':
        return _t(zh: 'SMBus-SUI6 电池', en: raw);
      case 'SMBus-Maxell':
        return _t(zh: 'SMBus-Maxell 电池', en: raw);
      case 'Generator-Elec':
        return _t(zh: '发电机-电量', en: raw);
      case 'Generator-Fuel':
        return _t(zh: '发电机-燃油', en: raw);
      case 'INA2XX':
        return _t(zh: 'INA2XX 电流电压传感器', en: raw);
      case 'LTC2946':
        return _t(zh: 'LTC2946 电量监测器', en: raw);
      default:
        return raw;
    }
  }

  String _displayApmVersionOption(String raw) {
    if (raw == 'CUAV V5/Pixhawk4 or APM1') {
      return _t(zh: 'CUAV V5 / Pixhawk4 / APM1', en: raw);
    }
    if (raw == 'APM2 - 2.5 non 3DR') {
      return _t(zh: 'APM2 - 2.5（非 3DR）', en: raw);
    }
    if (raw == 'APM2.5+/ZealotF427 - 3DR Power Module') {
      return _t(zh: 'APM2.5+/ZealotF427 - 3DR 电源模块', en: raw);
    }
    if (raw == 'The Cube or Pixhawk') {
      return _t(zh: 'The Cube 或 Pixhawk', en: raw);
    }
    if (raw == 'MindPX/Pixhawk Mini') {
      return _t(zh: 'MindPX / Pixhawk Mini', en: raw);
    }
    if (raw == 'Cube Orange') {
      return _t(zh: 'Cube Orange（橙色）', en: raw);
    }
    if (raw == 'Cube Yellow') {
      return _t(zh: 'Cube Yellow（黄色）', en: raw);
    }
    if (raw == 'Cube Purple') {
      return _t(zh: 'Cube Purple（紫色）', en: raw);
    }
    return raw;
  }

  String _displaySensorPresetName(String raw) {
    if (raw == 'Other') return _t(zh: '其他', en: raw);
    if (raw == '3DR Power Module') {
      return _t(zh: '3DR 电源模块', en: raw);
    }
    if (raw == '3DR 4 in 1 ESC') {
      return _t(zh: '3DR 四合一电调', en: raw);
    }
    if (raw == '3DR HV Power Module APM') {
      return _t(zh: '3DR 高压电源模块（APM）', en: raw);
    }
    if (raw == 'Power Module 90A') {
      return _t(zh: '电源模块 90A', en: raw);
    }
    if (raw == 'Power Module HV') {
      return _t(zh: '电源模块 高压版', en: raw);
    }
    if (raw == 'Blue Robotics Power Sense Module') {
      return _t(zh: 'Blue Robotics 电源检测模块', en: raw);
    }
    if (raw == 'Navigator w/ Blue Robotics Power Sense Module') {
      return _t(zh: 'Navigator（配 Blue Robotics 电源检测模块）', en: raw);
    }
    if (raw == '3DR Iris') {
      return _t(zh: '3DR Iris（机型预设）', en: raw);
    }
    return raw;
  }

  String _displayFailsafeActionOption(String raw) {
    // catalog 给出的已是「中文 (English)」成品，直接透传
    if (RegExp(r'[\u4e00-\u9fa5]').hasMatch(raw)) return raw;
    switch (raw) {
      case 'No Action':
        return _t(zh: '不执行动作', en: raw);
      case 'Warn Only':
        return _t(zh: '仅警告', en: raw);
      case 'RTL':
        return _t(zh: '返航', en: raw);
      case 'Land':
        return _t(zh: '降落', en: raw);
      default:
        return raw;
    }
  }

  String _displayCellCountOption(String raw) {
    if (raw == 'Other') return _t(zh: '其他', en: raw);
    return raw;
  }

  // 当前选中的电池索引（0=电池1, 1=电池2）
  int _selectedBatteryIndex = 0;

  // 校准步骤状态
  CalibrationStepStatus _voltageStep1Status = CalibrationStepStatus.pending;
  CalibrationStepStatus _voltageStep2Status = CalibrationStepStatus.pending;
  CalibrationStepStatus _currentStep1Status = CalibrationStepStatus.pending;
  CalibrationStepStatus _currentStep2Status = CalibrationStepStatus.pending;

  // 用户输入的校准值
  double? _measuredVoltage;
  double? _measuredCurrent;

  /// 电压倍率 / Amps per volt：手动覆盖「计算结果」框（优先于自动计算）
  double? _manualVoltMult;
  double? _manualAmpPerVolt;

  // 当前电池的芯数选择
  int? _selectedCellCount;

  // 当前传感器预设选择
  String? _selectedSensorPreset;

  // 节流控制
  Timer? _powerUpdateTimer;
  static const Duration _powerUpdateThrottle = Duration(milliseconds: 1000);

  /// 获取电池传感器预设列表
  List<_SensorPreset> _getSensorPresets() {
    return [
      const _SensorPreset(
        name: 'Other',
        voltPin: -1,
        currPin: -1,
        voltMult: 0,
        ampPerVolt: 0,
        ampOffset: 0,
      ),
      const _SensorPreset(
        name: 'AttoPilot 45A',
        voltPin: 2,
        currPin: 3,
        voltMult: 4.30,
        ampPerVolt: 13.66,
        ampOffset: 0,
      ),
      const _SensorPreset(
        name: 'AttoPilot 90A',
        voltPin: 2,
        currPin: 3,
        voltMult: 4.30,
        ampPerVolt: 27.32,
        ampOffset: 0,
      ),
      const _SensorPreset(
        name: 'AttoPilot 180A',
        voltPin: 2,
        currPin: 3,
        voltMult: 4.30,
        ampPerVolt: 54.64,
        ampOffset: 0,
      ),
      const _SensorPreset(
        name: '3DR Power Module',
        voltPin: 2,
        currPin: 3,
        voltMult: 10.1,
        ampPerVolt: 17.0,
        ampOffset: 0,
      ),
      const _SensorPreset(
        name: '3DR 4 in 1 ESC',
        voltPin: 2,
        currPin: 3,
        voltMult: 10.1,
        ampPerVolt: 17.0,
        ampOffset: 0,
      ),
      const _SensorPreset(
        name: '3DR HV Power Module APM',
        voltPin: 2,
        currPin: 3,
        voltMult: 12.02,
        ampPerVolt: 39.877,
        ampOffset: 0,
      ),
      const _SensorPreset(
        name: 'Power Module 90A',
        voltPin: 2,
        currPin: 3,
        voltMult: 10.1,
        ampPerVolt: 17.0,
        ampOffset: 0,
      ),
      const _SensorPreset(
        name: 'Power Module HV',
        voltPin: 2,
        currPin: 3,
        voltMult: 12.02,
        ampPerVolt: 39.877,
        ampOffset: 0,
      ),
      const _SensorPreset(
        name: '3DR Iris',
        voltPin: 2,
        currPin: 3,
        voltMult: 12.02,
        ampPerVolt: 17.0,
        ampOffset: 0,
      ),
      const _SensorPreset(
        name: 'Blue Robotics Power Sense Module',
        voltPin: 2,
        currPin: 3,
        voltMult: 11.000,
        ampPerVolt: 37.8788,
        ampOffset: 0.330,
      ),
      const _SensorPreset(
        name: 'Navigator w/ Blue Robotics Power Sense Module',
        voltPin: 5,
        currPin: 4,
        voltMult: 11.000,
        ampPerVolt: 37.8788,
        ampOffset: 0.330,
      ),
    ];
  }

  /// 获取电池监控器选项
  List<MapEntry<int, String>> _getBatteryMonitorOptions() {
    final ap = FcParameterContext.autopilotType(context);
    final mavType = FcParameterContext.mavType(context);
    final monitorParam =
        ParamBinding.resolve('batt_monitor', autopilotType: ap);
    final metadata = ParameterMetadataService.instance.getParameterMetadata(
      monitorParam,
      mavType: mavType,
      autopilotType: ap,
    );
    final locale = Localizations.localeOf(context);

    if (metadata?.enumValues != null && metadata!.enumValues!.isNotEmpty) {
      return metadata.enumValues!.entries
          .map((e) => MapEntry(e.key, e.value))
          .toList()
        ..sort((a, b) => a.key.compareTo(b.key));
    }

    // 默认选项列表
    final defaultOptions = [
      const MapEntry(0, 'Disabled'),
      const MapEntry(3, 'Analog Voltage Only'),
      const MapEntry(4, 'Analog Voltage and Current'),
      const MapEntry(5, 'Solo'),
      const MapEntry(6, 'Bebop'),
      const MapEntry(7, 'SMBus-Generic'),
      const MapEntry(8, 'DroneCAN-BatteryInfo'),
      const MapEntry(9, 'ESC'),
      const MapEntry(10, 'Sum Of Selected Monitors'),
      const MapEntry(11, 'FuelFlow'),
      const MapEntry(12, 'FuelLevelPWM'),
      const MapEntry(13, 'SMBUS-SUI3'),
      const MapEntry(14, 'SMBUS-SUI6'),
      const MapEntry(15, 'NeoDesign'),
      const MapEntry(16, 'SMBus-Maxell'),
      const MapEntry(17, 'Generator-Elec'),
      const MapEntry(18, 'Generator-Fuel'),
      const MapEntry(19, 'Rotoye'),
      const MapEntry(20, 'MPPT'),
      const MapEntry(21, 'INA2XX'),
      const MapEntry(22, 'LTC2946'),
      const MapEntry(23, 'Torqeedo'),
    ];

    // 尝试从翻译服务获取翻译
    final translationService = ParameterTranslationService.instance;
    return defaultOptions.map((entry) {
      final translated = translationService.getOptionValueTranslation(
        'BATT_MONITOR',
        entry.key.toString(),
        locale,
      );
      return MapEntry(entry.key, translated ?? entry.value);
    }).toList();
  }

  /// 获取APM版本选项（电压引脚对应不同APM硬件）
  List<MapEntry<int, String>> _getApmVersionOptions() {
    return [
      const MapEntry(0, 'CUAV V5/Pixhawk4 or APM1'),
      const MapEntry(1, 'APM2 - 2.5 non 3DR'),
      const MapEntry(2, 'APM2.5+/ZealotF427 - 3DR Power Module'),
      const MapEntry(3, 'PX4'),
      const MapEntry(4, 'The Cube or Pixhawk'),
      const MapEntry(5, 'VR Brain 4.5 - 5'),
      const MapEntry(6, 'VR Micro Brain 5'),
      const MapEntry(7, 'VR Brain Core 1.0'),
      const MapEntry(8, 'VR UAV Brain 1 / Raven'),
      const MapEntry(9, 'VR Brain 5.1 / 5.2'),
      const MapEntry(10, 'VR Micro Brain 5.1 / 5.2'),
      const MapEntry(11, 'VR Brain 5.4'),
      const MapEntry(12, 'VR Brain 5.5'),
      const MapEntry(13, 'Pixhawk2'),
      const MapEntry(14, 'Pixracer'),
      const MapEntry(15, 'MindPX/Pixhawk Mini'),
      const MapEntry(16, 'MindRacer'),
      const MapEntry(17, 'Cube Orange'),
      const MapEntry(18, 'Cube Yellow'),
      const MapEntry(19, 'Cube Purple'),
      const MapEntry(20, 'Pixhawk 5X'),
      const MapEntry(21, 'Pixhawk 6X'),
    ];
  }

  @override
  void initState() {
    super.initState();
    // 该页在部分宿主（如固件页单独复用）里没有注册表，取不到就跳过——
    // 与之前 dispose 里的 try/catch 行为一致，但不影响正常宿主里的注销。
    try {
      _aiContextRegistry = context.read<AiContextRegistryProvider>();
    } catch (_) {}
    ParameterMetadataService.instance.triggerMetadataLoad();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        context.read<AiContextRegistryProvider>().register(
              ownerToken: this,
              builder: _buildAiScreenContext,
            );
      } catch (e) {
        debugPrint('⚠️ [电源设置] 注册 AiContextRegistryProvider 失败: $e');
      }
    });
  }

  @override
  void dispose() {
    _aiContextRegistry?.unregister(this);
    _powerUpdateTimer?.cancel();
    super.dispose();
  }

  ScreenContext? _buildAiScreenContext() {
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final parameters = provider.parameters;
    final related = <String, double>{};
    for (final entry in parameters.entries) {
      final key = entry.key.toString();
      if ((key.startsWith('BATT_') ||
              key.startsWith('BATT2_') ||
              key.startsWith('BAT1_') ||
              key.startsWith('BAT2_')) &&
          entry.value != null &&
          entry.value is num) {
        related[key] = (entry.value as num).toDouble();
      }
    }
    if (related.isEmpty) return null;
    return ScreenContext(
      type: ScreenType.flightControlPower,
      name: AppText.ui('飞控设置 - 电源设置'),
      description: AppText.ui('电池监控与电源管理参数'),
      relatedParameters: related,
    );
  }

  /// 获取当前电池前缀（含尾部下划线，如 `BATT_` / `BAT1_`）
  String _currentPrefixFor(int autopilotType) {
    final base = ParamBinding.powerPrefix(_selectedBatteryIndex + 1,
        autopilotType: autopilotType);
    return '${base}_';
  }

  String _powerParamName(String suffix, int autopilotType,
      {int? batteryIndex}) {
    final idx = batteryIndex ?? (_selectedBatteryIndex + 1);
    if (ParamBinding.isPx4(autopilotType) && suffix == 'MONITOR') {
      // PX4 电池监控源：BAT1_SOURCE / BAT2_SOURCE
      final monPrefix =
          ParamBinding.powerPrefix(idx, autopilotType: autopilotType);
      return '${monPrefix}_SOURCE';
    }
    final prefix = ParamBinding.powerPrefix(idx, autopilotType: autopilotType);
    return '${prefix}_$suffix';
  }

  @override
  Widget build(BuildContext context) {
    return Selector<TelemetryProvider, _PowerSettingsStateData>(
      selector: (context, provider) {
        final powerParamNames = <String>{};
        for (final entry in provider.parameters.entries) {
          final k = entry.key;
          if (k.startsWith('BATT_') ||
              k.startsWith('BATT2_') ||
              k.startsWith('BAT1_') ||
              k.startsWith('BAT2_')) {
            powerParamNames.add(k);
          }
        }
        return _PowerSettingsStateData(
          powerParamNames: powerParamNames,
          isLoading: provider.isLoadingParameters,
          // voltageBattery 是 mV，转换为 V
          batteryVoltage: provider.telemetryData.voltageBattery > 0
              ? provider.telemetryData.voltageBattery / 1000.0
              : null,
          // currentBattery 是 cA (0.01A)，转换为 A
          current: provider.telemetryData.currentBattery != 0
              ? provider.telemetryData.currentBattery / 100.0
              : null,
          batteryRemaining: provider.telemetryData.batteryRemaining > 0
              ? provider.telemetryData.batteryRemaining
              : null,
        );
      },
      builder: (context, state, child) {
        final provider = Provider.of<TelemetryProvider>(context, listen: false);
        final ColorScheme glass = Theme.of(context).colorScheme;

        // 构建参数映射
        final parameters = <String, dynamic>{};
        for (final name in state.powerParamNames) {
          final value = provider.parameters[name];
          if (value != null) parameters[name] = value;
        }

        // 加载中状态（4G 子页按需拉参；USB/蓝牙仅全量加载时阻塞）
        if (state.isLoading ||
            (provider.isDtuCloudLink &&
                provider.isConnected &&
                parameters.isEmpty)) {
          return Center(
            child: FlightControlParameterLoadingColumn(
              loadingMessage:
                  AppLocalizations.of(context)!.refreshingParameters,
              message: AppLocalizations.of(context)!.noParametersData,
              messageColor: glass.onSurfaceVariant,
            ),
          );
        }

        // 响应式布局：优先内容区宽度，竖屏单列
        return LayoutBuilder(
          builder: (context, constraints) {
            final contentWidth = constraints.maxWidth;
            final useTwoColumns = !FcSettingsUi.isLayoutNarrow(
              context,
              maxWidth: contentWidth,
              breakpoint: 600,
            );

            return fcSettingsLazyScroll(
              padding: EdgeInsets.all(
                useTwoColumns ? AgcSpacing.lg + 4 : AgcSpacing.lg,
              ),
              sections: [
                _buildHeader(glass, provider),
                const SizedBox(height: AgcSpacing.md),
                useTwoColumns
                    ? _buildTwoColumnLayout(
                        parameters, provider, state, glass, contentWidth >= 900)
                    : _buildSingleColumnLayout(
                        parameters, provider, state, glass),
              ],
            );
          },
        );
      },
    );
  }

  /// 构建标题栏
  Widget _buildHeader(ColorScheme glass, TelemetryProvider provider) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        _buildBatteryTabs(glass),
        const Spacer(),
        TextButton.icon(
          onPressed: () => _refreshParameters(provider),
          icon: Icon(Icons.refresh, size: 18, color: glass.onSurface),
          label: Text(AppLocalizations.of(context)!.refresh,
              style: TextStyle(color: glass.onSurface)),
        ),
      ],
    );
  }

  /// 构建电池切换标签（与标题同一行时使用，宽度随内容）
  Widget _buildBatteryTabs(ColorScheme glass) {
    final narrow = MediaQuery.sizeOf(context).width < 420;
    return SizedBox(
      width: narrow ? 180 : 220,
      child: AgcSegmentedControl<int>(
        segments: [
          AgcSegment(
            value: 0,
            label: _t(zh: '电池1', en: 'Battery 1'),
          ),
          AgcSegment(
            value: 1,
            label: _t(zh: '电池2', en: 'Battery 2'),
          ),
        ],
        selected: _selectedBatteryIndex,
        onChanged: (index) => setState(() {
          _selectedBatteryIndex = index;
          _resetCalibrationState();
        }),
        accentColor: AgcStatus.info,
      ),
    );
  }

  void _resetCalibrationState() {
    _voltageStep1Status = CalibrationStepStatus.pending;
    _voltageStep2Status = CalibrationStepStatus.pending;
    _currentStep1Status = CalibrationStepStatus.pending;
    _currentStep2Status = CalibrationStepStatus.pending;
    _measuredVoltage = null;
    _measuredCurrent = null;
    _manualVoltMult = null;
    _manualAmpPerVolt = null;
  }

  /// 两栏布局（桌面/平板）
  Widget _buildTwoColumnLayout(
    Map<String, dynamic> parameters,
    TelemetryProvider provider,
    _PowerSettingsStateData state,
    ColorScheme glass,
    bool isDesktop,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final totalWidth = constraints.maxWidth;
        final spacing = 16.0;
        final leftWidth = isDesktop
            ? (totalWidth - spacing) * 0.6
            : (totalWidth - spacing) * 0.55;
        final rightWidth = isDesktop
            ? (totalWidth - spacing) * 0.4
            : (totalWidth - spacing) * 0.45;

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 左侧主内容区
            SizedBox(
              width: leftWidth,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildBasicSettingsCard(parameters, provider, glass),
                  const SizedBox(height: AgcSpacing.lg),
                  BatteryRealtimeCard(
                    batteryVoltage: state.batteryVoltage,
                    current: state.current,
                    batteryRemaining: state.batteryRemaining,
                  ),
                  const SizedBox(height: AgcSpacing.lg),
                  _buildFailsafeCard(parameters, provider, glass),
                ],
              ),
            ),
            SizedBox(width: spacing),
            // 右侧校准区
            SizedBox(
              width: rightWidth,
              child: _buildCalibrationPanel(parameters, provider, glass),
            ),
          ],
        );
      },
    );
  }

  /// 单栏布局（手机）
  Widget _buildSingleColumnLayout(
    Map<String, dynamic> parameters,
    TelemetryProvider provider,
    _PowerSettingsStateData state,
    ColorScheme glass,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 基本设置
        _buildBasicSettingsCard(parameters, provider, glass),
        const SizedBox(height: AgcSpacing.lg),
        // 实时数据
        BatteryRealtimeCard(
          batteryVoltage: state.batteryVoltage,
          current: state.current,
          batteryRemaining: state.batteryRemaining,
        ),
        const SizedBox(height: AgcSpacing.lg),
        // 故障保护
        _buildFailsafeCard(parameters, provider, glass),
        const SizedBox(height: AgcSpacing.lg),
        // 校准区（可折叠）
        _buildCollapsibleCalibrationPanel(parameters, provider, glass),
      ],
    );
  }

  /// 构建基本设置卡片
  Widget _buildBasicSettingsCard(
    Map<String, dynamic> parameters,
    TelemetryProvider provider,
    ColorScheme glass,
  ) {
    final ap = FcParameterContext.autopilotType(context);
    final prefix = _currentPrefixFor(ap);
    final monitorParam = _powerParamName('MONITOR', ap);
    final monitorValue = parameters[monitorParam]?.toInt() ?? 0;
    final capacity = parameters['${prefix}CAPACITY']?.toInt() ?? 3300;
    final voltPin = parameters['${prefix}VOLT_PIN']?.toInt() ?? 2;

    // 检测当前传感器预设
    _detectSensorPreset(parameters, prefix);

    return FcSettingsSectionCard(
      title: _t(zh: '基本设置', en: 'Basic Settings'),
      icon: Icons.settings,
      showTitle: true,
      margin: EdgeInsets.zero,
      children: [
        _buildSettingsRow(
          _t(zh: '监测方式', en: 'Monitor'),
          _buildMonitorDropdown(prefix, monitorValue, provider, glass),
        ),
        const SizedBox(height: AgcSpacing.md),
        _buildSettingsRow(
          _t(zh: '电池容量', en: 'Battery Capacity'),
          StepperInput(
            value: capacity,
            minValue: 0,
            maxValue: 99999,
            step: 100,
            unit: 'mAh',
            onChanged: (value) {
              if (value != null) {
                widget.setParameterSync('${prefix}CAPACITY', value.toDouble());
              }
            },
          ),
        ),
        const SizedBox(height: AgcSpacing.md),
        _buildSettingsRow(
          _t(zh: 'APM版本', en: 'APM Version'),
          _buildApmVersionDropdown(prefix, voltPin, provider, glass),
        ),
        const SizedBox(height: AgcSpacing.md),
        _buildSettingsRow(
          _t(zh: '传感器', en: 'Sensor'),
          _buildSensorPresetDropdown(prefix, parameters, provider, glass),
        ),
        const SizedBox(height: AgcSpacing.md),
        _buildVoltageInputRow(
            prefix,
            'ARM_VOLT',
            _t(zh: '最小解锁电压', en: 'Min arming voltage'),
            parameters,
            provider,
            glass),
      ],
    );
  }

  /// 检测当前传感器预设
  void _detectSensorPreset(Map<String, dynamic> parameters, String prefix) {
    final voltPin = parameters['${prefix}VOLT_PIN']?.toInt() ?? -1;
    final currPin = parameters['${prefix}CURR_PIN']?.toInt() ?? -1;
    final voltMult = parameters['${prefix}VOLT_MULT']?.toDouble() ?? 0.0;
    final ampPerVolt = parameters['${prefix}AMP_PERVLT']?.toDouble() ??
        parameters['${prefix}AMP_PERVOLT']?.toDouble() ??
        0.0;
    final ampOffset = parameters['${prefix}AMP_OFFSET']?.toDouble() ?? 0.0;

    final presets = _getSensorPresets();
    for (final preset in presets) {
      if (preset.name == 'Other') continue;

      if (preset.voltPin == voltPin &&
          preset.currPin == currPin &&
          (preset.voltMult - voltMult).abs() < 0.1 &&
          (preset.ampPerVolt - ampPerVolt).abs() < 0.1 &&
          (preset.ampOffset - ampOffset).abs() < 0.01) {
        _selectedSensorPreset = preset.name;
        return;
      }
    }

    _selectedSensorPreset = 'Other';
  }

  /// 构建APM版本下拉框（电压引脚选择）
  Widget _buildApmVersionDropdown(
    String prefix,
    int currentValue,
    TelemetryProvider provider,
    ColorScheme glass,
  ) {
    final options = _getApmVersionOptions();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AgcSpacing.md),
      decoration: AgcSurface.inputCard(context),
      child: DropdownButton<int>(
        value: currentValue,
        isExpanded: true,
        underline: const SizedBox(),
        dropdownColor: AppTheme.dropdownMenuBackground(context),
        style: TextStyle(color: glass.onSurface, fontSize: 14),
        items: options.map((e) {
          return DropdownMenuItem<int>(
            value: e.key,
            child: Text(_displayApmVersionOption(e.value),
                overflow: TextOverflow.ellipsis),
          );
        }).toList(),
        onChanged: (value) {
          if (value != null) {
            widget.setParameterSync('${prefix}VOLT_PIN', value.toDouble());
          }
        },
      ),
    );
  }

  /// 构建传感器预设下拉框
  Widget _buildSensorPresetDropdown(
    String prefix,
    Map<String, dynamic> parameters,
    TelemetryProvider provider,
    ColorScheme glass,
  ) {
    final presets = _getSensorPresets();
    final presetNames = presets.map((p) => p.name).toList();
    final currentPreset = _selectedSensorPreset ?? 'Other';
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AgcSpacing.md),
      decoration: AgcSurface.inputCard(context),
      child: DropdownButton<String>(
        value: currentPreset,
        isExpanded: true,
        underline: const SizedBox(),
        dropdownColor: AppTheme.dropdownMenuBackground(context),
        style: TextStyle(color: glass.onSurface, fontSize: 14),
        items: presetNames.map((name) {
          return DropdownMenuItem<String>(
            value: name,
            child: Text(_displaySensorPresetName(name),
                overflow: TextOverflow.ellipsis),
          );
        }).toList(),
        onChanged: (value) {
          if (value != null && value != 'Other') {
            _applySensorPreset(prefix, value);
          }
        },
      ),
    );
  }

  /// Apply传感器预设
  Future<void> _applySensorPreset(String prefix, String presetName) async {
    final presets = _getSensorPresets();
    final preset = presets.firstWhere((p) => p.name == presetName);

    if (preset.name == 'Other') return;

    // 批量设置参数
    final paramsToSet = [
      {'${prefix}VOLT_PIN': preset.voltPin.toDouble()},
      {'${prefix}CURR_PIN': preset.currPin.toDouble()},
      {'${prefix}VOLT_MULT': preset.voltMult},
      {'${prefix}AMP_PERVLT': preset.ampPerVolt},
      {'${prefix}AMP_OFFSET': preset.ampOffset},
    ];

    int successCount = 0;
    for (final param in paramsToSet) {
      for (final entry in param.entries) {
        final success = await widget.setParameterSync(entry.key, entry.value);
        if (success) {
          successCount++;
          await Future.delayed(const Duration(milliseconds: 100));
        }
      }
    }

    if (!mounted) return;
    setState(() {
      _selectedSensorPreset = presetName;
    });

    if (mounted) {
      CustomAlert.showSuccess(
        context,
        _t(
            zh: '${AppText.ui('传感器预设已应用（')}${successCount}${'/'}${paramsToSet.length}${'）'}',
            en: 'Sensor preset applied ($successCount/${paramsToSet.length})'),
        duration: const Duration(seconds: 2),
      );
    }
  }

  /// 构建设置行（标签 + 控件）- 响应式布局
  Widget _buildSettingsRow(String label, Widget control) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final isMobile = FcSettingsUi.isLayoutNarrow(context, breakpoint: 600);

    if (isMobile) {
      // 手机端：垂直布局
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: glass.onSurfaceVariant,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 6),
          control,
        ],
      );
    }

    // 桌面/平板端：水平布局
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(
          width: 90,
          child: Text(
            label,
            style: TextStyle(
              color: glass.onSurfaceVariant,
              fontSize: 13,
            ),
          ),
        ),
        Expanded(child: control),
      ],
    );
  }

  /// 构建监控器下拉
  Widget _buildMonitorDropdown(
    String prefix,
    int currentValue,
    TelemetryProvider provider,
    ColorScheme glass,
  ) {
    final options = _getBatteryMonitorOptions();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AgcSpacing.md),
      decoration: AgcSurface.inputCard(context),
      child: DropdownButton<int>(
        value: currentValue,
        isExpanded: true,
        underline: const SizedBox(),
        dropdownColor: AppTheme.dropdownMenuBackground(context),
        style: TextStyle(color: glass.onSurface, fontSize: 14),
        items: options.map((e) {
          return DropdownMenuItem<int>(
            value: e.key,
            child: Text(_displayBatteryMonitorOption(e.value),
                overflow: TextOverflow.ellipsis),
          );
        }).toList(),
        onChanged: (value) {
          if (value != null) {
            final ap = FcParameterContext.autopilotType(context);
            widget.setParameterSync(
                _powerParamName('MONITOR', ap), value.toDouble());
          }
        },
      ),
    );
  }

  /// 构建电压输入行
  Widget _buildVoltageInputRow(
    String prefix,
    String paramName,
    String label,
    Map<String, dynamic> parameters,
    TelemetryProvider provider,
    ColorScheme glass,
  ) {
    final fullParamName = '$prefix$paramName';
    final value = parameters[fullParamName]?.toDouble();

    return _buildSettingsRow(
      label,
      UnitInputField(
        value: value,
        unit: 'V',
        onChanged: (newValue) {
          if (newValue != null) {
            widget.setParameterSync(fullParamName, newValue);
          }
        },
      ),
    );
  }

  /// 故障保护动作选项：catalog 优先（按机型、与失控设置页同一份数据）。
  /// 查不到时返回空，调用方回退内置列表。
  List<MapEntry<int, String>> _failsafeActionOptions(
    String paramName,
    TelemetryProvider provider,
  ) {
    final mavType = provider.telemetryData.mavType;
    final preferZh =
        Localizations.localeOf(context).languageCode.toLowerCase().startsWith('zh');
    final catalogOptions =
        ApEnumCatalogService.instance.options(paramName, mavType: mavType);
    if (catalogOptions == null || catalogOptions.isEmpty) return const [];
    return catalogOptions.map((e) {
      final zh = preferZh ? e.zh : null;
      final text = (zh != null && zh.isNotEmpty) ? '$zh (${e.en})' : e.en;
      return MapEntry(e.code, text);
    }).toList();
  }

  /// 构建故障保护卡片
  Widget _buildFailsafeCard(
    Map<String, dynamic> parameters,
    TelemetryProvider provider,
    ColorScheme glass,
  ) {
    final ap = FcParameterContext.autopilotType(context);
    final prefix = _currentPrefixFor(ap);
    final fsLowAct = parameters['${prefix}FS_LOW_ACT']?.toInt() ?? 0;
    final fsCrtAct = parameters['${prefix}FS_CRT_ACT']?.toInt() ?? 0;

    // catalog 覆盖 AP 全部 8 个动作；INAV/PX4 查不到时回退内置列表。
    // LOW 与 CRT 必须各取各的：code 5 在两者分别为 Parachute release / Parachute。
    const fallbackOptions = [
      MapEntry(0, 'No Action'),
      MapEntry(1, 'Warn Only'),
      MapEntry(2, 'RTL'),
      MapEntry(3, 'Land'),
    ];
    final lowFromCatalog =
        _failsafeActionOptions('${prefix}FS_LOW_ACT', provider);
    final crtFromCatalog =
        _failsafeActionOptions('${prefix}FS_CRT_ACT', provider);
    final options =
        lowFromCatalog.isNotEmpty ? lowFromCatalog : fallbackOptions;
    final crtOptions =
        crtFromCatalog.isNotEmpty ? crtFromCatalog : fallbackOptions;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AgcStatus.warning.withOpacity(0.05),
        borderRadius: BorderRadius.circular(AgcRadius.md),
        border: Border.all(color: AgcStatus.warning.withOpacity(0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.warning_amber, color: AgcStatus.warning, size: 18),
              const SizedBox(width: 8),
              Text(
                _t(zh: '失控保护', en: 'Failsafe'),
                style: TextStyle(
                  color: glass.onSurface,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _buildSettingsRow(
            _t(zh: '低电量动作', en: 'Low battery action'),
            _buildDropdownFromOptions(
                '${prefix}FS_LOW_ACT', fsLowAct, options, provider, glass),
          ),
          const SizedBox(height: 12),
          _buildSettingsRow(
            _t(zh: '严重低电量动作', en: 'Critical battery action'),
            _buildDropdownFromOptions(
                '${prefix}FS_CRT_ACT', fsCrtAct, crtOptions, provider, glass),
          ),
        ],
      ),
    );
  }

  /// 通用下拉构建
  Widget _buildDropdownFromOptions(
    String paramName,
    int currentValue,
    List<MapEntry<int, String>> options,
    TelemetryProvider provider,
    ColorScheme glass,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AgcSpacing.md),
      decoration: AgcSurface.inputCard(context),
      child: DropdownButton<int>(
        value: currentValue,
        isExpanded: true,
        underline: const SizedBox(),
        dropdownColor: AppTheme.dropdownMenuBackground(context),
        style: TextStyle(color: glass.onSurface, fontSize: 14),
        items: options.map((e) {
          return DropdownMenuItem<int>(
            value: e.key,
            child: Text(_displayFailsafeActionOption(e.value)),
          );
        }).toList(),
        onChanged: (value) {
          if (value != null) {
            widget.setParameterSync(paramName, value.toDouble());
          }
        },
      ),
    );
  }

  /// 构建校准面板（桌面/平板）
  Widget _buildCalibrationPanel(
    Map<String, dynamic> parameters,
    TelemetryProvider provider,
    ColorScheme glass,
  ) {
    final ap = FcParameterContext.autopilotType(context);
    final prefix = _currentPrefixFor(ap);
    final voltMult = parameters['${prefix}VOLT_MULT']?.toDouble() ??
        parameters['${prefix}V_DIV']?.toDouble() ??
        10.1;
    final ampPerVolt = parameters['${prefix}AMP_PERVLT']?.toDouble() ??
        parameters['${prefix}AMP_PERVOLT']?.toDouble() ??
        17.0;

    // 根据芯数计算电压范围
    final cellCount =
        _selectedCellCount ?? _detectCellCount(parameters, prefix);
    final maxVoltage = cellCount * 4.2;
    final minVoltage = cellCount * 3.0;
    // 飞控上报电池电压（V），用于电压倍率校准（与 Mission Planner 逻辑一致）
    // voltageBattery 为 mV，阈值用 mV 避免把「有读数」误判成有效包压
    final fcVolts = provider.telemetryData.voltageBattery > 5000
        ? provider.telemetryData.voltage
        : 0.0;
    // 飞控上报电流（A），用于电流比例校准（与 Mission Planner：新值=旧值×实测/上报）
    final fcReportedAmps = provider.telemetryData.current.abs();
    final suggestedVoltMult = (_measuredVoltage != null && fcVolts > 0.05)
        ? voltMult * (_measuredVoltage! / fcVolts)
        : null;
    final voltMultDisplay = _manualVoltMult ?? suggestedVoltMult ?? voltMult;
    final suggestedAmpPerVolt =
        (_measuredCurrent != null && fcReportedAmps >= 0.05)
            ? ampPerVolt * (_measuredCurrent!.abs() / fcReportedAmps)
            : null;
    final ampPerVoltDisplay =
        _manualAmpPerVolt ?? suggestedAmpPerVolt ?? ampPerVolt;

    return FcSettingsSectionCard(
      title: _t(zh: '快速校准', en: 'Quick Calibration'),
      icon: Icons.tune,
      showTitle: true,
      accentColor: AgcStatus.info,
      margin: EdgeInsets.zero,
      children: [
        Row(
          children: [
            SizedBox(
              width: 70,
              child: Text(
                _t(zh: '电芯数', en: 'Cell count'),
                style: TextStyle(
                  color: glass.onSurfaceVariant,
                  fontSize: 13,
                ),
              ),
            ),
            Expanded(child: _buildCellCountDropdown(glass)),
          ],
        ),
        const SizedBox(height: AgcSpacing.md),
        Container(
          padding: const EdgeInsets.all(AgcSpacing.md),
          decoration: AgcSurface.inputCard(context),
          child: Column(
            children: [
              _buildVoltageRangeRow(
                  _t(zh: '最高电压', en: 'Max voltage'), maxVoltage, glass),
              const SizedBox(height: AgcSpacing.sm),
              _buildVoltageRangeRow(
                  _t(zh: '最低电压', en: 'Min voltage'), minVoltage, glass),
            ],
          ),
        ),
        const SizedBox(height: AgcSpacing.lg),
        Text(
          _t(zh: '分步校准', en: 'Step-by-step calibration'),
          style: TextStyle(
            color: glass.onSurfaceVariant,
            fontSize: AgcType.label,
          ),
        ),
        const SizedBox(height: AgcSpacing.md),
        CalibrationStepCard(
          stepNumber: 1,
          title: _t(zh: '测量电池电压', en: 'Measure battery voltage'),
          currentValue: fcVolts > 0.05 ? fcVolts : null,
          inputUnit: 'V',
          inputValue: _measuredVoltage,
          status: _voltageStep1Status,
          onInputChanged: (value) {
            setState(() {
              _measuredVoltage = value;
              _manualVoltMult = null;
              if (value != null) {
                _voltageStep1Status = CalibrationStepStatus.completed;
                _voltageStep2Status = CalibrationStepStatus.current;
              }
            });
          },
        ),
        const SizedBox(height: 12),

        // 步骤2: Voltage divider
        CalibrationStepCard(
          stepNumber: 2,
          title: _t(zh: '电压分压系数', en: 'Voltage divider'),
          subtitle: _t(zh: '计算值', en: 'Calculated'),
          editableCalculatedResult: true,
          calculatedInputValue: voltMultDisplay,
          calculatedDecimalPlaces: 4,
          calculatedInputHint:
              _t(zh: '可使用计算值或手动输入', en: 'Calculated value or manual input'),
          onCalculatedInputChanged: (v) {
            setState(() => _manualVoltMult = v);
          },
          status: _voltageStep2Status,
          // 始终显示Apply：未走完上一步也可只填已知倍率后Apply（由 onApply 校验）
          showApplyButton: true,
          onApply: () async {
            final newMult = _manualVoltMult ?? suggestedVoltMult;
            if (newMult == null || newMult <= 0) {
              CustomAlert.showWarning(
                context,
                _t(
                    zh: AppText.ui('请输入有效的电压倍率，或先完成上一步并确保飞控电压有效后使用计算值。'),
                    en: 'Enter a valid voltage multiplier manually, or complete the previous step and ensure FC voltage is valid to use calculated value.'),
                duration: const Duration(seconds: 3),
              );
              return;
            }
            if (_manualVoltMult == null &&
                (_measuredVoltage == null || fcVolts <= 0.05)) {
              CustomAlert.showWarning(
                context,
                _t(
                    zh: AppText.ui('飞控电池电压读数无效或缺少实测电压，无法使用计算值。请手动输入已知倍率。'),
                    en: 'FC battery voltage reading is invalid or measured voltage is missing; cannot use calculated value. Please enter a known multiplier manually.'),
                duration: const Duration(seconds: 3),
              );
              return;
            }
            final ok =
                await widget.setParameterSync('${prefix}VOLT_MULT', newMult);
            if (!mounted) return;
            if (ok) {
              CustomAlert.showSuccess(
                context,
                _t(
                    zh: '${AppText.ui('电压倍率已写入：')}${prefix}${'VOLT_MULT = '}${newMult.toStringAsFixed(4)}',
                    en: 'Voltage multiplier written: ${prefix}VOLT_MULT = ${newMult.toStringAsFixed(4)}'),
                duration: const Duration(seconds: 2),
              );
              setState(() {
                _voltageStep2Status = CalibrationStepStatus.completed;
                _currentStep1Status = CalibrationStepStatus.current;
              });
            } else {
              CustomAlert.showError(
                context,
                _t(
                    zh: AppText.ui('写入电压倍率失败，请检查连接后重试'),
                    en: 'Failed to write voltage multiplier, check connection and retry'),
                duration: const Duration(seconds: 3),
              );
            }
          },
        ),
        const SizedBox(height: 12),

        // 步骤3: Measure current
        CalibrationStepCard(
          stepNumber: 3,
          title: _t(zh: '测量电流', en: 'Measure current'),
          currentValue: provider.telemetryData.currentBattery.abs() > 0
              ? provider.telemetryData.current
              : null,
          inputUnit: 'A',
          inputValue: _measuredCurrent,
          status: _currentStep1Status,
          onInputChanged: (value) {
            setState(() {
              _measuredCurrent = value;
              _manualAmpPerVolt = null;
              if (value != null) {
                _currentStep1Status = CalibrationStepStatus.completed;
                _currentStep2Status = CalibrationStepStatus.current;
              }
            });
          },
        ),
        const SizedBox(height: 12),

        // 步骤4: Amps per volt（BATT_AMP_PERVLT）
        // 与 Mission Planner / ArduPilot 一致：新值 = 当前参数 × (万用表实测电流 / 飞控当前显示电流)
        CalibrationStepCard(
          stepNumber: 4,
          title: _t(zh: '每伏电流系数', en: 'Amps per volt'),
          subtitle: _t(zh: '计算值', en: 'Calculated'),
          editableCalculatedResult: true,
          calculatedInputValue: ampPerVoltDisplay,
          calculatedDecimalPlaces: 4,
          calculatedInputHint:
              _t(zh: '可使用计算值或手动输入', en: 'Calculated value or manual input'),
          onCalculatedInputChanged: (v) {
            setState(() => _manualAmpPerVolt = v);
          },
          status: _currentStep2Status,
          showApplyButton: true,
          onApply: () async {
            final newAmpPerVolt = _manualAmpPerVolt ?? suggestedAmpPerVolt;
            if (newAmpPerVolt == null || newAmpPerVolt <= 0) {
              CustomAlert.showWarning(
                context,
                _t(
                    zh: AppText.ui('请输入有效的每伏电流系数，或先完成上一步后使用计算值。'),
                    en: 'Enter a valid Amps per volt manually, or complete previous step to use calculated value.'),
                duration: const Duration(seconds: 3),
              );
              return;
            }
            if (_manualAmpPerVolt == null &&
                (_measuredCurrent == null || fcReportedAmps < 0.05)) {
              CustomAlert.showWarning(
                context,
                _t(
                    zh: AppText.ui('飞控电流读数无效或缺少实测电流，无法使用计算值。请手动输入已知系数。'),
                    en: 'FC current reading is invalid or measured current is missing; cannot use calculated value. Please enter known Amps per volt manually.'),
                duration: const Duration(seconds: 3),
              );
              return;
            }
            final ok = await widget.setParameterSync(
                '${prefix}AMP_PERVLT', newAmpPerVolt);
            if (!mounted) return;
            if (ok) {
              CustomAlert.showSuccess(
                context,
                _t(
                    zh: '${AppText.ui('每伏电流系数已写入：')}${prefix}${'AMP_PERVLT = '}${newAmpPerVolt.toStringAsFixed(4)}',
                    en: 'Amps per volt written: ${prefix}AMP_PERVLT = ${newAmpPerVolt.toStringAsFixed(4)}'),
                duration: const Duration(seconds: 2),
              );
              setState(() {
                _currentStep2Status = CalibrationStepStatus.completed;
              });
            } else {
              CustomAlert.showError(
                context,
                _t(
                    zh: AppText.ui('写入每伏电流系数失败，请检查连接后重试'),
                    en: 'Failed to write Amps per volt, check connection and retry'),
                duration: const Duration(seconds: 3),
              );
            }
          },
        ),
      ],
    );
  }

  /// 构建可折叠校准面板（手机）
  Widget _buildCollapsibleCalibrationPanel(
    Map<String, dynamic> parameters,
    TelemetryProvider provider,
    ColorScheme glass,
  ) {
    return ExpansionTile(
      title: Row(
        children: [
          Icon(Icons.tune, color: AgcStatus.info, size: 18),
          const SizedBox(width: 8),
          Text(
            _t(zh: '快速校准', en: 'Quick Calibration'),
            style: TextStyle(
              color: glass.onSurface,
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
      children: [
        _buildCalibrationPanel(parameters, provider, glass),
      ],
    );
  }

  /// 构建芯数下拉
  Widget _buildCellCountDropdown(ColorScheme glass) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AgcSpacing.md),
      decoration: AgcSurface.inputCard(context),
      child: DropdownButton<int>(
        value: _selectedCellCount,
        isExpanded: true,
        underline: const SizedBox(),
        dropdownColor: AppTheme.dropdownMenuBackground(context),
        style: TextStyle(color: glass.onSurface, fontSize: 14),
        hint: Text(_t(zh: '请选择电芯数', en: 'Select cell count'),
            style: TextStyle(color: glass.onSurfaceVariant)),
        items: _batteryCellOptions.map((e) {
          return DropdownMenuItem<int>(
            value: e.key,
            child: Text(_displayCellCountOption(e.value)),
          );
        }).toList(),
        onChanged: (value) {
          setState(() {
            _selectedCellCount = value;
          });
          // 自动设置电压范围
          if (value != null && value > 0) {
            final ap = FcParameterContext.autopilotType(context);
            final prefix = _currentPrefixFor(ap);
            final maxV = value * 4.2;
            final minV = value * 3.0;
            widget.setParameterSync('${prefix}VOLT_MAX', maxV);
            widget.setParameterSync('${prefix}VOLT_MIN', minV);
          }
        },
      ),
    );
  }

  /// 构建电压范围行
  Widget _buildVoltageRangeRow(String label, double value, ColorScheme glass) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            color: glass.onSurfaceVariant,
            fontSize: AgcType.bodySmall,
          ),
        ),
        Text(
          '${value.toStringAsFixed(1)}V',
          style: TextStyle(
            color: glass.onSurface,
            fontSize: 14,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  /// 检测电池芯数
  int _detectCellCount(Map<String, dynamic> parameters, String prefix) {
    final maxV = parameters['${prefix}VOLT_MAX']?.toDouble() ?? 12.6;
    return (maxV / 4.2).round();
  }

  /// 刷新参数
  void _refreshParameters(TelemetryProvider provider) {
    final ap = provider.telemetryData.autopilotType;
    final params = <String>[];
    for (int i = 1; i <= 2; i++) {
      final prefix = ParamBinding.powerPrefix(i, autopilotType: ap);
      // 使用 _powerParamName 确保 PX4 的 MONITOR 走 BAT1_SOURCE 等绑定
      params.add(_powerParamName('MONITOR', ap, batteryIndex: i));
      params.addAll([
        '${prefix}_CAPACITY',
        '${prefix}_VOLT_MULT',
        '${prefix}_AMP_PERVLT',
        '${prefix}_FS_LOW_ACT',
        '${prefix}_FS_CRT_ACT',
      ]);
    }
    provider.requestParametersByNames(params);
  }
}

/// 电源设置状态数据
class _PowerSettingsStateData {
  final Set<String> powerParamNames;
  final bool isLoading;
  final double? batteryVoltage;
  final double? current;
  final int? batteryRemaining;

  _PowerSettingsStateData({
    required this.powerParamNames,
    required this.isLoading,
    this.batteryVoltage,
    this.current,
    this.batteryRemaining,
  });
}
