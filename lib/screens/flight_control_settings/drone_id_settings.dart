import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/telemetry_provider.dart';
import '../../services/fc_settings_param_manifest.dart';
import '../../services/parameter_metadata_service.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../../config/app_theme.dart';
import '../../widgets/parameter_load_circular_indicator.dart';
import '../../models/screen_context.dart';
import '../../providers/ai_context_registry_provider.dart';
import '../remote_id_screen.dart';
import '../../theme/agc_tokens.dart';
import '../../widgets/flight_control/fc_settings_ui.dart';
import '../../widgets/agc/agc.dart';
import '../../utils/app_text.dart';

/// Drone ID 设置页状态（用于 Selector）
class _DroneIdSettingsSelectorState {
  final Set<String> didParamNames;
  final bool isLoading;

  _DroneIdSettingsSelectorState({
    required this.didParamNames,
    required this.isLoading,
  });
}

/// Drone ID（OpenDroneID / 远程识别）设置页
/// 仅当飞控参数中存在 DID_* 时由 FlightControlSettingsScreen 显示
class DroneIdSettings extends StatefulWidget {
  final Future<bool> Function(String, double) setParameterSync;

  const DroneIdSettings({
    super.key,
    required this.setParameterSync,
  });

  @override
  State<DroneIdSettings> createState() => _DroneIdSettingsState();
}

class _DroneIdSettingsState extends State<DroneIdSettings> {
  /// 在 initState 缓存：dispose 阶段 element 已停用，
  /// `context.read` 会抛「Looking up a deactivated widget's ancestor」，
  /// 被 catch 吞掉后 `unregister` 其实没执行，注册表会一直持有已销毁页面。
  AiContextRegistryProvider? _aiContextRegistry;

  final Map<String, TextEditingController> _inputControllers = {};
  final Map<String, FocusNode> _focusNodes = {};
  final Set<String> _focusListenersAdded = {};
  final Map<String, DateTime> _savingParameters = {};
  static const Duration _parameterSaveIgnoreDuration = Duration(seconds: 2);
  Timer? _updateTimer;
  Map<String, dynamic>? _pendingParameters;
  bool? _pendingIsLoading;
  static const Duration _throttle = Duration(milliseconds: 1000);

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
      final provider = Provider.of<TelemetryProvider>(context, listen: false);
      if (provider.isConnected) {
        final manifest = FcSettingsParamManifest.forScreen(
          FcSettingsScreenId.droneId,
          provider.telemetryData.mavType,
        );
        if (!manifest.any((n) => provider.parameters.containsKey(n))) {
          provider.requestParamsForFcUi(FcSettingsScreenId.droneId);
        }
      }
      try {
        context.read<AiContextRegistryProvider>().register(
              ownerToken: this,
              builder: _buildAiScreenContext,
            );
      } catch (e) {
        debugPrint('⚠️ [Drone ID] 注册 AiContextRegistryProvider 失败: $e');
      }
    });
  }

  ScreenContext? _buildAiScreenContext() {
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final parameters = provider.parameters;
    final related = <String, double>{};
    for (final entry in parameters.entries) {
      final key = entry.key.toString();
      if (key.toUpperCase().startsWith('DID_') &&
          entry.value != null &&
          entry.value is num) {
        related[key] = (entry.value as num).toDouble();
      }
    }
    for (final e in _inputControllers.entries) {
      final text = e.value.text.trim();
      if (text.isEmpty) continue;
      final value = double.tryParse(text);
      if (value != null) related[e.key] = value;
    }
    if (related.isEmpty) return null;
    return ScreenContext(
      type: ScreenType.flightControlDroneId,
      name: AppText.ui('飞控设置 - Drone ID'),
      description: AppText.ui('OpenDroneID / 远程识别相关参数'),
      relatedParameters: related,
    );
  }

  @override
  void dispose() {
    _aiContextRegistry?.unregister(this);
    for (final c in _inputControllers.values) {
      c.dispose();
    }
    _inputControllers.clear();
    for (final f in _focusNodes.values) {
      f.dispose();
    }
    _focusNodes.clear();
    _updateTimer?.cancel();
    super.dispose();
  }

  void _throttledUpdate(Map<String, dynamic> parameters, bool isLoading) {
    _pendingParameters = parameters;
    _pendingIsLoading = isLoading;
    _updateTimer?.cancel();
    _updateTimer = Timer(_throttle, () {
      if (mounted) setState(() {});
    });
  }

  List<MapEntry<int, String>> _didEnableOptions() => [
        const MapEntry(0, 'Disabled'),
        const MapEntry(1, 'Enabled'),
      ];

  List<MapEntry<int, String>> _didMavportOptions() => [
        const MapEntry(-1, 'Disabled'),
        const MapEntry(0, 'Serial0'),
        const MapEntry(1, 'Serial1'),
        const MapEntry(2, 'Serial2'),
        const MapEntry(3, 'Serial3'),
        const MapEntry(4, 'Serial4'),
        const MapEntry(5, 'Serial5'),
        const MapEntry(6, 'Serial6'),
      ];

  List<MapEntry<int, String>> _didCandriverOptions() => [
        const MapEntry(0, 'Disabled'),
        const MapEntry(1, 'Driver1'),
        const MapEntry(2, 'Driver2'),
      ];

  @override
  Widget build(BuildContext context) {
    return Selector<TelemetryProvider, _DroneIdSettingsSelectorState>(
      selector: (context, provider) {
        final didNames = FcSettingsParamManifest.forScreen(
          FcSettingsScreenId.droneId,
          provider.telemetryData.mavType,
        ).toSet();
        return _DroneIdSettingsSelectorState(
          didParamNames: didNames,
          isLoading: provider.isLoadingParameters,
        );
      },
      shouldRebuild: (prev, next) {
        if (prev.isLoading != next.isLoading) return true;
        if (prev.didParamNames.length != next.didParamNames.length) return true;
        if (!prev.didParamNames.containsAll(next.didParamNames) ||
            !next.didParamNames.containsAll(prev.didParamNames)) {
          return true;
        }
        return false;
      },
      builder: (context, selectorState, child) {
        final provider = Provider.of<TelemetryProvider>(context, listen: false);
        final scheme = Theme.of(context).colorScheme;
        final didParams = <String, dynamic>{};
        for (final name in selectorState.didParamNames) {
          final v = provider.parameters[name];
          if (v != null) didParams[name] = v;
        }
        _throttledUpdate(didParams, selectorState.isLoading);
        final parameters = _pendingParameters ?? didParams;
        final isLoading = _pendingIsLoading ?? selectorState.isLoading;

        if (isLoading ||
            (provider.isDtuCloudLink &&
                provider.isConnected &&
                parameters.isEmpty)) {
          return Center(
            child: FlightControlParameterLoadingColumn(
              loadingMessage:
                  AppLocalizations.of(context)!.refreshingParameters,
              message: AppLocalizations.of(context)!.noParametersData,
              messageColor: scheme.onSurfaceVariant,
            ),
          );
        }

        return SingleChildScrollView(
          padding: const EdgeInsets.all(AgcSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FcSettingsInfoBanner(
                message: AppLocalizations.of(context)!.droneIdDescription,
                accent: AgcPalette.flightControl,
              ),
              const SizedBox(height: AgcSpacing.md),
              FcSettingsSectionCard(
                title: AppLocalizations.of(context)!.droneId,
                icon: Icons.fingerprint,
                accentColor: AgcPalette.flightControl,
                margin: EdgeInsets.zero,
                children: [
              Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () {
                    Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (ctx) => AgcPageScaffold(
                          title: AppLocalizations.of(ctx)!.remoteId,
                          accentColor: AgcPalette.flightControl,
                          onBack: () => Navigator.pop(ctx),
                          body: const RemoteIdScreen(
                            showInternalBack: false,
                          ),
                        ),
                      ),
                    );
                  },
                  borderRadius: BorderRadius.circular(AgcRadius.sm),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHighest.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(AgcRadius.sm),
                      border: Border.all(color: scheme.outlineVariant, width: 1),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.open_in_new,
                            size: 20, color: scheme.onSurface),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            AppLocalizations.of(context)!.remoteIdDroneIdBanner,
                            style: TextStyle(
                              color: scheme.onSurface,
                              fontSize: AgcType.bodySmall,
                            ),
                          ),
                        ),
                        Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
                      ],
                    ),
                  ),
                ),
              ),
              if (parameters.containsKey('DID_ENABLE'))
                _buildParamRow(
                  paramName: 'DID_ENABLE',
                  label: _paramLabel('DID_ENABLE'),
                  description: _paramDescription('DID_ENABLE'),
                  parameters: parameters,
                  type: 'dropdown',
                  options: _didEnableOptions(),
                ),
              if (parameters.containsKey('DID_MAVPORT'))
                _buildParamRow(
                  paramName: 'DID_MAVPORT',
                  label: _paramLabel('DID_MAVPORT'),
                  description: _paramDescription('DID_MAVPORT'),
                  parameters: parameters,
                  type: 'dropdown',
                  options: _didMavportOptions(),
                ),
              if (parameters.containsKey('DID_CANDRIVER'))
                _buildParamRow(
                  paramName: 'DID_CANDRIVER',
                  label: _paramLabel('DID_CANDRIVER'),
                  description: _paramDescription('DID_CANDRIVER'),
                  parameters: parameters,
                  type: 'dropdown',
                  options: _didCandriverOptions(),
                ),
              if (parameters.containsKey('DID_OPTIONS'))
                _buildDidOptionsRow(parameters),
              if (parameters.containsKey('DID_BARO_ACC'))
                _buildParamRow(
                  paramName: 'DID_BARO_ACC',
                  label: _paramLabel('DID_BARO_ACC'),
                  description: _paramDescription('DID_BARO_ACC'),
                  parameters: parameters,
                  type: 'input',
                  isDouble: true,
                ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  String _paramLabel(String name) {
    final info = ParameterMetadataService.instance.getParameterInfo(
      name,
      locale: Localizations.localeOf(context),
    );
    return info['displayName'] ?? name;
  }

  String _paramDescription(String name) {
    final info = ParameterMetadataService.instance.getParameterInfo(
      name,
      locale: Localizations.localeOf(context),
    );
    return info['description'] ?? '';
  }

  Widget _buildParamRow({
    required String paramName,
    required String label,
    required String description,
    required Map<String, dynamic> parameters,
    String type = 'input',
    bool isDouble = false,
    List<MapEntry<int, String>>? options,
  }) {
    return Selector<TelemetryProvider, double?>(
      key: ValueKey(paramName),
      selector: (context, provider) =>
          provider.parameters[paramName]?.toDouble(),
      shouldRebuild: (prev, next) {
        if (prev == null && next == null) return false;
        if (prev == null || next == null) return true;
        return (prev - next).abs() > 0.0001;
      },
      builder: (context, paramValue, child) {
        final currentValue = paramValue ?? 0.0;
        final scheme = Theme.of(context).colorScheme;
        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(AgcRadius.sm),
            border: Border.all(
              color: scheme.outlineVariant.withValues(alpha: 0.3),
              width: 1,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        color: scheme.onSurface,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (type == 'dropdown' && options != null)
                      _buildDropdown(paramName, currentValue.toInt(), options)
                    else
                      _buildTextInput(paramName, currentValue,
                          isDouble: isDouble),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                flex: 3,
                child: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    description,
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: AgcType.bodySmall,
                      height: 1.4,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDropdown(
    String paramName,
    int currentValue,
    List<MapEntry<int, String>> options,
  ) {
    final hasCurrent = options.any((e) => e.key == currentValue);
    final displayOptions = hasCurrent
        ? options
        : [
            ...options,
            MapEntry(
              currentValue,
              '${AppLocalizations.of(context)!.unknown}($currentValue)',
            ),
          ];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: Theme.of(context).brightness == Brightness.dark
            ? AppTheme.darkDropdownFieldBackground
            : Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: Theme.of(context).colorScheme.outlineVariant,
          width: 1,
        ),
      ),
      child: DropdownButton<int>(
        value: currentValue,
        isExpanded: true,
        underline: const SizedBox(),
        style: TextStyle(
          color: Theme.of(context).colorScheme.onSurface,
          fontSize: AgcType.bodySmall,
        ),
        dropdownColor: AppTheme.dropdownMenuBackground(context),
        items: displayOptions
            .map((e) =>
                DropdownMenuItem<int>(value: e.key, child: Text(e.value)))
            .toList(),
        onChanged: (value) async {
          if (value != null) {
            _savingParameters[paramName] = DateTime.now();
            await widget.setParameterSync(paramName, value.toDouble());
            if (mounted) setState(() {});
          }
        },
      ),
    );
  }

  Widget _buildTextInput(String paramName, double currentValue,
      {bool isDouble = false}) {
    if (!_inputControllers.containsKey(paramName)) {
      _inputControllers[paramName] = TextEditingController(
        text: isDouble
            ? currentValue.toStringAsFixed(3)
            : currentValue.toInt().toString(),
      );
    }
    if (!_focusNodes.containsKey(paramName)) {
      _focusNodes[paramName] = FocusNode();
    }
    final controller = _inputControllers[paramName]!;
    final focusNode = _focusNodes[paramName]!;

    if (!focusNode.hasFocus) {
      final text = isDouble
          ? currentValue.toStringAsFixed(3)
          : currentValue.toInt().toString();
      if (controller.text != text) controller.text = text;
    }

    if (!_focusListenersAdded.contains(paramName)) {
      _focusListenersAdded.add(paramName);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        focusNode.addListener(() {
          if (!focusNode.hasFocus && mounted) {
            final value = controller.text.trim();
            final numValue = isDouble
                ? double.tryParse(value)
                : int.tryParse(value)?.toDouble();
            if (numValue != null) {
              _savingParameters[paramName] = DateTime.now();
              unawaited(widget.setParameterSync(paramName, numValue).then((_) {
                if (mounted) setState(() {});
              }));
            } else {
              final provider =
                  Provider.of<TelemetryProvider>(context, listen: false);
              final latest =
                  provider.parameters[paramName]?.toDouble() ?? currentValue;
              controller.text = isDouble
                  ? latest.toStringAsFixed(3)
                  : latest.toInt().toString();
            }
          }
        });
      });
    }
    return TextField(
      controller: controller,
      focusNode: focusNode,
      style: TextStyle(color: Theme.of(context).colorScheme.onSurface),
      decoration: InputDecoration(
        hintText: AppLocalizations.of(context)!.inputValue,
        hintStyle:
            TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: BorderSide(
            color: Theme.of(context).colorScheme.outlineVariant
                .withValues(alpha: 0.3),
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: BorderSide(
            color: Theme.of(context).colorScheme.outlineVariant
                .withValues(alpha: 0.3),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: const BorderSide(color: AgcStatus.info, width: 2),
        ),
        filled: true,
        fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        suffixText: isDouble ? 'm' : null,
        suffixStyle: TextStyle(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          fontSize: AgcType.micro,
        ),
      ),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      onSubmitted: (value) async {
        final trimmed = value.trim();
        final numValue =
            isDouble ? double.tryParse(trimmed) : int.tryParse(trimmed)?.toDouble();
        if (numValue != null) {
          _savingParameters[paramName] = DateTime.now();
          await widget.setParameterSync(paramName, numValue);
          if (mounted) setState(() {});
        } else {
          final provider =
              Provider.of<TelemetryProvider>(context, listen: false);
          final latest =
              provider.parameters[paramName]?.toDouble() ?? currentValue;
          controller.text = isDouble
              ? latest.toStringAsFixed(3)
              : latest.toInt().toString();
        }
      },
    );
  }

  Widget _buildDidOptionsRow(Map<String, dynamic> parameters) {
    final scheme = Theme.of(context).colorScheme;
    final optionsValue = parameters['DID_OPTIONS']?.toInt() ?? 0;
    final desc = _paramDescription('DID_OPTIONS');
    const bits = [
      (0, 'EnforcePreArmChecks'),
      (1, 'AllowNonGPSPosition'),
      (2, 'LockUASIDOnFirstBasicIDRx'),
    ];
    return Selector<TelemetryProvider, int>(
      key: const ValueKey('DID_OPTIONS'),
      selector: (context, provider) =>
          provider.parameters['DID_OPTIONS']?.toInt() ?? 0,
      builder: (context, value, child) {
        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(AgcRadius.sm),
            border: Border.all(
              color: scheme.outlineVariant.withValues(alpha: 0.3),
              width: 1,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _paramLabel('DID_OPTIONS'),
                      style: TextStyle(
                        color: scheme.onSurface,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ...bits.map((e) {
                      final bit = e.$1;
                      final label = e.$2;
                      final checked = (value & (1 << bit)) != 0;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: CheckboxListTile(
                          value: checked,
                          onChanged: (v) async {
                            final newVal = v == true
                                ? (value | (1 << bit))
                                : (value & ~(1 << bit));
                            _savingParameters['DID_OPTIONS'] = DateTime.now();
                            await widget.setParameterSync(
                                'DID_OPTIONS', newVal.toDouble());
                            if (mounted) setState(() {});
                          },
                          title: Text(
                            label,
                            style: TextStyle(
                              color: scheme.onSurface,
                              fontSize: AgcType.bodySmall,
                            ),
                          ),
                          controlAffinity: ListTileControlAffinity.leading,
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                        ),
                      );
                    }),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                flex: 3,
                child: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    desc,
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: AgcType.bodySmall,
                      height: 1.4,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
