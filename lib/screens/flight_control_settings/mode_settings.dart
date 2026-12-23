import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/telemetry_provider.dart';
import '../../services/fc_settings_param_manifest.dart';
import '../../providers/language_provider.dart';
import '../../widgets/flight_mode_dialog.dart';
import '../../widgets/flight_mode_reference_sheet.dart';
import '../../services/parameter_metadata_service.dart';
import '../../services/parameter_xml_parser.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../../config/app_theme.dart';
import '../../widgets/parameter_load_circular_indicator.dart';
import '../../models/screen_context.dart';
import '../../providers/ai_context_registry_provider.dart';
import '../../firmware/px4/px4_flight_mode_codec.dart';
import '../../protocol/mavlink_command_builder.dart';
import '../../utils/vehicle_type_detector.dart';
import '../../theme/agc_tokens.dart';
import '../../widgets/flight_control/fc_settings_ui.dart';
import '../../widgets/agc/agc_center_sheet.dart';
import '../../services/parameter_translation_service.dart';
import '../../utils/app_text.dart';

/// 模式设置状态数据（用于Selector优化性能）
class _ModeSettingsSelectorState {
  final Set<String> modeParamNames; // 只保存模式参数名集合，而不是所有参数值
  final bool isLoading;
  final bool isRoverFirmware;
  final bool isPx4Firmware;

  _ModeSettingsSelectorState({
    required this.modeParamNames,
    required this.isLoading,
    required this.isRoverFirmware,
    required this.isPx4Firmware,
  });
}

/// 模式设置Widget
class ModeSettings extends StatefulWidget {
  final Future<bool> Function(String, double) setParameterSync;

  const ModeSettings({
    super.key,
    required this.setParameterSync,
  });

  @override
  State<ModeSettings> createState() => _ModeSettingsState();
}

class _ModeSettingsState extends State<ModeSettings> {
  /// 在 initState 缓存：dispose 阶段 element 已停用，
  /// `context.read` 会抛「Looking up a deactivated widget's ancestor」，
  /// 被 catch 吞掉后 `unregister` 其实没执行，注册表会一直持有已销毁页面。
  AiContextRegistryProvider? _aiContextRegistry;

  String _unknownWithValue(int value) {
    final isZh = Localizations.localeOf(context)
        .languageCode
        .toLowerCase()
        .startsWith('zh');
    final unknown = AppLocalizations.of(context)!.unknown;
    return isZh ? '$unknown（$value）' : '$unknown($value)';
  }

  int _flightModeChannel = 5;
  final List<int?> _flightModes = List.filled(6, null);
  final List<String> _flightModeLabels = List.filled(6, ''); // 将在build中初始化
  final List<int> _rcChannelOptions = List.filled(16, 0);

  // 模式设置更新节流机制（降低刷新频率）
  Timer? _modeUpdateTimer;
  Map<String, dynamic>? _pendingParameters;
  bool? _pendingIsLoading;
  static const Duration _modeUpdateThrottle =
      Duration(milliseconds: 1000); // 模式设置1000ms更新一次（1秒1次）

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
      // 安卓/iOS 跳过飞控设置页预加载；进入模式页后按需触发，避免首次点通道时列表为空。
      ParameterMetadataService.instance.triggerMetadataLoad();
      try {
        context.read<AiContextRegistryProvider>().register(
              ownerToken: this,
              builder: _buildAiScreenContext,
            );
      } catch (e) {
        debugPrint('⚠️ [模式设置] 注册 AiContextRegistryProvider 失败: $e');
      }
    });
  }

  @override
  void dispose() {
    _aiContextRegistry?.unregister(this);
    _modeUpdateTimer?.cancel();
    super.dispose();
  }

  ScreenContext? _buildAiScreenContext() {
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final parameters = provider.parameters;
    final related = <String, double>{};
    for (final entry in parameters.entries) {
      final key = entry.key.toString();
      final k = key.toUpperCase();
      final isMode = k.startsWith('FLIGHT_MODE_') ||
          k.startsWith('FLTMODE') ||
          k.startsWith('MODE_CH') ||
          k.startsWith('RC_MAP_');
      final isRcOption = RegExp(r'^RC\d+_OPTION$').hasMatch(k);
      if ((isMode || isRcOption) && entry.value != null && entry.value is num) {
        related[key] = (entry.value as num).toDouble();
      }
    }
    if (related.isEmpty) return null;
    return ScreenContext(
      type: ScreenType.flightControlMode,
      name: AppText.ui('飞控设置 - 模式设置'),
      description: AppText.ui('飞行模式与通道映射（FLIGHT_MODE_x、RCx_OPTION 等）'),
      relatedParameters: related,
    );
  }

  void _openFlightModeReference(
    TelemetryProvider provider, {
    String? initialModeLabel,
  }) {
    final telemetry = provider.telemetryData;
    showFlightModeReferenceForTelemetry(
      context: context,
      autopilotType: telemetry.autopilotType,
      mavType: telemetry.mavType,
      firmwareName: telemetry.firmwareName,
      firmwareVersion: telemetry.firmwareVersion,
      parameters: Map<String, dynamic>.from(provider.parameters),
      initialModeLabel: initialModeLabel,
    );
  }

  /// 节流更新模式设置参数（降低刷新频率）
  void _throttledUpdateModeParameters(
      Map<String, dynamic> parameters, bool isLoading) {
    _pendingParameters = parameters;
    _pendingIsLoading = isLoading;

    // 取消之前的定时器
    _modeUpdateTimer?.cancel();

    // 启动新的定时器，延迟更新
    _modeUpdateTimer = Timer(_modeUpdateThrottle, () {
      if (mounted) {
        setState(() {
          // 触发UI更新
        });
      }
    });
  }

  /// PX4: COM_FLTMODE1–6；Rover: MODE1–6；其它 AP: FLTMODE1–6
  String _getModeParamName(
      int position, bool isRoverFirmware, bool isPx4Firmware) {
    if (isPx4Firmware) return 'COM_FLTMODE$position';
    return isRoverFirmware ? 'MODE$position' : 'FLTMODE$position';
  }

  @override
  Widget build(BuildContext context) {
    return Selector<TelemetryProvider, _ModeSettingsSelectorState>(
      selector: (context, provider) {
        final telemetry = provider.telemetryData;
        final mavType = telemetry.mavType;
        final paramMap =
            provider.parameters.map((k, v) => MapEntry(k.toString(), v));
        final vt = VehicleTypeDetector.detectVehicleType(
          paramMap,
          mavType,
          firmwareVersion: telemetry.firmwareVersion,
          firmwareName: telemetry.firmwareName,
        );
        final isRover = vt == VehicleType.rover || vt == VehicleType.boat;
        final isPx4 =
            telemetry.autopilotType == MavlinkCommandBuilder.MAV_AUTOPILOT_PX4;
        final modeParamNames = FcSettingsParamManifest.forScreen(
          FcSettingsScreenId.mode,
          mavType,
        ).toSet();
        return _ModeSettingsSelectorState(
          modeParamNames: modeParamNames,
          isLoading: provider.isLoadingParameters,
          isRoverFirmware: isRover,
          isPx4Firmware: isPx4,
        );
      },
      shouldRebuild: (prev, next) {
        // 检查参数是否变化
        if (prev.isLoading != next.isLoading) return true;
        if (prev.isRoverFirmware != next.isRoverFirmware) return true;
        if (prev.isPx4Firmware != next.isPx4Firmware) return true;
        // 第一层优化：只检查模式参数名集合是否变化（参数名集合变化时重建，用于显示/隐藏输入框）
        if (prev.modeParamNames.length != next.modeParamNames.length)
          return true;
        // 检查参数名集合是否变化（用于显示/隐藏参数输入框）
        if (!prev.modeParamNames.containsAll(next.modeParamNames) ||
            !next.modeParamNames.containsAll(prev.modeParamNames)) {
          return true;
        }
        // 参数值的变化由内层Selector处理（第二层优化），这里不需要检查
        return false;
      },
      builder: (context, selectorState, child) {
        final provider = Provider.of<TelemetryProvider>(context, listen: false);
        final scheme = Theme.of(context).colorScheme;

        // 从provider获取模式参数值（用于构建UI）
        final modeParameters = <String, dynamic>{};
        for (final paramName in selectorState.modeParamNames) {
          final paramValue = provider.parameters[paramName];
          if (paramValue != null) {
            modeParameters[paramName] = paramValue;
          }
        }

        final localizations = AppLocalizations.of(context)!;
        // 初始化_flightModeLabels（如果还未初始化）
        if (_flightModeLabels[0].isEmpty) {
          for (int i = 0; i < 6; i++) {
            _flightModeLabels[i] = localizations.notSet;
          }
        }

        // 使用节流更新模式参数（降低刷新频率）
        _throttledUpdateModeParameters(modeParameters, selectorState.isLoading);

        // 使用缓存的参数或当前参数
        final parameters = _pendingParameters ?? modeParameters;
        final isLoading = _pendingIsLoading ?? selectorState.isLoading;

        if (provider.isDtuCloudLink &&
            provider.isConnected &&
            parameters.isEmpty &&
            !isLoading) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              provider.requestParamsForFcUi(FcSettingsScreenId.mode);
            }
          });
        }

        // 全量加载中或 4G 子页按需拉参中才阻塞；USB/蓝牙参数已在缓存则直接展示
        if (isLoading ||
            (provider.isDtuCloudLink &&
                provider.isConnected &&
                parameters.isEmpty)) {
          return Center(
            child: FlightControlParameterLoadingColumn(
              loadingMessage: localizations.refreshingParameters,
              message: localizations.noParametersData,
              messageColor: scheme.onSurfaceVariant,
            ),
          );
        }

        // 从参数中读取飞行模式通道，并更新状态
        final fltmodeCh = selectorState.isPx4Firmware
            ? (parameters['RC_MAP_FLTMODE']?.toInt() ?? 5)
            : (parameters['FLTMODE_CH']?.toInt() ?? 5);
        final clampedChannel = fltmodeCh.clamp(5, 10);
        if (clampedChannel != _flightModeChannel) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              setState(() {
                _flightModeChannel = clampedChannel;
              });
            }
          });
        }

        // 加载飞行模式参数（FLTMODE1-FLTMODE6），确保从参数中实时读取
        // 注意：这里不直接更新_flightModes和_flightModeLabels，而是在_buildFlightModeRowWithPwm中实时读取
        // 这样可以确保参数变化时UI能够自动更新

        final screenWidth = MediaQuery.sizeOf(context).width;
        final isMobile = FcSettingsUi.isLayoutNarrow(context, breakpoint: 600);
        final scrollPadding = isMobile
            ? const EdgeInsets.fromLTRB(8, 4, 8, 8)
            : const EdgeInsets.fromLTRB(10, 8, 10, 10);
        final cardPadding = isMobile
            ? const EdgeInsets.symmetric(horizontal: 6, vertical: 4)
            : const EdgeInsets.symmetric(horizontal: 8, vertical: 6);
        final gapBetweenLeftCards = isMobile ? 4.0 : 6.0;
        final gapBetweenColumns = isMobile ? 8.0 : 12.0;
        final flightModeRowGap = isMobile ? 1.0 : 2.0;
        final rcRowGap = isMobile ? 4.0 : 8.0;
        final rightTitleSize = isMobile ? 12.0 : 14.0;
        final gapAfterRightTitle = isMobile ? 4.0 : 8.0;
        final gapAfterRightSubtitle = isMobile ? 3.0 : 6.0;
        final gapBeforeRcList = isMobile ? 6.0 : 12.0;
        final rightHintFont = isMobile ? 9.5 : 10.0;

        final leftPanel = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: cardPadding,
              decoration: AgcSurface.inputCard(context),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    localizations.flightModeChannel,
                    style: TextStyle(
                      color: scheme.onSurface,
                      fontSize: isMobile ? 11.0 : 12.0,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SizedBox(height: isMobile ? 1.0 : 2.0),
                  _buildFlightModeChannelDropdown(
                      Provider.of<TelemetryProvider>(context, listen: false)),
                ],
              ),
            ),
            SizedBox(height: gapBetweenLeftCards),
            Container(
              padding: cardPadding,
              decoration: AgcSurface.inputCard(context),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          localizations.flightModeSettings,
                          style: TextStyle(
                            color: scheme.onSurface,
                            fontSize: isMobile ? 11.0 : 12.0,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () => _openFlightModeReference(
                          Provider.of<TelemetryProvider>(context,
                              listen: false),
                        ),
                        icon: Icon(
                          Icons.menu_book_outlined,
                          size: isMobile ? 14 : 16,
                          color: scheme.primary,
                        ),
                        label: Text(
                          Localizations.localeOf(context)
                                  .languageCode
                                  .toLowerCase()
                                  .startsWith('zh')
                              ? AppText.ui('模式说明')
                              : 'Mode guide',
                          style: TextStyle(
                            fontSize: isMobile ? 10.0 : 11.0,
                          ),
                        ),
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.symmetric(
                            horizontal: isMobile ? 4 : 8,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: isMobile ? 1.0 : 2.0),
                  Text(
                    localizations.setChannelPositionsFlightModes.replaceAll(
                        '通道', '${localizations.channel}$_flightModeChannel'),
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: isMobile ? 9.5 : 10.0,
                      height: 1.15,
                    ),
                  ),
                  SizedBox(height: isMobile ? 2.0 : 4.0),
                  _buildModeSwitchBar(context, isMobile),
                  SizedBox(height: isMobile ? 4.0 : 8.0),
                  for (int i = 0; i < 6; i++) ...[
                    Selector<TelemetryProvider, int?>(
                      key: ValueKey('mode_param_${i + 1}'),
                      selector: (context, provider) {
                        final paramName = _getModeParamName(
                          i + 1,
                          selectorState.isRoverFirmware,
                          selectorState.isPx4Firmware,
                        );
                        var paramValue =
                            provider.parameters[paramName]?.toInt();
                        if (paramValue == null &&
                            !selectorState.isRoverFirmware &&
                            !selectorState.isPx4Firmware) {
                          final altParamName = 'FLIGHT_MODE_${i + 1}';
                          paramValue =
                              provider.parameters[altParamName]?.toInt();
                        }
                        return paramValue;
                      },
                      shouldRebuild: (prev, next) => prev != next,
                      builder: (context, paramValue, child) {
                        return _buildFlightModeRowWithPwm(
                          context,
                          i + 1,
                          Provider.of<TelemetryProvider>(context,
                              listen: false),
                          selectorState.isRoverFirmware,
                          selectorState.isPx4Firmware,
                        );
                      },
                    ),
                    if (i < 5) SizedBox(height: flightModeRowGap),
                  ],
                ],
              ),
            ),
          ],
        );

        final rightPanel = selectorState.isPx4Firmware
            ? _buildPx4RcMapPanel(context, parameters, cardPadding)
            : Container(
                padding: cardPadding,
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(AgcRadius.sm),
                  border: Border.all(
                    color: scheme.outlineVariant,
                    width: 1,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      localizations.otherChannelSwitchOptions,
                      style: TextStyle(
                        color: scheme.onSurface,
                        fontSize: rightTitleSize,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: gapAfterRightTitle),
                    Text(
                      localizations.setChannelSwitchOptions,
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: isMobile ? 10.0 : 11.0,
                      ),
                    ),
                    SizedBox(height: gapAfterRightSubtitle),
                    Text(
                      localizations.rcAuxSwitchHighlightHint,
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: rightHintFont,
                        height: 1.2,
                      ),
                    ),
                    SizedBox(height: gapBeforeRcList),
                    for (int i = 4; i < 16; i++) ...[
                      Selector<TelemetryProvider, int?>(
                        key: ValueKey('RC${i + 1}_OPTION'),
                        selector: (context, provider) {
                          return provider.parameters['RC${i + 1}_OPTION']
                              ?.toInt();
                        },
                        shouldRebuild: (prev, next) => prev != next,
                        builder: (context, paramValue, child) {
                          return _buildRcChannelOptionRow(i + 1);
                        },
                      ),
                      if (i < 15) SizedBox(height: rcRowGap),
                    ],
                  ],
                ),
              );

        return SizedBox.expand(
          child: LayoutBuilder(
            builder: (context, constraints) {
              // 飞控设置页常为分栏/面板，可用宽度远小于全屏；窄时改为上下布局。
              final useStackedLayout = constraints.maxWidth < 1100 ||
                  MediaQuery.orientationOf(context) == Orientation.portrait;
              return SingleChildScrollView(
                padding: scrollPadding,
                child: useStackedLayout
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          leftPanel,
                          SizedBox(height: gapBetweenColumns),
                          rightPanel,
                        ],
                      )
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 1, child: leftPanel),
                          SizedBox(width: gapBetweenColumns),
                          Expanded(flex: 1, child: rightPanel),
                        ],
                      ),
              );
            },
          ),
        );
      },
    );
  }

  /// 构建飞行模式通道下拉框
  Widget _buildFlightModeChannelDropdown(TelemetryProvider provider) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isMobile = FcSettingsUi.isLayoutNarrow(context, breakpoint: 600);
    final channels = [5, 6, 7, 8, 9, 10];

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: 6,
        vertical: isMobile ? 2 : 4,
      ),
      decoration: BoxDecoration(
        // 黑色UI下下拉框本体背景不要透明
        color: isDark
            ? AppTheme.darkDropdownFieldBackground
            : scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: scheme.outlineVariant,
          width: 1,
        ),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int>(
          value: _flightModeChannel.clamp(5, 10),
          isExpanded: true,
          isDense: isMobile,
          icon: Icon(
            Icons.arrow_drop_down,
            color: scheme.onSurface,
            size: isMobile ? 16 : 18,
          ),
          style: TextStyle(
            color: scheme.onSurface,
            fontSize: isMobile ? 10.0 : 11.0,
          ),
          // 下拉菜单弹出层背景：暗色模式下必须不透明
          dropdownColor: AppTheme.dropdownMenuBackground(context),
          items: channels.map((int channel) {
            return DropdownMenuItem<int>(
              value: channel,
              child: Text('${AppLocalizations.of(context)!.channel}$channel'),
            );
          }).toList(),
          onChanged: (int? newValue) {
            if (newValue != null) {
              setState(() {
                _flightModeChannel = newValue;
              });
              _saveFlightModeChannel(
                provider,
                newValue,
                provider.telemetryData.autopilotType ==
                    MavlinkCommandBuilder.MAV_AUTOPILOT_PX4,
              );
            }
          },
        ),
      ),
    );
  }

  /// 保存飞行模式通道
  Future<void> _saveFlightModeChannel(
      TelemetryProvider provider, int channel, bool isPx4Firmware) async {
    final name = isPx4Firmware ? 'RC_MAP_FLTMODE' : 'FLTMODE_CH';
    await widget.setParameterSync(name, channel.toDouble());
  }

  String _modeSwitchBarLiveLabel(BuildContext context) {
    final isZh = Localizations.localeOf(context)
        .languageCode
        .toLowerCase()
        .startsWith('zh');
    return isZh ? '实时档位' : 'Live position';
  }

  /// 六档模式开关条：与 ArduPilot / MP 固定 PWM 区间一致，实时高亮当前档位。
  Widget _buildModeSwitchBar(BuildContext context, bool isMobile) {
    final scheme = Theme.of(context).colorScheme;
    final localizations = AppLocalizations.of(context)!;

    return Selector<TelemetryProvider, int>(
      selector: (context, provider) {
        final ch = _flightModeChannel;
        if (ch < 1 || ch > 18) return 0;
        return provider.telemetryData.rcChannels[ch - 1];
      },
      shouldRebuild: (prev, next) => prev != next,
      builder: (context, pwm, _) {
        final hasLivePwm = pwm > 0 && pwm != 65535;
        final activePosition =
            hasLivePwm ? _ardupilotModeSwitchIndexFromPwm(pwm) + 1 : null;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (hasLivePwm) ...[
              Row(
                children: [
                  Icon(
                    Icons.sensors,
                    size: isMobile ? 12 : 14,
                    color: AgcStatus.info,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '${localizations.channel}$_flightModeChannel · $pwm µs',
                    style: TextStyle(
                      color: AgcStatus.info,
                      fontSize: isMobile ? 9.5 : 10.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (activePosition != null) ...[
                    Text(
                      ' → ${localizations.mode}$activePosition',
                      style: TextStyle(
                        color: AgcStatus.info,
                        fontSize: isMobile ? 9.5 : 10.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
              SizedBox(height: isMobile ? 3 : 5),
            ] else ...[
              Text(
                _modeSwitchBarLiveLabel(context),
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontSize: isMobile ? 9.0 : 10.0,
                ),
              ),
              SizedBox(height: isMobile ? 3 : 5),
            ],
            Container(
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(AgcRadius.sm),
                border: Border.all(color: scheme.outlineVariant),
              ),
              clipBehavior: Clip.antiAlias,
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (int i = 0; i < 6; i++) ...[
                      if (i > 0)
                        VerticalDivider(
                          width: 1,
                          thickness: 1,
                          color: scheme.outlineVariant,
                        ),
                      Expanded(
                        child: _buildModeSwitchBarSegment(
                          context,
                          position: i + 1,
                          pwmRange: _ardupilotModeSwitchPwmRanges[i],
                          isActive: activePosition == i + 1,
                          isMobile: isMobile,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildModeSwitchBarSegment(
    BuildContext context, {
    required int position,
    required MapEntry<int, int> pwmRange,
    required bool isActive,
    required bool isMobile,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final localizations = AppLocalizations.of(context)!;
    final pwmLabel = _modeSwitchPwmRangeLabel(position, pwmRange);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      padding: EdgeInsets.symmetric(
        horizontal: isMobile ? 2 : 4,
        vertical: isMobile ? 5 : 7,
      ),
      decoration: BoxDecoration(
        color: isActive
            ? AgcStatus.info.withValues(alpha: 0.22)
            : Colors.transparent,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '${localizations.mode}$position',
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: isActive ? AgcStatus.info : scheme.onSurface,
              fontSize: isMobile ? 9.0 : 10.0,
              fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
          SizedBox(height: isMobile ? 1 : 2),
          Text(
            pwmLabel,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: isActive ? AgcStatus.info : scheme.onSurfaceVariant,
              fontSize: isMobile ? 8.0 : 9.0,
              fontWeight: isActive ? FontWeight.w600 : FontWeight.normal,
            ),
          ),
          if (isActive) ...[
            SizedBox(height: isMobile ? 2 : 3),
            Container(
              width: isMobile ? 4 : 5,
              height: isMobile ? 4 : 5,
              decoration: const BoxDecoration(
                color: AgcStatus.info,
                shape: BoxShape.circle,
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// 构建飞行模式行（PWM 区间见上方开关条，行内仅模式序号 + 下拉）。
  Widget _buildFlightModeRowWithPwm(
    BuildContext context,
    int position,
    TelemetryProvider provider,
    bool isRoverFirmware,
    bool isPx4Firmware,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isMobile = FcSettingsUi.isLayoutNarrow(context, breakpoint: 600);
    final parameters = provider.parameters;
    final telemetry = provider.telemetryData;
    final localizations = AppLocalizations.of(context)!;

    final paramName =
        _getModeParamName(position, isRoverFirmware, isPx4Firmware);
    var paramValue = parameters[paramName]?.toInt();
    if (paramValue == null && paramName.startsWith('FLTMODE')) {
      // 非Rover固件尝试备用参数名
      final altParamName = 'FLIGHT_MODE_$position';
      paramValue = parameters[altParamName]?.toInt();
    }

    final modes = FlightModeItem.getModesForAutopilot(
      telemetry.autopilotType,
      mavType: telemetry.mavType,
      firmwareName: telemetry.firmwareName,
      firmwareVersion: telemetry.firmwareVersion,
      parameters: Map<String, dynamic>.from(parameters),
    );
    int? dropdownValue = paramValue;
    if (isPx4Firmware && paramValue != null) {
      dropdownValue =
          Px4FlightModeCodec.customModeFromComFltmodeParam(paramValue) ??
              paramValue;
    }

    String modeLabel = localizations.notSet;
    String? selectedModeKey;
    if (paramValue != null) {
      final mode = modes.firstWhere(
        (m) => isPx4Firmware
            ? Px4FlightModeCodec.paramMatchesCustomMode(paramValue!, m.value)
            : m.value == paramValue,
        orElse: () => FlightModeItem(
          label: _unknownWithValue(
              isPx4Firmware ? (dropdownValue ?? paramValue!) : paramValue!),
          value: isPx4Firmware ? (dropdownValue ?? paramValue!) : paramValue!,
          icon: Icons.help_outline,
          category: FlightModeCategory.manual,
        ),
      );
      modeLabel = mode.getDisplayLabel(context);
      selectedModeKey = mode.label;
      _flightModes[position - 1] = isPx4Firmware ? mode.value : paramValue!;
      _flightModeLabels[position - 1] = modeLabel;
    }

    // 判断是否为当前激活的位置
    final currentPosition = _getCurrentPosition(provider);
    final isActive = currentPosition == position;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: 6,
        vertical: isMobile ? 2 : 4,
      ),
      decoration: BoxDecoration(
        color: isActive ? AgcStatus.info.withOpacity(0.2) : Colors.transparent,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: isActive ? AgcStatus.info : Colors.transparent,
          width: isActive ? 2 : 0,
        ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: isMobile ? 52.0 : 60.0,
            child: Row(
              children: [
                Text(
                  '${AppLocalizations.of(context)!.mode}$position',
                  style: TextStyle(
                    color: isActive ? AgcStatus.info : scheme.onSurfaceVariant,
                    fontSize: isMobile ? 10.0 : 11.0,
                    fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
                  ),
                ),
                if (isActive) ...[
                  const SizedBox(width: 4),
                  Icon(
                    Icons.radio_button_checked,
                    color: AgcStatus.info,
                    size: isMobile ? 12 : 14,
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: 6,
                vertical: isMobile ? 2 : 4,
              ),
              decoration: BoxDecoration(
                // 黑色UI下下拉框本体背景不要透明
                color: isDark
                    ? AppTheme.darkDropdownFieldBackground
                    : scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: isActive
                      ? AgcStatus.info.withOpacity(0.5)
                      : scheme.outlineVariant,
                  width: isActive ? 2 : 1,
                ),
              ),
              child: DropdownButton<int>(
                value: dropdownValue != null &&
                        modes.any((m) => m.value == dropdownValue)
                    ? dropdownValue
                    : null,
                isExpanded: true,
                isDense: isMobile,
                underline: const SizedBox.shrink(), // 移除默认下划线
                // 下拉菜单弹出层背景：暗色模式下必须不透明
                dropdownColor: AppTheme.dropdownMenuBackground(context),
                icon: Icon(
                  Icons.arrow_drop_down,
                  color: isActive ? AgcStatus.info : scheme.onSurface,
                  size: isMobile ? 16 : 18,
                ),
                style: TextStyle(
                  color: isActive ? AgcStatus.info : scheme.onSurface,
                  fontSize: isMobile ? 10.0 : 11.0,
                  fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
                ),
                hint: Text(
                  AppLocalizations.of(context)!.notSet,
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: isMobile ? 10.0 : 11.0,
                  ),
                ),
                items: modes.map((mode) {
                  return DropdownMenuItem<int>(
                    value: mode.value,
                    child: Text(
                      mode.getDisplayLabel(context),
                      style: TextStyle(
                        color: scheme.onSurface,
                        fontSize: isMobile ? 10.0 : 11.0,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                }).toList(),
                onChanged: provider.isConnected
                    ? (int? newValue) async {
                        if (newValue != null && newValue != paramValue) {
                          final selectedMode = modes.firstWhere(
                            (m) => m.value == newValue,
                            orElse: () => FlightModeItem(
                              label:
                                  '${AppLocalizations.of(context)!.unknown}($newValue)',
                              value: newValue,
                              icon: Icons.help_outline,
                              category: FlightModeCategory.manual,
                            ),
                          );
                          setState(() {
                            _flightModes[position - 1] = newValue;
                            _flightModeLabels[position - 1] =
                                selectedMode.getDisplayLabel(context);
                          });
                          final writeValue = isPx4Firmware
                              ? Px4FlightModeCodec.comFltmodeParamValue(
                                  newValue)
                              : newValue;
                          await widget.setParameterSync(
                              paramName, writeValue.toDouble());
                        }
                      }
                    : null, // 未连接时禁用
              ),
            ),
          ),
          if (selectedModeKey != null)
            IconButton(
              tooltip: Localizations.localeOf(context)
                      .languageCode
                      .toLowerCase()
                      .startsWith('zh')
                  ? AppText.ui('查看该模式说明')
                  : 'Mode details',
              padding: EdgeInsets.zero,
              constraints: BoxConstraints(
                minWidth: isMobile ? 28 : 32,
                minHeight: isMobile ? 28 : 32,
              ),
              iconSize: isMobile ? 16 : 18,
              onPressed: () => _openFlightModeReference(
                provider,
                initialModeLabel: selectedModeKey,
              ),
              icon: Icon(Icons.info_outline, color: scheme.primary),
            ),
        ],
      ),
    );
  }

  /// 获取当前飞行模式通道的PWM值
  int _getCurrentFlightModePwm(TelemetryProvider provider) {
    final telemetry = provider.telemetryData;
    if (_flightModeChannel >= 1 && _flightModeChannel <= 18) {
      return telemetry.rcChannels[_flightModeChannel - 1];
    }
    return 0;
  }

  /// 与 Mission Planner `ConfigFlightModes.readSwitch`、ArduPilot `RC_Channel::read_6pos_switch`
  /// 一致的六档模式开关 PWM 档位（µs）。勿再按 RCn_MIN/RCn_MAX 均分——与 MP/固件不一致。
  static const List<MapEntry<int, int>> _ardupilotModeSwitchPwmRanges = [
    MapEntry(0, 1230),
    MapEntry(1231, 1360),
    MapEntry(1361, 1490),
    MapEntry(1491, 1620),
    MapEntry(1621, 1749),
    MapEntry(1750, 2000), // 第 6 档固件为 >=1750；上界仅用于占位，展示用 [1750+]
  ];

  /// 当前 PWM 对应的档位索引 0..5（与 MP readSwitch 返回值一致）。
  int _ardupilotModeSwitchIndexFromPwm(int pulsewidth) {
    if (pulsewidth > 1230 && pulsewidth <= 1360) return 1;
    if (pulsewidth > 1360 && pulsewidth <= 1490) return 2;
    if (pulsewidth > 1490 && pulsewidth <= 1620) return 3;
    if (pulsewidth > 1620 && pulsewidth <= 1749) return 4;
    if (pulsewidth >= 1750) return 5;
    return 0;
  }

  String _modeSwitchPwmRangeLabel(
      int position1Based, MapEntry<int, int> pwmRange) {
    if (position1Based == 6) return '${pwmRange.key}+';
    return '${pwmRange.key}-${pwmRange.value}';
  }

  /// 获取当前PWM值对应的位置（1~6）
  int? _getCurrentPosition(TelemetryProvider provider) {
    final currentPwm = _getCurrentFlightModePwm(provider);
    if (currentPwm == 0 || currentPwm == 65535) return null;

    return _ardupilotModeSwitchIndexFromPwm(currentPwm) + 1;
  }

  /// 构建RC通道选项行
  Widget _buildRcChannelOptionRow(int channel) {
    return Selector<TelemetryProvider, (int, bool)>(
      selector: (context, provider) {
        final optionValue =
            provider.parameters['RC${channel}_OPTION']?.toInt() ?? 0;
        return (optionValue, _isChannelActivated(channel, provider));
      },
      shouldRebuild: (prev, next) => prev.$1 != next.$1 || prev.$2 != next.$2,
      builder: (context, state, child) {
        final provider = Provider.of<TelemetryProvider>(context, listen: false);
        final scheme = Theme.of(context).colorScheme;
        final isMobile = FcSettingsUi.isLayoutNarrow(context, breakpoint: 600);
        final optionValue = state.$1;
        final optionLabel = _getRcChannelOptionLabel(
          optionValue,
          context: context,
          mavType: provider.telemetryData.mavType,
        );

        _rcChannelOptions[channel - 1] = optionValue;
        final isActive = state.$2;

        return Container(
          padding: EdgeInsets.symmetric(
            horizontal: 6,
            vertical: isMobile ? 2 : 4,
          ),
          decoration: BoxDecoration(
            color:
                isActive ? AgcStatus.info.withOpacity(0.2) : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: isActive ? AgcStatus.info : Colors.transparent,
              width: isActive ? 2 : 0,
            ),
          ),
          child: Row(
            children: [
              SizedBox(
                width: isMobile ? 72.0 : 80.0,
                child: Row(
                  children: [
                    Text(
                      '${AppLocalizations.of(context)!.channel}$channel',
                      style: TextStyle(
                        color: isActive ? AgcStatus.info : scheme.onSurface,
                        fontSize: isMobile ? 11.0 : 12.0,
                        fontWeight:
                            isActive ? FontWeight.bold : FontWeight.normal,
                      ),
                    ),
                    if (isActive) ...[
                      const SizedBox(width: 4),
                      Icon(
                        Icons.radio_button_checked,
                        color: AgcStatus.info,
                        size: isMobile ? 12 : 14,
                      ),
                    ],
                  ],
                ),
              ),
              Expanded(
                child: Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: isMobile ? 6 : 8,
                    vertical: isMobile ? 3 : 6,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: isActive
                          ? AgcStatus.info.withOpacity(0.5)
                          : scheme.outlineVariant,
                      width: isActive ? 2 : 1,
                    ),
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () =>
                          _showRcChannelOptionSelector(channel, provider),
                      borderRadius: BorderRadius.circular(6),
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          vertical: isMobile ? 6 : 4,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                optionLabel,
                                style: TextStyle(
                                  color: isActive
                                      ? AgcStatus.info
                                      : scheme.onSurface,
                                  fontSize: isMobile ? 11.0 : 12.0,
                                  fontWeight: isActive
                                      ? FontWeight.bold
                                      : FontWeight.normal,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Icon(
                              Icons.arrow_drop_down,
                              color:
                                  isActive ? AgcStatus.info : scheme.onSurface,
                              size: isMobile ? 18 : 20,
                            ),
                          ],
                        ),
                      ),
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

  /// 右侧辅助通道是否显示「高位」高亮（与固件 RC Option 常见「高段」语义一致）。
  /// - [RCn_OPTION]==0（无动作）不高亮，避免闲置中位 PWM≈TRIM 被误认为功能开启。
  /// - 仅当 `PWM > TRIM + margin` 视为高位；margin 优先用 [RCn_DZ]，否则至少 100µs，避免中位等于 TRIM 时误亮。
  bool _isChannelActivated(int channel, TelemetryProvider provider) {
    final telemetry = provider.telemetryData;
    final parameters = provider.parameters;

    if (channel < 1 || channel > 18) return false;

    final optionValue = parameters['RC${channel}_OPTION']?.toInt() ?? 0;
    if (optionValue == 0) return false;

    final currentPwm = telemetry.rcChannels[channel - 1];
    if (currentPwm == 0 || currentPwm == 65535) return false;

    final trimValue = parameters['RC${channel}_TRIM']?.toInt() ?? 1500;
    final dz = parameters['RC${channel}_DZ']?.toInt();
    final margin = (dz != null && dz >= 50) ? dz : 100;

    return currentPwm > trimValue + margin;
  }

  /// 显示RC通道选项选择器
  Future<void> _showRcChannelOptionSelector(
      int channelNum, TelemetryProvider provider) async {
    final telemetry = provider.telemetryData;
    final mavType = telemetry.mavType;
    // 确保传递context以支持双语显示，并等待元数据加载完成
    final localizations = AppLocalizations.of(context)!;
    final currentValue = _rcChannelOptions[channelNum - 1];
    final optionsFuture =
        _getRcChannelOptionOptions(mavType: mavType, context: context);
    final selectorTitle = localizations.selectChannelSwitchOption.replaceAll(
      AppText.ui('通道'),
      '${localizations.channel}$channelNum',
    );

    final selectedOption = await showAgcCenterSheet<MapEntry<int, String>>(
      context: context,
      barrierDismissible: true,
      scrollable: false,
      builder: (dialogContext) {
        final scheme = Theme.of(dialogContext).colorScheme;
        final listHeight = agcCenterSheetMaxHeight(dialogContext).clamp(
          240.0,
          420.0,
        );

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
              child: Text(
                selectorTitle,
                style: TextStyle(
                  color: scheme.onSurface,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            SizedBox(
              height: listHeight,
              width: double.infinity,
              child: FutureBuilder<List<MapEntry<int, String>>>(
                future: optionsFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final allOptions = snapshot.data ??
                      [
                        MapEntry(
                          currentValue,
                          _getRcChannelOptionLabel(
                            currentValue,
                            context: context,
                            mavType: mavType,
                          ),
                        ),
                      ];
                  final uniqueOptions = _dedupeRcChannelOptions(
                    allOptions,
                    currentValue,
                    context: context,
                    mavType: mavType,
                  );

                  if (uniqueOptions.isEmpty) {
                    return Center(
                      child: Text(
                        localizations.noAction,
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    );
                  }

                  return ListView.builder(
                    itemCount: uniqueOptions.length,
                    itemBuilder: (context, index) {
                      final entry = uniqueOptions[index];
                      final isSelected = entry.key == currentValue;
                      return ListTile(
                        selected: isSelected,
                        selectedTileColor:
                            AgcStatus.info.withValues(alpha: 0.2),
                        title: Text(
                          entry.value,
                          style: TextStyle(
                            color: isSelected
                                ? AgcStatus.info
                                : scheme.onSurface,
                            fontWeight: isSelected
                                ? FontWeight.bold
                                : FontWeight.normal,
                          ),
                        ),
                        onTap: () {
                          Navigator.pop(context, entry);
                        },
                      );
                    },
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
          ],
        );
      },
    );

    if (selectedOption != null) {
      if (!mounted) return;
      setState(() {
        _rcChannelOptions[channelNum - 1] = selectedOption.key;
      });
      await widget.setParameterSync(
          'RC${channelNum}_OPTION', selectedOption.key.toDouble());
    }
  }

  /// 获取RC通道开关选项列表（从参数元数据服务获取，确保与全部参数表一致）
  /// 根据固件类型（MAV_TYPE）过滤选项，不同固件类型支持的选项不同
  /// [mavType] MAV_TYPE类型：1=固定翼, 2=多旋翼, 3=同轴直升机, 4=直升机, 5=车, 10=地面车, 11=船
  Future<List<MapEntry<int, String>>> _getRcChannelOptionOptions(
      {int? mavType, BuildContext? context}) async {
    // 获取当前语言设置
    Locale? currentLocale;
    if (context != null) {
      final languageProvider =
          Provider.of<LanguageProvider>(context, listen: false);
      currentLocale = languageProvider.locale;
    }

    // 优先从参数元数据服务获取RC_OPTION的枚举值（与全部参数表保持一致）
    final metadataService = ParameterMetadataService.instance;

    // 确保元数据已加载
    await metadataService.ensureMetadataLoaded();

    // 与 _getRcChannelOptionLabel 一致：按机型依次尝试，避免 mavType 映射失败时列表为空
    final mavTypesToTry = <int?>[
      if (mavType != null && mavType > 0) mavType,
      1, // 固定翼 / 垂起
      2, // 多旋翼
      null,
    ];

    ParameterMetadata? metadataEn;
    for (final type in mavTypesToTry) {
      for (final paramName in const ['RC1_OPTION', 'RC5_OPTION']) {
        final candidate = metadataService.getParameterMetadata(
          paramName,
          mavType: type,
          locale: const Locale('en'),
        );
        if (candidate?.enumValues != null &&
            candidate!.enumValues!.isNotEmpty) {
          metadataEn = candidate;
          break;
        }
      }
      if (metadataEn != null) {
        break;
      }
    }

    // 调试：检查元数据是否找到
    if (metadataEn == null) {
      debugPrint(
          '❌ [通道选项] 无法找到 RC1_OPTION/RC5_OPTION 的元数据（已尝试 mavType=$mavTypesToTry）');
    } else if (metadataEn.enumValues == null ||
        metadataEn.enumValues!.isEmpty) {
      debugPrint('❌ [通道选项] RC1_OPTION/RC5_OPTION 都没有枚举值');
    } else {
      debugPrint('✅ [通道选项] 找到${metadataEn.enumValues!.length}个枚举值');
    }

    // 如果当前语言是中文，获取中文翻译
    Map<int, String>? translatedEnumValues;
    if (currentLocale != null && currentLocale.languageCode == 'zh') {
      for (final type in mavTypesToTry) {
        for (final paramName in const ['RC1_OPTION', 'RC5_OPTION']) {
          final metadataZh = metadataService.getParameterMetadata(
            paramName,
            mavType: type,
            locale: currentLocale,
          );
          if (metadataZh?.enumValues != null &&
              metadataZh!.enumValues!.isNotEmpty) {
            translatedEnumValues = metadataZh.enumValues;
            break;
          }
        }
        if (translatedEnumValues != null) {
          break;
        }
      }
    }

    // 如果参数元数据中有枚举值，处理双语显示
    if (metadataEn?.enumValues != null && metadataEn!.enumValues!.isNotEmpty) {
      final enumEntries = metadataEn.enumValues!.entries.map((e) {
        final code = e.key;
        final englishText = e.value;

        // 如果语言是英文，只显示英文
        if (currentLocale == null || currentLocale.languageCode == 'en') {
          return MapEntry(code, englishText);
        }

        // 如果语言是中文，显示"中文 (English)"格式
        if (currentLocale.languageCode == 'zh' &&
            translatedEnumValues != null &&
            translatedEnumValues.containsKey(code)) {
          final chineseText = translatedEnumValues[code]!;
          // 如果中文翻译与英文相同，只显示英文（避免重复）
          if (chineseText == englishText) {
            return MapEntry(code, englishText);
          }
          return MapEntry(code, '$chineseText ($englishText)');
        }

        // 如果没有中文翻译，只显示英文
        return MapEntry(code, englishText);
      }).toList()
        ..sort((a, b) => a.key.compareTo(b.key));
      return enumEntries;
    }

    // 元数据缺失时，从翻译表读取 RC1_OPTION 完整枚举（与行标签兜底一致）
    final translationEntries =
        _rcOptionEntriesFromTranslation(currentLocale, mavType: mavType);
    if (translationEntries != null && translationEntries.isNotEmpty) {
      debugPrint(
          '⚠️ [通道选项] 使用翻译表兜底，共 ${translationEntries.length} 项');
      return translationEntries;
    }

    // 最后兜底：仅「无动作」
    return _rcOptionDoNothingFallback(context);
  }

  List<MapEntry<int, String>> _dedupeRcChannelOptions(
    List<MapEntry<int, String>> allOptions,
    int currentValue, {
    required BuildContext context,
    int? mavType,
  }) {
    final uniqueOptionsMap = <int, MapEntry<int, String>>{};
    for (final entry in allOptions) {
      final optionKey = entry.key;
      if (!uniqueOptionsMap.containsKey(optionKey) ||
          entry.key == currentValue) {
        uniqueOptionsMap[optionKey] = entry;
      }
    }
    uniqueOptionsMap.putIfAbsent(
      currentValue,
      () => MapEntry(
        currentValue,
        _getRcChannelOptionLabel(
          currentValue,
          context: context,
          mavType: mavType,
        ),
      ),
    );
    return uniqueOptionsMap.values.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
  }

  List<MapEntry<int, String>>? _rcOptionEntriesFromTranslation(
    Locale? locale, {
    int? mavType,
  }) {
    if (locale == null) {
      return null;
    }
    final translations =
        ParameterTranslationService.instance.getRc1OptionValueTranslations(
      locale,
    );
    if (translations == null || translations.isEmpty) {
      return null;
    }
    final metadataService = ParameterMetadataService.instance;
    return translations.entries
        .map((e) {
          final label = metadataService.formatRcOptionBilingualLabel(
            e.value,
            locale,
            optionCode: e.key,
            mavType: mavType,
          );
          return MapEntry(e.key, label);
        })
        .toList()
      ..sort((a, b) => a.key.compareTo(b.key));
  }

  List<MapEntry<int, String>> _rcOptionDoNothingFallback(
      BuildContext? context) {
    if (context == null || !context.mounted) {
      return [const MapEntry(0, 'Do Nothing')];
    }
    final contextLocale = Localizations.localeOf(context);
    if (contextLocale.languageCode == 'en') {
      return [const MapEntry(0, 'Do Nothing')];
    }
    final localizations = AppLocalizations.of(context)!;
    return [MapEntry(0, '${localizations.noAction} (Do Nothing)')];
  }

  /// 获取RC通道开关选项标签
  /// 优先从参数元数据服务获取（与全部参数表保持一致）
  /// 注意：这是一个同步方法，如果元数据未加载，可能返回默认值
  String _getRcChannelOptionLabel(int optionValue,
      {BuildContext? context, int? mavType}) {
    // 获取当前语言设置
    Locale? currentLocale;
    if (context != null) {
      final languageProvider =
          Provider.of<LanguageProvider>(context, listen: false);
      currentLocale = languageProvider.locale;
    }

    // 优先从参数元数据服务获取RC_OPTION的枚举值（与全部参数表保持一致）
    final metadataService = ParameterMetadataService.instance;

    // 注意：这是一个同步方法，如果元数据未加载，会返回默认值
    // 在异步方法中应该先调用ensureMetadataLoaded()

    // 获取英文枚举值（优先当前机型，再尝试固定翼/多旋翼/通用）
    String? englishText;
    final mavTypesToTry = <int?>[
      if (mavType != null && mavType > 0) mavType,
      1,
      2,
      null,
    ];
    for (final type in mavTypesToTry) {
      for (final paramName in const ['RC1_OPTION', 'RC5_OPTION']) {
        final metadataEn = metadataService.getParameterMetadata(paramName,
            mavType: type, locale: const Locale('en'));
        if (metadataEn?.enumValues != null &&
            metadataEn!.enumValues!.containsKey(optionValue)) {
          englishText = metadataEn.enumValues![optionValue]!;
          break;
        }
      }
      if (englishText != null) {
        break;
      }
    }

    // 元数据缺失时，尝试从翻译表反查（RC1_OPTION 为共享键）
    if (englishText == null && currentLocale != null) {
      final translatedOnly = metadataService.getRcOptionTranslationLabel(
          optionValue, currentLocale);
      if (translatedOnly != null) {
        return metadataService.formatRcOptionBilingualLabel(
          translatedOnly,
          currentLocale,
          optionCode: optionValue,
          mavType: mavType,
        );
      }
    }

    // 如果找不到英文文本，使用默认值
    if (englishText == null) {
      if (optionValue == 0) {
        if (context == null ||
            currentLocale == null ||
            currentLocale.languageCode == 'en') {
          return 'Do Nothing';
        } else {
          final loc = AppLocalizations.of(context)!;
          return '${loc.noAction} (Do Nothing)';
        }
      }
      if (context == null) return 'Unknown($optionValue)';
      final loc = AppLocalizations.of(context)!;
      return '${loc.unknown}($optionValue)';
    }

    // 如果语言是英文，只显示英文
    if (currentLocale == null || currentLocale.languageCode == 'en') {
      return englishText;
    }

    // 如果语言是中文，获取中文翻译并显示双语
    if (currentLocale.languageCode == 'zh') {
      String? chineseText;
      for (final type in mavTypesToTry) {
        for (final paramName in const ['RC1_OPTION', 'RC5_OPTION']) {
          final metadataZh = metadataService.getParameterMetadata(paramName,
              mavType: type, locale: currentLocale);
          if (metadataZh?.enumValues != null &&
              metadataZh!.enumValues!.containsKey(optionValue)) {
            chineseText = metadataZh.enumValues![optionValue]!;
            break;
          }
        }
        if (chineseText != null) {
          break;
        }
      }

      chineseText ??= metadataService.getRcOptionTranslationLabel(
          optionValue, currentLocale);

      // 如果有中文翻译且与英文不同，显示双语格式
      if (chineseText != null && chineseText != englishText) {
        return '$chineseText ($englishText)';
      }
    }

    // 如果没有中文翻译或与英文相同，只显示英文
    return englishText;
  }

  Widget _buildPx4RcMapPanel(
    BuildContext context,
    Map<String, dynamic> parameters,
    EdgeInsets cardPadding,
  ) {
    final loc = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    const mapParams = [
      'RC_MAP_ROLL',
      'RC_MAP_PITCH',
      'RC_MAP_THROTTLE',
      'RC_MAP_YAW',
      'RC_MAP_FLTMODE',
    ];

    return Container(
      padding: cardPadding,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(color: scheme.outlineVariant, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            AppText.ui('遥控器映射 (RC_MAP)'),
            style: TextStyle(
              color: scheme.onSurface,
              fontSize: AgcType.bodySmall,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            AppText.ui('PX4 使用 RC_MAP_* 将物理摇杆映射到飞行模式通道。'),
            style: TextStyle(color: scheme.onSurfaceVariant, fontSize: AgcType.micro),
          ),
          const SizedBox(height: 8),
          for (final name in mapParams)
            if (parameters.containsKey(name))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(name,
                          style: TextStyle(
                              color: scheme.onSurfaceVariant, fontSize: 11)),
                    ),
                    Text(
                      '${parameters[name]?.toInt() ?? '—'}',
                      style: TextStyle(color: scheme.onSurface, fontSize: 11),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}
