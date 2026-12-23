import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/telemetry_provider.dart';
import '../../services/fc_settings_param_manifest.dart';
import '../../services/connection_service.dart';
import '../../protocol/mavlink_command_builder.dart';
import '../../utils/vehicle_type_detector.dart';
import '../../services/parameter_metadata_service.dart';
import '../../services/parameter_translation_service.dart';
import '../../services/ap_enum_catalog_service.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../../utils/settings_input_focus_scope.dart';
import '../../config/app_theme.dart';
import '../../config/app_breakpoints.dart';
import '../../widgets/parameter_load_circular_indicator.dart';
import '../../widgets/flight_control/fc_settings_ui.dart';
import '../../widgets/flight_control/parameter_tile.dart';
import '../../models/screen_context.dart';
import '../../providers/ai_context_registry_provider.dart';
import '../../utils/custom_alert.dart';
import '../../theme/agc_tokens.dart';
import '../../firmware/apm/ap_copter_47_parameter_profile.dart';
import '../../firmware/apm/ap_param_unit_spec.dart';
import '../../utils/ap_firmware_version.dart';
import '../../utils/app_text.dart';

/// 失控设置状态数据（用于Selector优化性能）
class _FailsafeSettingsSelectorState {
  final Set<String> failsafeParamNames; // 只保存失控参数名集合，而不是所有参数值
  final bool isLoading;

  _FailsafeSettingsSelectorState({
    required this.failsafeParamNames,
    required this.isLoading,
  });
}

/// 失控设置面板布局度量（基于内容区宽度，而非全屏宽度）
class _FailsafeLayoutMetrics {
  const _FailsafeLayoutMetrics(this.maxWidth, {this.portrait = false});

  final double maxWidth;
  final bool portrait;

  bool get isNarrow => portrait || maxWidth < 520;
  bool get isWide => maxWidth >= 720;

  int get columns {
    if (portrait || maxWidth < 400) return 1;
    if (maxWidth >= 720) return 3;
    if (maxWidth >= 400) return 2;
    return 1;
  }

  double get sectionGap => isNarrow ? 8 : 12;
  double get afterIntroGap => isNarrow ? 6 : 10;
  double get fieldRowGap => isNarrow ? 6 : 8;
  double get titleBodyGap => isNarrow ? 6 : 10;
  double get wrapSpacing => columns >= 3 ? 12 : 8;
  double get wrapRunSpacing => isNarrow ? 6 : 10;

  EdgeInsets get pagePadding => EdgeInsets.fromLTRB(
        isNarrow ? 8 : 12,
        isNarrow ? 4 : 8,
        isNarrow ? 8 : 12,
        isNarrow ? 8 : 12,
      );

  EdgeInsets get cardPadding => EdgeInsets.symmetric(
        horizontal: isNarrow ? 8 : 12,
        vertical: isNarrow ? 6 : 10,
      );

  bool get compactInputs => isNarrow || maxWidth < 640;
  double get labelFontSize => compactInputs ? 11.5 : 13;
  double get inputFontSize => compactInputs ? 12 : 13;
  double get titleFontSize => isNarrow ? 14 : 16;
  double get sectionTitleFontSize => isNarrow ? 12.5 : 14;

  EdgeInsets get inputPadding => EdgeInsets.symmetric(
        horizontal: compactInputs ? 8 : 12,
        vertical: compactInputs ? 4 : 8,
      );

  double itemWidth(int columnCount) {
    final cols = columnCount.clamp(1, 3);
    final inner = maxWidth - cardPadding.horizontal * 2;
    final gap = cols > 1 ? wrapSpacing * (cols - 1) : 0;
    return (inner - gap) / cols;
  }
}

/// 失控设置Widget
class FailsafeSettings extends StatefulWidget {
  final Future<bool> Function(String, double) setParameterSync;
  final Map<String, TextEditingController> failsafeInputControllers;
  final Map<String, FocusNode> failsafeInputFocusNodes;
  final Set<String> failsafeInputFocusNodesAdded;
  final bool? localFsGcsEnable;
  final int? lastSyncedFsGcsEnable;
  final Map<String, dynamic>? failsafeLocalParameters;
  final ValueChanged<bool?> onLocalFsGcsEnableChanged;
  final ValueChanged<int?> onLastSyncedFsGcsEnableChanged;
  final Function(String key, dynamic value) onFailsafeLocalParametersChanged;
  final VoidCallback loadFailsafeParameters;

  const FailsafeSettings({
    super.key,
    required this.setParameterSync,
    required this.failsafeInputControllers,
    required this.failsafeInputFocusNodes,
    required this.failsafeInputFocusNodesAdded,
    required this.localFsGcsEnable,
    required this.lastSyncedFsGcsEnable,
    required this.failsafeLocalParameters,
    required this.onLocalFsGcsEnableChanged,
    required this.onLastSyncedFsGcsEnableChanged,
    required this.onFailsafeLocalParametersChanged,
    required this.loadFailsafeParameters,
  });

  @override
  State<FailsafeSettings> createState() => _FailsafeSettingsState();
}

class _FailsafeSettingsState extends State<FailsafeSettings> {
  /// 在 initState 缓存：dispose 阶段 element 已停用，
  /// `context.read` 会抛「Looking up a deactivated widget's ancestor」，
  /// 被 catch 吞掉后 `unregister` 其实没执行，注册表会一直持有已销毁页面。
  AiContextRegistryProvider? _aiContextRegistry;

  late Map<String, dynamic>? _failsafeLocalParameters;
  bool _hasUnsavedChanges = false;

  // 正在保存的参数集合（用于防止参数刷新覆盖刚保存的值）
  final Map<String, DateTime> _savingParameters = {}; // 参数名 -> 保存时间
  static const Duration _parameterSaveIgnoreDuration =
      Duration(seconds: 2); // 保存后2秒内忽略该参数的刷新

  // 失控设置更新节流机制（降低刷新频率）
  Timer? _failsafeUpdateTimer;
  Map<String, dynamic>? _pendingParameters;
  static const Duration _failsafeUpdateThrottle =
      Duration(milliseconds: 1000); // 失控设置1000ms更新一次（1秒1次）
  // 保存参数到EEPROM的节流定时器（参数修改后延迟保存）
  Timer? _eepromSaveTimer;
  late Map<String, TextEditingController> _failsafeInputControllers;
  late Map<String, FocusNode> _failsafeInputFocusNodes;
  late Set<String> _failsafeInputFocusNodesAdded;
  late bool? _localFsGcsEnable;
  late int? _lastSyncedFsGcsEnable;
  _FailsafeLayoutMetrics _layout =
      const _FailsafeLayoutMetrics(720, portrait: false);

  /// 根据面板宽度将表单项排成 1/2/3 列
  Widget _buildResponsiveFieldGrid(List<Widget> fields) {
    final layout = _layout;
    final cols = layout.columns;
    final gap = layout.wrapSpacing;
    final rowGap = layout.fieldRowGap;

    if (cols == 1) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < fields.length; i++) ...[
            if (i > 0) SizedBox(height: rowGap),
            fields[i],
          ],
        ],
      );
    }

    if (cols == 2) {
      final rows = <Widget>[];
      for (var i = 0; i < fields.length; i += 2) {
        if (i > 0) rows.add(SizedBox(height: rowGap));
        rows.add(
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: fields[i]),
              if (i + 1 < fields.length) ...[
                SizedBox(width: gap),
                Expanded(child: fields[i + 1]),
              ] else
                const Spacer(),
            ],
          ),
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: rows,
      );
    }

    final itemW = layout.itemWidth(3);
    return Wrap(
      spacing: gap,
      runSpacing: rowGap,
      children: [
        for (final field in fields) SizedBox(width: itemW, child: field),
      ],
    );
  }

  String _t({required String zh, required String en}) =>
      AppText.pick(context, zh: zh, en: en);

  Widget _buildBatteryThresholdGroup({
    required String groupTitle,
    required Color accent,
    required List<Widget> fields,
  }) {
    final layout = _layout;
    return FcSettingsSubSection(
      accent: accent,
      title: groupTitle,
      padding: EdgeInsets.all(layout.isNarrow ? 8 : 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < fields.length; i++) ...[
            if (i > 0) SizedBox(height: layout.fieldRowGap),
            fields[i],
          ],
        ],
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    // 该页在部分宿主（如固件页单独复用）里没有注册表，取不到就跳过——
    // 与之前 dispose 里的 try/catch 行为一致，但不影响正常宿主里的注销。
    try {
      _aiContextRegistry = context.read<AiContextRegistryProvider>();
    } catch (_) {}
    final initStartTime = DateTime.now();
    debugPrint(
        '⏱️ [失控设置] initState开始: ${initStartTime.millisecondsSinceEpoch}');

    _failsafeLocalParameters = widget.failsafeLocalParameters;
    _failsafeInputControllers = widget.failsafeInputControllers;
    _failsafeInputFocusNodes = widget.failsafeInputFocusNodes;
    _failsafeInputFocusNodesAdded = widget.failsafeInputFocusNodesAdded;
    _localFsGcsEnable = widget.localFsGcsEnable;
    _lastSyncedFsGcsEnable = widget.lastSyncedFsGcsEnable;

    // 确保参数元数据已加载（使用triggerMetadataLoad避免阻塞）
    ParameterMetadataService.instance.triggerMetadataLoad();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        context.read<AiContextRegistryProvider>().register(
              ownerToken: this,
              builder: _buildAiScreenContext,
            );
      } catch (e) {
        debugPrint('⚠️ [失控设置] 注册 AiContextRegistryProvider 失败: $e');
      }
    });

    final initEndTime = DateTime.now();
    final initDuration = initEndTime.difference(initStartTime);
    debugPrint('⏱️ [失控设置] initState完成，耗时: ${initDuration.inMilliseconds}ms');
  }

  @override
  void didUpdateWidget(covariant FailsafeSettings oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.failsafeLocalParameters != oldWidget.failsafeLocalParameters) {
      _failsafeLocalParameters = widget.failsafeLocalParameters;
    }
    if (widget.localFsGcsEnable != oldWidget.localFsGcsEnable) {
      _localFsGcsEnable = widget.localFsGcsEnable;
    }
    if (widget.lastSyncedFsGcsEnable != oldWidget.lastSyncedFsGcsEnable) {
      _lastSyncedFsGcsEnable = widget.lastSyncedFsGcsEnable;
    }
  }

  /// 节流更新失控设置参数（降低刷新频率到1000ms）
  void _throttledUpdateFailsafeParameters(Map<String, dynamic> parameters) {
    _pendingParameters = parameters;

    // 取消之前的定时器
    _failsafeUpdateTimer?.cancel();

    // 启动新的定时器，延迟1000ms更新
    _failsafeUpdateTimer = Timer(_failsafeUpdateThrottle, () {
      if (mounted && _pendingParameters != null) {
        setState(() {
          // 触发UI更新
        });
        _pendingParameters = null;
      }
    });
  }

  Future<bool> _setParameterSync(String paramName, double paramValue) {
    return widget.setParameterSync(paramName, paramValue);
  }

  bool _isFixedWingVehicle(
      Map<String, dynamic> parameters, TelemetryProvider provider) {
    final t = provider.telemetryData;
    return VehicleTypeDetector.detectVehicleType(
          parameters,
          t.mavType,
          firmwareVersion: t.firmwareVersion,
          firmwareName: t.firmwareName,
        ) ==
        VehicleType.plane;
  }

  /// 写入飞控并同步本地缓存，避免退出页时用旧缓存覆盖刚写入的值。
  Future<bool> _applyFailsafeParamChange(String paramName, num value) async {
    _savingParameters[paramName] = DateTime.now();
    if (_failsafeLocalParameters != null) {
      _updateFailsafeLocalParameter(paramName, value);
    }
    final success = await widget.setParameterSync(paramName, value.toDouble());
    if (success) {
      debugPrint('✅ [失控设置] 参数保存成功: $paramName = $value');
      _scheduleSaveToEeprom();
    } else {
      debugPrint('❌ [失控设置] 参数保存失败: $paramName = $value');
      _savingParameters.remove(paramName);
    }
    return success;
  }

  /// 获取参数值（优先使用本地缓存，否则使用parameters）
  /// 返回int值
  int _getParameterInt(String paramName, Map<String, dynamic> parameters) {
    // 首先检查本地缓存（不区分大小写）
    if (_failsafeLocalParameters != null) {
      try {
        final localKey = _failsafeLocalParameters!.keys.firstWhere(
          (key) => key.toString().toUpperCase() == paramName.toUpperCase(),
        );
        return _failsafeLocalParameters![localKey]?.toInt() ?? 0;
      } catch (e) {
        // 本地缓存中没有此参数，继续从parameters读取
      }
    }

    // 从parameters中读取（不区分大小写）
    try {
      final paramKey = parameters.keys.firstWhere(
        (key) => key.toString().toUpperCase() == paramName.toUpperCase(),
        orElse: () => paramName,
      );
      return parameters[paramKey]?.toInt() ?? 0;
    } catch (e) {
      return 0;
    }
  }

  /// 获取参数值（优先使用本地缓存，否则使用parameters）
  /// 返回double值
  double _getParameterDouble(
      String paramName, Map<String, dynamic> parameters) {
    // 首先检查本地缓存（不区分大小写）
    if (_failsafeLocalParameters != null) {
      try {
        final localKey = _failsafeLocalParameters!.keys.firstWhere(
          (key) => key.toString().toUpperCase() == paramName.toUpperCase(),
        );
        return _failsafeLocalParameters![localKey]?.toDouble() ?? 0.0;
      } catch (e) {
        // 本地缓存中没有此参数，继续从parameters读取
      }
    }

    // 从parameters中读取（不区分大小写）
    try {
      final paramKey = parameters.keys.firstWhere(
        (key) => key.toString().toUpperCase() == paramName.toUpperCase(),
        orElse: () => paramName,
      );
      return parameters[paramKey]?.toDouble() ?? 0.0;
    } catch (e) {
      return 0.0;
    }
  }

  void _updateFailsafeLocalParameter(String key, dynamic value) {
    if (_failsafeLocalParameters != null) {
      _failsafeLocalParameters![key] = value;
      widget.onFailsafeLocalParametersChanged(key, value);
      if (mounted && !_hasUnsavedChanges) {
        setState(() {
          _hasUnsavedChanges = true;
        });
      } else {
        _hasUnsavedChanges = true;
      }
    }
  }

  @override
  void dispose() {
    _aiContextRegistry?.unregister(this);
    _failsafeUpdateTimer?.cancel();
    _eepromSaveTimer?.cancel();
    // 注意：控制器和焦点节点由主文件管理，这里不需要dispose
    super.dispose();
  }

  static bool _isFailsafeParamKey(String key) {
    final k = key.toUpperCase();
    return k.startsWith('FS_') ||
        k.startsWith('BATT_FS_') ||
        k.startsWith('BATT_LOW_') ||
        k.startsWith('BATT_CRT_') ||
        k == 'THR_FAILSAFE' ||
        k == 'THR_FS_VALUE' ||
        k.startsWith('FS_GCS') ||
        k.startsWith('FS_BATT');
  }

  ScreenContext? _buildAiScreenContext() {
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final source = _failsafeLocalParameters ?? provider.parameters;
    final related = <String, double>{};
    for (final entry in source.entries) {
      final key = entry.key.toString();
      if (!_isFailsafeParamKey(key)) continue;
      final v = entry.value;
      if (v == null) continue;
      if (v is num) {
        related[key] = v.toDouble();
      } else if (v is String) {
        final d = double.tryParse(v);
        if (d != null) related[key] = d;
      }
    }
    if (related.isEmpty) return null;
    return ScreenContext(
      type: ScreenType.flightControlFailsafe,
      name: AppText.ui('飞控设置 - 失控设置'),
      description: AppText.ui('失控保护与电池故障保护相关参数'),
      relatedParameters: related,
    );
  }

  /// 保存参数到EEPROM（节流方式：参数修改后延迟500ms保存，避免频繁写入）
  void _scheduleSaveToEeprom() {
    // 取消之前的定时器
    _eepromSaveTimer?.cancel();

    // 延迟500ms后保存到EEPROM，如果在这期间有新的参数修改，会重新计时
    _eepromSaveTimer = Timer(const Duration(milliseconds: 500), () {
      _saveParametersToEeprom();
    });
  }

  /// 保存参数到EEPROM（确保重启后不丢失）
  Future<void> _saveParametersToEeprom() async {
    final connectionService = ConnectionService();
    if (!connectionService.isConnected) {
      debugPrint('⚠️ [失控设置] 未连接，无法保存参数到EEPROM');
      return;
    }

    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final fcT = provider.resolveMavlinkAutopilotCommandTarget();
    final targetSystem = fcT.$1;
    final targetComponent = fcT.$2;

    debugPrint('💾 [失控设置] 开始保存参数到EEPROM...');
    final success = await MavlinkCommandBuilder.saveParametersToEeprom(
      connectionService,
      targetSystem,
      targetComponent,
    );

    if (success) {
      debugPrint('✅ [失控设置] 保存参数到EEPROM命令已发送');
      debugPrint('ℹ️ [失控设置] 提示：如果命令被拒绝(result=2)，这是正常的');
      debugPrint('ℹ️ [失控设置] 参数已经保存在RAM中，重启飞控时会自动写入EEPROM');
    } else {
      debugPrint('❌ [失控设置] 保存参数到EEPROM命令发送失败');
      debugPrint('ℹ️ [失控设置] 但参数已经保存在RAM中，重启飞控时会自动写入EEPROM');
    }
  }

  TextEditingController _getFailsafeInputController(
      String paramName, int currentValue, bool isDouble) {
    final displayValue =
        isDouble ? currentValue.toDouble() : currentValue.toDouble();
    if (!_failsafeInputControllers.containsKey(paramName)) {
      _failsafeInputControllers[paramName] = TextEditingController(
        text: isDouble
            ? displayValue.toStringAsFixed(1)
            : currentValue.toString(),
      );
    }
    // 不再在重建时用参数覆盖已存在的 controller，避免用户切到其它输入框时未保存内容被还原；失焦保存由 FocusNode 监听器负责。
    return _failsafeInputControllers[paramName]!;
  }

  FocusNode _getFailsafeInputFocusNode(String paramName) {
    if (!_failsafeInputFocusNodes.containsKey(paramName)) {
      _failsafeInputFocusNodes[paramName] = FocusNode();
    }
    return _failsafeInputFocusNodes[paramName]!;
  }

  void _updateFailsafeInputFocusScope() {
    final anyFocus = _failsafeInputFocusNodes.values.any((n) => n.hasFocus);
    SettingsInputFocusScope.hasFocus.value = anyFocus;
  }

  ApFirmwareVersion? _parseApFirmwareVersion(TelemetryProvider provider) =>
      ApFirmwareVersion.parse(provider.telemetryData.firmwareVersion);

  double _landSpeedDisplayMs(
    Map<String, dynamic> parameters,
    TelemetryProvider provider,
  ) {
    final version = _parseApFirmwareVersion(provider);
    final uses47 = ApParamUnitSpec.copterUses47(
      version: version,
      parameters: parameters,
    );
    const legacy = 'LAND_SPEED';
    final from47 = ApCopter47ParameterProfile.renamedName(legacy) != null &&
        parameters.containsKey(ApCopter47ParameterProfile.renamedName(legacy));
    final raw = ApParamUnitSpec.readFirmwareRaw(
          legacy,
          parameters,
          isPlaneContext: false,
          version: version,
        ) ??
        ApParamUnitSpec.qLandSpeedDefaultLegacyCmS;
    return ApParamUnitSpec.firmwareToUi(
      legacy,
      raw,
      isPlaneContext: false,
      uses47OnFc: uses47,
      readFrom47Name: from47,
    );
  }

  Future<void> _submitLandSpeedInput(
    String valueText,
    TextEditingController controller,
  ) async {
    valueText = valueText.trim();
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final uiFallback = _landSpeedDisplayMs(provider.parameters, provider);
    if (valueText.isEmpty) {
      controller.text = uiFallback.toStringAsFixed(1);
      return;
    }
    final ui = double.tryParse(valueText);
    if (ui == null) {
      controller.text = uiFallback.toStringAsFixed(1);
      return;
    }
    final clampedUi = ApParamUnitSpec.clampLandSpeedUi(ui);
    if ((clampedUi - ui).abs() > 0.0001) {
      controller.text = clampedUi.toStringAsFixed(1);
    }
    final entry = ApParamUnitSpec.uiToFirmwareWrite(
      'LAND_SPEED',
      clampedUi,
      isPlaneContext: false,
      version: _parseApFirmwareVersion(provider),
      parameters: provider.parameters,
    );
    if (entry == null) return;

    _savingParameters[entry.key] = DateTime.now();
    final success = await widget.setParameterSync(entry.key, entry.value);
    if (success && _failsafeLocalParameters != null) {
      _updateFailsafeLocalParameter(entry.key, entry.value);
      _scheduleSaveToEeprom();
    } else {
      _savingParameters.remove(entry.key);
    }
  }

  Future<void> _handleFailsafeInputSubmit(
    String paramName,
    String valueText,
    int currentValue,
    int minValue,
    int maxValue,
    bool isDouble,
    TextEditingController controller,
  ) async {
    if (paramName.toUpperCase() == 'LAND_SPEED') {
      await _submitLandSpeedInput(valueText, controller);
      return;
    }
    valueText = valueText.trim();
    // 对于小数参数，需要将int转换为double再格式化
    final displayValue =
        isDouble ? currentValue.toDouble() : currentValue.toDouble();
    if (valueText.isEmpty) {
      controller.text =
          isDouble ? displayValue.toStringAsFixed(1) : currentValue.toString();
      return;
    }

    // 对于小数参数，使用double.tryParse；对于整数参数，使用int.tryParse再转换为double
    final value = isDouble
        ? double.tryParse(valueText)
        : int.tryParse(valueText)?.toDouble();
    if (value == null) {
      controller.text =
          isDouble ? displayValue.toStringAsFixed(1) : currentValue.toString();
      return;
    }

    // 对于小数参数，使用double的clamp；对于整数参数，转换为int再clamp
    final clampedValue = isDouble
        ? value.clamp(minValue.toDouble(), maxValue.toDouble())
        : value.toInt().clamp(minValue, maxValue).toDouble();
    if ((clampedValue - value).abs() > 0.0001) {
      controller.text = isDouble
          ? clampedValue.toStringAsFixed(1)
          : clampedValue.toInt().toString();
    }

    // 立即保存到飞控，同时更新本地缓存（确保数据一致性）
    // 标记参数正在保存，防止被provider刷新覆盖
    _savingParameters[paramName] = DateTime.now();

    final success =
        await widget.setParameterSync(paramName, clampedValue.toDouble());
    if (success && _failsafeLocalParameters != null) {
      _updateFailsafeLocalParameter(paramName, clampedValue);
      debugPrint('✅ [失控设置] 参数保存成功: $paramName = $clampedValue');

      // 参数已保存到RAM，延迟保存到EEPROM（节流方式，避免频繁写入）
      _scheduleSaveToEeprom();
    } else {
      // 保存失败，移除保存标记
      _savingParameters.remove(paramName);
    }
  }

  /// 获取失控相关参数列表（预定义列表）
  static Set<String> _getFailsafeParamNames(
      Map<String, dynamic> allParameters) {
    // 根据飞控类型确定地面站保护参数名
    final frameClass = allParameters['FRAME_CLASS']?.toInt();
    final isFixedWing = frameClass == 2;
    final gcsEnableParamName = isFixedWing ? 'FS_GCS_ENABL' : 'FS_GCS_ENABLE';

    final failsafeParams = [
      'FS_THR_ENABLE', 'FS_THR_VALUE', 'THR_FAILSAFE', 'THR_FS_VALUE',
      'FS_GCS_ENABLE', 'FS_GCS_ENABL', 'FS_GCSENABL',
      gcsEnableParamName, // 地面站保护参数（固定翼使用FS_GCS_ENABL，多旋翼使用FS_GCS_ENABLE）
      'FS_GCS_TIMEOUT', 'FS_EKF_THRESH', 'FS_SHORT_ACTN', 'FS_LONG_ACTN',
      'FS_SHORT_TIMEOUT', 'FS_LONG_TIMEOUT',
      // 电池故障保护参数（固定翼使用FS_BATT_*，多旋翼使用BATT_FS_*）
      'BATT_FS_LOW_ACT', 'BATT_FS_CRT_ACT', 'FS_BATT_ENABLE', 'FS_BATT_MAH',
      'FS_BATT_VOLTAGE',
      'BATT_LOW_VOLT', 'BATT_CRT_VOLT', 'BATT_LOW_MAH', 'BATT_CRT_MAH',
      'RTL_ALT', 'RTL_ALTITUDE', 'RTL_OPTIONS', 'ARMING_CHECK', 'FRAME_CLASS'
    ];

    // 只返回实际存在的参数名
    final paramNames = <String>{};
    for (final paramName in failsafeParams) {
      if (allParameters.containsKey(paramName)) {
        paramNames.add(paramName);
      }
    }
    return paramNames;
  }

  @override
  Widget build(BuildContext context) {
    return Selector<TelemetryProvider, _FailsafeSettingsSelectorState>(
      selector: (context, provider) {
        final failsafeParamNames = FcSettingsParamManifest.forScreen(
          FcSettingsScreenId.failsafe,
          provider.telemetryData.mavType,
        ).toSet();
        return _FailsafeSettingsSelectorState(
          failsafeParamNames: failsafeParamNames,
          isLoading: provider.isLoadingParameters,
        );
      },
      shouldRebuild: (prev, next) {
        // 检查参数是否变化
        if (prev.isLoading != next.isLoading) return true;
        // 第一层优化：只检查失控参数名集合是否变化（参数名集合变化时重建，用于显示/隐藏输入框）
        if (prev.failsafeParamNames.length != next.failsafeParamNames.length)
          return true;
        // 检查参数名集合是否变化（用于显示/隐藏参数输入框）
        if (!prev.failsafeParamNames.containsAll(next.failsafeParamNames) ||
            !next.failsafeParamNames.containsAll(prev.failsafeParamNames)) {
          return true;
        }
        // 参数值的变化由内层Selector处理（第二层优化），这里不需要检查
        return false;
      },
      builder: (context, selectorState, child) {
        final provider = Provider.of<TelemetryProvider>(context, listen: false);
        final ColorScheme glass = Theme.of(context).colorScheme;

        // 从provider获取失控参数值（用于构建UI）
        final failsafeParameters = <String, dynamic>{};
        for (final paramName in selectorState.failsafeParamNames) {
          final paramValue = provider.parameters[paramName];
          if (paramValue != null) {
            failsafeParameters[paramName] = paramValue;
          }
        }

        // 使用节流更新失控设置参数（降低刷新频率到1000ms）
        _throttledUpdateFailsafeParameters(failsafeParameters);

        // 使用缓存的参数或当前参数（节流机制：优先使用pending参数，否则使用当前参数）
        final displayParameters = _pendingParameters ?? failsafeParameters;

        final isLoading = provider.isLoadingParameters;
        if (provider.isDtuCloudLink &&
            provider.isConnected &&
            displayParameters.isEmpty &&
            !isLoading &&
            !provider.dtuFullParameterCacheReady) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              provider.requestParamsForFcUi(FcSettingsScreenId.failsafe);
            }
          });
        }
        if (isLoading ||
            (provider.isDtuCloudLink &&
                provider.isConnected &&
                displayParameters.isEmpty &&
                !provider.dtuFullParameterCacheReady)) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(32.0),
              child: FlightControlParameterLoadingColumn(
                showRing: isLoading,
                message: AppLocalizations.of(context)!.refreshingParameters,
                messageColor: glass.onSurfaceVariant,
              ),
            ),
          );
        }

        // 检查固件类型是否可识别
        // 优先使用FRAME_CLASS参数，如果不存在则使用mavType（参考快速设置界面的实现）
        // FRAME_CLASS的有效值范围：1-20（根据MAVLink标准）
        // 1=多旋翼, 2=固定翼, 3=垂直起降, 4=直升机, 5=飞艇, 6=船, 7=潜艇, 8=漫游车, 9=飞机, 10=反扭矩
        // 11-20=各种直升机类型
        // mavType: 1=固定翼, 2=多旋翼（根据MAVLink标准）
        // 使用不区分大小写的方式查找FRAME_CLASS参数
        int? frameClass;
        try {
          final frameClassKey = displayParameters.keys.firstWhere(
            (key) => key.toString().toUpperCase() == 'FRAME_CLASS',
            orElse: () => 'FRAME_CLASS',
          );
          frameClass = displayParameters[frameClassKey]?.toInt();
        } catch (e) {
          frameClass = null;
        }

        // 如果FRAME_CLASS不存在，尝试使用mavType作为备用方案（参考快速设置界面）
        int? detectedFrameClass = frameClass;
        if (detectedFrameClass == null ||
            detectedFrameClass < 1 ||
            detectedFrameClass > 20) {
          // 使用mavType作为备用方案
          final mavType = provider.telemetryData.mavType;
          // mavType: 1=固定翼, 2=多旋翼
          if (mavType == 1) {
            detectedFrameClass = 2; // 固定翼
          } else if (mavType == 2) {
            detectedFrameClass = 1; // 多旋翼
          }
        }

        final isFrameClassValid = detectedFrameClass != null &&
            detectedFrameClass >= 1 &&
            detectedFrameClass <= 20;

        // 如果FRAME_CLASS和mavType都无法识别，视为无法识别，不显示UI
        if (!isFrameClassValid) {
          // 尝试查找所有可能的FRAME_CLASS变体
          final allFrameClassKeys = displayParameters.keys
              .where((key) =>
                  key.toString().toUpperCase().contains('FRAME') &&
                  key.toString().toUpperCase().contains('CLASS'))
              .toList();

          final mavType = provider.telemetryData.mavType;

          return Center(
            child: Padding(
              padding: const EdgeInsets.all(32.0),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    color: AgcStatus.warning.withOpacity(0.8),
                    size: 48,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    AppLocalizations.of(context)!.cannotIdentifyFirmwareType,
                    style: TextStyle(
                      color: glass.onSurface,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    frameClass != null
                        ? '${AppText.ui('FRAME_CLASS参数值无效: ')}${frameClass}${AppText.ui('\n有效范围: 1-20\nmavType: ')}${mavType}${AppText.ui('\n请检查参数值是否正确')}'
                        : allFrameClassKeys.isNotEmpty
                            ? '${AppText.ui('找到相关参数: ')}${allFrameClassKeys.join(", ")}${AppText.ui('\n但无法读取FRAME_CLASS值\nmavType: ')}${mavType}${AppText.ui('\n请确保已连接飞控并加载参数')}'
                            : '${AppText.ui('FRAME_CLASS参数不存在\nmavType: ')}${mavType}${AppText.ui('\n请确保已连接飞控并加载参数\n如果确定是固定翼固件，请检查参数列表')}',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: glass.onSurfaceVariant,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        // 使用检测到的固件类型（优先FRAME_CLASS，备用mavType）
        // 如果FRAME_CLASS不存在，使用mavType推导的值
        // 注意：displayParameters是只读的，我们会在localParams中添加FRAME_CLASS

        if (_failsafeLocalParameters == null && displayParameters.isNotEmpty) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              widget.loadFailsafeParameters();
              setState(() {});
            }
          });
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(32.0),
              child: FlightControlParameterLoadingColumn(
                showRing: true,
                message: AppLocalizations.of(context)!.refreshingParameters,
                messageColor: glass.onSurfaceVariant,
              ),
            ),
          );
        }

        if (_failsafeLocalParameters == null) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(32.0),
              child: FlightControlParameterLoadingColumn(
                showRing: true,
                message: AppLocalizations.of(context)!.refreshingParameters,
                messageColor: glass.onSurfaceVariant,
              ),
            ),
          );
        }

        // 合并本地缓存和provider中的参数，确保显示最新的参数值
        // 优先使用本地缓存（用户修改过的参数），然后使用provider中的参数（最新从飞控读取的参数）
        // 合并本地缓存和provider中的参数，确保显示最新的参数值
        // 优先使用本地缓存（用户修改过的参数），然后使用provider中的参数（最新从飞控读取的参数）
        final localParams = <String, dynamic>{};
        // 首先从provider.parameters中复制所有参数（确保包含所有参数，包括未修改的）
        // 这样可以确保即使本地缓存中没有某个参数，也能从provider中读取到最新的值
        localParams.addAll(provider.parameters);
        // 然后用本地缓存覆盖（用户修改过的参数优先）
        // 注意：这里应该只覆盖用户修改过的参数，而不是全部覆盖
        // 但为了保持兼容性，先全部覆盖，后面再优化
        if (_failsafeLocalParameters != null) {
          localParams.addAll(_failsafeLocalParameters!);
        }
        // 确保localParams包含FRAME_CLASS（如果不存在，使用检测到的值）
        if (!localParams.containsKey('FRAME_CLASS') &&
            detectedFrameClass != null) {
          localParams['FRAME_CLASS'] = detectedFrameClass;
        }

        return SizedBox.expand(
          child: LayoutBuilder(
            builder: (context, constraints) {
              _layout = _FailsafeLayoutMetrics(
                constraints.maxWidth,
                portrait:
                    MediaQuery.orientationOf(context) == Orientation.portrait,
              );
              final layout = _layout;
              final compactHeader = layout.isNarrow;

              return RepaintBoundary(
                child: SingleChildScrollView(
                  padding: layout.pagePadding,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.warning_amber,
                              color: AgcStatus.warning,
                              size: compactHeader ? 18 : 20),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              AppLocalizations.of(context)!.failsafeSettings,
                              style: TextStyle(
                                color: glass.onSurface,
                                fontSize: layout.titleFontSize,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          if (compactHeader)
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 32,
                                minHeight: 32,
                              ),
                              onPressed: () async {
                                final loc = AppLocalizations.of(context)!;
                                CustomAlert.showInfo(
                                    context, loc.refreshingParameters,
                                    duration: const Duration(seconds: 1));
                                widget.loadFailsafeParameters();
                                if (mounted) {
                                  CustomAlert.showSuccess(
                                    context,
                                    _t(
                                        zh: AppText.ui('参数刷新成功'),
                                        en: 'Parameters refreshed'),
                                    duration: const Duration(seconds: 2),
                                  );
                                  setState(() {
                                    _hasUnsavedChanges = false;
                                  });
                                }
                              },
                              icon: Icon(Icons.refresh,
                                  size: 18, color: glass.onSurface),
                            )
                          else
                            TextButton.icon(
                              onPressed: () async {
                                final loc = AppLocalizations.of(context)!;
                                CustomAlert.showInfo(
                                    context, loc.refreshingParameters,
                                    duration: const Duration(seconds: 1));
                                widget.loadFailsafeParameters();
                                if (mounted) {
                                  CustomAlert.showSuccess(
                                    context,
                                    _t(
                                        zh: AppText.ui('参数刷新成功'),
                                        en: 'Parameters refreshed'),
                                    duration: const Duration(seconds: 2),
                                  );
                                  setState(() {
                                    _hasUnsavedChanges = false;
                                  });
                                }
                              },
                              icon: Icon(Icons.refresh,
                                  size: 18, color: glass.onSurface),
                              label: Text(AppLocalizations.of(context)!.refresh,
                                  style: TextStyle(color: glass.onSurface)),
                            ),
                          const SizedBox(width: 4),
                          if (compactHeader)
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 32,
                                minHeight: 32,
                              ),
                              onPressed: () {
                                _scheduleSaveToEeprom();
                                CustomAlert.showSuccess(
                                  context,
                                  AppLocalizations.of(context)!
                                      .parametersSavedRestartRequired,
                                  duration: const Duration(seconds: 2),
                                );
                                if (mounted) {
                                  setState(() {
                                    _hasUnsavedChanges = false;
                                  });
                                }
                              },
                              icon: const Icon(Icons.save,
                                  size: 18, color: AgcStatus.success),
                            )
                          else
                            TextButton.icon(
                              onPressed: () {
                                _scheduleSaveToEeprom();
                                CustomAlert.showSuccess(
                                  context,
                                  AppLocalizations.of(context)!
                                      .parametersSavedRestartRequired,
                                  duration: const Duration(seconds: 2),
                                );
                                if (mounted) {
                                  setState(() {
                                    _hasUnsavedChanges = false;
                                  });
                                }
                              },
                              icon: const Icon(Icons.save,
                                  size: 18, color: AgcStatus.success),
                              label: Text(
                                AppLocalizations.of(context)!.save,
                                style: const TextStyle(
                                    color: AgcStatus.success,
                                    fontWeight: FontWeight.w500),
                              ),
                            ),
                        ],
                      ),
                      SizedBox(height: layout.isNarrow ? 4 : 6),
                      Text(
                        AppLocalizations.of(context)!.safetySettingsDescription,
                        style: TextStyle(
                          color: glass.onSurfaceVariant,
                          fontSize: layout.isNarrow ? 11 : 12,
                          height: 1.25,
                        ),
                      ),
                      if (_hasUnsavedChanges) ...[
                        const SizedBox(height: 4),
                        Text(
                          '${AppLocalizations.of(context)!.unsavedChanges} · ${AppLocalizations.of(context)!.save}',
                          style: TextStyle(
                            color: AgcStatus.warning.withValues(alpha: 0.9),
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                      SizedBox(height: layout.afterIntroGap),
                      Builder(
                        builder: (context) {
                          final battery1Section =
                              _buildBattery1FailsafeTriggersSection(
                                  localParams, provider);
                          final battery2Section =
                              _buildBattery2FailsafeTriggersSection(
                                  localParams, provider);
                          final generalSection =
                              _buildGeneralFailsafeTriggersSection(
                                  localParams, provider);
                          final returnHomeSection =
                              _buildReturnToHomeSection(localParams, provider);

                          final triggerSection = Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                width: double.infinity,
                                child: battery1Section,
                              ),
                              SizedBox(height: layout.sectionGap),
                              if (battery2Section is! SizedBox) ...[
                                SizedBox(
                                  width: double.infinity,
                                  child: battery2Section,
                                ),
                                SizedBox(height: layout.sectionGap),
                              ],
                              SizedBox(
                                width: double.infinity,
                                child: generalSection,
                              ),
                            ],
                          );

                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              triggerSection,
                              SizedBox(height: layout.sectionGap),
                              SizedBox(
                                width: double.infinity,
                                child: returnHomeSection,
                              ),
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  /// 构建电池1故障保护触发器区域（参考QGC通用组件）
  Widget _buildBattery1FailsafeTriggersSection(
      Map<String, dynamic> parameters, TelemetryProvider provider) {
    // 检查BATT_MONITOR和BATT_CAPACITY
    // 注意：根据QGC实现，即使BATT_MONITOR=0或BATT_CAPACITY不存在，也应该显示此区域
    // 因为参数可能还未加载，或者用户需要配置这些参数
    // 注意：根据QGC实现，即使BATT_MONITOR=0或BATT_CAPACITY不存在，也应该显示此区域
    // 因为参数可能还未加载，或者用户需要配置这些参数

    return _buildBatteryFailsafeTriggersSection(
      parameters: parameters,
      provider: provider,
      batteryPrefix: 'BATT_',
      batteryLabel: AppLocalizations.of(context)!.battery1FailsafeTrigger,
    );
  }

  /// 构建电池2故障保护触发器区域（参考QGC通用组件）
  Widget _buildBattery2FailsafeTriggersSection(
      Map<String, dynamic> parameters, TelemetryProvider provider) {
    // 检查BATT2_MONITOR和BATT2_CAPACITY
    final batt2Monitor = _getParameterInt('BATT2_MONITOR', parameters);
    // 检查BATT2_CAPACITY是否存在（不区分大小写）
    dynamic batt2Capacity;
    if (_failsafeLocalParameters != null) {
      try {
        final localKey = _failsafeLocalParameters!.keys.firstWhere(
          (key) => key.toString().toUpperCase() == 'BATT2_CAPACITY',
        );
        batt2Capacity = _failsafeLocalParameters![localKey];
      } catch (e) {
        // 本地缓存中没有
      }
    }
    if (batt2Capacity == null) {
      try {
        final paramKey = parameters.keys.firstWhere(
          (key) => key.toString().toUpperCase() == 'BATT2_CAPACITY',
        );
        batt2Capacity = parameters[paramKey];
      } catch (e) {
        // parameters中也没有
        batt2Capacity = null;
      }
    }
    final batt2MonitorEnabled = batt2Monitor != 0;
    final batt2ParamsAvailable = batt2Capacity != null;

    // 仅在BATT2_MONITOR != 0且BATT2_CAPACITY存在时显示
    if (!batt2MonitorEnabled || !batt2ParamsAvailable) {
      return const SizedBox.shrink();
    }

    return _buildBatteryFailsafeTriggersSection(
      parameters: parameters,
      provider: provider,
      batteryPrefix: 'BATT2_',
      batteryLabel: AppLocalizations.of(context)!.battery2FailsafeTrigger,
    );
  }

  /// 构建电池故障保护触发器区域（通用组件，GridLayout 2列布局）
  Widget _buildBatteryFailsafeTriggersSection({
    required Map<String, dynamic> parameters,
    required TelemetryProvider provider,
    required String batteryPrefix,
    required String batteryLabel,
  }) {
    final isFixedWing = _isFixedWingVehicle(parameters, provider);
    // 获取参数名（不区分大小写）
    String getParamName(String paramName) {
      final fullParamName = '$batteryPrefix$paramName';
      final hasParam = parameters.keys.any(
          (key) => key.toString().toUpperCase() == fullParamName.toUpperCase());
      if (hasParam) {
        return parameters.keys
            .firstWhere(
              (key) =>
                  key.toString().toUpperCase() == fullParamName.toUpperCase(),
              orElse: () => fullParamName,
            )
            .toString();
      }
      return fullParamName;
    }

    // 注意：对于BATT_前缀，动作参数是BATT_FS_LOW_ACT，不是BATT_FS_LOW_ACT
    // 对于BATT2_前缀，动作参数是BATT2_FS_LOW_ACT
    final battLowActParam = getParamName('FS_LOW_ACT');
    final battCrtActParam = getParamName('FS_CRT_ACT');
    final battLowVoltParam = getParamName('LOW_VOLT');
    final battCrtVoltParam = getParamName('CRT_VOLT');
    final battLowMahParam = getParamName('LOW_MAH');
    final battCrtMahParam = getParamName('CRT_MAH');

    final layout = _layout;
    final ColorScheme glass = Theme.of(context).colorScheme;
    final fieldPad = EdgeInsets.zero;

    Widget lowAct() => Padding(
          padding: fieldPad,
          child: _buildFailsafeDropdownField(
            label: AppLocalizations.of(context)!.lowVoltageAction,
            paramName: battLowActParam,
            parameters: parameters,
            provider: provider,
            options: _getBatteryFailsafeActionOptions(
              battLowActParam,
              isFixedWing: isFixedWing,
              mavType: provider.telemetryData.mavType,
            ),
          ),
        );
    Widget crtAct() => Padding(
          padding: fieldPad,
          child: _buildFailsafeDropdownField(
            label: AppLocalizations.of(context)!.criticalVoltageAction,
            paramName: battCrtActParam,
            parameters: parameters,
            provider: provider,
            options: _getBatteryFailsafeActionOptions(
              battCrtActParam,
              isFixedWing: isFixedWing,
              mavType: provider.telemetryData.mavType,
            ),
          ),
        );
    Widget lowV() => Padding(
          padding: fieldPad,
          child: _buildFailsafeInputField(
            label: AppLocalizations.of(context)!.lowVoltageThreshold,
            paramName: battLowVoltParam,
            unit: 'V',
            parameters: parameters,
            provider: provider,
          ),
        );
    Widget crtV() => Padding(
          padding: fieldPad,
          child: _buildFailsafeInputField(
            label: AppLocalizations.of(context)!.criticalVoltageThreshold,
            paramName: battCrtVoltParam,
            unit: 'V',
            parameters: parameters,
            provider: provider,
          ),
        );
    Widget lowMah() => Padding(
          padding: fieldPad,
          child: _buildFailsafeInputField(
            label: AppLocalizations.of(context)!.lowMahThreshold,
            paramName: battLowMahParam,
            unit: 'mAh',
            parameters: parameters,
            provider: provider,
          ),
        );
    Widget crtMah() => Padding(
          padding: fieldPad,
          child: _buildFailsafeInputField(
            label: AppLocalizations.of(context)!.criticalMahThreshold,
            paramName: battCrtMahParam,
            unit: 'mAh',
            parameters: parameters,
            provider: provider,
          ),
        );

    final lowGroup = _buildBatteryThresholdGroup(
      groupTitle: _t(zh: '低位保护', en: 'Low level'),
      accent: AgcStatus.warning,
      fields: [lowAct(), lowV(), lowMah()],
    );
    final crtGroup = _buildBatteryThresholdGroup(
      groupTitle: _t(zh: '临界保护', en: 'Critical level'),
      accent: AgcStatus.danger,
      fields: [crtAct(), crtV(), crtMah()],
    );

    final fieldGrid = layout.columns >= 2
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: lowGroup),
              SizedBox(width: layout.wrapSpacing),
              Expanded(child: crtGroup),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              lowGroup,
              SizedBox(height: layout.fieldRowGap),
              crtGroup,
            ],
          );

    return Container(
      padding: layout.cardPadding,
      decoration: FcSettingsUi.sectionDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          FcSettingsSectionTitle(
            title: batteryLabel,
            icon: Icons.battery_alert,
            accentColor: AgcStatus.danger,
            compact: layout.isNarrow,
            titleFontSize: layout.sectionTitleFontSize,
            showTitle: true,
          ),
          SizedBox(height: layout.titleBodyGap),
          fieldGrid,
        ],
      ),
    );
  }

  /// 构建故障保护下拉框字段（统一风格，参考直升机设置）
  Widget _buildFailsafeDropdownField({
    required String label,
    required String paramName,
    required Map<String, dynamic> parameters,
    required TelemetryProvider provider,
    required List<MapEntry<int, String>> options,
  }) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final currentValue = _getParameterInt(paramName, parameters);
    final layout = _layout;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: glass.onSurface,
            fontSize: layout.labelFontSize,
          ),
          overflow: TextOverflow.ellipsis,
          maxLines: 1,
        ),
        SizedBox(height: layout.isNarrow ? 2 : 4),
        DropdownButtonFormField<int>(
          value: currentValue,
          isExpanded: true,
          decoration: InputDecoration(
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(6),
              borderSide: BorderSide(
                  color: glass.outlineVariant.withValues(alpha: 0.3)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(6),
              borderSide: BorderSide(
                  color: glass.outlineVariant.withValues(alpha: 0.3)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(6),
              borderSide: const BorderSide(color: AgcStatus.info),
            ),
            filled: true,
            fillColor: glass.surfaceContainerHighest,
            contentPadding: layout.inputPadding,
            isDense: layout.compactInputs,
          ),
          dropdownColor: AppTheme.dropdownMenuBackground(context),
          style:
              TextStyle(color: glass.onSurface, fontSize: layout.inputFontSize),
          selectedItemBuilder: (context) {
            return options.map((option) {
              return Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  option.value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: glass.onSurface,
                    fontSize: layout.inputFontSize,
                  ),
                ),
              );
            }).toList();
          },
          items: options.map((option) {
            return DropdownMenuItem<int>(
              value: option.key,
              child: Text(
                option.value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            );
          }).toList(),
          onChanged: (value) async {
            if (value == null || value == currentValue) return;
            final success = await _applyFailsafeParamChange(paramName, value);
            if (mounted && success) setState(() {});
          },
        ),
      ],
    );
  }

  /// 构建故障保护输入框字段（统一风格，参考直升机设置）
  /// 使用 [_buildFailsafeTextInput]：避免每次 rebuild 新建 [TextEditingController] 把输入打回旧参数值（如 PWM 一直 950）。
  Widget _buildFailsafeInputField({
    required String label,
    required String paramName,
    required String unit,
    required Map<String, dynamic> parameters,
    required TelemetryProvider provider,
    int minValue = 0,
    int maxValue = 100000,
  }) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final currentValue = _getParameterDouble(paramName, parameters) ?? 0.0;
    final layout = _layout;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: glass.onSurface,
            fontSize: layout.labelFontSize,
          ),
          overflow: TextOverflow.ellipsis,
          maxLines: 1,
        ),
        SizedBox(height: layout.isNarrow ? 2 : 4),
        _buildFailsafeTextInput(
          paramName,
          currentValue,
          isDouble: true,
          unit: unit,
          minValue: minValue,
          maxValue: maxValue,
          provider: provider,
          compact: layout.compactInputs,
        ),
      ],
    );
  }

  /// 构建紧凑的标签+下拉框组合
  Widget _buildCompactLabelDropdown({
    required String label,
    required String paramName,
    required Map<String, dynamic> parameters,
    required TelemetryProvider provider,
    bool isAction = false,
  }) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final currentValue = _getParameterInt(paramName, parameters);

    // 获取选项
    final localizations = AppLocalizations.of(context)!;
    final options = isAction
        ? [
            MapEntry(0, localizations.noAction),
            MapEntry(1, localizations.warning),
            MapEntry(2, localizations.land),
            MapEntry(3, localizations.returnToHome),
            MapEntry(4, localizations.terminate),
          ]
        : [
            MapEntry(0, localizations.disable),
            MapEntry(1, localizations.enable),
          ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: TextStyle(
            color: glass.onSurfaceVariant,
            fontSize: 11,
          ),
        ),
        const SizedBox(height: 4),
        _buildFailsafeDropdownInput(
          paramName,
          currentValue,
          options,
          provider,
          parameters,
        ),
      ],
    );
  }

  /// 构建紧凑的标签+输入框组合
  Widget _buildCompactLabelInput({
    required String label,
    required String paramName,
    required String unit,
    required Map<String, dynamic> parameters,
    required TelemetryProvider provider,
  }) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final currentValue = _getParameterDouble(paramName, parameters);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: TextStyle(
            color: glass.onSurfaceVariant,
            fontSize: 11,
          ),
        ),
        const SizedBox(height: 4),
        _buildFailsafeTextInput(
          paramName,
          currentValue,
          isDouble: true,
          unit: unit,
          minValue: 0,
          maxValue: unit == 'V' ? 50 : 100000,
          provider: provider,
        ),
      ],
    );
  }

  /// 构建GridLayout标签（保留供其他方法使用）
  Widget _buildGridLabel(String label) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.only(left: 2),
        child: Text(
          label,
          style: TextStyle(
            color: glass.onSurfaceVariant,
            fontSize: AgcType.bodySmall,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }

  /// 构建电池动作下拉框
  Widget _buildBatteryActionDropdown({
    required String paramName,
    required Map<String, dynamic> parameters,
    required TelemetryProvider provider,
  }) {
    final currentValue = _getParameterInt(paramName, parameters);

    // 从翻译服务获取选项值翻译
    final translationService = ParameterTranslationService.instance;
    final locale = Localizations.localeOf(context);

    // 默认选项（中文）
    final localizations = AppLocalizations.of(context)!;
    final defaultOptions = [
      MapEntry(0, localizations.noAction),
      MapEntry(1, localizations.warning),
      MapEntry(2, localizations.land),
      MapEntry(3, localizations.returnToHome),
      MapEntry(4, localizations.terminate),
    ];

    // 尝试获取翻译，如果找不到则使用默认值
    final options = defaultOptions.map((entry) {
      final translated = translationService.getOptionValueTranslation(
        paramName, // 使用参数名（BATT_FS_LOW_ACT或BATT_FS_CRT_ACT）
        entry.key.toString(),
        locale,
      );
      return MapEntry(entry.key, translated ?? entry.value);
    }).toList();

    return _buildFailsafeDropdownInput(
        paramName, currentValue, options, provider, parameters);
  }

  /// 构建电池阈值输入框
  Widget _buildBatteryThresholdInput({
    required String paramName,
    required String unit,
    required Map<String, dynamic> parameters,
    required TelemetryProvider provider,
  }) {
    final currentValue = _getParameterDouble(paramName, parameters);

    return _buildFailsafeTextInput(
      paramName,
      currentValue,
      isDouble: true,
      unit: unit,
      minValue: 0,
      maxValue: unit == 'V' ? 50 : 100000,
      provider: provider,
    );
  }

  /// 构建通用故障保护触发器区域
  Widget _buildGeneralFailsafeTriggersSection(
      Map<String, dynamic> parameters, TelemetryProvider provider) {
    final mavType = provider.telemetryData.mavType;
    final t = provider.telemetryData;
    final vehicleType = VehicleTypeDetector.detectVehicleType(
      parameters,
      mavType,
      firmwareVersion: t.firmwareVersion,
      firmwareName: t.firmwareName,
    );
    final frameClass = parameters['FRAME_CLASS']?.toInt();
    final isFixedWing = vehicleType == VehicleType.plane || frameClass == 2;
    final isRover =
        vehicleType == VehicleType.rover || vehicleType == VehicleType.boat;
    final isHelicopter = vehicleType == VehicleType.helicopter;

    if (isFixedWing) {
      // 固定翼：Column布局，包含油门PWM threshold和GCS故障保护
      return _buildFixedWingFailsafeTriggersSection(parameters, provider);
    } else if (isRover) {
      // ROVER/Boat：使用类似多旋翼的布局，但参数不同
      return _buildRoverFailsafeTriggersSection(parameters, provider);
    } else if (isHelicopter) {
      // 直升机：使用类似多旋翼的布局
      return _buildMultirotorGeneralFailsafeTriggersSection(
          parameters, provider);
    } else {
      // 多旋翼：GridLayout 2列布局，包含地面站故障保护、Throttle failsafe和PWM threshold
      return _buildMultirotorGeneralFailsafeTriggersSection(
          parameters, provider);
    }
  }

  /// 构建固定翼故障保护触发器区域（紧凑Wrap布局）
  Widget _buildFixedWingFailsafeTriggersSection(
      Map<String, dynamic> parameters, TelemetryProvider provider) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final layout = _layout;

    // 获取参数名（不区分大小写）
    String getParamName(String paramName) {
      final hasParam = parameters.keys.any(
          (key) => key.toString().toUpperCase() == paramName.toUpperCase());
      if (hasParam) {
        return parameters.keys
            .firstWhere(
              (key) => key.toString().toUpperCase() == paramName.toUpperCase(),
              orElse: () => paramName,
            )
            .toString();
      }
      return paramName;
    }

    final thrFailsafeParam = getParamName('THR_FAILSAFE');
    final thrFsValueParam = getParamName('THR_FS_VALUE');
    final thrFsActionParam = getParamName('THR_FS_ACTION');
    final fsGcsEnablParam = getParamName('FS_GCS_ENABL');

    // 短/长失控参数
    final shortActnKey = getParamName('FS_SHORT_ACTN');
    final longActnKey = getParamName('FS_LONG_ACTN');
    final shortTimeoutKey = getParamName('FS_SHORT_TIMEOUT');
    final longTimeoutKey = getParamName('FS_LONG_TIMEOUT');

    // 高级故障保护参数（ArduPlane专用）
    final afsEnableParam = getParamName('AFS_ENABLE');
    final afsTerminateParam = getParamName('AFS_TERMINATE');
    final afsOptionsParam = getParamName('AFS_OPTIONS');
    final afsMaxGpsDriftParam = getParamName('AFS_MAX_GPS_DRIFT');
    final afsRcFailTimeParam = getParamName('AFS_RC_FAIL_TIME');
    final afsManBuManParam = getParamName('AFS_MAN_BU_MAN');

    final pwmField = _buildFailsafeInputField(
      label: AppLocalizations.of(context)!.throttlePwmThreshold,
      paramName: thrFsValueParam,
      unit: '',
      parameters: parameters,
      provider: provider,
      minValue: 910,
      maxValue: 1100,
    );

    final thrActionField = _buildFailsafeDropdownField(
      label: AppLocalizations.of(context)!.throttleFailsafeActionLabel,
      paramName: thrFsActionParam,
      parameters: parameters,
      provider: provider,
      options: [
        MapEntry(0, AppLocalizations.of(context)!.disabledAlarmOnly),
        MapEntry(1, AppLocalizations.of(context)!.enableRtl),
        MapEntry(2, AppLocalizations.of(context)!.continueMissionInAutoMode),
        MapEntry(3, AppLocalizations.of(context)!.glide),
      ],
    );

    final thrEnableTile = CheckboxListTile(
      contentPadding: EdgeInsets.zero,
      dense: layout.compactInputs,
      controlAffinity: ListTileControlAffinity.leading,
      title: Text(
        AppLocalizations.of(context)!.throttleFailsafe,
        style: TextStyle(
          color: glass.onSurface,
          fontSize: layout.labelFontSize,
          fontWeight: FontWeight.w500,
        ),
      ),
      value: _getParameterInt(thrFailsafeParam, parameters) == 1,
      onChanged: (v) async {
        final newValue = v == true ? 1.0 : 0.0;
        final success =
            await _applyFailsafeParamChange(thrFailsafeParam, newValue);
        if (success && mounted) setState(() {});
      },
      activeColor: AgcStatus.warning,
    );

    return Container(
      padding: layout.cardPadding,
      decoration: FcSettingsUi.sectionDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          FcSettingsSectionTitle(
            title: AppLocalizations.of(context)!.generalFailsafeTrigger,
            icon: Icons.warning_amber_rounded,
            accentColor: AgcStatus.warning,
            compact: layout.isNarrow,
            titleFontSize: layout.sectionTitleFontSize,
            showTitle: true,
          ),
          SizedBox(height: layout.titleBodyGap),

          // 油门故障保护：启用 + PWM + 动作，同一子区块
          FcSettingsSubSection(
            accent: AgcStatus.warning,
            padding: EdgeInsets.all(layout.isNarrow ? 8 : 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildResponsiveFieldGrid([
                  thrEnableTile,
                  pwmField,
                ]),
                SizedBox(height: layout.fieldRowGap),
                thrActionField,
              ],
            ),
          ),
          SizedBox(height: layout.fieldRowGap),

          _buildFixedWingGcsFailsafeSection(
            fsGcsEnablParam,
            shortActnKey,
            longActnKey,
            shortTimeoutKey,
            longTimeoutKey,
            parameters,
            provider,
          ),

          _buildAdvancedFailsafeSection(
            parameters,
            provider,
            afsEnableParam,
            afsTerminateParam,
            afsOptionsParam,
            afsMaxGpsDriftParam,
            afsRcFailTimeParam,
            afsManBuManParam,
          ),
        ],
      ),
    );
  }

  /// 构建高级故障保护区域（ArduPlane AFS参数）
  Widget _buildAdvancedFailsafeSection(
    Map<String, dynamic> parameters,
    TelemetryProvider provider,
    String afsEnableParam,
    String afsTerminateParam,
    String afsOptionsParam,
    String afsMaxGpsDriftParam,
    String afsRcFailTimeParam,
    String afsManBuManParam,
  ) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final layout = _layout;

    final hasAnyAfsParam = afsEnableParam.isNotEmpty ||
        afsTerminateParam.isNotEmpty ||
        afsOptionsParam.isNotEmpty;

    if (!hasAnyAfsParam) return SizedBox.shrink();

    final afsEnabled = _getParameterInt(afsEnableParam, parameters) == 1;

    final afsTerminateField = _buildFailsafeDropdownField(
      label: _t(zh: '终止动作', en: 'Termination action'),
      paramName: afsTerminateParam,
      parameters: parameters,
      provider: provider,
      options: [
        MapEntry(0, 'Disabled'),
        MapEntry(1, AppText.ui('终止模式')),
        MapEntry(2, AppText.ui('开伞')),
        MapEntry(3, 'RTL'),
      ],
    );

    final afsGpsDriftField = _buildFailsafeInputField(
      label: _t(zh: '最大 GPS 漂移', en: 'Max GPS drift'),
      paramName: afsMaxGpsDriftParam,
      unit: 'm',
      parameters: parameters,
      provider: provider,
      minValue: 0,
      maxValue: 100,
    );

    final afsRcFailField = _buildFailsafeInputField(
      label: _t(zh: 'RC 故障时间', en: 'RC failsafe time'),
      paramName: afsRcFailTimeParam,
      unit: 's',
      parameters: parameters,
      provider: provider,
      minValue: 0,
      maxValue: 300,
    );

    final afsManualBackupField = _buildFailsafeDropdownField(
      label: _t(zh: '手动备份模式', en: 'Manual backup mode'),
      paramName: afsManBuManParam,
      parameters: parameters,
      provider: provider,
      options: const [
        MapEntry(0, 'Disabled'),
        MapEntry(1, 'FBWA'),
        MapEntry(2, 'CIRCLE'),
        MapEntry(3, 'RTL'),
        MapEntry(4, 'LOITER'),
      ],
    );

    return FcSettingsSubSection(
      accent: AgcSpaceColors.orbitalPurple,
      title: _t(zh: '高级故障保护 (AFS)', en: 'Advanced Failsafe (AFS)'),
      margin: EdgeInsets.only(top: layout.fieldRowGap),
      padding: EdgeInsets.all(layout.isNarrow ? 8 : 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            dense: layout.compactInputs,
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(
              _t(zh: '启用 AFS', en: 'Enable AFS'),
              style: TextStyle(
                color: glass.onSurface,
                fontSize: layout.labelFontSize,
                fontWeight: FontWeight.w500,
              ),
            ),
            subtitle: Text(
              'AFS_ENABLE',
              style: TextStyle(
                color: glass.onSurfaceVariant,
                fontSize: layout.isNarrow ? 10 : 11,
              ),
            ),
            value: afsEnabled,
            onChanged: (v) async {
              final newValue = v == true ? 1.0 : 0.0;
              final success =
                  await _applyFailsafeParamChange(afsEnableParam, newValue);
              if (success && mounted) setState(() {});
            },
            activeColor: AgcSpaceColors.orbitalPurple,
          ),
          SizedBox(height: layout.fieldRowGap),
          _buildResponsiveFieldGrid([
            afsTerminateField,
            afsGpsDriftField,
            afsRcFailField,
            afsManualBackupField,
          ]),
          if (afsEnabled && afsOptionsParam.isNotEmpty) ...[
            SizedBox(height: layout.fieldRowGap),
            _buildAfsOptionsSection(parameters, provider, afsOptionsParam),
          ],
        ],
      ),
    );
  }

  /// 构建 AFS_TERMINATE 下拉框
  Widget _buildAfsTerminateDropdown(String paramName,
      Map<String, dynamic> parameters, TelemetryProvider provider) {
    final currentValue = _getParameterInt(paramName, parameters);

    final options = [
      MapEntry(0, 'Disabled'),
      MapEntry(1, AppText.ui('终止模式')),
      MapEntry(2, AppText.ui('开伞')),
      MapEntry(3, 'RTL'),
    ];

    return _buildFailsafeDropdownInput(
        paramName, currentValue, options, provider, parameters);
  }

  /// 构建 AFS_OPTIONS 位掩码区域
  Widget _buildAfsOptionsSection(Map<String, dynamic> parameters,
      TelemetryProvider provider, String paramName) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final currentValue = _getParameterInt(paramName, parameters);
    final screenWidth = MediaQuery.of(context).size.width;
    final isMobile = FcSettingsUi.isLayoutNarrow(context, breakpoint: 600);

    // AFS_OPTIONS 位定义
    final afsOptionsBits = [
      MapEntry(0, AppText.ui('启用终止')),
      MapEntry(1, AppText.ui('RC故障时终止')),
      MapEntry(2, AppText.ui('GCS故障时终止')),
      MapEntry(3, AppText.ui('GPS故障时终止')),
      MapEntry(4, AppText.ui('气压计故障时终止')),
      MapEntry(5, AppText.ui('保险丝故障时终止')),
      MapEntry(6, AppText.ui('EFC故障时终止')),
      MapEntry(7, AppText.ui('始终RTL')),
    ];

    return StatefulBuilder(
      builder: (context, setLocalState) {
        return Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: glass.surfaceContainerHighest.withOpacity(0.5),
            borderRadius: BorderRadius.circular(AgcRadius.sm),
            border: Border.all(
              color: glass.outlineVariant.withOpacity(0.3),
              width: 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Icon(Icons.settings, color: glass.onSurface, size: 16),
                  const SizedBox(width: 6),
                  Text(
                    AppText.ui('AFS选项 (AFS_OPTIONS)'),
                    style: TextStyle(
                      color: glass.onSurface,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${AppText.ui('值: ')}${currentValue}',
                    style: TextStyle(
                      color: glass.onSurfaceVariant,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: afsOptionsBits.map((bit) {
                  final isChecked = (currentValue & (1 << bit.key)) != 0;
                  return SizedBox(
                    width: isMobile ? (screenWidth - 60) / 2 : 160,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 32,
                          height: 32,
                          child: Checkbox(
                            value: isChecked,
                            onChanged: (value) async {
                              if (value == null) return;

                              int newValue;
                              if (value) {
                                newValue = currentValue | (1 << bit.key);
                              } else {
                                newValue = currentValue & ~(1 << bit.key);
                              }

                              final success = await widget.setParameterSync(
                                  paramName, newValue.toDouble());
                              if (success) {
                                _savingParameters[paramName] = DateTime.now();
                                _scheduleSaveToEeprom();
                                setLocalState(() {});
                              }
                            },
                            activeColor: glass.onSurface,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                          ),
                        ),
                        Expanded(
                          child: Text(
                            bit.value,
                            style: TextStyle(
                              color: glass.onSurface,
                              fontSize: 11,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        );
      },
    );
  }

  /// 构建 THR_FAILSAFE 复选框
  Widget _buildThrFailsafeCheckbox(String paramName,
      Map<String, dynamic> parameters, TelemetryProvider provider) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final value = _getParameterInt(paramName, parameters);
    final isEnabled = value == 1;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 32,
          height: 32,
          child: Checkbox(
            value: isEnabled,
            onChanged: (v) async {
              final newValue = v == true ? 1.0 : 0.0;
              final success =
                  await widget.setParameterSync(paramName, newValue);
              if (success) {
                _savingParameters[paramName] = DateTime.now();
                _scheduleSaveToEeprom();
                if (mounted) setState(() {});
              }
            },
            activeColor: glass.onSurface,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ),
        Text(
          'Throttle failsafe',
          style: TextStyle(color: glass.onSurface, fontSize: AgcType.bodySmall),
        ),
      ],
    );
  }

  /// 构建 THR_FS_ACTION 下拉框
  Widget _buildThrFsActionDropdown(String paramName,
      Map<String, dynamic> parameters, TelemetryProvider provider) {
    final currentValue = _getParameterInt(paramName, parameters);

    final options = [
      const MapEntry(0, 'Disabled (alarm only)'),
      const MapEntry(1, 'Enter RTL'),
      const MapEntry(2, 'Continue mission'),
      const MapEntry(3, 'Enter glide'),
    ];

    return _buildFailsafeDropdownInput(
        paramName, currentValue, options, provider, parameters);
  }

  /// 构建固定翼地面站故障保护区域
  Widget _buildFixedWingGcsFailsafeSection(
    String fsGcsEnablParam,
    String shortActnKey,
    String longActnKey,
    String shortTimeoutKey,
    String longTimeoutKey,
    Map<String, dynamic> parameters,
    TelemetryProvider provider,
  ) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final layout = _layout;

    final isEnabled = _getParameterInt(fsGcsEnablParam, parameters) == 1;

    final shortActionField = _buildFailsafeDropdownField(
      label: _t(zh: '短失控动作', en: 'Short failsafe action'),
      paramName: shortActnKey,
      parameters: parameters,
      provider: provider,
      options: _getShortFailsafeActionOptions(),
    );

    final shortTimeoutField = _buildFailsafeInputField(
      label: _t(zh: '短失控超时', en: 'Short timeout'),
      paramName: shortTimeoutKey,
      unit: 's',
      parameters: parameters,
      provider: provider,
      minValue: 0,
      maxValue: 10,
    );

    final longActionField = _buildFailsafeDropdownField(
      label: _t(zh: '长失控动作', en: 'Long failsafe action'),
      paramName: longActnKey,
      parameters: parameters,
      provider: provider,
      options: _getLongFailsafeActionOptions(),
    );

    final longTimeoutField = _buildFailsafeInputField(
      label: _t(zh: '长失控超时', en: 'Long timeout'),
      paramName: longTimeoutKey,
      unit: 's',
      parameters: parameters,
      provider: provider,
      minValue: 0,
      maxValue: 300,
    );

    return FcSettingsSubSection(
      accent: AgcPalette.connection,
      title: AppLocalizations.of(context)!.groundStationFailsafe,
      padding: EdgeInsets.all(layout.isNarrow ? 8 : 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            dense: layout.compactInputs,
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(
              _t(zh: '启用地面站故障保护', en: 'Enable GCS failsafe'),
              style: TextStyle(
                color: glass.onSurface,
                fontSize: layout.labelFontSize,
                fontWeight: FontWeight.w500,
              ),
            ),
            subtitle: Text(
              fsGcsEnablParam,
              style: TextStyle(
                color: glass.onSurfaceVariant,
                fontSize: layout.isNarrow ? 10 : 11,
              ),
            ),
            value: isEnabled,
            onChanged: (v) async {
              final newValue = v == true ? 1.0 : 0.0;
              final success =
                  await _applyFailsafeParamChange(fsGcsEnablParam, newValue);
              if (success && mounted) setState(() {});
            },
            activeColor: AgcPalette.connection,
          ),
          if (isEnabled) ...[
            SizedBox(height: layout.fieldRowGap),
            Divider(
              height: 1,
              color: AgcSurface.line(context).withValues(alpha: 0.6),
            ),
            SizedBox(height: layout.fieldRowGap),
            _buildResponsiveFieldGrid([
              shortActionField,
              shortTimeoutField,
              longActionField,
              longTimeoutField,
            ]),
          ],
        ],
      ),
    );
  }

  /// 构建ROVER/Boat故障保护触发器区域
  Widget _buildRoverFailsafeTriggersSection(
      Map<String, dynamic> parameters, TelemetryProvider provider) {
    // ROVER/Boat使用类似多旋翼的布局
    return _buildMultirotorGeneralFailsafeTriggersSection(parameters, provider);
  }

  /// 构建多旋翼通用故障保护触发器区域（GridLayout 2列布局）
  Widget _buildMultirotorGeneralFailsafeTriggersSection(
      Map<String, dynamic> parameters, TelemetryProvider provider) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final layout = _layout;

    // 获取参数名（不区分大小写）
    String getParamName(String paramName) {
      final hasParam = parameters.keys.any(
          (key) => key.toString().toUpperCase() == paramName.toUpperCase());
      if (hasParam) {
        return parameters.keys
            .firstWhere(
              (key) => key.toString().toUpperCase() == paramName.toUpperCase(),
              orElse: () => paramName,
            )
            .toString();
      }
      return paramName;
    }

    final fsGcsEnableParam = getParamName('FS_GCS_ENABLE');
    final fsThrEnableParam = getParamName('FS_THR_ENABLE');
    final fsThrValueParam = getParamName('FS_THR_VALUE');
    final fsOptionsParam = getParamName('FS_OPTIONS');
    final fsVibeEnableParam = getParamName('FS_VIBE_ENABLE');
    final fsTempEnableParam = getParamName('FS_TEMP_ENABLE');
    final fsTempMaxParam = getParamName('FS_TEMP_MAX');
    final fsDrEnableParam = getParamName('FS_DR_ENABLE');
    final fsDrTimeoutParam = getParamName('FS_DR_TIMEOUT');

    final hp = EdgeInsets.zero;

    final gcsField = Padding(
      padding: hp,
      child: _buildFailsafeDropdownField(
        label: AppLocalizations.of(context)!.groundStationFailsafe,
        paramName: fsGcsEnableParam,
        parameters: parameters,
        provider: provider,
        options: [
          MapEntry(0, AppLocalizations.of(context)!.disabled),
          MapEntry(1, AppLocalizations.of(context)!.onlyAlarm),
          MapEntry(2, AppLocalizations.of(context)!.enableRtl),
        ],
      ),
    );
    final thrField = Padding(
      padding: hp,
      child: _buildFailsafeDropdownField(
        label: AppLocalizations.of(context)!.throttleFailsafe,
        paramName: fsThrEnableParam,
        parameters: parameters,
        provider: provider,
        options: [
          MapEntry(0, AppLocalizations.of(context)!.disabled),
          MapEntry(1, AppLocalizations.of(context)!.alwaysRtl),
          MapEntry(2, AppLocalizations.of(context)!.continueMissionInAutoMode),
          MapEntry(3, AppLocalizations.of(context)!.alwaysLand),
        ],
      ),
    );
    final pwmField = Padding(
      padding: hp,
      child: _buildFailsafeInputField(
        label: AppLocalizations.of(context)!.throttlePwmThreshold,
        paramName: fsThrValueParam,
        unit: '',
        parameters: parameters,
        provider: provider,
        minValue: 910,
        maxValue: 1100,
      ),
    );

    final topGrid = _buildResponsiveFieldGrid([gcsField, thrField, pwmField]);

    return Container(
      padding: layout.cardPadding,
      decoration: FcSettingsUi.sectionDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          FcSettingsSectionTitle(
            title: AppLocalizations.of(context)!.generalFailsafeTrigger,
            icon: Icons.warning_amber_rounded,
            accentColor: AgcStatus.warning,
            compact: layout.isNarrow,
            titleFontSize: layout.sectionTitleFontSize,
            showTitle: true,
          ),
          SizedBox(height: layout.titleBodyGap),
          topGrid,
          SizedBox(height: layout.titleBodyGap),

          // FS_OPTIONS 故障保护选项
          _buildFsOptionsSection(parameters, provider, fsOptionsParam),

          // 振动故障保护（多旋翼/ROVER专用）
          if (fsVibeEnableParam.isNotEmpty)
            _buildVibeFailsafeSection(parameters, provider, fsVibeEnableParam),

          // 温度故障保护（多旋翼/ROVER专用）
          if (fsTempEnableParam.isNotEmpty)
            _buildTempFailsafeSection(
                parameters, provider, fsTempEnableParam, fsTempMaxParam),

          // 深度释放保护（水下航行器/Submarine专用）
          // 检查 mavType 是否为水下航行器 (MAV_TYPE_SUBMARINE = 12) 或 FRAME_CLASS=7
          if (fsDrEnableParam.isNotEmpty &&
              (provider.telemetryData.mavType == 12 ||
                  parameters['FRAME_CLASS']?.toInt() == 7))
            _buildDeepReleaseFailsafeSection(
                parameters, provider, fsDrEnableParam, fsDrTimeoutParam),
        ],
      ),
    );
  }

  /// 构建振动故障保护区域
  Widget _buildVibeFailsafeSection(
    Map<String, dynamic> parameters,
    TelemetryProvider provider,
    String paramName,
  ) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final isEnabled = _getParameterInt(paramName, parameters) == 1;

    return FcSettingsSubSection(
      accent: AgcSpaceColors.orbitalPurple,
      margin: const EdgeInsets.only(top: 12),
      child: Row(
        children: [
          SizedBox(
            width: 32,
            height: 32,
            child: Checkbox(
              value: isEnabled,
              onChanged: (v) async {
                final newValue = v == true ? 1.0 : 0.0;
                final success =
                    await widget.setParameterSync(paramName, newValue);
                if (success) {
                  _savingParameters[paramName] = DateTime.now();
                  _scheduleSaveToEeprom();
                  if (mounted) setState(() {});
                }
              },
              activeColor: AgcSpaceColors.orbitalPurple,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppText.ui('振动故障保护 (FS_VIBE_ENABLE)'),
                  style: TextStyle(
                    color: glass.onSurface,
                    fontSize: AgcType.bodySmall,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  AppText.ui('当检测到过度振动时触发故障保护'),
                  style: TextStyle(
                    color: glass.onSurfaceVariant,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 构建 FS_OPTIONS 故障保护选项位掩码区域
  Widget _buildFsOptionsSection(Map<String, dynamic> parameters,
      TelemetryProvider provider, String paramName) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final currentValue = _getParameterInt(paramName, parameters);
    final screenWidth = MediaQuery.of(context).size.width;
    final isMobile = FcSettingsUi.isLayoutNarrow(context, breakpoint: 600);

    // FS_OPTIONS 位定义（根据 ArduPilot 文档）
    final fsOptionsBits = [
      MapEntry(0, 'Continue in Auto mode'),
      MapEntry(1, AppText.ui('Guided模式继续')),
      MapEntry(2, AppText.ui('RTL模式继续')),
      MapEntry(3, AppText.ui('Circle模式继续')),
      MapEntry(4, AppText.ui('Land模式继续')),
      MapEntry(5, AppText.ui('Follow模式继续')),
      MapEntry(6, AppText.ui('Sport模式继续')),
      MapEntry(7, AppText.ui('Flip模式继续')),
      MapEntry(8, AppText.ui('Tune模式继续')),
      MapEntry(9, AppText.ui('Land模式触发RTL')),
      MapEntry(10, AppText.ui('Prec Land模式RTL')),
      MapEntry(11, AppText.ui('ZigZag模式继续')),
      MapEntry(12, AppText.ui('SystemID模式继续')),
      MapEntry(13, AppText.ui('Auto RTL模式继续')),
      MapEntry(14, AppText.ui('Tuning模式继续')),
      MapEntry(15, AppText.ui('Scripting模式继续')),
      MapEntry(16, AppText.ui('RTL模式继续')),
      MapEntry(17, AppText.ui('Follow模式继续')),
    ];

    return StatefulBuilder(
      builder: (context, setLocalState) {
        return Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: glass.surfaceContainerHighest.withOpacity(0.5),
            borderRadius: BorderRadius.circular(AgcRadius.sm),
            border: Border.all(
              color: glass.outlineVariant.withOpacity(0.3),
              width: 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Icon(Icons.settings, color: glass.onSurface, size: 16),
                  const SizedBox(width: 6),
                  Text(
                    AppText.ui('故障保护选项 (FS_OPTIONS)'),
                    style: TextStyle(
                      color: glass.onSurface,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${AppText.ui('值: ')}${currentValue}',
                    style: TextStyle(
                      color: glass.onSurfaceVariant,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // 位掩码复选框网格
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: fsOptionsBits.map((bit) {
                  final isChecked = (currentValue & (1 << bit.key)) != 0;
                  return SizedBox(
                    width: isMobile ? (screenWidth - 60) / 2 : 160,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 32,
                          height: 32,
                          child: Checkbox(
                            value: isChecked,
                            onChanged: (value) async {
                              if (value == null) return;

                              int newValue;
                              if (value) {
                                newValue = currentValue | (1 << bit.key);
                              } else {
                                newValue = currentValue & ~(1 << bit.key);
                              }

                              // 保存参数
                              final success = await widget.setParameterSync(
                                  paramName, newValue.toDouble());
                              if (success) {
                                _savingParameters[paramName] = DateTime.now();
                                _scheduleSaveToEeprom();
                                setLocalState(() {});
                              }
                            },
                            activeColor: glass.onSurface,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                          ),
                        ),
                        Expanded(
                          child: Text(
                            bit.value,
                            style: TextStyle(
                              color: glass.onSurface,
                              fontSize: 11,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        );
      },
    );
  }

  /// 构建温度故障保护区域
  Widget _buildTempFailsafeSection(
    Map<String, dynamic> parameters,
    TelemetryProvider provider,
    String enableParamName,
    String maxTempParamName,
  ) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final layout = _layout;
    final isEnabled = _getParameterInt(enableParamName, parameters) == 1;
    final maxTemp = _getParameterDouble(maxTempParamName, parameters);

    return FcSettingsSubSection(
      accent: AgcStatus.danger,
      margin: EdgeInsets.only(top: layout.fieldRowGap),
      title: AppText.tr('温度故障保护', 'Temperature failsafe'),
      child: Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          // 启用复选框
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 32,
                height: 32,
                child: Checkbox(
                  value: isEnabled,
                  onChanged: (v) async {
                    final newValue = v == true ? 1.0 : 0.0;
                    final success = await widget.setParameterSync(
                        enableParamName, newValue);
                    if (success) {
                      _savingParameters[enableParamName] = DateTime.now();
                      _scheduleSaveToEeprom();
                      if (mounted) setState(() {});
                    }
                  },
                  activeColor: AgcStatus.danger,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
              Text(
                AppText.ui('启用 (FS_TEMP_ENABLE)'),
                style: TextStyle(color: glass.onSurface, fontSize: 11),
              ),
            ],
          ),

          // 最大温度输入框
          SizedBox(
            width: layout.isNarrow ? double.infinity : 120,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  AppText.ui('最高温度'),
                  style: TextStyle(color: glass.onSurfaceVariant, fontSize: 11),
                ),
                const SizedBox(height: 4),
                _buildFailsafeTextInput(
                  maxTempParamName,
                  maxTemp,
                  isDouble: false,
                  unit: '°C',
                  minValue: 0,
                  maxValue: 150,
                  provider: provider,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 构建深度释放故障保护区域
  Widget _buildDeepReleaseFailsafeSection(
    Map<String, dynamic> parameters,
    TelemetryProvider provider,
    String enableParamName,
    String timeoutParamName,
  ) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final layout = _layout;
    final isEnabled = _getParameterInt(enableParamName, parameters) == 1;
    final timeout = _getParameterDouble(timeoutParamName, parameters);

    final deepReleaseAccent = AgcSurface.cyan(context);

    return FcSettingsSubSection(
      accent: deepReleaseAccent,
      margin: EdgeInsets.only(top: layout.fieldRowGap),
      title: AppText.tr('深度释放保护 (水下航行器)', 'Depth release protection (underwater vehicle)'),
      child: Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          // 启用复选框
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 32,
                height: 32,
                child: Checkbox(
                  value: isEnabled,
                  onChanged: (v) async {
                    final newValue = v == true ? 1.0 : 0.0;
                    final success = await widget.setParameterSync(
                        enableParamName, newValue);
                    if (success) {
                      _savingParameters[enableParamName] = DateTime.now();
                      _scheduleSaveToEeprom();
                      if (mounted) setState(() {});
                    }
                  },
                  activeColor: deepReleaseAccent,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
              Text(
                AppText.ui('启用 (FS_DR_ENABLE)'),
                style: TextStyle(color: glass.onSurface, fontSize: 11),
              ),
            ],
          ),

          // 超时输入框
          SizedBox(
            width: layout.isNarrow ? double.infinity : 120,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  AppText.ui('超时时间'),
                  style: TextStyle(color: glass.onSurfaceVariant, fontSize: 11),
                ),
                const SizedBox(height: 4),
                _buildFailsafeTextInput(
                  timeoutParamName,
                  timeout,
                  isDouble: false,
                  unit: 's',
                  minValue: 0,
                  maxValue: 300,
                  provider: provider,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 构建地面站故障保护下拉框（多旋翼）
  Widget _buildGcsFailsafeDropdown({
    required String paramName,
    required Map<String, dynamic> parameters,
    required TelemetryProvider provider,
  }) {
    final currentValue = _getParameterInt(paramName, parameters);

    final localizations = AppLocalizations.of(context)!;
    final options = [
      MapEntry(0, localizations.disabled),
      MapEntry(1, localizations.onlyAlarm),
      MapEntry(2, localizations.enableRtl),
    ];

    return _buildFailsafeDropdownInput(
        paramName, currentValue, options, provider, parameters);
  }

  /// 构建Throttle failsafe下拉框（多旋翼）
  Widget _buildThrottleFailsafeDropdown({
    required String paramName,
    required Map<String, dynamic> parameters,
    required TelemetryProvider provider,
  }) {
    final currentValue = _getParameterInt(paramName, parameters);

    final localizations = AppLocalizations.of(context)!;
    final options = [
      MapEntry(0, localizations.disabled),
      MapEntry(1, localizations.alwaysRtl),
      MapEntry(2, localizations.continueMissionInAutoMode),
      MapEntry(3, localizations.alwaysLand),
    ];

    return _buildFailsafeDropdownInput(
        paramName, currentValue, options, provider, parameters);
  }

  /// 构建遥控器故障保护区域（已废弃，使用_buildGeneralFailsafeTriggersSection代替）
  @Deprecated('使用_buildGeneralFailsafeTriggersSection代替')
  Widget _buildRcFailsafeSection(
      Map<String, dynamic> parameters, TelemetryProvider provider) {
    final paramMetadata = ParameterMetadataService.instance;

    // 根据飞控类型确定参数名
    // 参考QGC代码：
    // - 固定翼(ArduPlane): THR_FAILSAFE/THR_FS_VALUE, FS_GCS_ENABL（MP地面站标准参数名，有下划线）
    // - 多旋翼(ArduCopter): FS_THR_ENABLE/FS_THR_VALUE, FS_GCS_ENABLE
    final isFixedWing = _isFixedWingVehicle(parameters, provider);

    // 确定油门保护参数名（根据飞控类型优先级选择）
    String? thrEnableParamName;
    String thrValueParamName; // 在所有分支中都会被赋值，不会是null

    // 先检查参数是否存在（不区分大小写，但优先使用标准大小写）
    final hasThrFailsafe = parameters.keys
        .any((key) => key.toString().toUpperCase() == 'THR_FAILSAFE');
    final hasThrFsValue = parameters.keys
        .any((key) => key.toString().toUpperCase() == 'THR_FS_VALUE');
    final hasFsThrEnable = parameters.keys
        .any((key) => key.toString().toUpperCase() == 'FS_THR_ENABLE');
    final hasFsThrValue = parameters.keys
        .any((key) => key.toString().toUpperCase() == 'FS_THR_VALUE');

    // 获取标准参数名（保持原始大小写），如果不存在则使用标准参数名
    String thrFailsafeKey = 'THR_FAILSAFE';
    String thrFsValueKey = 'THR_FS_VALUE';
    String fsThrEnableKey = 'FS_THR_ENABLE';
    String fsThrValueKey = 'FS_THR_VALUE';

    if (hasThrFailsafe) {
      try {
        final foundKey = parameters.keys.firstWhere(
          (key) => key.toString().toUpperCase() == 'THR_FAILSAFE',
          orElse: () => 'THR_FAILSAFE',
        );
        thrFailsafeKey = foundKey.toString();
      } catch (e) {
        // 如果找不到，使用默认值
        thrFailsafeKey = 'THR_FAILSAFE';
      }
    }

    if (hasThrFsValue) {
      try {
        final foundKey = parameters.keys.firstWhere(
          (key) => key.toString().toUpperCase() == 'THR_FS_VALUE',
          orElse: () => 'THR_FS_VALUE',
        );
        thrFsValueKey = foundKey.toString();
      } catch (e) {
        // 如果找不到，使用默认值
        thrFsValueKey = 'THR_FS_VALUE';
      }
    }

    if (hasFsThrEnable) {
      try {
        final foundKey = parameters.keys.firstWhere(
          (key) => key.toString().toUpperCase() == 'FS_THR_ENABLE',
          orElse: () => 'FS_THR_ENABLE',
        );
        fsThrEnableKey = foundKey.toString();
      } catch (e) {
        // 如果找不到，使用默认值
        fsThrEnableKey = 'FS_THR_ENABLE';
      }
    }

    if (hasFsThrValue) {
      try {
        final foundKey = parameters.keys.firstWhere(
          (key) => key.toString().toUpperCase() == 'FS_THR_VALUE',
          orElse: () => 'FS_THR_VALUE',
        );
        fsThrValueKey = foundKey.toString();
      } catch (e) {
        // 如果找不到，使用默认值
        fsThrValueKey = 'FS_THR_VALUE';
      }
    }

    if (isFixedWing) {
      // 固定翼：优先使用 THR_FAILSAFE/THR_FS_VALUE
      if (hasThrFailsafe) {
        thrEnableParamName = thrFailsafeKey;
        // 即使值参数不存在，也使用标准参数名（可能参数还未加载）
        thrValueParamName = hasThrFsValue ? thrFsValueKey : 'THR_FS_VALUE';
      } else if (hasFsThrEnable) {
        // 如果固定翼固件也支持多旋翼的参数名（向后兼容）
        thrEnableParamName = fsThrEnableKey;
        // 即使值参数不存在，也使用标准参数名（可能参数还未加载）
        thrValueParamName = hasFsThrValue ? fsThrValueKey : 'FS_THR_VALUE';
      } else {
        // 即使参数不存在，也尝试使用固定翼的标准参数名（可能参数还未加载或值为0）
        thrEnableParamName = 'THR_FAILSAFE';
        thrValueParamName = 'THR_FS_VALUE'; // 尝试使用标准参数名
      }
    } else {
      // 多旋翼：优先使用 FS_THR_ENABLE/FS_THR_VALUE
      if (hasFsThrEnable) {
        thrEnableParamName = fsThrEnableKey;
        // 即使值参数不存在，也使用标准参数名（可能参数还未加载）
        thrValueParamName = hasFsThrValue ? fsThrValueKey : 'FS_THR_VALUE';
      } else if (hasThrFailsafe) {
        // 如果多旋翼固件也支持固定翼的参数名（向后兼容）
        thrEnableParamName = thrFailsafeKey;
        // 即使值参数不存在，也使用标准参数名（可能参数还未加载）
        thrValueParamName = hasThrFsValue ? thrFsValueKey : 'THR_FS_VALUE';
      } else {
        // 即使参数不存在，也尝试使用多旋翼的标准参数名（可能参数还未加载或值为0）
        thrEnableParamName = 'FS_THR_ENABLE';
        thrValueParamName = 'FS_THR_VALUE'; // 尝试使用标准参数名
      }
    }

    // 确定地面站保护参数名
    // 参考MP地面站：固定翼使用FS_GCS_ENABL（有下划线），多旋翼使用FS_GCS_ENABLE
    // 对于固定翼，即使参数不存在，也尝试使用FS_GCS_ENABL（因为这是MP地面站和ArduPilot的标准参数名）
    // 对于多旋翼，即使参数不存在，也尝试使用FS_GCS_ENABLE（因为这是多旋翼的标准参数名）
    String gcsEnableParamName;
    if (isFixedWing) {
      // 固定翼：优先使用 FS_GCS_ENABL（有下划线，MP地面站和ArduPilot标准参数名）
      // 同时兼容 FS_GCSENABL（无下划线，旧版本）的情况
      final hasFsGcsEnabl = parameters.keys.any((key) {
        final keyUpper = key.toString().toUpperCase();
        return keyUpper == 'FS_GCS_ENABL' || keyUpper == 'FS_GCSENABL';
      });
      if (hasFsGcsEnabl) {
        try {
          // 优先查找 FS_GCS_ENABL（有下划线，标准参数名）
          final foundKey = parameters.keys.firstWhere(
            (key) => key.toString().toUpperCase() == 'FS_GCS_ENABL',
            orElse: () {
              // 如果没有找到有下划线的，尝试无下划线的（向后兼容）
              try {
                return parameters.keys.firstWhere(
                  (key) => key.toString().toUpperCase() == 'FS_GCSENABL',
                  orElse: () => 'FS_GCS_ENABL',
                );
              } catch (e) {
                return 'FS_GCS_ENABL';
              }
            },
          );
          gcsEnableParamName = foundKey.toString();
        } catch (e) {
          // 如果找不到，使用默认值（有下划线，标准参数名）
          gcsEnableParamName = 'FS_GCS_ENABL';
        }
      } else {
        // 即使参数不存在，也尝试使用标准参数名（可能参数还未加载或值为0）
        gcsEnableParamName = 'FS_GCS_ENABL';
      }
    } else {
      // 多旋翼：优先使用 FS_GCS_ENABLE
      final hasFsGcsEnable = parameters.keys
          .any((key) => key.toString().toUpperCase() == 'FS_GCS_ENABLE');
      if (hasFsGcsEnable) {
        try {
          final foundKey = parameters.keys.firstWhere(
            (key) => key.toString().toUpperCase() == 'FS_GCS_ENABLE',
            orElse: () => 'FS_GCS_ENABLE',
          );
          gcsEnableParamName = foundKey.toString();
        } catch (e) {
          // 如果找不到，使用默认值
          gcsEnableParamName = 'FS_GCS_ENABLE';
        }
      } else {
        // 即使参数不存在，也尝试使用标准参数名（可能参数还未加载或值为0）
        gcsEnableParamName = 'FS_GCS_ENABLE';
      }
    }
    // FS_GCS_TIMEOUT 是标准参数名，即使参数不存在也应该显示输入框
    // 使用不区分大小写的方式检查参数是否存在
    final hasGcsTimeout = parameters.keys
        .any((key) => key.toString().toUpperCase() == 'FS_GCS_TIMEOUT');
    // 即使参数不存在，也使用标准参数名（可能参数还未加载或值为0）
    final gcsTimeoutParamName = hasGcsTimeout
        ? (parameters.keys
            .firstWhere(
              (key) => key.toString().toUpperCase() == 'FS_GCS_TIMEOUT',
              orElse: () => 'FS_GCS_TIMEOUT',
            )
            .toString())
        : 'FS_GCS_TIMEOUT'; // 使用标准参数名

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(
          color: Colors.white.withOpacity(0.2),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.warning,
                  color: AgcStatus.warning.withOpacity(0.8), size: 18),
              const SizedBox(width: 8),
              Text(
                AppLocalizations.of(context)!.rcFailsafe,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // 油门PWM threshold启用（复选框+输入框）
          // 注意：我们已经确保 thrEnableParamName 总是有值（在else分支中设置了默认值）
          _buildFailsafeCheckboxWithInput(
            paramName: thrEnableParamName,
            label: AppLocalizations.of(context)!.throttlePwmThresholdEnable,
            description: paramMetadata.getParameterInfo(thrEnableParamName,
                    locale: Localizations.localeOf(context))['displayName'] ??
                (isFixedWing
                    ? AppLocalizations.of(context)!
                        .enableThrottlePwmFailsafeFixedWing
                    : AppLocalizations.of(context)!
                        .enableThrottlePwmFailsafeMultirotor),
            parameters: parameters,
            provider: provider,
            inputParamName: thrValueParamName,
            inputLabel: AppLocalizations.of(context)!.throttlePwmThreshold,
            inputUnit: '',
            inputMin: 910,
            inputMax: 1100,
            inputDescription: paramMetadata.getParameterInfo(thrValueParamName,
                    locale: Localizations.localeOf(context))['desc'] ??
                AppLocalizations.of(context)!.throttlePwmThresholdDescription,
          ),

          const SizedBox(height: 8),

          // 地面站故障保护（复选框+超时）
          // 注意：固定翼使用FS_GCS_ENABL（有下划线，MP地面站标准参数名），多旋翼使用FS_GCS_ENABLE
          // 即使参数不存在也显示（因为这是标准参数名，可能参数还未加载）
          // 注意：我们已经确保 gcsEnableParamName 总是有值（在else分支中设置了默认值）
          _buildFailsafeCheckboxWithInput(
            paramName: gcsEnableParamName,
            label: AppLocalizations.of(context)!.groundStationFailsafe,
            description: paramMetadata.getParameterInfo(gcsEnableParamName,
                    locale: Localizations.localeOf(context))['displayName'] ??
                (isFixedWing
                    ? AppLocalizations.of(context)!
                        .enableGroundStationFailsafeFixedWing
                    : AppLocalizations.of(context)!
                        .enableGroundStationFailsafeMultirotor),
            parameters: parameters,
            provider: provider,
            inputParamName: gcsTimeoutParamName,
            inputLabel: AppLocalizations.of(context)!.groundStationTimeout,
            inputUnit: AppText.ui('秒'),
            inputMin: 0,
            inputMax: 300,
            inputDescription: paramMetadata.getParameterInfo('FS_GCS_TIMEOUT',
                    locale: Localizations.localeOf(context))['desc'] ??
                AppLocalizations.of(context)!
                    .groundStationConnectionTimeoutDescription,
          ),
        ],
      ),
    );
  }

  /// 构建电池故障保护区域（重构为2列布局）
  Widget _buildBatteryFailsafeSection(
      Map<String, dynamic> parameters, TelemetryProvider provider) {
    final paramMetadata = ParameterMetadataService.instance;

    // 根据飞控类型确定电池故障保护参数名
    // 参考QGC代码：
    // - 固定翼(ArduPlane): 使用 FS_BATT_MAH, FS_BATT_VOLTAGE（不包含动作参数）
    // - 多旋翼(ArduCopter): 使用 BATT_FS_LOW_ACT, BATT_FS_CRT_ACT, BATT_LOW_MAH, BATT_CRT_MAH, BATT_LOW_VOLT, BATT_CRT_VOLT
    final isFixedWing = _isFixedWingVehicle(parameters, provider);

    // 根据固件类型选择参数名
    String? battLowActParam;
    String? battCrtActParam;
    String? battLowVoltParam;
    String? battCrtVoltParam;
    String? battLowMahParam;
    String? battCrtMahParam;

    if (isFixedWing) {
      // 固定翼：只显示阈值参数，不显示动作参数
      // 使用不区分大小写的方式检查参数
      final hasFsBattVoltage = parameters.keys
          .any((key) => key.toString().toUpperCase() == 'FS_BATT_VOLTAGE');
      final hasBattLowVolt = parameters.keys
          .any((key) => key.toString().toUpperCase() == 'BATT_LOW_VOLT');
      final hasFsBattMah = parameters.keys
          .any((key) => key.toString().toUpperCase() == 'FS_BATT_MAH');
      final hasBattLowMah = parameters.keys
          .any((key) => key.toString().toUpperCase() == 'BATT_LOW_MAH');
      final hasBattCrtVolt = parameters.keys
          .any((key) => key.toString().toUpperCase() == 'BATT_CRT_VOLT');
      final hasBattCrtMah = parameters.keys
          .any((key) => key.toString().toUpperCase() == 'BATT_CRT_MAH');

      // 固定翼优先使用 FS_BATT_*，如果没有则使用 BATT_LOW_*
      if (hasFsBattVoltage) {
        battLowVoltParam = parameters.keys
            .firstWhere(
              (key) => key.toString().toUpperCase() == 'FS_BATT_VOLTAGE',
              orElse: () => 'FS_BATT_VOLTAGE',
            )
            .toString();
      } else if (hasBattLowVolt) {
        battLowVoltParam = parameters.keys
            .firstWhere(
              (key) => key.toString().toUpperCase() == 'BATT_LOW_VOLT',
              orElse: () => 'BATT_LOW_VOLT',
            )
            .toString();
      } else {
        // 即使参数不存在，也使用标准参数名（可能参数还未加载）
        battLowVoltParam = 'BATT_LOW_VOLT';
      }

      if (hasFsBattMah) {
        battLowMahParam = parameters.keys
            .firstWhere(
              (key) => key.toString().toUpperCase() == 'FS_BATT_MAH',
              orElse: () => 'FS_BATT_MAH',
            )
            .toString();
      } else if (hasBattLowMah) {
        battLowMahParam = parameters.keys
            .firstWhere(
              (key) => key.toString().toUpperCase() == 'BATT_LOW_MAH',
              orElse: () => 'BATT_LOW_MAH',
            )
            .toString();
      } else {
        // 即使参数不存在，也使用标准参数名（可能参数还未加载）
        battLowMahParam = 'BATT_LOW_MAH';
      }

      // 固定翼可能没有临界电压/电量参数
      if (hasBattCrtVolt) {
        battCrtVoltParam = parameters.keys
            .firstWhere(
              (key) => key.toString().toUpperCase() == 'BATT_CRT_VOLT',
              orElse: () => 'BATT_CRT_VOLT',
            )
            .toString();
      }
      if (hasBattCrtMah) {
        battCrtMahParam = parameters.keys
            .firstWhere(
              (key) => key.toString().toUpperCase() == 'BATT_CRT_MAH',
              orElse: () => 'BATT_CRT_MAH',
            )
            .toString();
      }

      // 固定翼不显示动作参数
      battLowActParam = null;
      battCrtActParam = null;
    } else {
      // 多旋翼：显示动作参数和阈值参数
      // 使用不区分大小写的方式检查参数
      final hasBattFsLowAct = parameters.keys
          .any((key) => key.toString().toUpperCase() == 'BATT_FS_LOW_ACT');
      final hasBattFsCrtAct = parameters.keys
          .any((key) => key.toString().toUpperCase() == 'BATT_FS_CRT_ACT');
      final hasBattLowVolt = parameters.keys
          .any((key) => key.toString().toUpperCase() == 'BATT_LOW_VOLT');
      final hasBattCrtVolt = parameters.keys
          .any((key) => key.toString().toUpperCase() == 'BATT_CRT_VOLT');
      final hasBattLowMah = parameters.keys
          .any((key) => key.toString().toUpperCase() == 'BATT_LOW_MAH');
      final hasBattCrtMah = parameters.keys
          .any((key) => key.toString().toUpperCase() == 'BATT_CRT_MAH');

      // 动作参数
      if (hasBattFsLowAct) {
        battLowActParam = parameters.keys
            .firstWhere(
              (key) => key.toString().toUpperCase() == 'BATT_FS_LOW_ACT',
              orElse: () => 'BATT_FS_LOW_ACT',
            )
            .toString();
      } else {
        // 即使参数不存在，也使用标准参数名（可能参数还未加载）
        battLowActParam = 'BATT_FS_LOW_ACT';
      }

      if (hasBattFsCrtAct) {
        battCrtActParam = parameters.keys
            .firstWhere(
              (key) => key.toString().toUpperCase() == 'BATT_FS_CRT_ACT',
              orElse: () => 'BATT_FS_CRT_ACT',
            )
            .toString();
      } else {
        // 即使参数不存在，也使用标准参数名（可能参数还未加载）
        battCrtActParam = 'BATT_FS_CRT_ACT';
      }

      // 阈值参数
      if (hasBattLowVolt) {
        battLowVoltParam = parameters.keys
            .firstWhere(
              (key) => key.toString().toUpperCase() == 'BATT_LOW_VOLT',
              orElse: () => 'BATT_LOW_VOLT',
            )
            .toString();
      } else {
        // 即使参数不存在，也使用标准参数名（可能参数还未加载）
        battLowVoltParam = 'BATT_LOW_VOLT';
      }

      if (hasBattCrtVolt) {
        battCrtVoltParam = parameters.keys
            .firstWhere(
              (key) => key.toString().toUpperCase() == 'BATT_CRT_VOLT',
              orElse: () => 'BATT_CRT_VOLT',
            )
            .toString();
      } else {
        // 即使参数不存在，也使用标准参数名（可能参数还未加载）
        battCrtVoltParam = 'BATT_CRT_VOLT';
      }

      if (hasBattLowMah) {
        battLowMahParam = parameters.keys
            .firstWhere(
              (key) => key.toString().toUpperCase() == 'BATT_LOW_MAH',
              orElse: () => 'BATT_LOW_MAH',
            )
            .toString();
      } else {
        // 即使参数不存在，也使用标准参数名（可能参数还未加载）
        battLowMahParam = 'BATT_LOW_MAH';
      }

      if (hasBattCrtMah) {
        battCrtMahParam = parameters.keys
            .firstWhere(
              (key) => key.toString().toUpperCase() == 'BATT_CRT_MAH',
              orElse: () => 'BATT_CRT_MAH',
            )
            .toString();
      } else {
        // 即使参数不存在，也使用标准参数名（可能参数还未加载）
        battCrtMahParam = 'BATT_CRT_MAH';
      }
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(
          color: Colors.white.withOpacity(0.2),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.battery_alert,
                  color: AgcStatus.danger.withOpacity(0.8), size: 18),
              const SizedBox(width: 8),
              Text(
                AppLocalizations.of(context)!.batteryFailsafe,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // 多旋翼与固定翼均使用 BATT_FS_* 动作参数（ArduPlane/ArduCopter 通用）
          if (battLowActParam != null) ...[
            _buildFailsafeParameterRow(
              paramName: battLowActParam,
              label: AppLocalizations.of(context)!.lowVoltageAction,
              unit: '',
              description: paramMetadata.getParameterInfo(battLowActParam,
                      locale: Localizations.localeOf(context))['displayName'] ??
                  AppText.ui('电池低电压时执行的动作'),
              parameters: parameters,
              provider: provider,
              type: 'dropdown',
              dropdownOptions: _getBatteryFailsafeActionOptions(
                battLowActParam,
                isFixedWing: isFixedWing,
                mavType: provider.telemetryData.mavType,
              ),
            ),
            const SizedBox(height: 8),
          ],

          if (battCrtActParam != null) ...[
            _buildFailsafeParameterRow(
              paramName: battCrtActParam,
              label: AppLocalizations.of(context)!.criticalVoltageAction,
              unit: '',
              description: paramMetadata.getParameterInfo(battCrtActParam,
                      locale: Localizations.localeOf(context))['displayName'] ??
                  AppText.ui('电池临界电压时执行的动作'),
              parameters: parameters,
              provider: provider,
              type: 'dropdown',
              dropdownOptions: _getBatteryFailsafeActionOptions(
                battCrtActParam,
                isFixedWing: isFixedWing,
                mavType: provider.telemetryData.mavType,
              ),
            ),
            const SizedBox(height: 12),
          ],

          // 阈值参数（固定翼和多旋翼都显示，代码逻辑确保这些变量会被赋值）
          if (battLowVoltParam != null) ...[
            const SizedBox(height: 12),
            _buildFailsafeParameterRow(
              paramName: battLowVoltParam!,
              label: AppLocalizations.of(context)!.lowVoltageThreshold,
              unit: 'V',
              description: paramMetadata.getParameterInfo(battLowVoltParam!,
                      locale: Localizations.localeOf(context))['displayName'] ??
                  AppText.ui('触发低电压故障保护的电压阈值'),
              parameters: parameters,
              provider: provider,
              type: 'input',
              isDouble: true,
            ),
          ],

          if (battCrtVoltParam != null) ...[
            const SizedBox(height: 12),
            _buildFailsafeParameterRow(
              paramName: battCrtVoltParam!,
              label: AppLocalizations.of(context)!.criticalVoltageThreshold,
              unit: 'V',
              description: paramMetadata.getParameterInfo(battCrtVoltParam!,
                      locale: Localizations.localeOf(context))['displayName'] ??
                  AppText.ui('触发临界电压故障保护的电压阈值'),
              parameters: parameters,
              provider: provider,
              type: 'input',
              isDouble: true,
            ),
          ],

          if (battLowMahParam != null) ...[
            const SizedBox(height: 12),
            _buildFailsafeParameterRow(
              paramName: battLowMahParam!,
              label: AppLocalizations.of(context)!.lowMahThreshold,
              unit: 'mAh',
              description: paramMetadata.getParameterInfo(battLowMahParam!,
                      locale: Localizations.localeOf(context))['displayName'] ??
                  AppText.ui('触发低电量故障保护的电量阈值'),
              parameters: parameters,
              provider: provider,
              type: 'input',
              isDouble: false,
            ),
          ],

          if (battCrtMahParam != null) ...[
            const SizedBox(height: 12),
            _buildFailsafeParameterRow(
              paramName: battCrtMahParam!,
              label: AppLocalizations.of(context)!.criticalMahThreshold,
              unit: 'mAh',
              description: paramMetadata.getParameterInfo(battCrtMahParam!,
                      locale: Localizations.localeOf(context))['displayName'] ??
                  AppText.ui('触发临界电量故障保护的电量阈值'),
              parameters: parameters,
              provider: provider,
              type: 'input',
              isDouble: false,
            ),
          ],
        ],
      ),
    );
  }

  /// 构建其他故障保护区域（新增，包含FS_SHORT_ACTN、FS_LONG_ACTN等）
  /// 注意：这些参数是固定翼专用的
  Widget _buildOtherFailsafeSection(
      Map<String, dynamic> parameters, TelemetryProvider provider) {
    // 检查是否为固定翼
    final isFixedWing = _isFixedWingVehicle(parameters, provider);

    // 如果不是固定翼，不显示此区域
    if (!isFixedWing) {
      return const SizedBox.shrink();
    }

    // 使用不区分大小写的方式检查参数是否存在
    final hasShortActn = parameters.keys
        .any((key) => key.toString().toUpperCase() == 'FS_SHORT_ACTN');
    final hasLongActn = parameters.keys
        .any((key) => key.toString().toUpperCase() == 'FS_LONG_ACTN');
    final hasShortTimeout = parameters.keys
        .any((key) => key.toString().toUpperCase() == 'FS_SHORT_TIMEOUT');
    final hasLongTimeout = parameters.keys
        .any((key) => key.toString().toUpperCase() == 'FS_LONG_TIMEOUT');

    // 获取标准参数名（保持原始大小写），如果不存在则使用标准参数名
    String shortActnKey = 'FS_SHORT_ACTN';
    String longActnKey = 'FS_LONG_ACTN';
    String shortTimeoutKey = 'FS_SHORT_TIMEOUT';
    String longTimeoutKey = 'FS_LONG_TIMEOUT';

    try {
      if (hasShortActn) {
        shortActnKey = parameters.keys
            .firstWhere(
              (key) => key.toString().toUpperCase() == 'FS_SHORT_ACTN',
            )
            .toString();
      }
    } catch (e) {
      shortActnKey = 'FS_SHORT_ACTN';
    }

    try {
      if (hasLongActn) {
        longActnKey = parameters.keys
            .firstWhere(
              (key) => key.toString().toUpperCase() == 'FS_LONG_ACTN',
            )
            .toString();
      }
    } catch (e) {
      longActnKey = 'FS_LONG_ACTN';
    }

    try {
      if (hasShortTimeout) {
        shortTimeoutKey = parameters.keys
            .firstWhere(
              (key) => key.toString().toUpperCase() == 'FS_SHORT_TIMEOUT',
            )
            .toString();
      }
    } catch (e) {
      shortTimeoutKey = 'FS_SHORT_TIMEOUT';
    }

    try {
      if (hasLongTimeout) {
        longTimeoutKey = parameters.keys
            .firstWhere(
              (key) => key.toString().toUpperCase() == 'FS_LONG_TIMEOUT',
            )
            .toString();
      }
    } catch (e) {
      longTimeoutKey = 'FS_LONG_TIMEOUT';
    }

    // 如果没有任何参数，不显示此区域
    if (!hasShortActn && !hasLongActn && !hasShortTimeout && !hasLongTimeout) {
      return const SizedBox.shrink();
    }

    return Container(
      padding: const EdgeInsets.all(16),
      margin: const EdgeInsets.only(bottom: 0),
      decoration: BoxDecoration(
        color: AgcSpaceColors.orbitalPurple.withOpacity(0.08),
        borderRadius: BorderRadius.circular(AgcRadius.md),
        border: Border.all(
          color: AgcSpaceColors.orbitalPurple.withOpacity(0.35),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.15),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: AgcSpaceColors.orbitalPurple.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(AgcRadius.xs),
                ),
                child: Icon(
                  Icons.settings_backup_restore,
                  color: AgcSpaceColors.orbitalPurple.withOpacity(0.9),
                  size: 16,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                AppText.ui('短失控和长失控设置（固定翼专用）'),
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.3,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // 短失控设置
          if (hasShortActn || hasShortTimeout) ...[
            Container(
              padding: const EdgeInsets.all(14),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: AgcSpaceColors.orbitalPurple.withOpacity(0.09),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: AgcSpaceColors.orbitalPurple.withOpacity(0.4),
                  width: 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: AgcSpaceColors.orbitalPurple.withOpacity(0.1),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    AppLocalizations.of(context)!.shortLossOfControlSettings,
                    style: TextStyle(
                      color: AgcSpaceColors.orbitalPurple.withOpacity(0.9),
                      fontSize: AgcType.bodySmall,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (hasShortActn) ...[
                    _buildFailsafeParameterRow(
                      paramName: shortActnKey,
                      label: AppLocalizations.of(context)!
                          .shortLossOfControlAction,
                      unit: '',
                      description: AppLocalizations.of(context)!
                          .shortLossOfControlActionDescription,
                      parameters: parameters,
                      provider: provider,
                      type: 'dropdown',
                      dropdownOptions: _getShortFailsafeActionOptions(),
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (hasShortTimeout) ...[
                    _buildFailsafeParameterRow(
                      paramName: shortTimeoutKey,
                      label: AppLocalizations.of(context)!
                          .shortLossOfControlTimeout,
                      unit: AppLocalizations.of(context)!.seconds,
                      description: AppLocalizations.of(context)!
                          .shortLossOfControlTimeoutDescription,
                      parameters: parameters,
                      provider: provider,
                      type: 'input',
                      isDouble: true, // 支持浮点数，如1.5
                      minValue: 0,
                      maxValue: 10,
                    ),
                  ],
                ],
              ),
            ),
          ],

          // 长失控设置
          if (hasLongActn || hasLongTimeout) ...[
            Container(
              padding: const EdgeInsets.all(14),
              margin: const EdgeInsets.only(bottom: 0),
              decoration: BoxDecoration(
                color: AgcStatus.warning.withOpacity(0.09),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: AgcStatus.warning.withOpacity(0.4),
                  width: 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: AgcStatus.warning.withOpacity(0.1),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    AppLocalizations.of(context)!.longLossOfControlSettings,
                    style: TextStyle(
                      color: AgcStatus.warning.withOpacity(0.9),
                      fontSize: AgcType.bodySmall,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (hasLongActn) ...[
                    _buildFailsafeParameterRow(
                      paramName: longActnKey,
                      label:
                          AppLocalizations.of(context)!.longLossOfControlAction,
                      unit: '',
                      description: AppLocalizations.of(context)!
                          .longLossOfControlActionDescription,
                      parameters: parameters,
                      provider: provider,
                      type: 'dropdown',
                      dropdownOptions: _getLongFailsafeActionOptions(),
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (hasLongTimeout) ...[
                    _buildFailsafeParameterRow(
                      paramName: longTimeoutKey,
                      label: AppLocalizations.of(context)!
                          .longLossOfControlTimeout,
                      unit: AppLocalizations.of(context)!.seconds,
                      description: AppLocalizations.of(context)!
                          .longLossOfControlTimeoutDescription,
                      parameters: parameters,
                      provider: provider,
                      type: 'input',
                      isDouble: false,
                      minValue: 0,
                      maxValue: 300,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// 获取短失控动作选项（固定翼专用）
  /// 根据Mission Planner源码：0=CIRCLE/no change, 1=CIRCLE, 2=FBWA at zero throttle, 3=Disable, 4=FBWB
  List<MapEntry<int, String>> _getShortFailsafeActionOptions() {
    final locale = Localizations.localeOf(context);

    // 优先使用硬编码的中文选项列表
    final localizations = AppLocalizations.of(context)!;
    final defaultOptions = [
      MapEntry(0, localizations.noChangeCircle),
      MapEntry(1, localizations.circle),
      MapEntry(2, localizations.forwardFlightStabilize),
      MapEntry(3, localizations.disabled),
      MapEntry(4, localizations.backwardFlightStabilize),
    ];

    // 尝试从翻译服务获取翻译（如果翻译服务有更好的翻译，则使用翻译服务的）
    final translationService = ParameterTranslationService.instance;
    return defaultOptions.map((entry) {
      final translated = translationService.getOptionValueTranslation(
        'FS_SHORT_ACTN',
        entry.key.toString(),
        locale,
      );
      // 优先使用翻译服务的翻译，如果没有则使用硬编码的中文选项
      return MapEntry(entry.key, translated ?? entry.value);
    }).toList();
  }

  /// 获取长失控动作选项（固定翼专用）
  /// 根据Mission Planner源码：0=Continue, 1=ReturnToLaunch, 2=Glide, 3=Deploy Parachute
  List<MapEntry<int, String>> _getLongFailsafeActionOptions() {
    final locale = Localizations.localeOf(context);

    // 使用本地化字符串
    final localizations = AppLocalizations.of(context)!;
    final defaultOptions = [
      MapEntry(0, localizations.continueAction),
      MapEntry(1, localizations.returnToLaunchRtl),
      MapEntry(2, localizations.glide),
      MapEntry(3, localizations.openParachute),
    ];

    // 尝试从翻译服务获取翻译（如果翻译服务有更好的翻译，则使用翻译服务的）
    final translationService = ParameterTranslationService.instance;
    return defaultOptions.map((entry) {
      final translated = translationService.getOptionValueTranslation(
        'FS_LONG_ACTN',
        entry.key.toString(),
        locale,
      );
      // 优先使用翻译服务的翻译，如果没有则使用本地化字符串
      return MapEntry(entry.key, translated ?? entry.value);
    }).toList();
  }

  /// 构建失控参数行（2列布局：左侧参数名称+单位+输入框，右侧说明）
  Widget _buildFailsafeParameterRow({
    required String paramName,
    required String label,
    required String unit,
    required String description,
    required Map<String, dynamic> parameters,
    required TelemetryProvider provider,
    String type = 'input', // 'input' or 'dropdown'
    bool isDouble = false,
    List<MapEntry<int, String>>? dropdownOptions,
    int minValue = 0,
    int maxValue = 99999,
  }) {
    // 实时读取参数值，确保下拉框能正确显示当前值
    // 对于小数参数，使用_getParameterDouble；对于整数参数，使用_getParameterInt
    final currentValue = isDouble
        ? _getParameterDouble(paramName, parameters).toInt()
        : _getParameterInt(paramName, parameters);
    final isPhoneLayout = AppBreakpoints.isPhone(context);
    final inputWidget = (type == 'dropdown' && dropdownOptions != null)
        ? Selector<TelemetryProvider, int?>(
            key: ValueKey(paramName),
            selector: (context, provider) {
              return provider.parameters[paramName]?.toInt();
            },
            shouldRebuild: (prev, next) => prev != next,
            builder: (context, paramValue, child) {
              final effectiveValue = paramValue ?? currentValue;
              final currentProvider =
                  Provider.of<TelemetryProvider>(context, listen: false);
              return _buildFailsafeDropdownInput(paramName, effectiveValue,
                  dropdownOptions, currentProvider, currentProvider.parameters);
            },
          )
        : _buildFailsafeTextInput(
            paramName,
            isDouble
                ? _getParameterDouble(paramName, parameters)
                : currentValue.toDouble(),
            isDouble: isDouble,
            unit: unit,
            minValue: minValue,
            maxValue: maxValue,
            provider: provider,
          );

    if (isPhoneLayout) {
      return ParameterTile(
        label: label,
        unit: unit.isEmpty ? null : unit,
        description: description,
        child: inputWidget,
      );
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: AgcSurface.inputCard(context),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 左侧：参数名称+单位+输入框
          Expanded(
            flex: 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        label,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurface,
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (unit.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Text(
                        '($unit)',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontSize: AgcType.bodySmall,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                inputWidget,
              ],
            ),
          ),
          const SizedBox(width: 12),
          // 右侧：参数说明
          Expanded(
            flex: 3,
            child: Padding(
              padding: const EdgeInsets.only(top: 24),
              child: Text(
                description,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: AgcType.bodySmall,
                  height: 1.4,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 构建文本输入框（优化版：使用独立的StatefulWidget避免频繁重建）
  /// 第二层优化：使用独立的Selector，只监听单个参数的值
  Widget _buildFailsafeTextInput(
    String paramName,
    double currentValue, {
    bool isDouble = false,
    String? unit,
    int minValue = 0,
    int maxValue = 99999,
    TelemetryProvider? provider,
    bool compact = false,
  }) {
    // 第二层优化：每个参数输入框独立监听单个参数的值
    return Selector<TelemetryProvider, double?>(
      key: ValueKey(paramName), // 使用ValueKey确保Widget身份稳定
      selector: (context, provider) {
        if (paramName.toUpperCase() == 'LAND_SPEED') {
          return _landSpeedDisplayMs(provider.parameters, provider);
        }
        return provider.parameters[paramName]?.toDouble();
      },
      shouldRebuild: (prev, next) {
        // 只有这个参数的值变化时才重建
        if (prev == null && next == null) return false;
        if (prev == null || next == null) return true;
        return (prev - next).abs() > 0.0001; // 使用阈值避免微小变化
      },
      builder: (context, paramValue, child) {
        // 只有这个参数变化时，这个输入框才会重建
        final effectiveValue = paramValue ?? currentValue;
        return _FailsafeInputFieldWidget(
          paramName: paramName,
          currentValue: effectiveValue,
          isDouble: isDouble,
          unit: unit ?? '',
          minValue: minValue,
          maxValue: maxValue,
          compact: compact,
          provider: provider ??
              Provider.of<TelemetryProvider>(context, listen: false),
          onSubmitted: (value) {
            final currentProvider =
                Provider.of<TelemetryProvider>(context, listen: false);
            final currentVal =
                currentProvider.parameters[paramName]?.toDouble() ??
                    effectiveValue;
            _handleFailsafeInputSubmit(
              paramName,
              value,
              isDouble ? currentVal.toInt() : currentVal.toInt(),
              minValue,
              maxValue,
              isDouble,
              _getFailsafeInputController(
                paramName,
                isDouble ? currentVal.toInt() : currentVal.toInt(),
                isDouble,
              ),
            );
          },
          getLocalParameter: (key) {
            if (_failsafeLocalParameters != null) {
              try {
                final localKey = _failsafeLocalParameters!.keys.firstWhere(
                  (k) => k.toString().toUpperCase() == key.toUpperCase(),
                );
                return _failsafeLocalParameters![localKey]?.toDouble();
              } catch (e) {
                return null;
              }
            }
            return null;
          },
          isSaving: (key) {
            if (!_savingParameters.containsKey(key)) return false;
            final saveTime = _savingParameters[key]!;
            return DateTime.now().difference(saveTime) <=
                _parameterSaveIgnoreDuration;
          },
        );
      },
    );
  }

  /// 构建下拉选择输入
  Widget _buildFailsafeDropdownInput(
    String paramName,
    int currentValue,
    List<MapEntry<int, String>> options,
    TelemetryProvider provider,
    Map<String, dynamic> parameters,
  ) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // 实时读取参数值，确保下拉框显示的是最新的值
    // 优先从本地缓存读取（用户刚修改的值），然后从parameters读取（从provider读取的最新值）
    int displayValue = currentValue;

    // 检查参数是否正在保存中（2秒内），如果是，优先使用本地缓存的值
    final now = DateTime.now();
    if (_savingParameters.containsKey(paramName)) {
      final saveTime = _savingParameters[paramName]!;
      if (now.difference(saveTime) <= _parameterSaveIgnoreDuration) {
        // 在保存后的2秒内，优先使用本地缓存的值
        if (_failsafeLocalParameters != null) {
          try {
            final localKey = _failsafeLocalParameters!.keys.firstWhere(
              (key) => key.toString().toUpperCase() == paramName.toUpperCase(),
            );
            final localValue = _failsafeLocalParameters![localKey]?.toInt();
            if (localValue != null) {
              displayValue = localValue;
            }
          } catch (e) {
            // 本地缓存中没有，使用currentValue
          }
        }
      } else {
        // 超过2秒，移除保存记录，使用最新的参数值
        _savingParameters.remove(paramName);
        // 从parameters中读取最新值
        try {
          final paramKey = parameters.keys.firstWhere(
            (key) => key.toString().toUpperCase() == paramName.toUpperCase(),
          );
          final paramValue = parameters[paramKey]?.toInt();
          if (paramValue != null) {
            displayValue = paramValue;
          }
        } catch (e) {
          // 如果找不到，使用currentValue
        }
      }
    } else {
      // 没有在保存中，使用最新的参数值
      try {
        final paramKey = parameters.keys.firstWhere(
          (key) => key.toString().toUpperCase() == paramName.toUpperCase(),
        );
        final paramValue = parameters[paramKey]?.toInt();
        if (paramValue != null) {
          displayValue = paramValue;
        }
      } catch (e) {
        // 如果找不到，使用currentValue
      }
    }

    // 确保显示的值在选项列表中，如果不在，使用默认值（第一个选项的key）
    final validValues = options.map((e) => e.key).toList();
    if (!validValues.contains(displayValue)) {
      displayValue = validValues.isNotEmpty ? validValues.first : 0;
      debugPrint('⚠️ [失控设置] 下拉框值不在有效选项中: $paramName = $displayValue，使用默认值');
    }

    debugPrint(
        '🔍 [失控设置] 下拉框当前值: $paramName = $displayValue (从parameters读取: ${parameters[paramName]?.toInt()})');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        // 黑色UI下下拉框本体背景不要透明
        color: isDark
            ? AppTheme.darkDropdownFieldBackground
            : glass.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: glass.outlineVariant.withValues(alpha: 0.3),
          width: 1,
        ),
      ),
      child: DropdownButton<int>(
        value: displayValue,
        isExpanded: true,
        underline: const SizedBox(),
        style: TextStyle(
          color: glass.onSurface,
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
        dropdownColor: AppTheme.dropdownMenuBackground(context),
        icon: Icon(
          Icons.arrow_drop_down,
          color: glass.onSurface,
          size: 18,
        ),
        selectedItemBuilder: (context) {
          return options.map((option) {
            return Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                option.value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: glass.onSurface,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            );
          }).toList();
        },
        items: options.map((option) {
          return DropdownMenuItem<int>(
            value: option.key,
            child: Text(
              option.value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: glass.onSurface),
            ),
          );
        }).toList(),
        onChanged: (value) async {
          if (value != null && value != displayValue) {
            debugPrint(
                '🔧 [失控设置] 下拉框选择变化: $paramName = $displayValue -> $value');
            // 标记参数正在保存，防止被provider刷新覆盖
            _savingParameters[paramName] = DateTime.now();
            // 立即更新本地缓存，确保UI能立即响应
            if (_failsafeLocalParameters != null) {
              _updateFailsafeLocalParameter(paramName, value);
            }
            // 保存到飞控
            final success =
                await _setParameterSync(paramName, value.toDouble());
            if (success) {
              debugPrint('✅ [失控设置] 下拉框参数保存成功: $paramName = $value');
              _scheduleSaveToEeprom();
            } else {
              debugPrint('❌ [失控设置] 下拉框参数保存失败: $paramName = $value');
              // 保存失败，恢复原值
              if (_failsafeLocalParameters != null) {
                _updateFailsafeLocalParameter(paramName, displayValue);
              }
              // 移除保存标记，允许后续更新
              _savingParameters.remove(paramName);
            }
            // 触发UI更新
            if (mounted) {
              setState(() {});
            }
          }
        },
      ),
    );
  }

  /// 构建复选框+输入框组合
  Widget _buildFailsafeCheckboxWithInput({
    required String paramName,
    required String label,
    required String description,
    required Map<String, dynamic> parameters,
    required TelemetryProvider provider,
    required String inputParamName, // 可以为空字符串，表示没有输入框
    required String inputLabel,
    required String inputUnit,
    required int inputMin,
    required int inputMax,
    required String inputDescription,
  }) {
    // 确定参数的值范围：
    // - 固定翼参数（THR_FAILSAFE, FS_GCS_ENABL）：0-1，0=Disabled, 1=启用
    // - 多旋翼参数（FS_THR_ENABLE, FS_GCS_ENABLE）：0-2，0=Disabled, 1=仅报警, 2=启用返航
    // 如果参数不存在，默认值为0（Disabled状态）
    // 优先使用本地缓存的值（如果存在），否则使用parameters中的值
    int paramValue = 0;

    // 优先从parameters中读取最新值（从provider读取，包含所有参数）
    // 然后使用本地缓存（用户修改过的参数优先）
    final hasParam = parameters.keys.any(
      (key) => key.toString().toUpperCase() == paramName.toUpperCase(),
    );
    if (hasParam) {
      try {
        final paramKey = parameters.keys.firstWhere(
          (key) => key.toString().toUpperCase() == paramName.toUpperCase(),
          orElse: () => paramName,
        );
        final rawValue = parameters[paramKey];
        // 处理不同类型的值（int, double, num）
        if (rawValue != null) {
          if (rawValue is int) {
            paramValue = rawValue;
          } else if (rawValue is double) {
            paramValue = rawValue.toInt();
          } else if (rawValue is num) {
            paramValue = rawValue.toInt();
          } else {
            // 尝试转换为int
            paramValue = int.tryParse(rawValue.toString()) ?? 0;
          }
          debugPrint(
              '🔍 [失控设置] 读取参数值: $paramName (实际键名: $paramKey) = $rawValue (转换为: $paramValue)');
        } else {
          paramValue = 0;
        }
      } catch (e) {
        debugPrint('❌ [失控设置] 读取参数值失败: $paramName, 错误: $e');
        paramValue = 0;
      }
    }

    // 如果parameters中没有，尝试从本地缓存读取（用户修改过的参数）
    if (!hasParam && _failsafeLocalParameters != null) {
      try {
        final localKey = _failsafeLocalParameters!.keys.firstWhere(
          (key) => key.toString().toUpperCase() == paramName.toUpperCase(),
        );
        final localValue = _failsafeLocalParameters![localKey]?.toInt() ?? 0;
        // 只有本地缓存有值且parameters中没有时才使用本地缓存
        paramValue = localValue;
        debugPrint('🔍 [失控设置] 从本地缓存读取参数值: $paramName = $paramValue');
      } catch (e) {
        // 本地缓存中也没有此参数，使用默认值0
        debugPrint('⚠️ [失控设置] 参数不存在（parameters和本地缓存都没有）: $paramName');
      }
    }
    // 固定翼参数：FS_GCS_ENABL（标准，有下划线）或 FS_GCSENABL（旧版本，无下划线），以及 THR_FAILSAFE
    final isFixedWingParam = paramName.toUpperCase() == 'FS_GCS_ENABL' ||
        paramName.toUpperCase() == 'FS_GCSENABL' ||
        paramName.toUpperCase() == 'THR_FAILSAFE';
    final isEnabled =
        isFixedWingParam ? paramValue >= 1 : paramValue >= 2; // 固定翼>=1，多旋翼>=2
    debugPrint(
        '🔍 [失控设置] 复选框状态: $paramName = $paramValue, isFixedWingParam = $isFixedWingParam, isEnabled = $isEnabled');
    // 如果 inputParamName 不为空，就应该显示输入框（即使参数不存在）
    // 因为这是标准参数名，可能参数还未加载或值为0
    final hasInput = inputParamName.isNotEmpty;
    double inputValue = 0.0;
    if (hasInput) {
      // 尝试获取参数值（不区分大小写）
      try {
        final hasParam = parameters.keys.any(
          (key) => key.toString().toUpperCase() == inputParamName.toUpperCase(),
        );
        if (hasParam) {
          final inputKey = parameters.keys.firstWhere(
            (key) =>
                key.toString().toUpperCase() == inputParamName.toUpperCase(),
            orElse: () => inputParamName,
          );
          inputValue = parameters[inputKey]?.toDouble() ?? 0.0;
        } else {
          // 参数不存在，使用默认值0
          inputValue = 0.0;
        }
      } catch (e) {
        // 如果找不到，使用默认值
        inputValue = 0.0;
      }
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: AgcSurface.inputCard(context, radius: AgcRadius.badge),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 左侧：复选框+标签+输入框
              Expanded(
                flex: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Checkbox(
                          value: isEnabled,
                          onChanged: (value) async {
                            if (value == null) return;
                            // 确定参数的值范围：
                            // - 固定翼参数（THR_FAILSAFE, FS_GCS_ENABL）：0-1，0=Disabled, 1=启用
                            // - 多旋翼参数（FS_THR_ENABLE, FS_GCS_ENABLE）：0-2，0=Disabled, 1=仅报警, 2=启用返航
                            // 复选框勾选时设置为 1（启用）或2（启用返航），不勾选时设置为 0（Disabled）
                            // 固定翼参数：FS_GCS_ENABL（标准，有下划线）或 FS_GCSENABL（旧版本，无下划线），以及 THR_FAILSAFE
                            final isFixedWingParam =
                                paramName.toUpperCase() == 'FS_GCS_ENABL' ||
                                    paramName.toUpperCase() == 'FS_GCSENABL' ||
                                    paramName.toUpperCase() == 'THR_FAILSAFE';
                            final newValue =
                                value ? (isFixedWingParam ? 1 : 2) : 0;
                            if (_failsafeLocalParameters != null) {
                              _updateFailsafeLocalParameter(
                                  paramName, newValue);
                            }
                            _savingParameters[paramName] = DateTime.now();
                            final success = await _setParameterSync(
                                paramName, newValue.toDouble());
                            if (success) {
                              _scheduleSaveToEeprom();
                              debugPrint(
                                  '✅ [失控设置] 设置参数成功: $paramName = $newValue (${value ? "启用返航" : "Disabled"})');
                            } else {
                              debugPrint(
                                  '❌ [失控设置] 设置参数失败: $paramName = $newValue');
                            }
                            if (mounted) {
                              setState(() {});
                            }
                          },
                          activeColor: AgcStatus.info,
                        ),
                        Expanded(
                          child: Text(
                            label,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.onSurface,
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    // 只有在启用状态且有输入框参数时才显示输入框
                    if (isEnabled && hasInput) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              inputLabel,
                              style: TextStyle(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                                fontSize: AgcType.bodySmall,
                              ),
                            ),
                          ),
                          if (inputUnit.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            Text(
                              '($inputUnit)',
                              style: TextStyle(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                                fontSize: AgcType.bodySmall,
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 8),
                      _buildFailsafeTextInput(
                        inputParamName,
                        inputValue,
                        isDouble: false,
                        unit: inputUnit,
                        provider: provider,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 16),
              // 右侧：说明
              Expanded(
                flex: 3,
                child: Padding(
                  padding: const EdgeInsets.only(top: 28),
                  child: Text(
                    description + (isEnabled ? '\n\n$inputDescription' : ''),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontSize: AgcType.bodySmall,
                      height: 1.4,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildReturnToHomeSection(
      Map<String, dynamic> parameters, TelemetryProvider provider) {
    final paramMetadata = ParameterMetadataService.instance;

    // 根据车辆类型确定返航参数名
    // 参考QGC代码：
    // - 固定翼(ArduPlane): 使用 RTL_ALTITUDE (单位为米, <0=维持当前高度, >=0=指定高度)
    // - 多旋翼(ArduCopter): 使用 RTL_ALT (单位为厘米, 0=维持当前高度, >0=指定高度) 和 RTL_OPTIONS (位掩码)
    // - ROVER/Boat: 使用 RTL_ALT (单位可能为米或厘米)，返航距离设置
    // - 直升机(Helicopter): 使用 RTL_ALT (单位为厘米)，类似多旋翼
    final mavType = provider.telemetryData.mavType;
    final t = provider.telemetryData;
    final vehicleType = VehicleTypeDetector.detectVehicleType(
      parameters,
      mavType,
      firmwareVersion: t.firmwareVersion,
      firmwareName: t.firmwareName,
    );
    final frameClass = parameters['FRAME_CLASS']?.toInt();
    final isFixedWing = vehicleType == VehicleType.plane || frameClass == 2;
    final isRover =
        vehicleType == VehicleType.rover || vehicleType == VehicleType.boat;
    final isHelicopter = vehicleType == VehicleType.helicopter;

    // 使用不区分大小写的方式检查参数是否存在
    final hasRtlAltitude = parameters.keys.any(
        (key) => key.toString().toUpperCase() == 'RTL_ALTITUDE'); // 固定翼可能使用这个参数
    final hasRtlAlt = parameters.keys
        .any((key) => key.toString().toUpperCase() == 'RTL_ALT'); // 多旋翼使用这个参数
    final hasRtlOptions = parameters.keys.any(
        (key) => key.toString().toUpperCase() == 'RTL_OPTIONS'); // 多旋翼使用这个参数

    // 注意：根据QGC实现，即使参数不存在，也应该显示返航设置区域
    // 因为参数可能还未加载，或者用户需要配置这些参数
    // 使用标准参数名作为默认值

    // 获取标准参数名（保持原始大小写，如果不存在则使用标准参数名）
    String rtlAltitudeKey = 'RTL_ALTITUDE';
    String rtlAltKey = 'RTL_ALT';
    String? rtlOptionsKey;

    if (hasRtlAltitude) {
      try {
        rtlAltitudeKey = parameters.keys
            .firstWhere(
              (key) => key.toString().toUpperCase() == 'RTL_ALTITUDE',
              orElse: () => 'RTL_ALTITUDE',
            )
            .toString();
      } catch (e) {
        rtlAltitudeKey = 'RTL_ALTITUDE';
      }
    }

    if (hasRtlAlt) {
      try {
        rtlAltKey = parameters.keys
            .firstWhere(
              (key) => key.toString().toUpperCase() == 'RTL_ALT',
              orElse: () => 'RTL_ALT',
            )
            .toString();
      } catch (e) {
        rtlAltKey = 'RTL_ALT';
      }
    }

    if (hasRtlOptions) {
      try {
        rtlOptionsKey = parameters.keys
            .firstWhere(
              (key) => key.toString().toUpperCase() == 'RTL_OPTIONS',
              orElse: () => 'RTL_OPTIONS',
            )
            .toString();
      } catch (e) {
        rtlOptionsKey = 'RTL_OPTIONS';
      }
    }

    return StatefulBuilder(
      builder: (context, setLocalState) {
        // 根据飞控类型确定如何判断维持当前高度
        bool maintainCurrentAlt;
        String? rtlAltParamName;

        if (isFixedWing) {
          // 固定翼：使用 RTL_ALTITUDE，<0 表示维持当前高度
          // 优先使用parameters中的最新值（从provider读取），然后使用本地缓存（用户修改过的值）
          double rtlAltitude = -1.0;
          // 首先从parameters中读取（最新从飞控读取的值）
          if (parameters.containsKey(rtlAltitudeKey)) {
            rtlAltitude = parameters[rtlAltitudeKey]?.toDouble() ?? -1.0;
          } else {
            // 如果parameters中没有，尝试从本地缓存读取
            if (_failsafeLocalParameters != null &&
                _failsafeLocalParameters!.containsKey(rtlAltitudeKey)) {
              rtlAltitude =
                  _failsafeLocalParameters![rtlAltitudeKey]?.toDouble() ?? -1.0;
            }
          }
          maintainCurrentAlt = rtlAltitude < 0;
          rtlAltParamName = rtlAltitudeKey;
          debugPrint(
              '🔍 [失控设置] 返航设置读取: $rtlAltitudeKey = $rtlAltitude, maintainCurrentAlt = $maintainCurrentAlt');
        } else if (isRover) {
          // ROVER/Boat：返航通常是返回起始点，使用 RTL_ALT 参数
          // 对于ROVER/Boat，返航距离（可能以米为单位）而不是高度
          double rtlAlt = 0.0;
          if (parameters.containsKey(rtlAltKey)) {
            rtlAlt = parameters[rtlAltKey]?.toDouble() ?? 0.0;
          } else {
            if (_failsafeLocalParameters != null &&
                _failsafeLocalParameters!.containsKey(rtlAltKey)) {
              rtlAlt = _failsafeLocalParameters![rtlAltKey]?.toDouble() ?? 0.0;
            }
          }
          // ROVER/Boat：返航距离为0表示返回起始点，>0表示指定距离
          maintainCurrentAlt = rtlAlt == 0;
          rtlAltParamName = rtlAltKey;
          debugPrint(
              '🔍 [失控设置] ROVER返航设置读取: $rtlAltKey = $rtlAlt, maintainCurrentAlt = $maintainCurrentAlt');
        } else if (isHelicopter || !isFixedWing) {
          // 直升机或多旋翼：使用 RTL_ALT 和 RTL_OPTIONS
          // RTL_ALT = 0 表示维持当前高度，或通过 RTL_OPTIONS 的位0来判断
          // 优先使用parameters中的最新值（从provider读取），然后使用本地缓存（用户修改过的值）
          double rtlAlt = 0.0;
          if (parameters.containsKey(rtlAltKey)) {
            rtlAlt = parameters[rtlAltKey]?.toDouble() ?? 0.0;
          } else {
            // 如果parameters中没有，尝试从本地缓存读取
            if (_failsafeLocalParameters != null &&
                _failsafeLocalParameters!.containsKey(rtlAltKey)) {
              rtlAlt = _failsafeLocalParameters![rtlAltKey]?.toDouble() ?? 0.0;
            }
          }

          if (hasRtlOptions && rtlOptionsKey != null) {
            // 如果有 RTL_OPTIONS，优先使用位掩码判断
            int rtlOptions = 0;
            if (parameters.containsKey(rtlOptionsKey)) {
              rtlOptions = parameters[rtlOptionsKey]?.toInt() ?? 0;
            } else {
              // 如果parameters中没有，尝试从本地缓存读取
              if (_failsafeLocalParameters != null &&
                  _failsafeLocalParameters!.containsKey(rtlOptionsKey)) {
                rtlOptions =
                    _failsafeLocalParameters![rtlOptionsKey]?.toInt() ?? 0;
              }
            }
            maintainCurrentAlt = (rtlOptions & 0x01) == 0;
            debugPrint(
                '🔍 [失控设置] 返航设置读取: $rtlOptionsKey = $rtlOptions, maintainCurrentAlt = $maintainCurrentAlt');
          } else {
            // 如果没有 RTL_OPTIONS，使用 RTL_ALT 判断（0 = 维持当前高度）
            maintainCurrentAlt = rtlAlt == 0;
            debugPrint(
                '🔍 [失控设置] 返航设置读取: $rtlAltKey = $rtlAlt, maintainCurrentAlt = $maintainCurrentAlt');
          }
          rtlAltParamName = rtlAltKey;
        } else {
          // 兼容处理：如果飞控类型未知，尝试使用通用的参数名
          // 优先使用固定翼的参数名
          if (hasRtlAltitude) {
            final rtlAltitude = _getParameterDouble(rtlAltitudeKey, parameters);
            maintainCurrentAlt = rtlAltitude < 0;
            rtlAltParamName = rtlAltitudeKey;
          } else if (hasRtlAlt) {
            final rtlAlt = _getParameterDouble(rtlAltKey, parameters);
            maintainCurrentAlt = rtlAlt == 0;
            rtlAltParamName = rtlAltKey;
          } else {
            // 如果都没有，默认使用固定翼的参数名
            maintainCurrentAlt = true;
            rtlAltParamName = rtlAltitudeKey;
          }
        }

        // 响应式布局 - 基于内容区宽度
        final layout = _layout;

        final innerColumns = layout.columns;
        final innerSpacing = layout.wrapSpacing;
        final innerItemWidth = layout.itemWidth(innerColumns);

        return FcSettingsSubSection(
          accent: AgcStatus.info,
          padding: layout.cardPadding,
          title: AppLocalizations.of(context)!.rtlSettings,
          child: Wrap(
            spacing: innerSpacing,
            runSpacing: layout.fieldRowGap,
            children: [
              SizedBox(
                width: layout.isNarrow
                    ? double.infinity
                    : (layout.columns >= 2
                        ? (innerItemWidth * 2 + innerSpacing)
                        : layout.maxWidth - layout.cardPadding.horizontal * 2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AppLocalizations.of(context)!.rtlMode,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.onSurface,
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Radio<bool>(
                              value: true,
                              groupValue: maintainCurrentAlt,
                              onChanged: (value) async {
                                if (value == true && rtlAltParamName != null) {
                                  if (isFixedWing) {
                                    // 固定翼：设置为 -1 表示维持当前高度
                                    if (_failsafeLocalParameters != null) {
                                      _updateFailsafeLocalParameter(
                                          rtlAltitudeKey, -1.0);
                                    }
                                    _savingParameters[rtlAltitudeKey] =
                                        DateTime.now();
                                    final success = await _setParameterSync(
                                        rtlAltitudeKey, -1.0);
                                    if (success) {
                                      _scheduleSaveToEeprom();
                                    } else {
                                      final currentRtlAltitude =
                                          _getParameterDouble(
                                              rtlAltitudeKey, parameters);
                                      if (_failsafeLocalParameters != null) {
                                        _updateFailsafeLocalParameter(
                                            rtlAltitudeKey, currentRtlAltitude);
                                      }
                                    }
                                  } else if (!isFixedWing) {
                                    // 多旋翼：设置 RTL_ALT = 0 或清除 RTL_OPTIONS 的位0
                                    if (hasRtlOptions &&
                                        rtlOptionsKey != null) {
                                      final currentRtlOptions =
                                          (_failsafeLocalParameters != null &&
                                                  _failsafeLocalParameters!
                                                      .containsKey(
                                                          rtlOptionsKey))
                                              ? _failsafeLocalParameters![
                                                          rtlOptionsKey]
                                                      ?.toInt() ??
                                                  0
                                              : parameters[rtlOptionsKey]
                                                      ?.toInt() ??
                                                  0;
                                      final newRtlOptions =
                                          currentRtlOptions & ~0x01;
                                      if (_failsafeLocalParameters != null) {
                                        _updateFailsafeLocalParameter(
                                            rtlOptionsKey, newRtlOptions);
                                      }
                                      _savingParameters[rtlOptionsKey] =
                                          DateTime.now();
                                      final success = await _setParameterSync(
                                          rtlOptionsKey,
                                          newRtlOptions.toDouble());
                                      if (success) {
                                        _scheduleSaveToEeprom();
                                      } else {
                                        if (_failsafeLocalParameters != null) {
                                          _updateFailsafeLocalParameter(
                                              rtlOptionsKey!, currentRtlOptions);
                                        }
                                      }
                                    } else {
                                      // 如果没有 RTL_OPTIONS，设置 RTL_ALT = 0
                                      if (_failsafeLocalParameters != null) {
                                        _updateFailsafeLocalParameter(
                                            rtlAltKey, 0.0);
                                      }
                                      _savingParameters[rtlAltKey] =
                                          DateTime.now();
                                      final success = await _setParameterSync(
                                          rtlAltKey, 0.0);
                                      if (success) {
                                        _scheduleSaveToEeprom();
                                      } else {
                                        final currentRtlAlt =
                                            parameters[rtlAltKey]?.toDouble() ??
                                                0.0;
                                        if (_failsafeLocalParameters != null) {
                                          _updateFailsafeLocalParameter(
                                              rtlAltKey, currentRtlAlt);
                                        }
                                      }
                                    }
                                  }
                                  setLocalState(() {});
                                }
                              },
                              activeColor: AgcStatus.info,
                            ),
                            Flexible(
                              child: Text(
                                AppLocalizations.of(context)!
                                    .maintainCurrentAltitudeRtl,
                                style: TextStyle(
                                    color:
                                        Theme.of(context).colorScheme.onSurface,
                                    fontSize: AgcType.bodySmall),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Radio<bool>(
                              value: false,
                              groupValue: maintainCurrentAlt,
                              onChanged: (value) async {
                                if (value == false && rtlAltParamName != null) {
                                  if (isFixedWing) {
                                    // 固定翼：设置为一个默认高度值
                                    final defaultRtlAltitude = 30.0; // 默认30米
                                    if (_failsafeLocalParameters != null) {
                                      _updateFailsafeLocalParameter(
                                          rtlAltitudeKey, defaultRtlAltitude);
                                    }
                                    _savingParameters[rtlAltitudeKey] =
                                        DateTime.now();
                                    final success = await _setParameterSync(
                                        rtlAltitudeKey, defaultRtlAltitude);
                                    if (success) {
                                      _scheduleSaveToEeprom();
                                    } else {
                                      // 恢复原值
                                      final currentRtlAltitude =
                                          _getParameterDouble(
                                              rtlAltitudeKey, parameters);
                                      if (_failsafeLocalParameters != null) {
                                        _updateFailsafeLocalParameter(
                                            rtlAltitudeKey, currentRtlAltitude);
                                      }
                                    }
                                  } else if (!isFixedWing) {
                                    // 多旋翼：设置 RTL_ALT > 0 或设置 RTL_OPTIONS 的位0
                                    if (hasRtlOptions &&
                                        rtlOptionsKey != null) {
                                      final currentRtlOptions =
                                          (_failsafeLocalParameters != null &&
                                                  _failsafeLocalParameters!
                                                      .containsKey(
                                                          rtlOptionsKey))
                                              ? _failsafeLocalParameters![
                                                          rtlOptionsKey]
                                                      ?.toInt() ??
                                                  0
                                              : parameters[rtlOptionsKey]
                                                      ?.toInt() ??
                                                  0;
                                      final newRtlOptions =
                                          currentRtlOptions | 0x01;
                                      if (_failsafeLocalParameters != null) {
                                        _updateFailsafeLocalParameter(
                                            rtlOptionsKey, newRtlOptions);
                                      }
                                      _savingParameters[rtlOptionsKey] =
                                          DateTime.now();
                                      final success = await _setParameterSync(
                                          rtlOptionsKey,
                                          newRtlOptions.toDouble());
                                      if (success) {
                                        _scheduleSaveToEeprom();
                                      } else {
                                        if (_failsafeLocalParameters != null) {
                                          _updateFailsafeLocalParameter(
                                              rtlOptionsKey!, currentRtlOptions);
                                        }
                                      }
                                    } else {
                                      // 如果没有 RTL_OPTIONS，设置 RTL_ALT 为默认值（比如30米 = 3000厘米）
                                      final defaultRtlAlt =
                                          3000.0; // 默认30米（单位是厘米）
                                      if (_failsafeLocalParameters != null) {
                                        _updateFailsafeLocalParameter(
                                            rtlAltKey, defaultRtlAlt);
                                      }
                                      _savingParameters[rtlAltKey] =
                                          DateTime.now();
                                      final success = await _setParameterSync(
                                          rtlAltKey, defaultRtlAlt);
                                      if (success) {
                                        _scheduleSaveToEeprom();
                                      } else {
                                        final currentRtlAlt =
                                            parameters[rtlAltKey]?.toDouble() ??
                                                0.0;
                                        if (_failsafeLocalParameters != null) {
                                          _updateFailsafeLocalParameter(
                                              rtlAltKey, currentRtlAlt);
                                        }
                                      }
                                    }
                                  }
                                  setLocalState(() {});
                                }
                              },
                              activeColor: AgcStatus.info,
                            ),
                            Text(
                              AppLocalizations.of(context)!
                                  .climbToSpecificAltitudeRtl,
                              style: TextStyle(
                                  color:
                                      Theme.of(context).colorScheme.onSurface,
                                  fontSize: AgcType.bodySmall),
                            ),
                          ],
                        ),
                        if (!maintainCurrentAlt && rtlAltParamName != null) ...[
                          const SizedBox(height: 8),
                          // 对于多旋翼的RTL_ALT，需要进行单位转换（厘米 <-> 米）
                          // 固定翼的RTL_ALTITUDE单位是米，不需要转换
                          _buildRtlAltitudeInput(
                            paramName: rtlAltParamName,
                            label: AppLocalizations.of(context)!.rtlAltitude,
                            parameters: parameters,
                            provider: provider,
                            isFixedWing: isFixedWing,
                            paramMetadata: paramMetadata,
                          ),
                        ],
                      ],
                    ),
                    SizedBox(height: layout.fieldRowGap),
                    Text(
                      paramMetadata.getParameterInfo('RTL_OPTIONS',
                                  locale: Localizations.localeOf(context))[
                              'displayName'] ??
                          AppLocalizations.of(context)!.rtlOptionsDescription,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: AgcType.bodySmall,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),

              // 多旋翼专用：Loiter above Home, Land speed, Final loiter altitude
              if (!isFixedWing) ...[
                SizedBox(height: layout.titleBodyGap),
                SizedBox(
                  width: double.infinity,
                  child: _buildMultirotorRtlAdvancedOptions(
                    parameters,
                    provider,
                    paramMetadata,
                    innerItemWidth,
                    layout.isNarrow,
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  /// 构建多旋翼返航高级选项（Loiter above Home, Land speed, Final loiter altitude）
  Widget _buildMultirotorRtlAdvancedOptions(
    Map<String, dynamic> parameters,
    TelemetryProvider provider,
    ParameterMetadataService paramMetadata,
    double itemWidth,
    bool isMobile,
  ) {
    // 获取参数名（不区分大小写）
    String getParamName(String paramName) {
      final hasParam = parameters.keys.any(
          (key) => key.toString().toUpperCase() == paramName.toUpperCase());
      if (hasParam) {
        return parameters.keys
            .firstWhere(
              (key) => key.toString().toUpperCase() == paramName.toUpperCase(),
              orElse: () => paramName,
            )
            .toString();
      }
      return paramName;
    }

    final rtlLoitTimeParam = getParamName('RTL_LOIT_TIME');
    final rtlAltFinalParam = getParamName('RTL_ALT_FINAL');
    final landSpeedParam = getParamName('LAND_SPEED');

    final rtlLoitTime = _getParameterDouble(rtlLoitTimeParam, parameters);
    final rtlAltFinal = _getParameterDouble(rtlAltFinalParam, parameters);
    final landSpeed = _landSpeedDisplayMs(parameters, provider);

    return StatefulBuilder(
      builder: (context, setLocalState) {
        return Wrap(
          spacing: isMobile ? 0 : 16,
          runSpacing: 12,
          children: [
            // Loiter above Home（复选框 + 输入框）
            SizedBox(
              width: isMobile ? double.infinity : itemWidth,
              child: Row(
                children: [
                  Checkbox(
                    value: rtlLoitTime > 0,
                    onChanged: (value) async {
                      final newValue = value == true ? 60.0 : 0.0;
                      if (_failsafeLocalParameters != null) {
                        _updateFailsafeLocalParameter(
                            rtlLoitTimeParam, newValue);
                      }
                      _savingParameters[rtlLoitTimeParam] = DateTime.now();
                      final success =
                          await _setParameterSync(rtlLoitTimeParam, newValue);
                      if (success) {
                        _scheduleSaveToEeprom();
                        setLocalState(() {});
                      } else {
                        if (_failsafeLocalParameters != null) {
                          _updateFailsafeLocalParameter(
                              rtlLoitTimeParam, rtlLoitTime);
                        }
                      }
                    },
                    activeColor: AgcStatus.info,
                  ),
                  Text(
                    AppText.ui('在返航点上方盘旋:'),
                    style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurface,
                        fontSize: AgcType.bodySmall),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: _buildFailsafeTextInput(
                      rtlLoitTimeParam,
                      rtlLoitTime,
                      isDouble: false,
                      unit: AppText.ui('秒'),
                      minValue: 0,
                      maxValue: 3600,
                      provider: provider,
                    ),
                  ),
                ],
              ),
            ),

            // Land with descent speed（单选按钮 + 输入框）
            SizedBox(
              width: isMobile ? double.infinity : itemWidth,
              child: Row(
                children: [
                  Radio<bool>(
                    value: true,
                    groupValue: rtlAltFinal == 0,
                    onChanged: (value) async {
                      if (value == true) {
                        if (_failsafeLocalParameters != null) {
                          _updateFailsafeLocalParameter(rtlAltFinalParam, 0.0);
                        }
                        _savingParameters[rtlAltFinalParam] = DateTime.now();
                        final success =
                            await _setParameterSync(rtlAltFinalParam, 0.0);
                        if (success) {
                          _scheduleSaveToEeprom();
                          setLocalState(() {});
                        } else {
                          if (_failsafeLocalParameters != null) {
                            _updateFailsafeLocalParameter(
                                rtlAltFinalParam, rtlAltFinal);
                          }
                        }
                      }
                    },
                    activeColor: AgcStatus.info,
                  ),
                  Text(
                    AppText.ui('以下降速度降落:'),
                    style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurface,
                        fontSize: AgcType.bodySmall),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: _buildFailsafeTextInput(
                      landSpeedParam,
                      landSpeed,
                      isDouble: true,
                      unit: 'm/s',
                      minValue: 0,
                      maxValue: 2,
                      provider: provider,
                    ),
                  ),
                ],
              ),
            ),

            // Final loiter altitude（单选按钮 + 输入框）
            SizedBox(
              width: isMobile ? double.infinity : itemWidth,
              child: Row(
                children: [
                  Radio<bool>(
                    value: false,
                    groupValue: rtlAltFinal == 0,
                    onChanged: (value) async {
                      if (value == false) {
                        final rtlAlt =
                            _getParameterDouble('RTL_ALT', parameters);
                        if (_failsafeLocalParameters != null) {
                          _updateFailsafeLocalParameter(
                              rtlAltFinalParam, rtlAlt);
                        }
                        _savingParameters[rtlAltFinalParam] = DateTime.now();
                        final success =
                            await _setParameterSync(rtlAltFinalParam, rtlAlt);
                        if (success) {
                          _scheduleSaveToEeprom();
                          setLocalState(() {});
                        } else {
                          if (_failsafeLocalParameters != null) {
                            _updateFailsafeLocalParameter(
                                rtlAltFinalParam, rtlAltFinal);
                          }
                        }
                      }
                    },
                    activeColor: AgcStatus.info,
                  ),
                  Text(
                    AppText.ui('最终盘旋高度:'),
                    style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurface,
                        fontSize: AgcType.bodySmall),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: _buildRtlAltFinalInput(
                      rtlAltFinalParam,
                      rtlAltFinal > 0 ? rtlAltFinal : 0.0,
                      parameters,
                      provider,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  /// 构建RTL_ALT_FINAL输入框（多旋翼专用，直接使用飞控原始单位）
  Widget _buildRtlAltFinalInput(
    String paramName,
    double displayValue,
    Map<String, dynamic> parameters,
    TelemetryProvider provider,
  ) {
    final controller =
        _getFailsafeInputController(paramName, displayValue.toInt(), true);
    final focusNode = _getFailsafeInputFocusNode(paramName);

    // 不再在重建时用 provider 覆盖 controller.text，避免用户切到其它输入框时未保存内容被还原；失焦保存由 FocusNode 监听器负责。

    if (!_failsafeInputFocusNodesAdded.contains(paramName)) {
      _failsafeInputFocusNodesAdded.add(paramName);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        focusNode.addListener(() {
          if (focusNode.hasFocus) {
            SettingsInputFocusScope.hasFocus.value = true;
          } else {
            final value = controller.text.trim();
            final numValue = double.tryParse(value);
            if (numValue != null && numValue > 0) {
              unawaited(_handleFailsafeInputSubmit(
                paramName,
                numValue.toString(),
                numValue.toInt(),
                0,
                100000,
                false,
                controller,
              ));
              controller.text = numValue.toStringAsFixed(1);
            }
            _updateFailsafeInputFocusScope();
          }
        });
      });
    }

    return SizedBox(
      width: 100,
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        style: TextStyle(
            color: Theme.of(context).colorScheme.onSurface, fontSize: AgcType.bodySmall),
        decoration: InputDecoration(
          suffixText: 'cm',
          suffixStyle: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: AgcType.bodySmall),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AgcRadius.xs),
            borderSide: BorderSide(
                color: Theme.of(context)
                    .colorScheme
                    .outlineVariant
                    .withOpacity(0.3)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AgcRadius.xs),
            borderSide: BorderSide(
                color: Theme.of(context)
                    .colorScheme
                    .outlineVariant
                    .withOpacity(0.3)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AgcRadius.xs),
            borderSide: const BorderSide(color: AgcStatus.info),
          ),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        ),
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        onSubmitted: (value) {
          final numValue = double.tryParse(value.trim());
          if (numValue != null && numValue > 0) {
            unawaited(_handleFailsafeInputSubmit(
              paramName,
              numValue.toString(),
              numValue.toInt(),
              0,
              100000,
              false,
              controller,
            ));
            controller.text = numValue.toStringAsFixed(1);
          }
        },
        onEditingComplete: () {
          final numValue = double.tryParse(controller.text.trim());
          if (numValue != null && numValue > 0) {
            unawaited(_handleFailsafeInputSubmit(
              paramName,
              numValue.toString(),
              numValue.toInt(),
              0,
              100000,
              false,
              controller,
            ));
            controller.text = numValue.toStringAsFixed(1);
          }
        },
      ),
    );
  }

  /// 获取电池故障保护动作选项。
  ///
  /// 顺序：按机型的 catalog（权威）→ 元数据（显式传 mavType）→ 硬编码兜底。
  /// 同一 code 在 Plane/Copter/Rover 下语义不同（Plane 1=RTL、Copter 1=Land），
  /// 必须按 mavType 取，不能全局查。
  List<MapEntry<int, String>> _getBatteryFailsafeActionOptions(
    String paramName, {
    required bool isFixedWing,
    int? mavType,
  }) {
    final locale = Localizations.localeOf(context);
    final preferZh = locale.languageCode.toLowerCase().startsWith('zh');

    final catalogOptions =
        ApEnumCatalogService.instance.options(paramName, mavType: mavType);
    if (catalogOptions != null && catalogOptions.isNotEmpty) {
      return catalogOptions.map((e) {
        final zh = preferZh ? e.zh : null;
        final text = (zh != null && zh.isNotEmpty) ? '$zh (${e.en})' : e.en;
        return MapEntry(e.code, text);
      }).toList();
    }

    final metadata = ParameterMetadataService.instance.getParameterMetadata(
      paramName,
      mavType: mavType,
      locale: locale,
    );

    if (metadata?.enumValues != null && metadata!.enumValues!.isNotEmpty) {
      return metadata.enumValues!.entries
          .map((e) => MapEntry(
                e.key,
                _localizeBatteryFailsafeActionLabel(e.value, locale),
              ))
          .toList()
        ..sort((a, b) => a.key.compareTo(b.key));
    }

    // 兜底：按机型给正确的枚举，固定翼 0-7，多旋翼 0-7
    if (isFixedWing) {
      return [
        MapEntry(0, _localizeBatteryFailsafeActionLabel('None', locale)),
        MapEntry(1, _localizeBatteryFailsafeActionLabel('RTL', locale)),
        MapEntry(2, _localizeBatteryFailsafeActionLabel('Land', locale)),
        MapEntry(3, _localizeBatteryFailsafeActionLabel('Terminate', locale)),
        MapEntry(4, _localizeBatteryFailsafeActionLabel('QLand', locale)),
        MapEntry(
            5, _localizeBatteryFailsafeActionLabel('Parachute release', locale)),
        MapEntry(6, _localizeBatteryFailsafeActionLabel('Loiter to QLand', locale)),
        MapEntry(7, _localizeBatteryFailsafeActionLabel('AUTOLAND or RTL', locale)),
      ];
    }

    return [
      MapEntry(0, _localizeBatteryFailsafeActionLabel('None', locale)),
      MapEntry(1, _localizeBatteryFailsafeActionLabel('Land', locale)),
      MapEntry(2, _localizeBatteryFailsafeActionLabel('RTL', locale)),
      MapEntry(
          3, _localizeBatteryFailsafeActionLabel('SmartRTL or RTL', locale)),
      MapEntry(
          4, _localizeBatteryFailsafeActionLabel('SmartRTL or Land', locale)),
      MapEntry(5, _localizeBatteryFailsafeActionLabel('Terminate', locale)),
      MapEntry(6, _localizeBatteryFailsafeActionLabel('Auto DO_LAND_START or RTL', locale)),
      MapEntry(7, _localizeBatteryFailsafeActionLabel('Brake or Land', locale)),
    ];
  }

  /// 构建返航高度输入框（处理单位转换）
  String _localizeBatteryFailsafeActionLabel(String label, Locale locale) {
    if (!locale.languageCode.toLowerCase().startsWith('zh')) {
      return label;
    }

    final normalized = label.trim();
    if (normalized.contains(RegExp(r'[\u4e00-\u9fff]'))) {
      return label;
    }

    final zhLabels = <String, String>{
      'None': AppText.ui('无动作'),
      'Disabled': AppText.ui('禁用'),
      'Warning': AppText.ui('警告'),
      'Land': AppText.ui('降落'),
      'RTL': AppText.ui('返航'),
      'SmartRTL or RTL': AppText.ui('智能返航或返航'),
      'SmartRTL or Land': AppText.ui('智能返航或降落'),
      'Brake or Land': AppText.ui('刹车或降落'),
      'Brake or Hold': AppText.ui('刹车或保持'),
      'QLand': AppText.ui('多旋翼降落'),
      'Loiter to QLand': AppText.ui('盘旋后降落'),
      'AUTOLAND or RTL': AppText.ui('自动降落或返航'),
      'Warn only': AppText.ui('仅警告'),
      'Terminate': AppText.ui('终止'),
      'Auto DO_LAND_START or RTL': AppText.ui('自动DO_LAND_START或返航'),
    };
    final zh = zhLabels[normalized];
    return zh == null ? label : '$zh ($normalized)';
  }

  Widget _buildRtlAltitudeInput({
    required String paramName,
    required String label,
    required Map<String, dynamic> parameters,
    required TelemetryProvider provider,
    required bool isFixedWing,
    required ParameterMetadataService paramMetadata,
  }) {
    // 直接使用飞控的原始单位和值，不进行转换
    final rawValue = _getParameterDouble(paramName, parameters);
    final displayValue = rawValue;
    final controller = _getFailsafeInputController(
        paramName, displayValue.toInt(), isFixedWing);
    final focusNode = _getFailsafeInputFocusNode(paramName);

    // 不再在重建时用 provider 覆盖 controller.text，避免用户切到其它输入框时未保存内容被还原；失焦保存由 FocusNode 监听器负责。

    if (!_failsafeInputFocusNodesAdded.contains(paramName)) {
      _failsafeInputFocusNodesAdded.add(paramName);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        focusNode.addListener(() {
          if (focusNode.hasFocus) {
            SettingsInputFocusScope.hasFocus.value = true;
          } else {
            final value = controller.text.trim();
            final numValue = double.tryParse(value);
            if (numValue != null) {
              unawaited(_handleFailsafeInputSubmit(
                paramName,
                numValue.toString(),
                numValue.toInt(),
                0,
                99999,
                isFixedWing,
                controller,
              ));
            }
            _updateFailsafeInputFocusScope();
          }
        });
      });
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(
          color: Colors.white.withOpacity(0.2),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '$label ${isFixedWing ? '(m)' : '(cm)'}',
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurface,
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: controller,
            focusNode: focusNode,
            style: TextStyle(color: Theme.of(context).colorScheme.onSurface),
            decoration: InputDecoration(
              hintText: AppLocalizations.of(context)!.enterValue,
              hintStyle: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(6),
                borderSide: BorderSide(
                    color: Theme.of(context)
                        .colorScheme
                        .outlineVariant
                        .withOpacity(0.3)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(6),
                borderSide: BorderSide(
                    color: Theme.of(context)
                        .colorScheme
                        .outlineVariant
                        .withOpacity(0.3)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(6),
                borderSide: const BorderSide(color: AgcStatus.info, width: 2),
              ),
              filled: true,
              fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              suffixText: isFixedWing ? 'm' : 'cm',
              suffixStyle: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: AgcType.micro,
              ),
            ),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onSubmitted: (value) {
              final numValue = double.tryParse(value.trim());
              if (numValue != null) {
                unawaited(_handleFailsafeInputSubmit(
                  paramName,
                  numValue.toString(),
                  numValue.toInt(),
                  0,
                  99999,
                  isFixedWing,
                  controller,
                ));
                controller.text = isFixedWing
                    ? numValue.toStringAsFixed(1)
                    : numValue.toInt().toString();
              }
            },
            onEditingComplete: () {
              final numValue = double.tryParse(controller.text.trim());
              if (numValue != null) {
                unawaited(_handleFailsafeInputSubmit(
                  paramName,
                  numValue.toString(),
                  numValue.toInt(),
                  0,
                  99999,
                  isFixedWing,
                  controller,
                ));
                controller.text = isFixedWing
                    ? numValue.toStringAsFixed(1)
                    : numValue.toInt().toString();
              }
            },
          ),
        ],
      ),
    );
  }

  /// 显示失控选择器
  Future<void> _showFailsafeSelector(
    String paramName,
    int currentValue,
    List<MapEntry<int, String>> options,
    TelemetryProvider provider,
  ) async {
    final selectedOption = await showDialog<MapEntry<int, String>>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Theme.of(context).brightness == Brightness.dark
            ? const Color(0xFF2C2C2C)
            : Colors.white,
        title: Text(
          '${AppText.ui('选择')}${paramName}',
          style: TextStyle(color: Theme.of(context).colorScheme.onSurface),
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: options.length,
            itemBuilder: (context, index) {
              final option = options[index];
              final isSelected = option.key == currentValue;
              return ListTile(
                selected: isSelected,
                selectedTileColor: AgcStatus.info.withOpacity(0.2),
                title: Text(
                  option.value,
                  style: TextStyle(
                    color: isSelected
                        ? AgcStatus.info
                        : Theme.of(context).colorScheme.onSurface,
                    fontWeight:
                        isSelected ? FontWeight.bold : FontWeight.normal,
                  ),
                ),
                onTap: () {
                  Navigator.pop(context, option);
                },
              );
            },
          ),
        ),
      ),
    );

    if (selectedOption != null) {
      // 标记参数正在保存，防止被provider刷新覆盖
      _savingParameters[paramName] = DateTime.now();
      // 立即保存到飞控，同时更新本地缓存（确保数据一致性）
      final success = await widget.setParameterSync(
          paramName, selectedOption.key.toDouble());
      if (success && _failsafeLocalParameters != null) {
        _updateFailsafeLocalParameter(paramName, selectedOption.key);
        // 参数已保存到RAM，延迟保存到EEPROM
        _scheduleSaveToEeprom();
      }
      if (mounted) {
        setState(() {});
      }
    }
  }
} // _FailsafeSettingsState 结束

/// 独立的失控设置输入框Widget，用于防止父widget重建时刷新输入框，提升键盘响应性能
class _FailsafeInputFieldWidget extends StatefulWidget {
  final String paramName;
  final double currentValue;
  final bool isDouble;
  final String unit;
  final int minValue;
  final int maxValue;
  final bool compact;
  final TelemetryProvider? provider;
  final Function(String) onSubmitted;
  final double? Function(String) getLocalParameter;
  final bool Function(String) isSaving;

  const _FailsafeInputFieldWidget({
    required this.paramName,
    required this.currentValue,
    required this.isDouble,
    required this.unit,
    required this.minValue,
    required this.maxValue,
    this.compact = false,
    this.provider,
    required this.onSubmitted,
    required this.getLocalParameter,
    required this.isSaving,
  });

  @override
  State<_FailsafeInputFieldWidget> createState() =>
      _FailsafeInputFieldWidgetState();
}

class _FailsafeInputFieldWidgetState extends State<_FailsafeInputFieldWidget> {
  late TextEditingController _controller;
  late FocusNode _focusNode;
  double _lastValue = 0.0;
  bool _isUserEditing = false; // 标记用户是否正在编辑

  @override
  void initState() {
    super.initState();
    _lastValue = widget.currentValue;
    _controller = TextEditingController(
      text: widget.isDouble
          ? widget.currentValue.toStringAsFixed(1)
          : widget.currentValue.toInt().toString(),
    );
    _focusNode = FocusNode();
    _focusNode.addListener(_onFocusChange);
    // 监听controller的文本变化，标记用户正在编辑
    _controller.addListener(_onTextChanged);
  }

  void _onTextChanged() {
    // 当用户输入时，标记为正在编辑
    if (_focusNode.hasFocus) {
      _isUserEditing = true;
    }
  }

  @override
  void didUpdateWidget(_FailsafeInputFieldWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 只有在输入框未聚焦且值实际改变时才更新
    // 并且用户没有正在编辑
    if (!_focusNode.hasFocus &&
        !_isUserEditing &&
        (widget.currentValue - oldWidget.currentValue).abs() > 0.0001) {
      _lastValue = widget.currentValue;
      final newValueStr = widget.isDouble
          ? widget.currentValue.toStringAsFixed(1)
          : widget.currentValue.toInt().toString();
      if (_controller.text != newValueStr) {
        _controller.text = newValueStr;
      }
    }
  }

  void _onFocusChange() {
    if (!_focusNode.hasFocus) {
      // 失去焦点时，先提交用户输入的值
      final wasEditing = _isUserEditing;
      widget.onSubmitted(_controller.text);

      // 如果用户正在编辑，保存当前输入的值，避免被覆盖
      if (wasEditing) {
        final text = _controller.text.trim();
        final currentTextValue = widget.isDouble
            ? double.tryParse(text)
            : int.tryParse(text)?.toDouble();
        if (currentTextValue != null) {
          _lastValue = currentTextValue;
        }
      }

      // 重置编辑标记
      _isUserEditing = false;

      // 只有在用户没有输入值的情况下，才从provider或本地缓存读取值
      // 这样可以避免覆盖用户刚输入的值
      if (!wasEditing && widget.provider != null) {
        // 检查是否在保存中
        if (widget.isSaving(widget.paramName)) {
          // 保存中，使用本地缓存的值
          final localValue = widget.getLocalParameter(widget.paramName);
          if (localValue != null && (localValue - _lastValue).abs() > 0.0001) {
            _lastValue = localValue;
            final displayValue = widget.isDouble
                ? localValue.toStringAsFixed(1)
                : localValue.toInt().toString();
            if (_controller.text != displayValue) {
              _controller.text = displayValue;
            }
          }
        } else {
          // 不在保存中，从provider读取最新值
          final providerValue =
              widget.provider!.parameters[widget.paramName]?.toDouble();
          if (providerValue != null &&
              (providerValue - _lastValue).abs() > 0.0001) {
            _lastValue = providerValue;
            final displayValue = widget.isDouble
                ? providerValue.toStringAsFixed(1)
                : providerValue.toInt().toString();
            if (_controller.text != displayValue) {
              _controller.text = displayValue;
            }
          }
        }
      }
    } else {
      // 获得焦点时，不清除编辑标记，让用户输入时自动设置
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChange);
    _controller.removeListener(_onTextChanged);
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 移除build方法中的自动更新逻辑，避免在用户输入时覆盖值
    // 值的更新应该由didUpdateWidget和_onFocusChange处理

    return TextField(
      controller: _controller,
      focusNode: _focusNode,
      style: TextStyle(
        color: Theme.of(context).colorScheme.onSurface,
        fontSize: widget.compact ? 12 : 13,
        fontWeight: FontWeight.w500,
      ),
      decoration: InputDecoration(
        hintText: AppLocalizations.of(context)!.enterValue,
        hintStyle:
            TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: BorderSide(
              color: Theme.of(context)
                  .colorScheme
                  .outlineVariant
                  .withValues(alpha: 0.3)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: BorderSide(
              color: Theme.of(context)
                  .colorScheme
                  .outlineVariant
                  .withValues(alpha: 0.3)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: const BorderSide(color: AgcStatus.info, width: 2),
        ),
        filled: true,
        fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
        contentPadding: widget.compact
            ? const EdgeInsets.symmetric(horizontal: 8, vertical: 6)
            : const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        isDense: widget.compact,
        suffixText: widget.unit.isNotEmpty ? widget.unit : null,
        suffixStyle: TextStyle(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          fontSize: widget.compact ? 11 : 12,
          fontWeight: FontWeight.w500,
        ),
      ),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      onSubmitted: widget.onSubmitted,
    );
  }
}
