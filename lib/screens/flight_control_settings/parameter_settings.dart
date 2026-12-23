import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:provider/provider.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as path;
import '../../providers/telemetry_provider.dart';
import '../../providers/language_provider.dart';
import '../../services/connection_service.dart';
import '../../services/serial_port_name_service.dart';
import '../../services/storage_service.dart';
import '../../services/parameter_metadata_service.dart';import '../../widgets/parameter_input_widget.dart';
import '../../protocol/mavlink_command_builder.dart';
import 'package:flutter/foundation.dart';
import '../../utils/custom_alert.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../../widgets/parameter_load_circular_indicator.dart';
import '../../widgets/reboot_waiting_overlay_dialog.dart';
import '../../models/screen_context.dart';
import '../../providers/ai_context_registry_provider.dart';
import '../../constants/ardupilot_root_params.dart';
import '../../utils/param_import_arming_helper.dart';
import '../../theme/agc_tokens.dart';
import '../../widgets/agc/agc.dart';
import '../../widgets/flight_control/fc_settings_ui.dart';
import '../../utils/performance_monitor.dart';
import 'parameter_settings_compute.dart';
import '../../utils/app_text.dart';

/// 单个参数行的 Selector 选中值：参数值 + 元数据版本号。
///
/// 版本号让「元数据异步就绪」也能触发该行重建；否则 Selector 只比较参数值，
/// 手机端首屏渲染成普通输入框后，元数据加载完也不会自动换成下拉框/位掩码。
@immutable
class _ParamRowSelection {
  final double? value;
  final int revision;

  const _ParamRowSelection(this.value, this.revision);
}

/// 参数分类规则（备份版大类）
class _CategoryRule {
  final String name;
  final List<String> prefixes;
  const _CategoryRule(this.name, this.prefixes);
}

/// 参数设置状态数据（用于Selector优化性能）
class _ParameterSettingsSelectorState {
  final Map<String, dynamic> parameters;
  final int paramCount;
  final bool isLoading;
  final double loadProgress;

  _ParameterSettingsSelectorState({
    required this.parameters,
    required this.paramCount,
    required this.isLoading,
    required this.loadProgress,
  });
}

/// 参数设置Widget
class ParameterSettings extends StatefulWidget {
  final Future<bool> Function(String, double) setParameterSync;

  const ParameterSettings({
    super.key,
    required this.setParameterSync,
  });

  @override
  State<ParameterSettings> createState() => _ParameterSettingsState();
}

class _ParameterSettingsState extends State<ParameterSettings> {
  /// 在 initState 缓存：dispose 阶段 element 已停用，
  /// `context.read` 会抛「Looking up a deactivated widget's ancestor」，
  /// 被 catch 吞掉后 `unregister` 其实没执行，注册表会一直持有已销毁页面。
  AiContextRegistryProvider? _aiContextRegistry;

  String _localeText({required String zh, required String en}) {
    final languageCode =
        Localizations.localeOf(context).languageCode.toLowerCase();
    return languageCode.startsWith('zh') ? zh : en;
  }

  String _categoryDisplayName(String categoryName) {
    final loc = AppLocalizations.of(context)!;
    switch (categoryName) {
      case 'All':
        return loc.all;
      case 'Other':
        return loc.other;
      case 'CAN Settings':
        return loc.parameterCategoryCanSettings;
      case 'GPS Settings':
        return loc.parameterCategoryGpsSettings;
      case 'IMU Settings':
        return loc.parameterCategoryImuSettings;
      case 'Serial Settings':
        return loc.parameterCategorySerialSettings;
      case 'RC Settings':
        return loc.parameterCategoryRcSettings;
      case 'Battery Settings':
        return loc.parameterCategoryBatterySettings;
      case 'Flight Modes':
        return loc.parameterCategoryFlightModes;
      case 'Waypoint Navigation':
        return loc.parameterCategoryWaypointNavigation;
      case 'RTL Settings':
        return loc.rtlSettings;
      case 'Landing Settings':
        return loc.landingSettings;
      case 'Arming Settings':
        return loc.parameterCategoryArmingSettings;
      case 'Accelerometer':
        return loc.accelerometer;
      case 'Gyroscope':
        return loc.gyroscope;
      case 'Magnetometer':
        return loc.parameterCategoryMagnetometer;
      case 'Barometer':
        return loc.barometer;
      case 'Airspeed':
        return loc.airspeed;
      case 'Altitude':
        return loc.altitude;
      case 'Speed':
        return loc.speed;
      case 'Attitude':
        return loc.parameterCategoryAttitude;
      case 'Servo':
        return loc.parameterCategoryServo;
      case 'Motor':
        return loc.parameterCategoryMotor;
      case 'Compass':
        return loc.compass;
      case 'ESC':
        return AppText.ui('电调 (ESC)');
      case 'Failsafe':
        return loc.parameterCategoryFailsafe;
      case 'Safety Settings':
        return loc.parameterCategorySafetySettings;
      case 'Board Settings':
        return loc.parameterCategoryBoardSettings;
      case 'Obstacle Avoidance':
        return loc.parameterCategoryObstacleAvoidance;
      case 'Navigation':
        return loc.parameterCategoryNavigation;
      case 'EKF Filter':
        return loc.parameterCategoryEkfFilter;
      case 'EKF2 Filter':
        return loc.parameterCategoryEkf2Filter;
      case 'EKF3 Filter':
        return loc.parameterCategoryEkf3Filter;
      case 'OSD':
        return 'OSD';
      case 'VTOL':
        return 'VTOL';
      default:
        return categoryName;
    }
  }

  String _parameterSearchText = '';
  String? _selectedParameterCategory;
  final TextEditingController _searchController = TextEditingController();
  // 搜索防抖：避免每个按键都触发对 1000+ 参数的全量过滤+排序导致主线程卡顿/ANR。
  Timer? _searchDebounce;
  // “全部参数”按名自然排序的结果缓存（与搜索文本无关，仅随参数集合变化失效），
  // 避免每次搜索按键都对全量参数 map+sort。
  List<MapEntry<String, double>>? _allParamsSortedCache;
  int _allParamsSortedCacheCount = -1;
  final Map<String, TextEditingController> _parameterControllers = {};
  final Map<String, FocusNode> _parameterFocusNodes = {};
  bool _isImportingParameters = false;
  double _importProgress = 0.0;
  String _importStatusText = '';
  bool _isWaitingForReboot = false;
  Timer? _rebootMonitorTimer;

  /// 方案 A：保存到 EEPROM 后等待再继续（确保飞控写完再重启/写参），单位毫秒
  static const Duration saveToEepromWaitAfter = Duration(milliseconds: 2500);

  /// 批量写参时 PARAM_SET 发送间隔（避免串口缓冲溢出）
  static const Duration _importParamSetDelay = Duration(milliseconds: 15);

  /// 批量导入时 UI/Provider 刷新节流
  static const Duration _importUiFlushInterval = Duration(milliseconds: 200);

  // 分类标签滚动控制器
  final ScrollController _categoryScrollController = ScrollController();

  // 参数更新节流机制（降低刷新频率）
  Timer? _parameterUpdateTimer;

  // 保存参数到EEPROM的节流定时器（参数修改后延迟保存）
  Timer? _saveToEepromTimer;
  Map<String, dynamic>? _pendingParameters;
  bool? _pendingIsLoading;
  double? _pendingLoadProgress;
  static const Duration _parameterUpdateThrottle =
      Duration(milliseconds: 500); // 参数500ms更新一次（减少延迟）

  // 存储用户当前输入的值（用于"设置"按钮获取最新输入值）
  final Map<String, double> _currentInputValues = {};

  // 存储每个参数输入组件的GlobalKey（用于访问输入组件的当前值）
  final Map<String, GlobalKey<ParameterInputWidgetState>> _parameterInputKeys =
      {};
  final Set<String> _loggedInputMetadataParams = <String>{};

  /// 这些参数在 ArduPilot 语义上是连续小数（0~1），即便元数据里有 Low/Default/High 也不应走下拉枚举。
  static const Set<String> _forceTextInputFractionParams = {
    'Q_M_SPIN_ARM',
    'Q_M_SPIN_MIN',
    'Q_M_SPIN_MAX',
    'Q_M_THST_HOVER',
    'MOT_SPIN_ARM',
    'MOT_SPIN_MIN',
    'MOT_SPIN_MAX',
    'MOT_THST_HOVER',
  };

  /// 全参数表：对 0~1 归一化参数做容错换算并强制写入范围。
  double _normalizeFractionParamInput(String paramName, double input) {
    if (!_forceTextInputFractionParams.contains(paramName)) return input;
    final normalized =
        (input > 1.0 && input <= 100.0) ? (input / 100.0) : input;
    return normalized.clamp(0.0, 1.0);
  }

  /// 全参数表范围列显示：这组参数按 ArduPilot 定义是 0~1 连续小数，避免被枚举档位误显示为 0.0~0.2 等“推荐值区间”。
  String _displayRangeForParam(String paramName, Map<String, String> metadata) {
    if (_forceTextInputFractionParams.contains(paramName)) {
      return '0~1';
    }
    return '${metadata['min'] ?? 'N/A'}~${metadata['max'] ?? 'N/A'}';
  }

  // 参数分类缓存（避免每次build都全量重新分组）
  Map<String, List<MapEntry<String, double>>>? _categorizedParamsCache;
  int _categorizedCacheParamCount = -1;
  int? _categorizedCacheMavType;
  Locale? _categorizedCacheLocale;
  bool _categorizedCacheUseMpGroup = false;
  bool _categorizeComputeInFlight = false;
  bool _sortComputeInFlight = false;
  static const int _heavyParamComputeThreshold = 200;
  TelemetryProvider? _paramLoadTelemetry;
  bool _paramLoadListenerAttached = false;
  bool _wasLoadingParameters = false;

  // 备份版“全部参数”分类规则（用户友好大类）
  // 说明：完全对齐 2026-01-19 备份版的 categoryRules 思路：
  // - 按前缀 startsWith 匹配
  // - 前缀按长度从长到短（例如 RC10 优先于 RC1）
  static const List<_CategoryRule> _backupCategoryRules = [
    _CategoryRule('VTOL', ['Q']),
    _CategoryRule('CAN Settings', ['CAN']),
    _CategoryRule('GPS Settings', ['GPS']),
    _CategoryRule('IMU Settings', ['INS', 'IMU']),
    _CategoryRule('OSD', ['OSD']), // OSD_OPTION/OSD_OPTIONS/OSD2_* 都会命中
    _CategoryRule('Serial Settings', ['SERIAL']),
    _CategoryRule(
      'RC Settings',
      [
        'RC16',
        'RC15',
        'RC14',
        'RC13',
        'RC12',
        'RC11',
        'RC10',
        'RC9',
        'RC8',
        'RC7',
        'RC6',
        'RC5',
        'RC4',
        'RC3',
        'RC2',
        'RC1',
        'RC',
      ],
    ),
    _CategoryRule('Battery Settings', ['BATT', 'BAT']),
    _CategoryRule('Compass', ['COMPASS']),
    _CategoryRule('Flight Modes', ['FLIGHT_MODE', 'MODE']),
    _CategoryRule('Waypoint Navigation', ['WPNAV', 'WP']),
    _CategoryRule('RTL Settings', ['SMART_RTL', 'RTL']),
    _CategoryRule('Landing Settings', ['PRECLAND', 'LAND']),
    _CategoryRule('Arming Settings', ['ARMING', 'ARM']),
    _CategoryRule('Accelerometer', ['ACC']),
    _CategoryRule('Gyroscope', ['GYR']),
    _CategoryRule('Magnetometer', ['MAG']),
    _CategoryRule('Barometer', ['BARO']),
    _CategoryRule('Airspeed', ['AIRSPEED', 'ARSPD', 'ARSP']),
    _CategoryRule('Altitude', ['ALT']),
    _CategoryRule('Speed', ['SPEED']),
    _CategoryRule('Attitude', ['AHRS', 'ATT']),
    _CategoryRule('Servo', ['SERVO']),
    _CategoryRule('Motor', ['MOTOR', 'MOT']),
    _CategoryRule('ESC', ['ESC']),
    _CategoryRule('Failsafe', ['FS_', 'FS']),
  ];

  @override
  void initState() {
    super.initState();
    // 该页在部分宿主（如固件页单独复用）里没有注册表，取不到就跳过——
    // 与之前 dispose 里的 try/catch 行为一致，但不影响正常宿主里的注销。
    try {
      _aiContextRegistry = context.read<AiContextRegistryProvider>();
    } catch (_) {}
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        context.read<AiContextRegistryProvider>().register(
              ownerToken: this,
              builder: _buildAiScreenContext,
            );
      } catch (e) {
        debugPrint('⚠️ [全部参数] 注册 AiContextRegistryProvider 失败: $e');
      }
    });
    // 主动加载MP同源元数据（group/user/path等），加载完成后刷新一次UI用于分类Tab
    ParameterMetadataService.instance.ensureMetadataLoaded().then((_) {
      if (!mounted) return;
      _categorizedParamsCache = null;
      _categorizedCacheParamCount = -1;
      setState(() {});
    }).catchError((error) {
      debugPrint('⚠️ [参数表] 元数据加载失败: $error');
    });
  }

  /// 全部参数页不参与“当前页参数”校验，返回“不支持验证”的上下文。
  ScreenContext _buildAiScreenContext() {
    return ScreenContext(
      type: ScreenType.flightControlParameters,
      name: 'Flight Control Settings - Parameters',
      description:
          'All-parameters page; AI parameter validation is not supported on this page',
      relatedParameters: null,
    );
  }

  void _detachParamLoadListener() {
    _paramLoadTelemetry?.removeListener(_onTelemetryParametersWhileLoading);
    _paramLoadTelemetry = null;
    _paramLoadListenerAttached = false;
  }

  void _onTelemetryParametersWhileLoading() {
    if (!mounted) return;
    final p = _paramLoadTelemetry;
    if (p == null) return;
    final loading = p.isLoadingParameters;
    if (!loading) {
      if (_wasLoadingParameters) {
        _wasLoadingParameters = false;
        _pendingParameters = p.parameters;
        _pendingIsLoading = false;
        _pendingLoadProgress = p.parameterLoadProgress;
        _parameterUpdateTimer?.cancel();
        setState(() {});
      }
      return;
    }
    _wasLoadingParameters = true;
    _throttledUpdateParameters(
      p.parameters,
      true,
      p.parameterLoadProgress,
    );
  }

  void _ensureParamLoadListener(BuildContext context) {
    final p = context.read<TelemetryProvider>();
    if (_paramLoadListenerAttached && identical(_paramLoadTelemetry, p)) {
      return;
    }
    _detachParamLoadListener();
    _paramLoadTelemetry = p;
    p.addListener(_onTelemetryParametersWhileLoading);
    _paramLoadListenerAttached = true;
    _wasLoadingParameters = p.isLoadingParameters;
  }

  @override
  void dispose() {
    _aiContextRegistry?.unregister(this);
    _detachParamLoadListener();
    _searchDebounce?.cancel();
    _searchController.dispose();
    _categoryScrollController.dispose();
    for (final controller in _parameterControllers.values) {
      controller.dispose();
    }
    _parameterControllers.clear();
    for (final focusNode in _parameterFocusNodes.values) {
      focusNode.dispose();
    }
    _parameterFocusNodes.clear();
    _rebootMonitorTimer?.cancel();
    _parameterUpdateTimer?.cancel();
    _saveToEepromTimer?.cancel();
    super.dispose();
  }

  /// 节流更新参数（降低刷新频率）
  void _throttledUpdateParameters(
      Map<String, dynamic> parameters, bool isLoading, double loadProgress) {
    if (parameters.isNotEmpty || !isLoading || _pendingParameters == null) {
      _pendingParameters = parameters;
    }
    _pendingIsLoading = isLoading;
    _pendingLoadProgress = loadProgress;

    final throttle = isLoading
        ? const Duration(milliseconds: 1200)
        : _parameterUpdateThrottle;

    _parameterUpdateTimer?.cancel();
    _parameterUpdateTimer = Timer(throttle, () {
      if (!mounted) return;
      if (isLoading) {
        final provider = context.read<TelemetryProvider>();
        _pendingParameters = provider.parameters;
        _pendingIsLoading = provider.isLoadingParameters;
        _pendingLoadProgress = provider.parameterLoadProgress;
      }
      setState(() {});
    });
  }

  /// 清空参数页本地缓存（重置/导入参数后调用，避免界面残留旧数据）
  void _clearParameterPageLocalCache() {
    _pendingParameters = null;
    _pendingIsLoading = null;
    _pendingLoadProgress = null;
    _categorizedParamsCache = null;
    _categorizedCacheParamCount = -1;
    _allParamsSortedCache = null;
    _allParamsSortedCacheCount = -1;
    _parameterUpdateTimer?.cancel();
    _parameterUpdateTimer = null;
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final localizations = AppLocalizations.of(context)!;
    return SizedBox.expand(
      child: Container(
        padding: const EdgeInsets.only(left: 16, right: 16, top: 8, bottom: 16),
        child: Selector<TelemetryProvider, _ParameterSettingsSelectorState>(
          selector: (context, provider) {
            return _ParameterSettingsSelectorState(
              parameters: provider.parameters,
              paramCount: provider.parameters.length,
              isLoading: provider.isLoadingParameters,
              loadProgress: provider.parameterLoadProgress,
            );
          },
          shouldRebuild: (prev, next) {
            if (prev.isLoading != next.isLoading) return true;
            if ((prev.loadProgress - next.loadProgress).abs() > 0.01) {
              return true;
            }
            // 全量拉参中：列表由节流定时器刷新，避免每个 PARAM_VALUE 重建分类 Tab + 表格（闪烁）
            if (next.isLoading) return false;
            // 数量在选中那一刻拷成 int。parameters 是同一张实时表，
            // 直接比 length 时前后看到的都是最新值，文件写入后页面不会刷新。
            if (prev.paramCount != next.paramCount) return true;
            return false;
          },
          builder: (context, selectorState, child) {
            _ensureParamLoadListener(context);
            // 加载完成后或非加载态：随 Selector 同步；加载中由 listener 节流刷新列表
            if (!selectorState.isLoading) {
              _throttledUpdateParameters(
                selectorState.parameters,
                selectorState.isLoading,
                selectorState.loadProgress,
              );
            } else {
              _pendingIsLoading = selectorState.isLoading;
              _pendingLoadProgress = selectorState.loadProgress;
            }
            // provider 为空时防御性清空本地缓存，避免从快速设置/网络加载 clear 后切回全部参数仍显示旧表
            if (selectorState.parameters.isEmpty && !selectorState.isLoading) {
              _pendingParameters = null;
              _pendingIsLoading = selectorState.isLoading;
              _pendingLoadProgress = selectorState.loadProgress;
              _categorizedParamsCache = null;
              _categorizedCacheParamCount = -1;
              _allParamsSortedCache = null;
              _allParamsSortedCacheCount = -1;
            }
            // 使用缓存的参数或当前参数
            final parameters = _pendingParameters ?? selectorState.parameters;
            final isLoading = _pendingIsLoading ?? selectorState.isLoading;
            final loadProgress =
                _pendingLoadProgress ?? selectorState.loadProgress;

            final provider =
                Provider.of<TelemetryProvider>(context, listen: false);
            final scheme = Theme.of(context).colorScheme;

            // 确保元数据和翻译服务已加载（异步触发，不阻塞UI）
            ParameterMetadataService.instance
                .ensureMetadataLoaded()
                .catchError((error) {
              debugPrint('⚠️ [参数表] 加载元数据失败: $error');
            });

            final isDtu4g =
                ConnectionService().currentType == ConnectionType.dtuCloud;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (isDtu4g)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AgcSpacing.sm),
                    child: FcSettingsInfoBanner(
                      message: AppText.tr('DTU 模块参数与全部飞控参数混合显示。', 'DTU module parameters are shown together with all flight controller parameters.'),
                      accent: scheme.onSurfaceVariant,
                    ),
                  ),
                _buildParameterTopBar(provider, isLoading, loadProgress),
                const SizedBox(height: 12),
                if (parameters.isNotEmpty)
                  _buildParameterCategoryTabs(parameters),
                if (parameters.isNotEmpty) const SizedBox(height: 16),
                Expanded(
                  child: parameters.isEmpty && !_hasAnyParameterCache()
                      ? Center(
                          child: FlightControlParameterLoadingColumn(
                            loadingMessage: localizations.refreshingParameters,
                            message:
                                localizations.noParametersAvailableClickRefresh,
                            messageColor: scheme.onSurfaceVariant,
                            ringSize: 88,
                          ),
                        )
                      : _buildParameterTable(parameters),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  bool _hasAnyParameterCache() {
    return (_pendingParameters?.isNotEmpty ?? false) ||
        (_categorizedParamsCache?.isNotEmpty ?? false) ||
        (_allParamsSortedCache?.isNotEmpty ?? false);
  }

  Widget _buildParameterTopBar(
      TelemetryProvider provider, bool isLoading, double loadProgress) {
    final scheme = Theme.of(context).colorScheme;
    // 统一的高度，确保按钮和输入框高度一致
    const double barHeight = 42.0;
    const int buttonFlex = 1;
    const int searchFlex = 2;

    return FcSettingsSectionContainer(
      padding: const EdgeInsets.all(AgcSpacing.md),
      margin: const EdgeInsets.only(bottom: AgcSpacing.sm),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final narrow = FcSettingsUi.isLayoutNarrow(
            context,
            maxWidth: constraints.maxWidth,
          );
          if (narrow) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: barHeight,
                        child: ElevatedButton.icon(
                          onPressed: () {
                            provider.requestParameterList(
                              force: true,
                              manualRefresh: true,
                            );
                            final localizations = AppLocalizations.of(context)!;
                            CustomAlert.showInfo(
                              context,
                              localizations.requestingParameterList,
                              duration: const Duration(seconds: 2),
                            );
                          },
                          icon: const Icon(Icons.refresh, size: 18),
                          label: Text(
                            AppLocalizations.of(context)!.refreshParameters,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AgcStatus.info,
                            foregroundColor: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: barHeight,
                  child: TextField(
                    controller: _searchController,
                    style: TextStyle(color: scheme.onSurface, fontSize: 15),
                    decoration: InputDecoration(
                      hintText:
                          AppLocalizations.of(context)!.searchParameterName,
                      hintStyle: TextStyle(color: scheme.onSurfaceVariant),
                      prefixIcon: Icon(Icons.search, color: scheme.onSurface),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AgcRadius.sm),
                      ),
                      filled: true,
                      fillColor: scheme.surfaceContainerHighest,
                    ),
                    onChanged: (value) {
                      _searchDebounce?.cancel();
                      _searchDebounce =
                          Timer(const Duration(milliseconds: 300), () {
                        if (!mounted) return;
                        if (_parameterSearchText == value) return;
                        setState(() {
                          _parameterSearchText = value;
                          if (value.isNotEmpty) {
                            _selectedParameterCategory = 'All';
                          }
                        });
                      });
                    },
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    SizedBox(
                      width: (constraints.maxWidth - 8) / 2,
                      height: barHeight,
                      child: ElevatedButton.icon(
                        onPressed: () => _importParameters(provider),
                        icon: const Icon(Icons.arrow_upward, size: 18),
                        label: Text(
                          AppLocalizations.of(context)!.importParameters,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AgcStatus.success,
                          foregroundColor: Colors.white,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: (constraints.maxWidth - 8) / 2,
                      height: barHeight,
                      child: ElevatedButton.icon(
                        onPressed: () => _exportParameters(provider),
                        icon: const Icon(Icons.arrow_downward, size: 18),
                        label: Text(
                          AppLocalizations.of(context)!.exportParameters,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AgcStatus.info,
                          foregroundColor: Colors.white,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: (constraints.maxWidth - 8) / 2,
                      height: barHeight,
                      child: ElevatedButton.icon(
                        onPressed: () => _resetAllParameters(provider),
                        icon: const Icon(Icons.restore, size: 18),
                        label: Text(
                          AppLocalizations.of(context)!.resetParameter,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AgcStatus.danger,
                          foregroundColor: Colors.white,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: (constraints.maxWidth - 8) / 2,
                      height: barHeight,
                      child: ElevatedButton.icon(
                        onPressed: () => _rebootFlightController(provider),
                        icon: const Icon(Icons.refresh, size: 18),
                        label: Text(
                          AppLocalizations.of(context)!.rebootFlightController,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AgcStatus.warning,
                          foregroundColor: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  // 左侧：刷新参数按钮（蓝色）
                  Expanded(
                    flex: buttonFlex,
                    child: SizedBox(
                      height: barHeight,
                      child: ElevatedButton.icon(
                        // 卡死在 0% 时 isLoading 仍为 true，必须允许强制刷新
                        onPressed: () {
                          provider.requestParameterList(
                            force: true,
                            manualRefresh: true,
                          );
                          final localizations = AppLocalizations.of(context)!;
                          CustomAlert.showInfo(
                              context, localizations.requestingParameterList,
                              duration: const Duration(seconds: 2));
                        },
                        icon: const Icon(Icons.refresh, size: 18),
                        label: Builder(
                          builder: (context) {
                            final localizations = AppLocalizations.of(context)!;
                            return Text(
                              localizations.refreshParameters,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            );
                          },
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AgcStatus.info,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 0),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  // 中间：搜索框（与其他按钮保持相同宽度）
                  Expanded(
                    flex: searchFlex,
                    child: Container(
                      height: barHeight,
                      decoration: AgcSurface.inputCard(
                        context,
                        radius: AgcRadius.sm,
                      ),
                      child: Builder(
                        builder: (context) {
                          final localizations = AppLocalizations.of(context)!;
                          return TextField(
                            controller: _searchController,
                            style: TextStyle(
                                color: scheme.onSurface, fontSize: 15),
                            decoration: InputDecoration(
                              hintText: localizations.searchParameterName,
                              hintStyle:
                                  TextStyle(color: scheme.onSurfaceVariant),
                              prefixIcon:
                                  Icon(Icons.search, color: scheme.onSurface),
                              prefixIconConstraints: const BoxConstraints(
                                minWidth: 40,
                                minHeight: barHeight,
                              ),
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              filled: false,
                              fillColor: Colors.transparent,
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 12),
                              isDense: false,
                            ),
                            onChanged: (value) {
                              // 防抖 300ms：输入框文本即时显示（由 controller 负责），
                              // 但重活（全量过滤+排序）只在停止输入后执行一次，避免逐键卡顿。
                              _searchDebounce?.cancel();
                              _searchDebounce =
                                  Timer(const Duration(milliseconds: 300), () {
                                if (!mounted) return;
                                if (_parameterSearchText == value) return;
                                setState(() {
                                  _parameterSearchText = value;
                                  // 搜索采用全局过滤（不受当前分类影响），避免“分类不对导致搜不到”
                                  // 只要有搜索文本，就自动切换到“全部”
                                  if (value.isNotEmpty) {
                                    _selectedParameterCategory = 'All';
                                  }
                                });
                              });
                            },
                          );
                        },
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  // 右侧：导入参数按钮（绿色，向上箭头）
                  Expanded(
                    flex: buttonFlex,
                    child: SizedBox(
                      height: barHeight,
                      child: ElevatedButton.icon(
                        onPressed: () => _importParameters(provider),
                        icon: const Icon(Icons.arrow_upward, size: 18),
                        label: Builder(
                          builder: (context) {
                            final localizations = AppLocalizations.of(context)!;
                            return Text(
                              localizations.importParameters,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            );
                          },
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AgcStatus.success,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 0),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  // 导出参数按钮（蓝色，向下箭头）
                  Expanded(
                    flex: buttonFlex,
                    child: SizedBox(
                      height: barHeight,
                      child: ElevatedButton.icon(
                        onPressed: () => _exportParameters(provider),
                        icon: const Icon(Icons.arrow_downward, size: 18),
                        label: Builder(
                          builder: (context) {
                            final localizations = AppLocalizations.of(context)!;
                            return Text(
                              localizations.exportParameters,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            );
                          },
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AgcStatus.info,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 0),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  // 重置参数按钮（红色，恢复图标）
                  Expanded(
                    flex: buttonFlex,
                    child: SizedBox(
                      height: barHeight,
                      child: ElevatedButton.icon(
                        onPressed: () => _resetAllParameters(provider),
                        icon: const Icon(Icons.restore, size: 18),
                        label: Text(
                          AppLocalizations.of(context)!.resetParameter,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AgcStatus.danger,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 0),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  // 重启飞控按钮（橙色，圆形箭头）
                  Expanded(
                    flex: buttonFlex,
                    child: SizedBox(
                      height: barHeight,
                      child: ElevatedButton.icon(
                        onPressed: () => _rebootFlightController(provider),
                        icon: const Icon(Icons.refresh, size: 18),
                        label: Builder(
                          builder: (context) {
                            final localizations = AppLocalizations.of(context)!;
                            return Text(
                              localizations.rebootFlightController,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            );
                          },
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AgcStatus.warning,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 0),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              // 导入参数进度条和状态显示
              if (_isImportingParameters)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              _importStatusText,
                              style: TextStyle(
                                color: AgcStatus.success.withOpacity(0.9),
                                fontSize: AgcType.bodySmall,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Text(
                            '${(_importProgress * 100).toStringAsFixed(1)}%',
                            style: TextStyle(
                              color: AgcStatus.success.withOpacity(0.9),
                              fontSize: AgcType.bodySmall,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      LinearProgressIndicator(
                        value: _importProgress,
                        backgroundColor: Theme.of(context)
                            .colorScheme
                            .outlineVariant
                            .withValues(alpha: 0.3),
                        valueColor: const AlwaysStoppedAnimation<Color>(
                            AgcStatus.success),
                        minHeight: 4,
                      ),
                    ],
                  ),
                ),
              // 参数加载进度条和状态显示（只在加载中显示，加载完成后隐藏）
              if (!_isImportingParameters && isLoading)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            AppLocalizations.of(context)!
                                .parameterLoadingProgress(
                                    (loadProgress * 100).toStringAsFixed(1)),
                            style: TextStyle(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                              fontSize: AgcType.bodySmall,
                            ),
                          ),
                          Text(
                            AppLocalizations.of(context)!
                                .parameterReceivedCount(
                                    provider.parameterSyncLoadedCount),
                            style: TextStyle(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                              fontSize: AgcType.bodySmall,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(AgcRadius.xs),
                        child: LinearProgressIndicator(
                          value: loadProgress,
                          backgroundColor: Theme.of(context)
                              .colorScheme
                              .outlineVariant
                              .withValues(alpha: 0.3),
                          valueColor: const AlwaysStoppedAnimation<Color>(
                              AgcStatus.info),
                          minHeight: 6,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildParameterCategoryTabs(Map<String, dynamic> parameters) {
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final languageProvider =
        Provider.of<LanguageProvider>(context, listen: false);
    final mavType = provider.telemetryData.mavType;
    final locale = languageProvider.locale;

    final categorizedParams = _categorizeParameters(
      parameters,
      mavType: mavType,
      locale: locale,
    );

    // Tab顺序：全部第一，其余按备份版规则顺序，其他最后
    final orderedEntries = <MapEntry<String, List<MapEntry<String, double>>>>[];
    for (final rule in _backupCategoryRules) {
      final list = categorizedParams[rule.name];
      if (list != null && list.isNotEmpty) {
        orderedEntries.add(MapEntry(rule.name, list));
      }
    }
    final otherList = categorizedParams['Other'];
    if (otherList != null && otherList.isNotEmpty) {
      orderedEntries.add(MapEntry('Other', otherList));
    }

    // 在第一个位置添加"全部"分类
    final allCategoryEntry = MapEntry<String, List<MapEntry<String, double>>>(
        'All',
        parameters.entries
            .map((e) => MapEntry(
                e.key,
                (e.value is double)
                    ? e.value as double
                    : (e.value as num).toDouble()))
            .toList());
    final finalCategoryList = [allCategoryEntry, ...orderedEntries];

    // 如果没有选中的分类，或选中分类已不存在，默认选中"全部"
    final availableCategoryNames = finalCategoryList.map((e) => e.key).toSet();
    if (_selectedParameterCategory == null ||
        !availableCategoryNames.contains(_selectedParameterCategory)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          setState(() {
            _selectedParameterCategory = 'All';
          });
        }
      });
    }

    return SizedBox(
      height: 36,
      child: ClipRect(
        child: Scrollbar(
          controller: _categoryScrollController,
          thumbVisibility: true,
          thickness: 6,
          radius: const Radius.circular(3),
          child: Listener(
            onPointerSignal: (event) {
              // 处理鼠标滚轮事件，实现水平滚动
              if (event is PointerScrollEvent) {
                final delta = event.scrollDelta.dx;
                if (delta != 0) {
                  // 如果有水平滚动，直接使用
                  _categoryScrollController.jumpTo(
                    (_categoryScrollController.offset - delta).clamp(
                      0.0,
                      _categoryScrollController.position.maxScrollExtent,
                    ),
                  );
                } else {
                  // 如果是垂直滚动，转换为水平滚动
                  final verticalDelta = event.scrollDelta.dy;
                  if (verticalDelta != 0) {
                    _categoryScrollController.jumpTo(
                      (_categoryScrollController.offset - verticalDelta).clamp(
                        0.0,
                        _categoryScrollController.position.maxScrollExtent,
                      ),
                    );
                  }
                }
              }
            },
            child: SingleChildScrollView(
              controller: _categoryScrollController,
              scrollDirection: Axis.horizontal,
              physics: const AlwaysScrollableScrollPhysics(),
              clipBehavior: Clip.hardEdge,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: finalCategoryList.asMap().entries.map((entry) {
                  final index = entry.key;
                  final category = entry.value;
                  final categoryName = category.key;
                  final paramCount = category.value.length;
                  final isSelected = _selectedParameterCategory == categoryName;

                  return Padding(
                    padding: EdgeInsets.only(
                      right: index < finalCategoryList.length - 1 ? 6 : 0,
                    ),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () {
                          setState(() {
                            _selectedParameterCategory = categoryName;
                          });
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 5),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? AgcStatus.info.withValues(alpha: 0.3)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(AgcRadius.sm),
                            border: Border.all(
                              color: isSelected
                                  ? AgcStatus.info
                                  : Theme.of(context)
                                      .colorScheme
                                      .outlineVariant
                                      .withValues(alpha: 0.3),
                              width: isSelected ? 2 : 1,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _categoryDisplayName(categoryName),
                                style: TextStyle(
                                  color: isSelected
                                      ? AgcStatus.info
                                      : Theme.of(context).colorScheme.onSurface,
                                  fontSize: 11,
                                  fontWeight: isSelected
                                      ? FontWeight.bold
                                      : FontWeight.normal,
                                ),
                                maxLines: 1,
                                softWrap: false,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(width: 4),
                              Container(
                                constraints: const BoxConstraints(
                                  minWidth: 22,
                                  maxWidth: 46,
                                ),
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 4),
                                height: 18,
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? AgcStatus.info
                                      : Theme.of(context)
                                          .colorScheme
                                          .surfaceContainerHighest,
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                child: Center(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      '$paramCount',
                                      style: TextStyle(
                                        color: isSelected
                                            ? Colors.white
                                            : Theme.of(context)
                                                .colorScheme
                                                .onSurface,
                                        fontSize: 9,
                                        fontWeight: FontWeight.bold,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 自然排序比较函数（参考MP的NaturalStringComparer）
  /// 数字按数值排序（RC1, RC2, RC10 而不是 RC1, RC10, RC2）
  int _naturalCompare(String a, String b) {
    int indexA = 0;
    int indexB = 0;

    while (true) {
      // 如果字符串A已结束
      if (indexA >= a.length) {
        return indexB >= b.length ? 0 : -1;
      }
      // 如果字符串B已结束
      if (indexB >= b.length) {
        return 1;
      }

      final charA = a[indexA];
      final charB = b[indexB];
      final codeA = charA.codeUnitAt(0);
      final codeB = charB.codeUnitAt(0);

      // 如果两个字符都是数字
      if (codeA >= 48 && codeA <= 57 && codeB >= 48 && codeB <= 57) {
        // 跳过前导零
        int startA = indexA;
        int startB = indexB;

        while (indexA < a.length && a[indexA] == '0') {
          indexA++;
        }
        while (indexB < b.length && b[indexB] == '0') {
          indexB++;
        }

        // 找到数字的结束位置
        int endA = indexA;
        int endB = indexB;
        while (endA < a.length) {
          final code = a[endA].codeUnitAt(0);
          if (code >= 48 && code <= 57) {
            endA++;
          } else {
            break;
          }
        }
        while (endB < b.length) {
          final code = b[endB].codeUnitAt(0);
          if (code >= 48 && code <= 57) {
            endB++;
          } else {
            break;
          }
        }

        // 比较数字长度
        int lenA = endA - indexA;
        int lenB = endB - indexB;
        if (lenA != lenB) {
          return lenA - lenB;
        }

        // 逐位比较数字
        while (indexA < endA) {
          final codeA = a[indexA].codeUnitAt(0);
          final codeB = b[indexB].codeUnitAt(0);
          if (codeA != codeB) {
            return codeA - codeB;
          }
          indexA++;
          indexB++;
        }
      } else {
        // 普通字符比较（忽略大小写）
        final upperA = charA.toUpperCase();
        final upperB = charB.toUpperCase();
        final compareResult = upperA.compareTo(upperB);
        if (compareResult != 0) {
          return compareResult;
        }
        indexA++;
        indexB++;
      }
    }
  }

  /// 查找两个参数名称的共同前缀（以下划线分隔）
  /// 例如：RC1_PWM 和 RC2_PWM 的共同前缀是 RC
  /// 例如：GPS_TYPE 和 GPS_HDOP 的共同前缀是 GPS_
  /// 例如：BATT 和 BATT2 的共同前缀是 BATT（通过基础前缀匹配）
  String? _findCommonPrefix(String a, String b) {
    final partsA = a.split('_');
    final partsB = b.split('_');

    final commonParts = <String>[];
    for (int i = 0; i < partsA.length && i < partsB.length; i++) {
      final partA = partsA[i].toUpperCase();
      final partB = partsB[i].toUpperCase();

      // 先尝试精确匹配
      if (partA == partB) {
        commonParts.add(partsA[i]);
      } else {
        // 如果精确匹配失败，尝试基础前缀匹配（去掉数字后缀）
        final baseA = _extractBasePrefix(partA);
        final baseB = _extractBasePrefix(partB);
        if (baseA.isNotEmpty && baseB.isNotEmpty && baseA == baseB) {
          // 使用基础前缀作为共同部分
          commonParts.add(baseA);
        } else {
          break;
        }
      }
    }

    if (commonParts.isEmpty) return null;

    // 如果只有一个共同部分，返回它（不带下划线）
    if (commonParts.length == 1) {
      return commonParts[0];
    }

    // 如果有多个共同部分，返回它们（带下划线）
    return commonParts.join('_') + '_';
  }

  /// 前缀到中文分类名称的映射表
  /// 不常用的分类已归类到"其他"
  static const Map<String, String> _prefixToCategoryName = {
    // 垂起参数
    'Q': 'VTOL',
    // CAN总线
    'CAN': 'CAN Settings',
    // 串口
    'SERIAL': 'Serial Settings',
    // 遥控
    'RC': 'RC Settings',
    'RC1': 'RC Settings',
    'RC2': 'RC Settings',
    'RC3': 'RC Settings',
    'RC4': 'RC Settings',
    'RC5': 'RC Settings',
    'RC6': 'RC Settings',
    'RC7': 'RC Settings',
    'RC8': 'RC Settings',
    'RC9': 'RC Settings',
    'RC10': 'RC Settings',
    'RC11': 'RC Settings',
    'RC12': 'RC Settings',
    'RC13': 'RC Settings',
    'RC14': 'RC Settings',
    'RC15': 'RC Settings',
    'RC16': 'RC Settings',
    // 解锁
    'ARM': 'Arming Settings',
    'ARMING': 'Arming Settings',
    // 飞行模式
    'FLIGHT_MODE': 'Flight Modes',
    'MODE': 'Flight Modes',
    // 航点导航
    'WPNAV': 'Waypoint Navigation',
    'WP': 'Waypoint Navigation',
    // 返航
    'RTL': 'RTL Settings',
    'SMART_RTL': 'RTL Settings',
    // 降落
    'LAND': 'Landing Settings',
    'PRECLAND': 'Landing Settings',
    // 指南针
    'COMPASS': 'Compass',
    // GPS
    'GPS': 'GPS Settings',
    // 电池
    'BATT': 'Battery Settings',
    'BAT': 'Battery Settings',
    // IMU
    'INS': 'IMU Settings',
    'IMU': 'IMU Settings',
    // 加速度计
    'ACC': 'Accelerometer',
    // 陀螺仪
    'GYR': 'Gyroscope',
    // 磁力计
    'MAG': 'Magnetometer',
    // 气压计
    'BARO': 'Barometer',
    // 空速
    'AIRSPEED': 'Airspeed',
    'ARSPD': 'Airspeed',
    'ARSP': 'Airspeed',
    // 高度
    'ALT': 'Altitude',
    // 速度
    'SPEED': 'Speed',
    // 姿态
    'AHRS': 'Attitude',
    'ATT': 'Attitude',
    // 舵机
    'SERVO': 'Servo',
    // 电机
    'MOTOR': 'Motor',
    'MOT': 'Motor',
    // 电调
    'ESC': 'ESC',
    // OSD
    'OSD': 'OSD',
    // 故障保护
    'FS': 'Failsafe',
    'FS_': 'Failsafe',
    // 安全
    'SAFETY': 'Safety Settings',
    // EKF扩展卡尔曼滤波器
    'EKF': 'EKF Filter',
    'EK2': 'EKF2 Filter',
    'EK3': 'EKF3 Filter',
    // 围栏
    'FENCE': 'Fence',
    // 抛飞
    'THROW': 'Throw',
    // PID和姿态控制
    'PID': 'PID',
    'ATC': 'Attitude Control',
    'ANGLE': 'Angle Limit',
    'RATE': 'Rate',
    'THR': 'Throttle',
    'THROTTLE': 'Throttle',
    'LIM': 'Limit',
    'LIMIT': 'Limit',
    // 导航
    'NAV': 'Navigation',
    'NAVIGATION': 'Navigation',
    // 避障
    'AVOID': 'Obstacle Avoidance',
    'PROX': 'Obstacle Avoidance',
    // 板载设置
    'BRD': 'Board Settings',
    'BOARD': 'Board Settings',
    // 振动
    'VIBE': 'Vibration',
    'VIBRATION': 'Vibration',
    // 以下不常用的分类归类到"其他"
    // 日志、相机、云台、LED、声呐、光流、激光雷达、跟随、脚本、通知、地形、调度器、视觉里程计、继电器、统计信息、数据流速率
    // 飞行模式相关（特技、漂移、运动、翻转、刹车、位置保持、高度保持、稳定、训练）
    // 调参、解锁、预解锁检查、辅助设备（绞盘、抓取器、降落伞）、ADS-B、编码器、轮式、信标、接近传感器
    // 通信（无线电、遥测）、校准、系统、电压、电流、温度、距离、时间、位置、速度、加速度
  };

  /// 获取前缀对应的中文分类名称
  String _getCategoryNameForPrefix(String prefix) {
    final normalized = prefix.toUpperCase();
    // 先尝试精确匹配
    if (_prefixToCategoryName.containsKey(normalized)) {
      return _prefixToCategoryName[normalized]!;
    }

    // 尝试匹配去掉下划线的版本
    final prefixWithoutUnderscore = normalized.replaceAll('_', '');
    if (_prefixToCategoryName.containsKey(prefixWithoutUnderscore)) {
      return _prefixToCategoryName[prefixWithoutUnderscore]!;
    }

    // 动态分组可能生成复合前缀（例如 OSD_TYPE、GPS_TYPE、BATT_FS）
    // 如果复合前缀本身无法映射，则退回使用第一个段（下划线前）进行映射，
    // 避免像 OSD_TYPE 被错误归类到“其他”，导致用户在 OSD 分类里找不到。
    final firstSegment = normalized.split('_').first;
    if (firstSegment.isNotEmpty) {
      final baseFirstSegment = _extractBasePrefix(firstSegment);
      if (_prefixToCategoryName.containsKey(baseFirstSegment)) {
        return _prefixToCategoryName[baseFirstSegment]!;
      }
      final baseFirstSegmentWithoutUnderscore =
          baseFirstSegment.replaceAll('_', '');
      if (_prefixToCategoryName
          .containsKey(baseFirstSegmentWithoutUnderscore)) {
        return _prefixToCategoryName[baseFirstSegmentWithoutUnderscore]!;
      }
    }

    // 如果无法映射，归类到"其他"
    return 'Other';
  }

  /// 提取基础前缀（去掉数字后缀）
  /// 例如：BATT2 -> BATT, GPS1 -> GPS, RC10 -> RC
  String _extractBasePrefix(String prefix) {
    if (prefix.isEmpty) return prefix;

    // 从后往前查找，找到第一个非数字字符的位置
    int lastNonDigitIndex = prefix.length - 1;
    while (lastNonDigitIndex >= 0 &&
        prefix.codeUnitAt(lastNonDigitIndex) >= 48 &&
        prefix.codeUnitAt(lastNonDigitIndex) <= 57) {
      lastNonDigitIndex--;
    }

    // 如果最后有数字，去掉数字部分
    if (lastNonDigitIndex < prefix.length - 1) {
      return prefix.substring(0, lastNonDigitIndex + 1);
    }

    return prefix;
  }

  /// 动态前缀分组算法（参考MP的BuildTree方法）
  /// 自动根据参数名称的前缀进行分组，无需预定义规则
  Map<String, List<MapEntry<String, double>>> _categorizeParametersDynamic(
      Map<String, dynamic> parameters) {
    if (parameters.isEmpty) {
      return {};
    }

    // 1. 获取所有参数名称并自然排序
    final paramNames = parameters.keys.toList();
    paramNames.sort(_naturalCompare);

    // 2. 基于前缀动态分组（改进算法）
    final prefixGroups = <String, List<String>>{};

    for (int i = 0; i < paramNames.length; i++) {
      final param = paramNames[i];
      String? prefixKey;

      // 策略1: 查找与下一个参数的共同前缀（如果存在）
      if (i < paramNames.length - 1) {
        final nextParam = paramNames[i + 1];
        final commonPrefix = _findCommonPrefix(param, nextParam);
        if (commonPrefix != null && commonPrefix.isNotEmpty) {
          // 移除末尾的下划线（如果有）
          String rawPrefix = commonPrefix.endsWith('_')
              ? commonPrefix.substring(0, commonPrefix.length - 1).toUpperCase()
              : commonPrefix.toUpperCase();
          // 提取基础前缀（去掉数字后缀），例如 BATT2 -> BATT
          prefixKey = _extractBasePrefix(rawPrefix);
          if (prefixKey.isEmpty) {
            prefixKey = rawPrefix;
          }
        }
      }

      // 策略2: 如果没有找到共同前缀，查找与前一个参数的共同前缀
      if (prefixKey == null && i > 0) {
        final prevParam = paramNames[i - 1];
        final commonPrefix = _findCommonPrefix(prevParam, param);
        if (commonPrefix != null && commonPrefix.isNotEmpty) {
          String rawPrefix = commonPrefix.endsWith('_')
              ? commonPrefix.substring(0, commonPrefix.length - 1).toUpperCase()
              : commonPrefix.toUpperCase();
          // 提取基础前缀（去掉数字后缀），例如 BATT2 -> BATT
          prefixKey = _extractBasePrefix(rawPrefix);
          if (prefixKey.isEmpty) {
            prefixKey = rawPrefix;
          }
        }
      }

      // 策略3: 如果仍然没有找到，使用参数的第一部分作为前缀（提取基础前缀，去掉数字后缀）
      if (prefixKey == null) {
        final parts = param.split('_');
        if (parts.isNotEmpty && parts[0].isNotEmpty) {
          final firstPart = parts[0].toUpperCase();
          // 提取基础前缀（去掉数字后缀），例如 BATT2 -> BATT, GPS1 -> GPS
          prefixKey = _extractBasePrefix(firstPart);
          // 如果提取后为空，使用原始前缀
          if (prefixKey.isEmpty) {
            prefixKey = firstPart;
          }
        }
      }

      // 如果仍然无法确定前缀，归类到"其他"
      prefixKey ??= 'Other';

      // 添加到对应前缀分组
      if (!prefixGroups.containsKey(prefixKey)) {
        prefixGroups[prefixKey] = [];
      }
      prefixGroups[prefixKey]!.add(param);
    }

    // 3. 将前缀分组映射到中文分类名称并合并
    final categories = <String, List<MapEntry<String, double>>>{};

    for (final entry in prefixGroups.entries) {
      final prefixKey = entry.key;
      final paramNames = entry.value;

      // 获取友好的中文分类名称
      final categoryName = _getCategoryNameForPrefix(prefixKey);

      // 合并相同名称的分类
      if (!categories.containsKey(categoryName)) {
        categories[categoryName] = [];
      }

      // 添加参数到分类
      for (final paramName in paramNames) {
        final paramValue = (parameters[paramName] is double)
            ? parameters[paramName] as double
            : (parameters[paramName] as num).toDouble();
        categories[categoryName]!.add(MapEntry(paramName, paramValue));
      }
    }

    // 4. 对每个分类内的参数进行自然排序
    for (final category in categories.keys) {
      categories[category]!.sort((a, b) => _naturalCompare(a.key, b.key));
    }

    // 5. 如果"其他"分类参数数量过多（超过100个），进一步按前缀细分
    const int otherCategoryThreshold = 100;
    if (categories.containsKey('Other') &&
        categories['Other']!.length > otherCategoryThreshold) {
      final otherParams = categories.remove('Other')!;

      // 按前缀进一步分组（使用基础前缀，去掉数字后缀）
      final subPrefixGroups = <String, List<MapEntry<String, double>>>{};

      for (final entry in otherParams) {
        final paramName = entry.key;
        // 提取前缀（第一个下划线前的部分，或前3-4个字符）
        String subPrefix = 'Other';

        final parts = paramName.split('_');
        if (parts.isNotEmpty && parts[0].isNotEmpty) {
          final firstPart = parts[0].toUpperCase();
          // 提取基础前缀（去掉数字后缀），例如 BATT2 -> BATT, GPS1 -> GPS
          final basePrefix = _extractBasePrefix(firstPart);

          // 如果基础前缀长度合理（2-6个字符），使用它作为子分类
          if (basePrefix.length >= 2 && basePrefix.length <= 6) {
            subPrefix = 'Other-$basePrefix';
          } else if (basePrefix.length > 6) {
            // 如果前缀太长，使用前4个字符
            subPrefix = 'Other-${basePrefix.substring(0, 4)}';
          } else if (basePrefix.length >= 1) {
            // 如果基础前缀太短（只有1个字符），使用原始前缀（可能包含数字）
            if (firstPart.length >= 2 && firstPart.length <= 6) {
              subPrefix = 'Other-$firstPart';
            }
          }
        }

        // 如果参数名没有下划线，使用前3个字符作为前缀（去掉数字后缀）
        if (subPrefix == 'Other' && paramName.length >= 3) {
          final basePrefix =
              _extractBasePrefix(paramName.substring(0, 3).toUpperCase());
          if (basePrefix.length >= 2) {
            subPrefix = 'Other-$basePrefix';
          } else {
            subPrefix = 'Other-${paramName.substring(0, 3).toUpperCase()}';
          }
        }

        if (!subPrefixGroups.containsKey(subPrefix)) {
          subPrefixGroups[subPrefix] = [];
        }
        subPrefixGroups[subPrefix]!.add(entry);
      }

      // 将细分后的分类添加到结果中
      for (final entry in subPrefixGroups.entries) {
        // 对每个子分类内的参数进行自然排序
        entry.value.sort((a, b) => _naturalCompare(a.key, b.key));
        categories[entry.key] = entry.value;
      }

      // 如果还有无法归类的参数（仍然叫"其他"），保留它们
      if (subPrefixGroups.containsKey('Other') &&
          subPrefixGroups['Other']!.isNotEmpty) {
        categories['Other'] = subPrefixGroups['Other']!;
      }
    }

    return categories;
  }

  /// 基于MP元数据Group字段进行分类（最接近Mission Planner）
  Map<String, List<MapEntry<String, double>>> _categorizeParametersByMpGroup(
    Map<String, dynamic> parameters, {
    required int? mavType,
    required Locale? locale,
  }) {
    // 兼容旧调用点：现在“全部参数”分类已对齐备份版大类，不再使用MP group
    // 忽略 mavType/locale，仅按备份版规则分组
    return _categorizeParametersByBackupRules(parameters);
  }

  /// 根据参数名推断“用户友好”的分类（优先级高于MP group）。
  /// 返回 null 表示无法推断（可回退到MP group 或 “其他”）。
  String? _inferCategoryFromParamName(String paramName) {
    final nameUpper = paramName.toUpperCase();
    // OSD / OSD1_ / OSD2_ / OSD3_ ... 统一归到 OSD
    if (nameUpper.startsWith('OSD')) {
      return 'OSD';
    }
    final firstToken = nameUpper.split('_').first;
    // 去掉数字后缀：RC10 -> RC, GPS1 -> GPS, SERIAL2 -> SERIAL, BATT2 -> BATT
    final baseToken = _extractBasePrefix(firstToken);
    final inferred = _getCategoryNameForPrefix(baseToken);
    if (inferred != 'Other') return inferred;
    return null;
  }

  /// 备份版大类分组（唯一分类入口）
  /// - 未命中任何规则：归入“其他”
  /// - 分类内排序：自然排序（RC1/RC2/RC10）
  Map<String, List<MapEntry<String, double>>>
      _categorizeParametersByBackupRules(Map<String, dynamic> parameters) {
    final categories = <String, List<MapEntry<String, double>>>{};

    for (final entry in parameters.entries) {
      final name = entry.key;
      final value = (entry.value is double)
          ? entry.value as double
          : (entry.value as num).toDouble();
      final upper = name.toUpperCase();

      String category = 'Other';

      // OSD强制归类：OSD_OPTION/OSD_OPTIONS/OSD2_* 等统一归到 OSD
      if (upper.startsWith('OSD')) {
        category = 'OSD';
      } else {
        for (final rule in _backupCategoryRules) {
          for (final prefix in rule.prefixes) {
            if (upper.startsWith(prefix)) {
              category = rule.name;
              break;
            }
          }
          if (category != 'Other') break;
        }
      }

      (categories[category] ??= []).add(MapEntry(name, value));
    }

    for (final key in categories.keys) {
      categories[key]!.sort((a, b) => _naturalCompare(a.key, b.key));
    }

    return categories;
  }

  Map<String, List<MapEntry<String, double>>> _categorizeParameters(
    Map<String, dynamic> parameters, {
    required int? mavType,
    required Locale? locale,
  }) {
    // 命中缓存
    if (_categorizedParamsCache != null &&
        _categorizedCacheParamCount == parameters.length &&
        _categorizedCacheMavType == mavType &&
        _categorizedCacheLocale == locale &&
        _categorizedCacheUseMpGroup == false) {
      return _categorizedParamsCache!;
    }

    if (parameters.length >= _heavyParamComputeThreshold) {
      if (_categorizeComputeInFlight) {
        return _categorizedParamsCache ?? const {};
      }
      _scheduleCategorizeCompute(parameters, mavType: mavType, locale: locale);
      return _categorizedParamsCache ?? const {};
    }

    // 完全对齐备份版大类：不再回退到MP group，也不再使用动态分组
    final categorized = _categorizeParametersByBackupRules(parameters);

    _categorizedParamsCache = categorized;
    _categorizedCacheParamCount = parameters.length;
    _categorizedCacheMavType = mavType;
    _categorizedCacheLocale = locale;
    _categorizedCacheUseMpGroup = false;

    return categorized;
  }

  Map<String, double> _toDoubleParamMap(Map<String, dynamic> parameters) {
    return parameters.map(
      (key, value) => MapEntry(
        key,
        (value is double) ? value : (value as num).toDouble(),
      ),
    );
  }

  void _scheduleCategorizeCompute(
    Map<String, dynamic> parameters, {
    required int? mavType,
    required Locale? locale,
  }) {
    _categorizeComputeInFlight = true;
    PerformanceMonitor()
        .startScenario(PerformanceMonitor.scenarioParamTableCategorize);
    final paramMap = _toDoubleParamMap(parameters);
    compute(agcCategorizeParametersIsolate, paramMap).then((raw) {
      if (!mounted) return;
      final provider = context.read<TelemetryProvider>();
      final latest = provider.parameters;
      _categorizedParamsCache = agcConvertCategorizedRaw(raw);
      _categorizedCacheParamCount = latest.length;
      _categorizedCacheMavType = mavType;
      _categorizedCacheLocale = locale;
      _categorizedCacheUseMpGroup = false;
      _categorizeComputeInFlight = false;
      PerformanceMonitor()
          .stopScenario(PerformanceMonitor.scenarioParamTableCategorize);
      setState(() {});
      if (provider.isLoadingParameters &&
          latest.length != paramMap.length &&
          latest.length >= _heavyParamComputeThreshold) {
        _scheduleCategorizeCompute(latest, mavType: mavType, locale: locale);
      }
    }).catchError((Object e) {
      debugPrint('⚠️ [参数表] isolate 分类失败，回退主线程: $e');
      if (!mounted) return;
      _categorizeComputeInFlight = false;
      PerformanceMonitor()
          .stopScenario(PerformanceMonitor.scenarioParamTableCategorize);
      final categorized = _categorizeParametersByBackupRules(parameters);
      _categorizedParamsCache = categorized;
      _categorizedCacheParamCount = parameters.length;
      _categorizedCacheMavType = mavType;
      _categorizedCacheLocale = locale;
      _categorizedCacheUseMpGroup = false;
      setState(() {});
    });
  }

  void _scheduleSortAllCompute(Map<String, dynamic> parameters) {
    if (_sortComputeInFlight) return;
    _sortComputeInFlight = true;
    final paramMap = _toDoubleParamMap(parameters);
    compute(agcSortAllParametersIsolate, paramMap).then((raw) {
      if (!mounted) return;
      final provider = context.read<TelemetryProvider>();
      final latest = provider.parameters;
      _allParamsSortedCache = agcConvertSortedRaw(raw);
      _allParamsSortedCacheCount = latest.length;
      _sortComputeInFlight = false;
      setState(() {});
      if (provider.isLoadingParameters &&
          latest.length != paramMap.length &&
          latest.length >= _heavyParamComputeThreshold) {
        _scheduleSortAllCompute(latest);
      }
    }).catchError((Object e) {
      debugPrint('⚠️ [参数表] isolate 排序失败，回退主线程: $e');
      if (!mounted) return;
      _sortComputeInFlight = false;
      final categoryParams = parameters.entries
          .map((e) => MapEntry(
                e.key,
                (e.value is double)
                    ? e.value as double
                    : (e.value as num).toDouble(),
              ))
          .toList();
      categoryParams.sort((a, b) => _naturalCompare(a.key, b.key));
      _allParamsSortedCache = categoryParams;
      _allParamsSortedCacheCount = parameters.length;
      setState(() {});
    });
  }

  Widget _buildParameterTable(Map<String, dynamic> parameters) {
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final languageProvider =
        Provider.of<LanguageProvider>(context, listen: false);
    final mavType = provider.telemetryData.mavType;
    final locale = languageProvider.locale;

    // 获取当前要展示的参数集合：
    // - 有搜索文本：全局搜索，直接在“全部参数”里过滤（不受分类影响）
    // - 无搜索文本：按当前分类展示
    List<MapEntry<String, double>> categoryParams;
    if (_parameterSearchText.isNotEmpty ||
        _selectedParameterCategory == 'All') {
      // 命中缓存：全量按名排序的结果与搜索文本无关，仅随参数集合大小变化失效。
      if (_allParamsSortedCache != null &&
          _allParamsSortedCacheCount == parameters.length) {
        categoryParams = _allParamsSortedCache!;
      } else if (parameters.length >= _heavyParamComputeThreshold) {
        if (!_sortComputeInFlight) {
          _scheduleSortAllCompute(parameters);
        }
        if (_allParamsSortedCache != null) {
          categoryParams = _allParamsSortedCache!;
        } else {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: CircularProgressIndicator(),
            ),
          );
        }
      } else {
        categoryParams = parameters.entries
            .map((e) => MapEntry(
                  e.key,
                  (e.value is double)
                      ? e.value as double
                      : (e.value as num).toDouble(),
                ))
            .toList();
        categoryParams.sort((a, b) => _naturalCompare(a.key, b.key));
        _allParamsSortedCache = categoryParams;
        _allParamsSortedCacheCount = parameters.length;
      }
    } else {
      final categorizedParams = _categorizeParameters(
        parameters,
        mavType: mavType,
        locale: locale,
      );
      if (_categorizeComputeInFlight &&
          categorizedParams.isEmpty &&
          parameters.length >= _heavyParamComputeThreshold) {
        return const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: CircularProgressIndicator(),
          ),
        );
      }
      final selectedCategory = _selectedParameterCategory ?? '';
      categoryParams = categorizedParams[selectedCategory] ?? [];
    }

    // Apply搜索过滤和排序
    List<MapEntry<String, double>> filteredParams;
    if (_parameterSearchText.isEmpty) {
      filteredParams = categoryParams;
    } else {
      final searchLower = _parameterSearchText.toLowerCase();
      filteredParams = categoryParams.where((entry) {
        return entry.key.toLowerCase().contains(searchLower);
      }).toList();

      // 按匹配度排序（最匹配的排在前面）
      filteredParams.sort((a, b) {
        final scoreA = _calculateMatchScore(a.key, _parameterSearchText);
        final scoreB = _calculateMatchScore(b.key, _parameterSearchText);
        return scoreB.compareTo(scoreA); // 降序排列
      });
    }

    if (filteredParams.isEmpty) {
      return AgcEmptyState(
        icon: _parameterSearchText.isEmpty
            ? Icons.folder_open_outlined
            : Icons.search_off,
        title: _parameterSearchText.isEmpty ? '该分类暂无参数' : AppText.ui('未找到匹配的参数'),
        message: _parameterSearchText.isEmpty ? null : AppText.ui('尝试调整搜索关键词或切换分类'),
      );
    }

    final groupTitle = _categoryDisplayName(
      _parameterSearchText.isNotEmpty
          ? 'All'
          : (_selectedParameterCategory ?? 'All'),
    );

    return Container(
      decoration: AgcSurface.inputCard(context),
      child: Column(
        children: [
          AgcSectionHeader(
            title: groupTitle,
            accentColor: AgcStatus.info,
          ),
          if (!FcSettingsUi.isLayoutNarrow(context))
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                border: Border(
                  bottom: BorderSide(
                    color: Theme.of(context)
                        .colorScheme
                        .outlineVariant
                        .withValues(alpha: 0.2),
                    width: 1,
                  ),
                ),
              ),
              child: Builder(
                builder: (context) {
                  final localizations = AppLocalizations.of(context)!;
                  return Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: Text(
                          localizations.parameterName,
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.onSurface,
                              fontSize: AgcType.bodySmall,
                              fontWeight: FontWeight.bold),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Text(
                          localizations.parameterValue,
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.onSurface,
                              fontSize: AgcType.bodySmall,
                              fontWeight: FontWeight.bold),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 1,
                        child: Text(
                          AppLocalizations.of(context)!.parameterRange,
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.onSurface,
                              fontSize: AgcType.bodySmall,
                              fontWeight: FontWeight.bold),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Text(
                          localizations.parameterDescription,
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.onSurface,
                              fontSize: AgcType.bodySmall,
                              fontWeight: FontWeight.bold),
                        ),
                      ),
                      const SizedBox(width: 60), // 设置按钮列宽度
                    ],
                  );
                },
              ),
            ),
          // 参数行（可滚动）
          // 第二层优化：每个参数行使用独立的Selector，只监听单个参数的值
          // 另外监听元数据版本号：手机端元数据是进页面后才异步加载的，加载
          // 完成时行必须重建，才能从普通输入框切换成下拉框/位掩码控件。
          Expanded(
            child: ValueListenableBuilder<int>(
              valueListenable:
                  ParameterMetadataService.instance.metadataRevision,
              builder: (context, metadataRevision, _) {
                return ListView.builder(
                  itemCount: filteredParams.length,
                  itemBuilder: (context, index) {
                    final entry = filteredParams[index];
                    final paramName = entry.key;
                    return Selector<TelemetryProvider, _ParamRowSelection>(
                      key: ValueKey(paramName), // 使用ValueKey确保Widget身份稳定
                      selector: (context, provider) => _ParamRowSelection(
                        provider.parameters[paramName]?.toDouble(),
                        metadataRevision,
                      ),
                      shouldRebuild: (prev, next) {
                        // 元数据刚就绪时无条件重建这一行
                        if (prev.revision != next.revision) return true;
                        final a = prev.value;
                        final b = next.value;
                        if (a == null && b == null) return false;
                        if (a == null || b == null) return true;
                        return (a - b).abs() > 0.0001; // 使用阈值避免微小变化
                      },
                      builder: (context, selection, child) {
                        // 只有这个参数值或元数据版本变化时，这个参数行才重建
                        final effectiveValue = selection.value ?? entry.value;
                        return _buildParameterRowNew(paramName, effectiveValue);
                      },
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  /// 计算参数匹配度（用于排序和高亮）
  int _calculateMatchScore(String paramName, String searchText) {
    final paramLower = paramName.toLowerCase();
    final searchLower = searchText.toLowerCase();

    // 完全匹配
    if (paramLower == searchLower) return 1000;
    // 以搜索文本开头
    if (paramLower.startsWith(searchLower)) return 800 - paramLower.length;
    // 包含搜索文本
    if (paramLower.contains(searchLower)) {
      final index = paramLower.indexOf(searchLower);
      return 500 - index; // 位置越靠前，得分越高
    }
    return 0;
  }

  /// 构建高亮文本（高亮显示匹配的搜索文本部分）
  Widget _buildHighlightedText(
      String text, String searchText, bool isHighMatch) {
    final scheme = Theme.of(context).colorScheme;
    if (searchText.isEmpty) {
      return Text(
        text,
        style: TextStyle(color: scheme.onSurface, fontSize: 13),
      );
    }

    final textLower = text.toLowerCase();
    final searchLower = searchText.toLowerCase();
    final index = textLower.indexOf(searchLower);

    if (index == -1) {
      // 没有匹配，正常显示
      return Text(
        text,
        style: TextStyle(color: scheme.onSurface, fontSize: 13),
      );
    }

    // 有匹配，高亮显示匹配部分
    final beforeMatch = text.substring(0, index);
    final matchText = text.substring(index, index + searchText.length);
    final afterMatch = text.substring(index + searchText.length);

    return RichText(
      text: TextSpan(
        style: TextStyle(color: scheme.onSurface, fontSize: 13),
        children: [
          TextSpan(text: beforeMatch),
          TextSpan(
            text: matchText,
            style: TextStyle(
              color: isHighMatch ? Colors.yellow : AgcStatus.warning,
              fontWeight: FontWeight.bold,
              backgroundColor: isHighMatch
                  ? AgcStatus.info.withValues(alpha: 0.3)
                  : AgcStatus.info.withValues(alpha: 0.2),
            ),
          ),
          TextSpan(text: afterMatch),
        ],
      ),
    );
  }

  /// 格式化参数值（根据类型显示整数或小数）
  String _formatParameterValue(double value, int? paramType) {
    // MAV_PARAM_TYPE: 1=INT8, 2=INT16, 3=INT32, 4=UINT8, 5=UINT16, 6=UINT32, 7=FLOAT, 8=DOUBLE
    // 整数类型：1, 2, 3, 4, 5, 6
    // 浮点类型：7, 8, 9(REAL32), 其他
    if (paramType != null && paramType >= 1 && paramType <= 6) {
      // 整数类型
      return value.toInt().toString();
    } else {
      // 浮点类型，检查是否为整数
      if (value == value.toInt()) {
        return value.toInt().toString();
      } else {
        // 显示小数，但去掉末尾的0
        return value.toString().replaceAll(RegExp(r'\.?0+$'), '');
      }
    }
  }

  /// 获取或创建参数控制器
  TextEditingController _getParameterController(
      String paramName, double paramValue, int? paramType) {
    if (!_parameterControllers.containsKey(paramName)) {
      _parameterControllers[paramName] = TextEditingController(
        text: _formatParameterValue(paramValue, paramType),
      );
    }
    return _parameterControllers[paramName]!;
  }

  /// 获取或创建参数焦点节点
  FocusNode _getParameterFocusNode(String paramName) {
    if (!_parameterFocusNodes.containsKey(paramName)) {
      final focusNode = FocusNode();
      _parameterFocusNodes[paramName] = focusNode;

      // 监听焦点变化，失去焦点时更新显示值
      focusNode.addListener(() {
        if (!focusNode.hasFocus) {
          // 失去焦点时，从provider获取最新值并更新显示
          final provider =
              Provider.of<TelemetryProvider>(context, listen: false);
          final currentValue = provider.parameters[paramName];
          if (currentValue != null) {
            final paramType = provider.getParameterType(paramName);
            final controller = _parameterControllers[paramName];
            if (controller != null) {
              final paramValue = currentValue.toDouble();
              final formattedValue =
                  _formatParameterValue(paramValue, paramType);
              if (controller.text != formattedValue) {
                controller.text = formattedValue;
              }
            }
          }
        }
      });
    }
    return _parameterFocusNodes[paramName]!;
  }

  /// 构建参数输入组件
  Widget _buildParameterInput(
      String paramName, double paramValue, int? paramType) {
    // 获取mavType和locale（从TelemetryProvider和LanguageProvider）
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final mavType = provider.telemetryData.mavType;
    final languageProvider =
        Provider.of<LanguageProvider>(context, listen: false);
    final locale = languageProvider.locale;

    // 确保元数据已加载（异步触发，不阻塞UI）
    ParameterMetadataService.instance.ensureMetadataLoaded();

    // 获取完整的参数元数据（包括枚举值和位掩码），传递mavType和locale以支持按固件类型查询和多语言
    final metadata = ParameterMetadataService.instance.getParameterMetadata(
      paramName,
      mavType: mavType,
      locale: locale,
    );

    // 参数表构建非常频繁，元数据日志只在每个参数首次出现时打印一次，避免刷屏拖慢参数加载。
    if (kDebugMode &&
        _loggedInputMetadataParams.add(paramName) &&
        metadata != null) {
      final enumCount = metadata.enumValues?.length ?? 0;
      final bitmaskCount = metadata.bitmaskOptions?.length ?? 0;
      if (enumCount > 0 || bitmaskCount > 0) {
        debugPrint(
            '📋 [参数输入] $paramName 元数据: enum=$enumCount bitmask=$bitmaskCount');
      }
    }

    // 为每个参数创建或获取GlobalKey
    if (!_parameterInputKeys.containsKey(paramName)) {
      _parameterInputKeys[paramName] = GlobalKey<ParameterInputWidgetState>();
    }
    final inputKey = _parameterInputKeys[paramName]!;

    final metadataForInput =
        _forceTextInputFractionParams.contains(paramName) ? null : metadata;

    return ParameterInputWidget(
      key: inputKey,
      paramName: paramName,
      paramValue: paramValue,
      metadata: metadataForInput,
      onChanged: (newValue) {
        // 只更新当前输入值缓存，不立即设置参数
        // 参数设置将在用户点击"设置"按钮时执行
        _currentInputValues[paramName] = newValue;
      },
      enabled: true,
      mavType: mavType,
    );
  }

  /// 构建参数行（新版本，按照附图布局）
  Widget _buildParameterRowNew(String paramName, double paramValue) {
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final paramType = provider.getParameterType(paramName);
    final mavType = provider.telemetryData.mavType;
    final languageProvider =
        Provider.of<LanguageProvider>(context, listen: false);
    final locale = languageProvider.locale;

    // 确保元数据已加载（异步触发，不阻塞UI）
    ParameterMetadataService.instance.ensureMetadataLoaded();

    // 获取参数元数据（范围、说明），传递mavType和locale以支持按固件类型查询和多语言
    final autopilotType = provider.telemetryData.autopilotType;
    final metadata = ParameterMetadataService.instance.getParameterInfo(
      paramName,
      mavType: mavType,
      autopilotType: autopilotType,
      locale: locale,
    );
    final paramRange = _displayRangeForParam(paramName, metadata);
    final localizations = AppLocalizations.of(context)!;
    final rawDesc = (metadata['desc'] ?? '').trim();
    final legacyPlaceholderZh = AppText.ui('参数说明');
    final legacyPlaceholderZhTw = AppText.ui('參數說明');
    final legacyPlaceholderEn = 'Parameter Description';
    final paramDesc = rawDesc.isEmpty ||
            rawDesc == localizations.parameterDescription ||
            rawDesc == legacyPlaceholderZh ||
            rawDesc == legacyPlaceholderZhTw ||
            rawDesc == legacyPlaceholderEn
        ? (autopilotType == 12
            ? localizations.parameterNoLocalDocumentationPx4
            : localizations.parameterNoLocalDocumentation)
        : rawDesc;

    // 计算匹配度，用于高亮显示
    final isMatched = _parameterSearchText.isNotEmpty;
    final matchScore =
        isMatched ? _calculateMatchScore(paramName, _parameterSearchText) : 0;
    final isHighMatch = matchScore >= 500;
    final isMediumMatch = matchScore >= 200 && matchScore < 500;

    if (FcSettingsUi.isLayoutNarrow(context)) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: isHighMatch
              ? AgcStatus.info.withOpacity(0.15)
              : isMediumMatch
                  ? AgcStatus.info.withOpacity(0.08)
                  : Colors.transparent,
          border: Border(
            bottom: BorderSide(
              color: Theme.of(context)
                  .colorScheme
                  .outlineVariant
                  .withValues(alpha: 0.15),
            ),
            left: isHighMatch
                ? BorderSide(
                    color: AgcStatus.info.withValues(alpha: 0.6),
                    width: 3,
                  )
                : BorderSide.none,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHighlightedText(paramName, _parameterSearchText, isHighMatch),
            const SizedBox(height: 8),
            _buildParameterInput(paramName, paramValue, paramType),
            if (paramRange.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                '${AppLocalizations.of(context)!.parameterRange}: $paramRange',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: AgcType.bodySmall,
                ),
              ),
            ],
            if (paramDesc.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                paramDesc,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: AgcType.bodySmall,
                  height: 1.35,
                ),
              ),
            ],
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: SizedBox(
                width: 72,
                height: 32,
                child: ElevatedButton(
                  onPressed: () {
                    double? valueToSet;
                    final inputKey = _parameterInputKeys[paramName];
                    if (inputKey != null && inputKey.currentState != null) {
                      valueToSet = inputKey.currentState!.getCurrentValue();
                    }
                    valueToSet ??= _currentInputValues[paramName];
                    valueToSet ??= provider.parameters[paramName]?.toDouble();
                    if (valueToSet != null) {
                      _setParameter(paramName, valueToSet);
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AgcStatus.success,
                    foregroundColor: Colors.white,
                    padding: EdgeInsets.zero,
                  ),
                  child: Text(AppLocalizations.of(context)!.setButton),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        // 根据匹配度设置背景色
        color: isHighMatch
            ? AgcStatus.info.withOpacity(0.15) // 高匹配：蓝色背景
            : isMediumMatch
                ? AgcStatus.info.withOpacity(0.08) // 中等匹配：浅蓝色背景
                : Colors.transparent, // 无匹配：透明
        border: Border(
          bottom: BorderSide(
            color: Theme.of(context)
                .colorScheme
                .outlineVariant
                .withValues(alpha: 0.15),
            width: 1,
          ),
          // 高匹配时添加左侧边框高亮
          left: isHighMatch
              ? BorderSide(
                  color: AgcStatus.info.withValues(alpha: 0.6),
                  width: 3,
                )
              : BorderSide.none,
        ),
      ),
      child: Row(
        children: [
          // 参数名称（高亮匹配部分）
          Expanded(
            flex: 2,
            child: _buildHighlightedText(
              paramName,
              _parameterSearchText,
              isHighMatch,
            ),
          ),
          // 参数值（智能输入组件：下拉框/复选框组/普通输入框）- flex 2 保证手机上显示宽度
          Expanded(
            flex: 2,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minWidth: 100, // 确保输入框最小宽度，避免太小
              ),
              child: _buildParameterInput(paramName, paramValue, paramType),
            ),
          ),
          const SizedBox(width: 8),
          // 范围
          Expanded(
            flex: 1,
            child: Text(
              paramRange,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 13,
              ),
            ),
          ),
          // 参数说明
          Expanded(
            flex: 2,
            child: Text(
              paramDesc,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 13,
              ),
            ),
          ),
          const SizedBox(width: 8),
          // 设置按钮（绿色）- 对于枚举和位掩码参数，按钮可选（因为值已自动设置）
          SizedBox(
            width: 60,
            child: ElevatedButton(
              onPressed: () {
                // 优先从输入组件获取当前值（确保获取到用户最新输入的值）
                double? valueToSet;

                // 尝试从输入组件的GlobalKey获取当前值
                final inputKey = _parameterInputKeys[paramName];
                if (inputKey != null && inputKey.currentState != null) {
                  valueToSet = inputKey.currentState!.getCurrentValue();
                  debugPrint('🔍 [设置按钮] 从输入组件获取值: $paramName = $valueToSet');
                }

                // 如果无法从输入组件获取，尝试从缓存获取
                if (valueToSet == null) {
                  valueToSet = _currentInputValues[paramName];
                  debugPrint('🔍 [设置按钮] 从缓存获取值: $paramName = $valueToSet');
                }

                // 如果还是没有，从provider获取
                if (valueToSet == null) {
                  final currentValue = provider.parameters[paramName];
                  if (currentValue != null) {
                    valueToSet = currentValue.toDouble();
                    debugPrint(
                        '🔍 [设置按钮] 从provider获取值: $paramName = $valueToSet');
                  }
                }

                // 设置参数
                if (valueToSet != null) {
                  _setParameter(paramName, valueToSet);
                } else {
                  debugPrint('⚠️ [设置按钮] 无法获取参数值: $paramName');
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AgcStatus.success,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                minimumSize: const Size(0, 32),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              child: Text(
                AppLocalizations.of(context)!.setButton,
                style:
                    const TextStyle(fontSize: AgcType.bodySmall, fontWeight: FontWeight.w500),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 保存参数到EEPROM（节流方式：参数修改后延迟500ms保存，避免频繁写入）
  void _scheduleSaveToEeprom() {
    // 取消之前的定时器
    _saveToEepromTimer?.cancel();

    // 延迟500ms后保存到EEPROM，如果在这期间有新的参数修改，会重新计时
    _saveToEepromTimer = Timer(const Duration(milliseconds: 500), () {
      _saveParametersToEeprom();
    });
  }

  /// 保存参数到EEPROM（确保重启后不丢失）
  Future<void> _saveParametersToEeprom() async {
    final connectionService = ConnectionService();
    if (!connectionService.isConnected) {
      debugPrint('⚠️ [全部参数表] 未连接，无法保存参数到EEPROM');
      return;
    }

    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final fcT = provider.resolveMavlinkAutopilotCommandTarget();
    final targetSystem = fcT.$1;
    final targetComponent = fcT.$2;

    debugPrint('💾 [全部参数表] 开始保存参数到EEPROM...');
    final success = await MavlinkCommandBuilder.saveParametersToEeprom(
      connectionService,
      targetSystem,
      targetComponent,
    );

    if (success) {
      debugPrint('✅ [全部参数表] 保存参数到EEPROM命令已发送');
      debugPrint('ℹ️ [全部参数表] 提示：如果命令被拒绝(result=2)，这是正常的');
      debugPrint('ℹ️ [全部参数表] 参数已经保存在RAM中，重启飞控时会自动写入EEPROM');
    } else {
      debugPrint('❌ [全部参数表] 保存参数到EEPROM命令发送失败');
      debugPrint('ℹ️ [全部参数表] 但参数已经保存在RAM中，重启飞控时会自动写入EEPROM');
    }
  }

  /// 设置参数
  Future<void> _setParameter(String paramName, double paramValue) async {
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final connectionService = ConnectionService();
    final normalizedValue = _normalizeFractionParamInput(paramName, paramValue);

    // CRSF协议不支持参数写入
    if (provider.isCrsfProtocol) {
      debugPrint('⚠️ [全部参数表] CRSF协议不支持参数写入: $paramName');
      CustomAlert.showWarning(context,
          AppLocalizations.of(context)!.parameterSettingNotSupportedInCrsf,
          duration: const Duration(seconds: 2));
      return;
    }

    if (!connectionService.isConnected) {
      debugPrint(
          '⚠️ [全部参数表] Not connected, unable to set parameter: $paramName');
      CustomAlert.showError(context,
          AppLocalizations.of(context)!.parameterCannotSetNotConnected);
      return;
    }

    final fcT = provider.resolveMavlinkAutopilotCommandTarget();
    final targetSystem = fcT.$1;
    final targetComponent = fcT.$2;

    // MAV_PARAM_TYPE_REAL32 = 9 (浮点型参数)
    const int paramType = 9;

    debugPrint(
        '📤 [全部参数表] 开始设置参数: $paramName = $normalizedValue (input: $paramValue)');

    try {
      final result = await MavlinkCommandBuilder.setParam(
        connectionService,
        targetSystem,
        targetComponent,
        paramName,
        normalizedValue,
        paramType,
      );

      if (result) {
        debugPrint('✅ [全部参数表] 参数设置命令已发送: $paramName = $normalizedValue');

        // 用户手动改过 SR* 参数就登记下来：AGC 的自动流控（USB 提频、
        // SR 分级）以后不再动它。否则 ArduPlane 会把我们的 REQUEST_DATA_STREAM
        // 写进 EEPROM，或自动提频把用户值顶回去，表现为"改了不生效、
        // 重启还是旧值"（2026-12-04 李闯现场，SR1_RAW_SENS 10 → 50）。
        if (StorageService.isSrRateParamName(paramName)) {
          final storage = StorageService();
          await storage.saveSrUserOverride(paramName);
          provider.noteSrUserOverride(paramName);
        }

        // 等待一小段时间，然后检查参数是否更新
        await Future.delayed(const Duration(milliseconds: 300));

        // 检查参数是否已更新（通过等待PARAM_VALUE回传）
        if (!mounted) return;
        final currentValue = provider.parameters[paramName];
        final valueMatch = currentValue != null &&
            (currentValue - normalizedValue).abs() < 0.001;

        if (valueMatch) {
          debugPrint(
              '✅ [全部参数表] 参数已确认更新: $paramName = $normalizedValue (飞控值: $currentValue)');
          final localizations = AppLocalizations.of(context)!;
          CustomAlert.showSuccess(
              context,
              localizations.parameterSetSuccessfully(
                  paramName, normalizedValue.toString()),
              duration: const Duration(seconds: 2));

          // 参数设置成功后，延迟保存到EEPROM（使用节流机制，避免频繁写入）
          _scheduleSaveToEeprom();
        } else {
          debugPrint(
              '⚠️ [全部参数表] 参数设置命令已发送，但值未更新: $paramName (期望: $normalizedValue, 当前: $currentValue)');
          final localizations = AppLocalizations.of(context)!;
          CustomAlert.showWarning(
              context,
              localizations.parameterSetCommandSent(
                  paramName,
                  normalizedValue.toString(),
                  currentValue?.toString() ?? localizations.unknown),
              duration: const Duration(seconds: 3));

          // 即使值未确认更新，也尝试保存到EEPROM（可能参数已写入但未及时回传）
          _scheduleSaveToEeprom();
        }
      } else {
        debugPrint('❌ [全部参数表] 参数设置命令发送失败: $paramName = $normalizedValue');
        if (!mounted) return;
        final localizations = AppLocalizations.of(context)!;
        CustomAlert.showError(
            context, localizations.parameterSetFailed(paramName),
            duration: const Duration(seconds: 3));
      }
    } catch (error) {
      debugPrint('❌ [全部参数表] 参数设置异常: $paramName = $normalizedValue, 错误: $error');
      final localizations = AppLocalizations.of(context)!;
      if (!mounted) return;
      CustomAlert.showError(
          context, localizations.parameterSetException(error.toString()),
          duration: const Duration(seconds: 3));
    }
  }

  /// 智能选择分类（根据搜索文本自动定位到匹配的分类）
  void _autoSelectCategory(String searchText, Map<String, dynamic> parameters) {
    if (searchText.isEmpty) return;

    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final languageProvider =
        Provider.of<LanguageProvider>(context, listen: false);
    final categorizedParams = _categorizeParameters(
      parameters,
      mavType: provider.telemetryData.mavType,
      locale: languageProvider.locale,
    );
    final searchLower = searchText.toLowerCase();

    // 优先匹配分类名称
    String? bestCategory;
    int bestScore = 0;

    for (final category in categorizedParams.keys) {
      final categoryLower = category.toLowerCase();
      int score = 0;

      // 如果分类名称以搜索文本开头，得分最高
      if (categoryLower.startsWith(searchLower)) {
        score = 1000 - categoryLower.length; // 更短的分类名优先
      }
      // 如果分类名称包含搜索文本
      else if (categoryLower.contains(searchLower)) {
        score = 500 - categoryLower.length;
      }

      // 检查该分类下是否有匹配的参数
      final categoryParams = categorizedParams[category] ?? [];
      final matchingParams = categoryParams.where((entry) {
        final paramLower = entry.key.toLowerCase();
        if (paramLower.startsWith(searchLower)) return true;
        if (paramLower.contains(searchLower)) return true;
        return false;
      }).length;

      if (matchingParams > 0) {
        score = score + matchingParams * 10; // 匹配参数数量越多，得分越高
      }

      if (score > bestScore) {
        bestScore = score;
        bestCategory = category;
      }
    }

    // 如果找到最佳分类，自动切换
    if (bestCategory != null && bestCategory != _selectedParameterCategory) {
      setState(() {
        _selectedParameterCategory = bestCategory;
      });
    }
  }

  /// 批量导入时节流刷新参数表与进度条，避免每个参数触发全表 rebuild。
  void _maybeFlushImportUi({
    required TelemetryProvider provider,
    required DateTime lastFlush,
    required int currentIndex,
    required int totalParams,
    required String paramKey,
    required void Function(DateTime) onFlushed,
    ValueNotifier<double?>? progressNotifier,
    ValueNotifier<String?>? progressLabelNotifier,
  }) {
    final now = DateTime.now();
    final isLast = currentIndex >= totalParams;
    if (!isLast &&
        now.difference(lastFlush) < _importUiFlushInterval) {
      return;
    }
    onFlushed(now);
    provider.notifyParameterListeners();
    if (progressNotifier != null) {
      progressNotifier.value =
          totalParams > 0 ? currentIndex / totalParams : 1.0;
    }
    if (progressLabelNotifier != null) {
      progressLabelNotifier.value = '$currentIndex / $totalParams';
    }
    if (!mounted) return;
    setState(() {
      _importProgress = totalParams > 0 ? currentIndex / totalParams : 1.0;
      _importStatusText = _localeText(
        zh: '${AppText.ui('正在导入：')}${currentIndex}${' / '}${totalParams}${'（'}${paramKey}${'）'}',
        en: 'Importing: $currentIndex / $totalParams ($paramKey)',
      );
    });
  }

  /// 导入参数（从.param文件）
  Future<void> _importParameters(TelemetryProvider provider) async {
    try {
      FilePickerResult? result;
      try {
        if (!mounted) return;
        if (!mounted) return;
        if (!mounted) return;
        result = await FilePicker.platform
            .pickFiles(
          type: FileType.custom,
          allowedExtensions: ['param'],
          dialogTitle: AppLocalizations.of(context)!.parameterSelectFileTitle,
          withData: false,
          withReadStream: false,
        )
            .timeout(
          const Duration(seconds: 30),
          onTimeout: () {
            if (mounted) {
              CustomAlert.showWarning(context,
                  AppLocalizations.of(context)!.parameterFileSelectionTimedOut,
                  duration: const Duration(seconds: 2));
            }
            return null;
          },
        );
      } catch (e) {
        // 如果 custom 类型失败，尝试使用 any 类型
        if (!mounted) return;
        result = await FilePicker.platform
            .pickFiles(
              type: FileType.any,
              dialogTitle:
                  AppLocalizations.of(context)!.parameterSelectParamFileTitle,
              withData: false,
              withReadStream: false,
            )
            .timeout(
              const Duration(seconds: 30),
              onTimeout: () => null,
            );
      }

      if (result == null || result.files.isEmpty) {
        return;
      }
      if (!mounted) return;

      final file = result.files.single;
      if (file.path == null) {
        CustomAlert.showError(
            context, AppLocalizations.of(context)!.unableToAccessFilePath);
        return;
      }

      final filePath = file.path!;
      if (!filePath.toLowerCase().endsWith('.param')) {
        CustomAlert.showWarning(
            context, AppLocalizations.of(context)!.pleaseSelectParamFormatFile,
            duration: const Duration(seconds: 2));
        return;
      }

      // 读取并解析.param文件（在 isolate 中解析，避免阻塞 UI）
      final fileContent = await File(filePath).readAsString();
      final Map<String, double> paramsToImport =
          await compute(agcParseParamFileIsolate, fileContent);
      if (!mounted) return;

      if (paramsToImport.isEmpty) {
        CustomAlert.showWarning(context,
            AppLocalizations.of(context)!.parameterNoValidParamsInFile);
        return;
      }

      // 检查是否有根参数
      final rootParamsInFile = <String, double>{};
      final otherParams = <String, double>{};

      for (final entry in paramsToImport.entries) {
        if (ardupilotRootParameters.contains(entry.key)) {
          rootParamsInFile[entry.key] = entry.value;
        } else {
          otherParams[entry.key] = entry.value;
        }
      }

      // Apply参数
      final connectionService = ConnectionService();
      if (!connectionService.isConnected) {
        CustomAlert.showError(context,
            AppLocalizations.of(context)!.parameterCannotImportNotConnected);
        return;
      }

      // 如果有根参数，先处理根参数
      if (rootParamsInFile.isNotEmpty) {
        // 检查当前飞控中的根参数值
        final rootParamsToSet = <String, double>{};

        for (final entry in rootParamsInFile.entries) {
          final currentValue = provider.parameters[entry.key]?.toDouble();
          if (currentValue == null || currentValue != entry.value) {
            rootParamsToSet[entry.key] = entry.value;
          }
        }

        if (rootParamsToSet.isNotEmpty) {
          // 显示根参数设置对话框
          final rootParamsList = rootParamsToSet.entries.map((e) {
            final currentVal = provider.parameters[e.key]?.toDouble();
            final newVal = e.value;
            if (currentVal != null) {
              return '${e.key}: $currentVal → $newVal';
            } else {
              return '${e.key}${': '}${_localeText(zh: "未设置", en: "Not set")}${' → '}${newVal}';
            }
          }).join('\n');

          if (!mounted) return;
          final shouldSetRootParams = await showDialog<bool>(
            context: context,
            barrierDismissible: true, // 允许点击外部关闭，提高老设备可用性
            builder: (context) => AlertDialog(
              backgroundColor: Theme.of(context).brightness == Brightness.dark
                  ? Theme.of(context).colorScheme.surfaceContainerHighest
                  : Colors.white,
              surfaceTintColor: Colors.transparent,
              title: Text(
                _localeText(zh: AppText.tr('检测到根参数', 'Root parameters detected'), en: 'Root parameters detected'),
                style: const TextStyle(color: AgcStatus.warning),
              ),
              content: Text(
                '${_localeText(zh: AppText.tr('文件包含以下根参数（必须先启用，其它相关参数才会出现）：', 'The file contains these root parameters (enable them first so the related parameters appear):'), en: 'The file contains the following root parameters (must be enabled before other related parameters can appear):')}\n\n'
                '$rootParamsList\n\n'
                '${_localeText(zh: AppText.tr('这些参数需要先设置并保存，然后重启飞控后才会生效。', 'These parameters must be set and saved, then take effect after restarting the flight controller.'), en: 'These parameters must be set and saved first, then the flight controller must be rebooted to take effect.')}\n\n'
                '${_localeText(zh: AppText.tr('重启后，请再次导入参数文件以设置剩余参数。', 'After restarting, import the parameter file again to set the remaining parameters.'), en: 'After reboot, import the parameter file again to set the remaining parameters.')}\n\n'
                '${_localeText(zh: AppText.tr('现在设置这些根参数吗？', 'Set these root parameters now?'), en: 'Set these root parameters now?')}',
                style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: Builder(
                    builder: (context) {
                      final localizations = AppLocalizations.of(context)!;
                      return Text(localizations.cancel);
                    },
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: Builder(
                    builder: (context) {
                      final localizations = AppLocalizations.of(context)!;
                      return Text(localizations.confirmAndSetRootParameter);
                    },
                  ),
                ),
              ],
            ),
          );

          if (shouldSetRootParams != true) {
            return;
          }

          // 设置根参数
          if (!mounted) return;
          setState(() {
            _isImportingParameters = true;
            _importProgress = 0.0;
            _importStatusText =
                _localeText(zh: AppText.tr('正在设置根参数...', 'Setting root parameters...'), en: 'Setting root parameters...');
          });

          provider.setSuppressLockStateUpdate(true); // 写参期间不更新界面锁定状态，避免误显示「已解锁」
          provider.clearParametersAndStopRefresh();
          _clearParameterPageLocalCache();

          final fcT = provider.resolveMavlinkAutopilotCommandTarget();
          final targetSystem = fcT.$1;
          final targetComponent = fcT.$2;

          final armingRudderResult =
              await ParamImportArmingHelper.suppressArmingRudderBeforeImport(
            connectionService,
            targetSystem,
            targetComponent,
            provider.parameters,
            [rootParamsToSet, otherParams],
          );
          await ParamImportArmingHelper.suppressArmingRequireBeforeImport(
            connectionService,
            targetSystem,
            targetComponent,
            provider.parameters,
            [rootParamsToSet, otherParams],
          );
          // 立即保存，使 ARMING_RUDDER=0 写入 EEPROM，避免后续写参触发飞控重启时从 EEPROM 读出旧值导致真解锁
          if (connectionService.isConnected && mounted) {
            setState(() => _importStatusText = _localeText(
                zh: AppText.ui('正在保存到飞控存储...'),
                en: 'Saving to flight controller storage...'));
            await _saveParametersToEeprom();
            await Future.delayed(saveToEepromWaitAfter); // 方案 A：保存后等待再继续
            await MavlinkCommandBuilder.sendForceDisarmCommand(
                connectionService, targetSystem, targetComponent);
            await Future.delayed(const Duration(milliseconds: 200));
          }

          const int paramType = 9; // MAV_PARAM_TYPE_REAL32
          int rootSuccessCount = 0;
          int rootErrorCount = 0;
          var lastRootUiFlush = DateTime.fromMillisecondsSinceEpoch(0);
          final rootTotal = rootParamsToSet.length;
          var rootIndex = 0;

          for (final entry in rootParamsToSet.entries) {
            rootIndex++;

            debugPrint('📤 [导入参数-根参数] 设置参数: ${entry.key} = ${entry.value}');
            final result = await MavlinkCommandBuilder.setParam(
              connectionService,
              targetSystem,
              targetComponent,
              entry.key,
              entry.value,
              paramType,
            );
            if (result) {
              rootSuccessCount++;
              debugPrint('✅ [导入参数-根参数] 参数设置成功: ${entry.key} = ${entry.value}');
              final existingType = provider.getParameterType(entry.key);
              provider.updateParameter(
                entry.key,
                entry.value,
                existingType ?? 9,
                false,
              );
            } else {
              rootErrorCount++;
              debugPrint('❌ [导入参数-根参数] 参数设置失败: ${entry.key} = ${entry.value}');
            }
            final now = DateTime.now();
            final flushRootUi = rootIndex == rootTotal ||
                now.difference(lastRootUiFlush) >= _importUiFlushInterval;
            if (flushRootUi) {
              lastRootUiFlush = now;
              provider.notifyParameterListeners();
              if (mounted) {
                setState(() {
                  _importStatusText = _localeText(
                    zh: '${AppText.ui('正在设置根参数：')}${rootIndex}${' / '}${rootTotal}${'（'}${entry.key}${'）'}',
                    en:
                        'Setting root parameter: $rootIndex / $rootTotal (${entry.key})',
                  );
                });
              }
            }
            await Future.delayed(const Duration(milliseconds: 50));
          }
          provider.notifyParameterListeners();

          if (mounted) {
            setState(() {
              _isImportingParameters = false;
            });
          }

          provider.resumeParameterRefresh();

          // 导入完成，发送强制上锁命令，避免写参期间杆式误判解锁导致界面显示“已解锁”
          if (connectionService.isConnected) {
            debugPrint('🔒 [导入参数] 导入完成，发送强制上锁命令…');
            await MavlinkCommandBuilder.sendForceDisarmCommand(
              connectionService,
              targetSystem,
              targetComponent,
            );
            await Future.delayed(const Duration(milliseconds: 200));
          }

          // 先保存到 EEPROM 再重启，否则重启后飞控从 EEPROM 读出旧值（如 ARMING_RUDDER=1），仍会误解锁
          if (mounted)
            setState(() => _importStatusText = _localeText(
                zh: AppText.ui('正在保存到飞控存储...'),
                en: 'Saving to flight controller storage...'));
          await _saveParametersToEeprom();
          await Future.delayed(saveToEepromWaitAfter); // 方案 A：保存后等待再重启

          // 根参数设置完成后，自动重启并继续设置剩余参数、二次重启（无需用户确认）
          if (rootErrorCount > 0 && mounted) {
            CustomAlert.showWarning(
              context,
              _localeText(
                  zh: '${AppText.ui('根参数设置完成：成功 ')}${rootSuccessCount}${AppText.ui('，失败 ')}${rootErrorCount}${AppText.ui('\n正在自动重启并继续导入剩余参数...')}',
                  en: 'Root parameters: succeeded $rootSuccessCount, failed $rootErrorCount\nRebooting automatically and continuing with remaining parameters...'),
              duration: const Duration(seconds: 2),
            );
          }
          await _rebootFlightController(
            provider,
            pendingParamsAfterReboot: otherParams,
            skipConfirm: true,
            armingRudderToRestore: armingRudderResult,
          );

          // 根参数设置完成，不继续导入其他参数
          return;
        }
      }

      // 如果没有根参数或根参数已设置，继续导入其他参数
      if (otherParams.isEmpty) {
        if (!mounted) return;
        CustomAlert.showWarning(
            context,
            _localeText(
                zh: AppText.ui('没有可导入的参数（仅包含根参数，且已设置）'),
                en: 'No parameters need to be imported (only root parameters exist and are already set)'));
        return;
      }

      // 确认对话框
      if (!mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        barrierDismissible: true, // 允许点击外部关闭，提高老设备可用性
        builder: (context) {
          final localizations = AppLocalizations.of(context)!;
          return AlertDialog(
            title: Text(localizations.confirmImport),
            content: Text(
              _localeText(
                  zh: '${AppText.ui('将向飞控导入 ')}${otherParams.length}${AppText.ui(' 个参数\n此操作会修改飞控参数，是否继续？')}',
                  en: '${otherParams.length} parameters will be imported to the flight controller\nThis operation will modify flight controller parameters. Continue?'),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(localizations.cancel),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(localizations.confirm),
              ),
            ],
          );
        },
      );

      if (confirmed != true) {
        return;
      }

      // 开始导入
      if (!mounted) return;
      setState(() {
        _isImportingParameters = true;
        _importProgress = 0.0;
        _importStatusText =
            _localeText(zh: AppText.tr('正在准备导入...', 'Preparing import...'), en: 'Preparing import...');
      });

      provider.setSuppressLockStateUpdate(true); // 写参期间不更新界面锁定状态，避免误显示「已解锁」
      provider.clearParametersAndStopRefresh();
      _clearParameterPageLocalCache();

      final fcT = provider.resolveMavlinkAutopilotCommandTarget();
      final targetSystem = fcT.$1;
      final targetComponent = fcT.$2;

      final armingRudderResult =
          await ParamImportArmingHelper.suppressArmingRudderBeforeImport(
        connectionService,
        targetSystem,
        targetComponent,
        provider.parameters,
        [otherParams],
      );
      await ParamImportArmingHelper.suppressArmingRequireBeforeImport(
        connectionService,
        targetSystem,
        targetComponent,
        provider.parameters,
        [otherParams],
      );
      // 立即保存，使 ARMING_RUDDER=0 写入 EEPROM，避免后续写参触发飞控重启时从 EEPROM 读出旧值导致真解锁
      if (connectionService.isConnected && mounted) {
        setState(() => _importStatusText = _localeText(
            zh: AppText.ui('正在保存到飞控存储...'), en: 'Saving to flight controller storage...'));
        await _saveParametersToEeprom();
        await Future.delayed(saveToEepromWaitAfter); // 方案 A：保存后等待再继续
        await MavlinkCommandBuilder.sendForceDisarmCommand(
            connectionService, targetSystem, targetComponent);
        await Future.delayed(const Duration(milliseconds: 200));
      }

      const int paramType = 9; // MAV_PARAM_TYPE_REAL32
      final totalParams = otherParams.length;
      int currentIndex = 0;
      int successCount = 0;
      int errorCount = 0;
      var lastImportUiFlush = DateTime.fromMillisecondsSinceEpoch(0);

      for (final entry in otherParams.entries) {
        currentIndex++;

        // 方案 C：写入易触发重启的参数（如 SERIALx_PROTOCOL）前再保存+强制上锁，降低中途重启后误解锁概率
        if (entry.key.startsWith('SERIAL') &&
            entry.key.endsWith('_PROTOCOL') &&
            connectionService.isConnected) {
          await MavlinkCommandBuilder.saveParametersToEeprom(
              connectionService, targetSystem, targetComponent);
          await MavlinkCommandBuilder.sendForceDisarmCommand(
              connectionService, targetSystem, targetComponent);
          await Future.delayed(const Duration(milliseconds: 200));
        }

        debugPrint('📤 [导入参数] 设置参数: ${entry.key} = ${entry.value}');
        final result = await MavlinkCommandBuilder.setParam(
          connectionService,
          targetSystem,
          targetComponent,
          entry.key,
          entry.value,
          paramType,
        );
        if (result) {
          successCount++;
          debugPrint('✅ [导入参数] 参数设置成功: ${entry.key} = ${entry.value}');
          final existingType = provider.getParameterType(entry.key);
          provider.updateParameter(
            entry.key,
            entry.value,
            existingType ?? 9,
            false,
          );
        } else {
          errorCount++;
          debugPrint('❌ [导入参数] 参数设置失败: ${entry.key} = ${entry.value}');
        }
        _maybeFlushImportUi(
          provider: provider,
          lastFlush: lastImportUiFlush,
          currentIndex: currentIndex,
          totalParams: totalParams,
          paramKey: entry.key,
          onFlushed: (t) => lastImportUiFlush = t,
        );
        // 每约 100 个参数发送一次强制上锁，防止写参过程中飞控重启后误解锁
        if (currentIndex % 100 == 0 && connectionService.isConnected) {
          await MavlinkCommandBuilder.sendForceDisarmCommand(
              connectionService, targetSystem, targetComponent);
          await Future.delayed(const Duration(milliseconds: 100));
        }
        await Future.delayed(_importParamSetDelay);
      }

      provider.notifyParameterListeners();

      if (mounted) {
        setState(() {
          _isImportingParameters = false;
          _importProgress = 1.0;
          _importStatusText = _localeText(zh: AppText.tr('导入完成', 'Import complete'), en: 'Import complete');
        });
      }

      debugPrint(
          '📊 [导入参数] 导入完成: 成功 $successCount 个, 失败 $errorCount 个, 总计 $totalParams 个');

      // 导入完成，发送强制上锁命令，避免写参期间杆式误判解锁导致界面显示“已解锁”
      if (successCount > 0 && connectionService.isConnected) {
        debugPrint('🔒 [导入参数] 导入完成，发送强制上锁命令…');
        await MavlinkCommandBuilder.sendForceDisarmCommand(
          connectionService,
          targetSystem,
          targetComponent,
        );
        await Future.delayed(const Duration(milliseconds: 200));
      }

      // 与快速设置一致：先保存到 EEPROM，再自动执行二次重启（无需用户确认）
      if (successCount > 0) {
        if (!mounted) return;
        setState(() => _importStatusText = _localeText(
            zh: AppText.ui('正在保存到飞控存储...'), en: 'Saving to flight controller storage...'));
        await _saveParametersToEeprom();
        await Future.delayed(saveToEepromWaitAfter); // 方案 A：保存后等待再重启
        provider.resumeParameterRefresh();
        await _rebootFlightController(
          provider,
          doSecondRebootAfterReconnect: true,
          armingRudderToRestore: armingRudderResult,
        );
      } else {
        final restoreValue =
            armingRudderResult.intended ?? armingRudderResult.original;
        await ParamImportArmingHelper.restoreArmingRudderAfterImport(
          connectionService,
          targetSystem,
          targetComponent,
          restoreValue,
        );
        provider.resumeParameterRefresh();
        provider.setSuppressLockStateUpdate(false); // 导入结束（无成功写入），恢复锁定状态显示
        if (!mounted) return;
        CustomAlert.showWarning(
            context,
            AppLocalizations.of(context)!
                .parameterImportCompletedNoReboot(successCount, errorCount),
            duration: const Duration(seconds: 3));
      }
    } catch (e) {
      provider.setSuppressLockStateUpdate(false); // 导入异常时恢复
      if (!mounted) return;
      CustomAlert.showError(
          context, AppLocalizations.of(context)!.parameterImportFailed('$e'));
    }
  }

  /// 导出参数（保存为.param文件）
  Future<void> _exportParameters(TelemetryProvider provider) async {
    try {
      final parameters = provider.parameters;
      if (parameters.isEmpty) {
        CustomAlert.showWarning(
            context, AppLocalizations.of(context)!.parameterNoParamsToExport);
        return;
      }

      // 构建.param文件内容
      final buffer = StringBuffer();
      buffer.writeln('# Parameter file for ArduPilot');
      buffer.writeln('# Generated by AGC GCS');
      buffer.writeln('# Format: PARAM_NAME,value');
      buffer.writeln('');

      final sortedParams = parameters.entries.toList()
        ..sort((a, b) => a.key.compareTo(b.key));

      for (final entry in sortedParams) {
        buffer.writeln('${entry.key},${entry.value}');
      }

      final fileContent = buffer.toString();
      final fileBytes = utf8.encode(fileContent);

      String? outputPath = await FilePicker.platform.saveFile(
        dialogTitle: AppLocalizations.of(context)!.saveParameterFile,
        fileName: 'parameters_${DateTime.now().millisecondsSinceEpoch}.param',
        type: FileType.custom,
        allowedExtensions: ['param'],
        bytes: Uint8List.fromList(fileBytes),
      );
      if (!mounted) return;

      if (outputPath == null) {
        return;
      }

      if (!outputPath.endsWith('.param')) {
        outputPath = '$outputPath.param';
      }

      try {
        final file = File(outputPath);
        await file.writeAsString(fileContent, encoding: utf8);
      } catch (e) {
        // 如果文件已由saveFile保存，忽略错误
      }

      if (!mounted) return;
      final localizations = AppLocalizations.of(context)!;
      CustomAlert.showSuccess(
          context, localizations.parameterExportedTo(path.basename(outputPath)),
          duration: const Duration(seconds: 2));
    } catch (e) {
      if (!mounted) return;
      CustomAlert.showError(
          context, AppLocalizations.of(context)!.parameterExportFailed('$e'));
    }
  }

  /// 重置所有参数为默认值（对应MP中重置所有参数的命令）
  /// 通过设置FORMAT_VERSION和SYSID_SW_MREV为0，然后重启飞控来实现
  Future<void> _resetAllParameters(TelemetryProvider provider) async {
    final connectionService = ConnectionService();
    if (!connectionService.isConnected) {
      CustomAlert.showError(context,
          AppLocalizations.of(context)!.parameterCannotResetNotConnected);
      return;
    }

    // 确认对话框
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (context) {
        final localizations = AppLocalizations.of(context)!;
        return AlertDialog(
          backgroundColor: Theme.of(context).brightness == Brightness.dark
              ? Theme.of(context).colorScheme.surfaceContainerHighest
              : Colors.white,
          surfaceTintColor: Colors.transparent,
          title: Text(
            AppLocalizations.of(context)!.parameterConfirmResetAllTitle,
            style: TextStyle(color: Theme.of(context).colorScheme.onSurface),
          ),
          content: Text(
            AppLocalizations.of(context)!.parameterConfirmResetAllContent,
            style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(localizations.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              style: TextButton.styleFrom(
                foregroundColor: AgcStatus.danger,
              ),
              child: Text(AppLocalizations.of(context)!.confirmReset),
            ),
          ],
        );
      },
    );

    if (confirmed != true) {
      return;
    }

    debugPrint('🔄 [参数重置] 开始重置飞控参数为默认值（参考MP实现）...');

    try {
      // 1. 设置FORMAT_VERSION和SYSID_SW_MREV为0
      // 这是ArduPilot识别需要重置参数的标志
      // 当飞控检测到这些参数为0时，会在启动时擦除所有参数并恢复为默认值
      debugPrint('📤 [参数重置] 设置FORMAT_VERSION = 0（参数重置标志）');
      final formatVersionSuccess =
          await widget.setParameterSync('FORMAT_VERSION', 0.0);
      if (!formatVersionSuccess) {
        debugPrint('⚠️ [参数重置] 设置FORMAT_VERSION失败，继续尝试设置SYSID_SW_MREV');
      }
      await Future.delayed(const Duration(milliseconds: 200));

      debugPrint('📤 [参数重置] 设置SYSID_SW_MREV = 0（参数重置标志）');
      final sysidSuccess = await widget.setParameterSync('SYSID_SW_MREV', 0.0);
      if (!sysidSuccess) {
        debugPrint('⚠️ [参数重置] 设置SYSID_SW_MREV失败，但继续执行重启');
      }

      // 等待参数写入完成
      await Future.delayed(const Duration(milliseconds: 1000));

      // 2. 清除本地缓存的参数
      provider.clearParametersAndStopRefresh();
      _clearParameterPageLocalCache();
      debugPrint('✅ [参数重置] 本地参数缓存已清除');

      // 3. 发送重启命令
      debugPrint('📤 [参数重置] 发送飞控重启命令...');
      final fcT = provider.resolveMavlinkAutopilotCommandTarget();
      final targetSystem = fcT.$1;
      final targetComponent = fcT.$2;

      final rebootSuccess = await MavlinkCommandBuilder.sendRebootCommand(
        connectionService,
        targetSystem,
        targetComponent,
      );

      if (rebootSuccess) {
        debugPrint('✅ [参数重置] 飞控重启命令已发送');
        debugPrint('ℹ️ [参数重置] 飞控将在重启时检测到FORMAT_VERSION=0和SYSID_SW_MREV=0');
        debugPrint('ℹ️ [参数重置] 飞控将自动擦除所有参数并恢复为默认值');

        provider.setSuppressLockStateUpdate(true);
        final overlayNav = Navigator.of(context);
        final statusText = ValueNotifier<String>(
          _localeText(
            zh: AppText.ui('飞控正在重启，等待 USB 重新连接...'),
            en: 'Flight controller is rebooting. Waiting for USB reconnection...',
          ),
        );
        if (mounted) {
          showDialog<void>(
            context: context,
            barrierDismissible: false,
            builder: (ctx) => RebootWaitingOverlayDialog(
              primaryText: statusText,
              secondaryText: _localeText(
                zh: AppText.ui('Windows USB 将自动关闭旧串口并重新枚举\n重连成功后再加载默认参数'),
                en: 'On Windows USB the old port will close and re-enumerate\nDefault parameters load after reconnect',
              ),
            ),
          );
        }

        debugPrint('⏳ [参数重置] 等待飞控重启与主动重连...');
        final reconnectTask = connectionService.scheduleReconnectAfterFcReboot();
        final reconnected = await reconnectTask;

        if (!mounted) return;

        if (!reconnected) {
          provider.setSuppressLockStateUpdate(false);
          if (overlayNav.mounted) overlayNav.pop();
          debugPrint('⚠️ [参数重置] 主动重连失败');
          CustomAlert.showWarning(
            context,
            _localeText(
              zh: AppText.ui('飞控已重启，但自动重连未成功。\n请手动拔插 USB 或在连接设置中重新连接，连接成功后再点「刷新参数」。\n请勿在未连接时继续操作，以免界面卡住。'),
              en: 'The flight controller rebooted but auto-reconnect failed.\nReconnect USB or use Connection settings, then refresh parameters.\nAvoid further actions while disconnected to prevent the UI from freezing.',
            ),
            duration: const Duration(seconds: 6),
          );
          return;
        }

        debugPrint('✅ [参数重置] 飞控已重新连接');
        statusText.value = _localeText(
          zh: AppText.ui('已重连，等待飞控就绪并加载默认参数...'),
          en: 'Reconnected. Waiting for FC ready and loading defaults...',
        );

        await provider.waitForFcReadyAfterReconnect(
          heartbeatTimeout: const Duration(seconds: 15),
          postHeartbeatDelay: const Duration(seconds: 3),
        );
        if (!mounted) return;

        provider.clearArmedStateForParamImport();
        debugPrint('📤 [参数重置] 重新请求参数列表...');
        provider.requestParameterList(force: true);

        const loadTimeout = Duration(seconds: 45);
        const pollInterval = Duration(milliseconds: 500);
        final deadline = DateTime.now().add(loadTimeout);
        while (DateTime.now().isBefore(deadline)) {
          await Future.delayed(pollInterval);
          if (!mounted) return;
          if (!provider.isLoadingParameters ||
              provider.parameterLoadProgress >= 1.0) {
            break;
          }
        }

        provider.setSuppressLockStateUpdate(false);
        if (overlayNav.mounted) overlayNav.pop();

        final loadDone = !provider.isLoadingParameters ||
            provider.parameterLoadProgress >= 1.0;
        debugPrint('✅ [参数重置] 参数重置流程完成 (加载${loadDone ? "已完成" : "超时"})');
        if (mounted) {
          if (loadDone) {
            CustomAlert.showSuccess(
              context,
              AppLocalizations.of(context)!.parameterResetCompletedAllRestored,
              duration: const Duration(seconds: 3),
            );
          } else {
            CustomAlert.showSuccess(
              context,
              AppLocalizations.of(context)!
                  .parameterResetCompletedPartialStillLoading,
              duration: const Duration(seconds: 4),
            );
          }
        }
      } else {
        debugPrint('❌ [参数重置] 飞控Failed to send reboot command');
        if (mounted) {
          CustomAlert.showError(
              context,
              AppLocalizations.of(context)!
                  .parameterResetFailedCannotSendReboot);
        }
      }
    } catch (e) {
      debugPrint('❌ [参数重置] Parameter reset failed: $e');
      if (mounted) {
        CustomAlert.showError(
            context, AppLocalizations.of(context)!.parameterResetFailed('$e'));
      }
    }
  }

  /// 重启飞控
  /// [pendingParamsAfterReboot] 可选，重连成功后自动导入的剩余参数（根参数场景）
  /// [skipConfirm] 为 true 时仅发重启命令，不弹确认框（用于二次重启等）
  /// [doSecondRebootAfterReconnect] 可选，重连后执行二次重启（与快速设置一致，用于导入参数等）
  /// [armingRudderToRestore] 写参前屏蔽 ARMING_RUDDER 的恢复值，流程结束时恢复
  /// ARMING_REQUIRE 导入期间强制为 1，导入后不恢复（始终保留为 1）
  Future<void> _rebootFlightController(
    TelemetryProvider provider, {
    Map<String, double>? pendingParamsAfterReboot,
    bool skipConfirm = false,
    bool doSecondRebootAfterReconnect = false,
    ({double? original, double? intended})? armingRudderToRestore,
  }) async {
    final connectionService = ConnectionService();
    if (!connectionService.isConnected) {
      CustomAlert.showError(context,
          AppLocalizations.of(context)!.parameterCannotRebootNotConnected);
      return;
    }

    if (!skipConfirm) {
      final confirmed = await showDialog<bool>(
        context: context,
        barrierDismissible: true, // 允许点击外部关闭，提高老设备可用性
        builder: (context) {
          final localizations = AppLocalizations.of(context)!;
          return AlertDialog(
            title: Text(localizations.confirmReboot),
            content: Text(
              localizations.parameterRebootConfirmDisconnectHint(
                  localizations.confirmRebootFc),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(localizations.cancel),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(localizations.confirm),
              ),
            ],
          );
        },
      );
      if (confirmed != true) return;
    }

    final fcT = provider.resolveMavlinkAutopilotCommandTarget();
    final targetSystem = fcT.$1;
    final targetComponent = fcT.$2;

    final result = await MavlinkCommandBuilder.sendRebootCommand(
      connectionService,
      targetSystem,
      targetComponent,
    );
    if (!mounted) return;

    if (result) {
      connectionService.scheduleReconnectAfterFcReboot();
      final hasPending = pendingParamsAfterReboot != null &&
          pendingParamsAfterReboot.isNotEmpty;
      final overlayNav = Navigator.of(context);

      if (hasPending) {
        provider.setSuppressAutoParamRequest(true); // 写第二批期间抑制重连后自动拉参，避免覆盖
        provider.setSuppressLockStateUpdate(true); // 写参数期间不更新界面锁定状态，避免误显示「已解锁」
        final statusText = ValueNotifier<String>(
            AppLocalizations.of(context)!.parameterFcRebootingPleaseWait);
        final progressNotifier = ValueNotifier<double?>(null);
        final progressLabelNotifier = ValueNotifier<String?>(null);
        showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => RebootWaitingOverlayDialog(
            primaryText: statusText,
            secondaryText: _localeText(
                zh: '${AppText.ui('重启后将自动继续导入剩余参数\n将自动导入 ')}${pendingParamsAfterReboot!.length}${AppText.ui(' 个剩余参数')}',
                en: 'After reboot, remaining parameters will continue automatically\n${pendingParamsAfterReboot!.length} remaining parameters will be imported automatically'),
            progressNotifier: progressNotifier,
            progressLabelNotifier: progressLabelNotifier,
          ),
        );
        _isWaitingForReboot = true;
        _rebootMonitorTimer?.cancel();
        _rebootMonitorTimer = Timer(const Duration(seconds: 75), () {
          if (mounted && _isWaitingForReboot) {
            setState(() => _isWaitingForReboot = false);
            provider.setSuppressAutoParamRequest(false);
            provider.setSuppressLockStateUpdate(false);
            if (overlayNav.mounted) overlayNav.pop();
            CustomAlert.showWarning(
                context,
                _localeText(
                    zh: AppText.ui('自动重连失败，请在连接设置中手动重连并在连接成功后刷新。'),
                    en: 'Auto reconnect failed. Please reconnect manually in connection settings and refresh after connection succeeds.'),
                duration: const Duration(seconds: 5));
          }
        });
        Timer.periodic(const Duration(milliseconds: 500), (timer) {
          if (!mounted || !_isWaitingForReboot) {
            timer.cancel();
            return;
          }
          if (connectionService.isConnected &&
              !connectionService.isFcRebootReconnectInProgress) {
            timer.cancel();
            _rebootMonitorTimer?.cancel();
            final pending = pendingParamsAfterReboot;
            final fcReconnect = provider.resolveMavlinkAutopilotCommandTarget();
            final ts = fcReconnect.$1;
            final tc = fcReconnect.$2;
            // 方案 D：重连后立即发一次强制上锁，缩短“已连接但未上锁”的时间窗口
            MavlinkCommandBuilder.sendForceDisarmCommand(
                connectionService, ts, tc);
            Future.delayed(const Duration(milliseconds: 500), () async {
              if (!connectionService.isConnected) return;
              await provider.waitForFcReadyAfterReconnect(
                heartbeatTimeout: const Duration(seconds: 10),
                postHeartbeatDelay: const Duration(seconds: 5),
                onFirstHeartbeat: () {
                  if (connectionService.isConnected) {
                    MavlinkCommandBuilder.sendForceDisarmCommand(
                        connectionService, ts, tc);
                  }
                },
              );
              if (!connectionService.isConnected) return;
              _isWaitingForReboot = false;
              provider.clearArmedStateForParamImport();
              // 必须先写剩余参数再拉全量：若先 requestParameterList()，FC 回包会用旧参数覆盖刚写入的剩余参数（与下载网络配置一致）
              if (pending == null || pending.isEmpty) {
                provider.setSuppressLockStateUpdate(false);
                provider.requestParameterList();
                if (overlayNav.mounted) overlayNav.pop();
                if (mounted)
                  CustomAlert.showSuccess(
                      context,
                      _localeText(
                          zh: AppText.ui('已重连，正在自动加载参数...'),
                          en: 'Reconnected, auto-loading parameters...'),
                      duration: const Duration(seconds: 2));
                return;
              }
              statusText.value = _localeText(
                  zh: AppText.ui('正在自动导入剩余参数...'),
                  en: 'Auto-importing remaining parameters...');
              progressNotifier.value = 0.0;
              progressLabelNotifier.value = '0 / ${pending.length}';
              provider.clearParametersAndStopRefresh();
              provider
                  .clearArmedStateForParamImport(); // 方案 B：开始写第二批前再次清除 armed
              // 方案 B：第二批写参前再次确保上锁 + ARMING_RUDDER=0 + 保存 + 强制上锁，避免第一次保存未生效或重启后 EEPROM 仍为旧值
              statusText.value = _localeText(
                  zh: AppText.ui('正在确保未解锁状态...'), en: 'Ensuring disarmed state...');
              if (connectionService.isConnected) {
                await MavlinkCommandBuilder.sendForceDisarmCommand(
                    connectionService, ts, tc);
              }
              await ParamImportArmingHelper.suppressArmingRudderBeforeImport(
                connectionService,
                ts,
                tc,
                provider.parameters,
                [pending],
              );
              await ParamImportArmingHelper.suppressArmingRequireBeforeImport(
                connectionService,
                ts,
                tc,
                provider.parameters,
                [pending],
              );
              if (connectionService.isConnected) {
                await MavlinkCommandBuilder.saveParametersToEeprom(
                    connectionService, ts, tc);
                await Future.delayed(saveToEepromWaitAfter); // 方案 A：保存后等待再写第二批
                await MavlinkCommandBuilder.sendForceDisarmCommand(
                    connectionService, ts, tc);
                await Future.delayed(const Duration(milliseconds: 300));
              }
              statusText.value = _localeText(
                  zh: AppText.ui('正在自动导入剩余参数...'),
                  en: 'Auto-importing remaining parameters...');
              int successCount = 0;
              int errorCount = 0;
              const paramType = 9;
              final total = pending.length;
              int idx = 0;
              var lastBatchUiFlush = DateTime.fromMillisecondsSinceEpoch(0);
              for (final entry in pending.entries) {
                // 方案 C：写入易触发重启的参数（如 SERIALx_PROTOCOL）前再保存+强制上锁
                if (entry.key.startsWith('SERIAL') &&
                    entry.key.endsWith('_PROTOCOL') &&
                    connectionService.isConnected) {
                  await MavlinkCommandBuilder.saveParametersToEeprom(
                      connectionService, ts, tc);
                  await MavlinkCommandBuilder.sendForceDisarmCommand(
                      connectionService, ts, tc);
                  await Future.delayed(const Duration(milliseconds: 200));
                }
                final ok = await MavlinkCommandBuilder.setParam(
                  connectionService,
                  ts,
                  tc,
                  entry.key,
                  entry.value,
                  paramType,
                );
                if (ok) {
                  successCount++;
                  final existingType = provider.getParameterType(entry.key);
                  provider.updateParameter(
                    entry.key,
                    entry.value,
                existingType ?? 9,
                false,
              );
                } else {
                  errorCount++;
                }
                idx++;
                _maybeFlushImportUi(
                  provider: provider,
                  lastFlush: lastBatchUiFlush,
                  currentIndex: idx,
                  totalParams: total,
                  paramKey: entry.key,
                  onFlushed: (t) => lastBatchUiFlush = t,
                  progressNotifier: progressNotifier,
                  progressLabelNotifier: progressLabelNotifier,
                );
                await Future.delayed(_importParamSetDelay);
              }
              provider.notifyParameterListeners();
              provider.resumeParameterRefresh();
              provider.setSuppressAutoParamRequest(false); // 第二批已写完，允许后续自动拉参
              progressNotifier.value = null;
              progressLabelNotifier.value = null;
              statusText.value = _localeText(
                  zh: AppText.ui('参数已保存，正在执行第二次重启...'),
                  en: 'Parameters saved, performing second reboot...');
              // 导入完成，发送强制上锁命令，避免写参期间杆式误判解锁导致界面显示“已解锁”
              if (connectionService.isConnected) {
                debugPrint('🔒 [导入参数] 第二批参数已写完，发送强制上锁命令…');
                await MavlinkCommandBuilder.sendForceDisarmCommand(
                  connectionService,
                  ts,
                  tc,
                );
                await Future.delayed(const Duration(milliseconds: 200));
              }
              await _saveParametersToEeprom();
              await _rebootFlightController(
                provider,
                skipConfirm: true,
                armingRudderToRestore: armingRudderToRestore,
              );
              provider.setSuppressLockStateUpdate(false);
              if (overlayNav.mounted) overlayNav.pop();
              if (mounted) {
                CustomAlert.showSuccess(
                  context,
                  _localeText(
                      zh: '${AppText.ui('参数导入完成。成功：')}${successCount}${AppText.ui('，失败：')}${errorCount}',
                      en: 'Parameter import completed. Success: $successCount, Failed: $errorCount'),
                  duration: const Duration(seconds: 3),
                );
              }
            });
          }
        });
      } else if (doSecondRebootAfterReconnect) {
        // 与快速设置一致：二次重启流程（参数已保存，首次重启后重连再二次重启）
        provider.setSuppressLockStateUpdate(true);
        final statusText = ValueNotifier<String>(_localeText(
            zh: AppText.ui('飞控正在重启，请稍候...'),
            en: 'Flight controller rebooting, please wait...'));
        showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => RebootWaitingOverlayDialog(
            primaryText: statusText,
            secondaryText: _localeText(
                zh: AppText.ui('重连后将自动执行第二次重启，以确保参数生效'),
                en: 'A second reboot will run automatically after reconnect to ensure parameters take effect'),
          ),
        );
        _isWaitingForReboot = true;
        _rebootMonitorTimer?.cancel();
        _rebootMonitorTimer = Timer(const Duration(seconds: 75), () {
          if (mounted && _isWaitingForReboot) {
            setState(() => _isWaitingForReboot = false);
            provider.setSuppressLockStateUpdate(false);
            if (overlayNav.mounted) overlayNav.pop();
            CustomAlert.showWarning(
                context,
                _localeText(
                    zh: AppText.ui('自动重连失败，请在连接设置中手动重连并在连接成功后刷新。'),
                    en: 'Auto reconnect failed. Please reconnect manually in connection settings and refresh after connection succeeds.'),
                duration: const Duration(seconds: 5));
          }
        });
        Timer.periodic(const Duration(milliseconds: 500), (timer) async {
          if (!mounted || !_isWaitingForReboot) {
            timer.cancel();
            return;
          }
          if (connectionService.isConnected &&
              !connectionService.isFcRebootReconnectInProgress) {
            timer.cancel();
            _rebootMonitorTimer?.cancel();
            await provider.waitForFcReadyAfterReconnect(
              heartbeatTimeout: const Duration(seconds: 10),
              postHeartbeatDelay: const Duration(seconds: 5),
            );
            if (!mounted || !connectionService.isConnected) return;
            _isWaitingForReboot = false;
            provider.clearArmedStateForParamImport();
            provider.requestParameterList();
            statusText.value = _localeText(
                zh: AppText.ui('参数已保存，正在执行第二次重启...'),
                en: 'Parameters saved, performing second reboot...');
            final mavTarget = provider.resolveMavlinkAutopilotCommandTarget();
            final restoreVal = armingRudderToRestore?.intended ??
                armingRudderToRestore?.original;
            if (restoreVal != null) {
              await ParamImportArmingHelper.restoreArmingRudderAfterImport(
                connectionService,
                mavTarget.$1,
                mavTarget.$2,
                restoreVal,
              );
              await MavlinkCommandBuilder.saveParametersToEeprom(
                connectionService,
                mavTarget.$1,
                mavTarget.$2,
              );
              await Future.delayed(const Duration(milliseconds: 300));
            }
            await MavlinkCommandBuilder.sendRebootCommand(
              connectionService,
              mavTarget.$1,
              mavTarget.$2,
            );
            provider.setSuppressLockStateUpdate(false);
            if (overlayNav.mounted) overlayNav.pop();
            if (mounted) {
              CustomAlert.showSuccess(
                  context,
                  _localeText(
                      zh: AppText.ui('参数导入完成，已执行第二次重启'),
                      en: 'Parameter import completed, second reboot executed'),
                  duration: const Duration(seconds: 3));
            }
          }
        });
      } else {
        provider.setSuppressLockStateUpdate(true);
        final statusText = ValueNotifier<String>(
            AppLocalizations.of(context)!.parameterFcRebootingPleaseWait);
        showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => RebootWaitingOverlayDialog(
            primaryText: statusText,
            secondaryText: _localeText(
              zh: AppText.ui('正在等待 USB 重新连接，连接成功后将自动加载参数'),
              en: 'Waiting for USB to reconnect. Parameters will load automatically after reconnection.',
            ),
          ),
        );
        CustomAlert.showSuccess(context,
            AppLocalizations.of(context)!.parameterRebootCommandSentAutoLoad,
            duration: const Duration(seconds: 3));
        _isWaitingForReboot = true;
        _rebootMonitorTimer?.cancel();
        _rebootMonitorTimer = Timer(const Duration(seconds: 75), () {
          if (mounted && _isWaitingForReboot) {
            setState(() => _isWaitingForReboot = false);
            provider.setSuppressLockStateUpdate(false);
            if (overlayNav.mounted) overlayNav.pop();
            CustomAlert.showWarning(
                context,
                AppLocalizations.of(context)!
                    .parameterAutoReconnectFailedManualReconnect,
                duration: const Duration(seconds: 5));
          }
        });
        Timer.periodic(const Duration(milliseconds: 500), (timer) async {
          if (!mounted || !_isWaitingForReboot) {
            timer.cancel();
            return;
          }
          if (connectionService.isConnected &&
              !connectionService.isFcRebootReconnectInProgress) {
            timer.cancel();
            _rebootMonitorTimer?.cancel();
            setState(() => _isWaitingForReboot = false);
            final restoreVal = armingRudderToRestore?.intended ??
                armingRudderToRestore?.original;
            if (restoreVal != null) {
              await ParamImportArmingHelper.restoreArmingRudderAfterImport(
                connectionService,
                targetSystem,
                targetComponent,
                restoreVal,
              );
            }
            if (!mounted) return;
            provider.setSuppressLockStateUpdate(false);
            provider.clearArmedStateForParamImport();
            provider.requestParameterList();
            if (overlayNav.mounted) overlayNav.pop();
            if (mounted) {
              CustomAlert.showSuccess(context,
                  AppLocalizations.of(context)!.parameterReconnectedAutoLoading,
                  duration: const Duration(seconds: 2));
            }
          }
        });
      }
    } else {
      CustomAlert.showError(
          context, AppLocalizations.of(context)!.parameterFailedToSendReboot);
    }
  }
}
