import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'dart:async';
import '../../providers/telemetry_provider.dart';
import '../../services/connection_service.dart';
import '../../services/fc_settings_param_manifest.dart';
import '../../firmware/px4/px4_param_manifest.dart';
import '../../firmware/apm/ap_param_unit_spec.dart';
import '../../protocol/mavlink_command_builder.dart';
import '../../services/connection_service.dart' show ProtocolType;
import '../../utils/custom_alert.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../../config/app_theme.dart';
import '../../widgets/flight_control/fc_settings_scroll_page.dart';
import '../../widgets/agc/agc.dart';
import '../../widgets/parameter_load_circular_indicator.dart';
import '../../widgets/flight_control/parameter_tile.dart';
import '../../models/screen_context.dart';
import '../../providers/ai_context_registry_provider.dart';
import '../../widgets/flight_control/fc_settings_ui.dart';
import '../../theme/agc_tokens.dart';
import '../../utils/app_text.dart';

/// PID设置状态数据（用于Selector优化性能）
class _PidSettingsSelectorState {
  final Map<String, double> pidParameters;
  final bool isLoading;
  final bool isConnected;
  final int mavType;

  /// 本地 `_localParameters` 在「刷新」等路径下的世代；用于打破 Selector 仅对比 provider 时误判无需重建的问题。
  final int localCacheGeneration;

  _PidSettingsSelectorState({
    required this.pidParameters,
    required this.isLoading,
    required this.isConnected,
    required this.mavType,
    required this.localCacheGeneration,
  });
}

/// PID设置Widget
class PidSettings extends StatefulWidget {
  final Future<bool> Function(String, double) setParameterSync;

  const PidSettings({
    super.key,
    required this.setParameterSync,
  });

  @override
  State<PidSettings> createState() => _PidSettingsState();
}

class _PidSettingsState extends State<PidSettings> {
  /// 在 initState 缓存：dispose 阶段 element 已停用，
  /// `context.read` 会抛「Looking up a deactivated widget's ancestor」，
  /// 被 catch 吞掉后 `unregister` 其实没执行，注册表会一直持有已销毁页面。
  AiContextRegistryProvider? _aiContextRegistry;

  int _pidTabIndex = 0;
  bool _lockPitchRoll = false;

  // 参数输入框控制器和焦点节点（防止输入时被刷新）
  final Map<String, TextEditingController> _parameterControllers = {};
  final Map<String, FocusNode> _parameterFocusNodes = {};
  // 缓存fallback参数的实际参数名（避免在build时切换参数名）
  final Map<String, String> _actualParamNameCache = {};

  // 标记是否已请求参数（避免重复请求）
  bool _hasRequestedParameters = false;

  // 本地参数缓存（用于提升性能，避免频繁的UI重建）
  Map<String, double> _localParameters = {};
  Map<String, double> _originalParameters = {}; // 保存原始参数，用于比较哪些参数被修改了
  bool _isLoadingLocalParameters = false;
  int? _localMavType;

  // 正在保存的参数集合（用于防止参数刷新覆盖刚保存的值）
  final Map<String, DateTime> _savingParameters = {}; // 参数名 -> 保存时间
  static const Duration _parameterSaveIgnoreDuration =
      Duration(seconds: 2); // 保存后2秒内忽略该参数的刷新

  /// 与 [TelemetryProvider.requestParametersByNames] 错发间隔一致（见 quick_settings）
  static const int _paramRequestStaggerMs = 25;
  static const int _paramRefreshExtraMarginMs = 500;
  static const int _paramRefreshPollReserveMs = 400;

  // 待保存的 PID 参数（用户编辑后未点击保存，不写入飞控）
  final Map<String, double> _pendingPidParameters = {};
  bool _isSavingPidParameters = false;

  /// 点「刷新」从飞控写回 `_localParameters` 后递增，强制 Selector/输入框与本地缓存对齐。
  int _pidLocalCacheGeneration = 0;

  /// 按名刷新参数进行中（遮罩 + 进度，避免用户误以为卡死）
  bool _pidNamedRefreshBusy = false;
  int _pidNamedRefreshTotal = 0;
  int _pidNamedRefreshReceived = 0;

  TelemetryProvider? _telemetryProviderForPidLoad;

  String _t({required String zh, required String en}) =>
      AppText.pick(context, zh: zh, en: en);

  @override
  void initState() {
    super.initState();
    // 该页在部分宿主（如固件页单独复用）里没有注册表，取不到就跳过——
    // 与之前 dispose 里的 try/catch 行为一致，但不影响正常宿主里的注销。
    try {
      _aiContextRegistry = context.read<AiContextRegistryProvider>();
    } catch (_) {}
    // 加载参数到本地缓存
    _loadParametersToLocalCache();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        context.read<AiContextRegistryProvider>().register(
              ownerToken: this,
              builder: _buildAiScreenContext,
            );
      } catch (e) {
        debugPrint('⚠️ [PID设置] 注册 AiContextRegistryProvider 失败: $e');
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    if (!identical(_telemetryProviderForPidLoad, provider)) {
      _telemetryProviderForPidLoad
          ?.removeListener(_onTelemetryProviderForPidLoad);
      _telemetryProviderForPidLoad = provider;
      provider.addListener(_onTelemetryProviderForPidLoad);
    }
    // 当依赖变化时（如切换到PID界面），重新加载参数到本地缓存
    _loadParametersToLocalCache();
  }

  void _onTelemetryProviderForPidLoad() {
    if (!mounted) return;
    final provider = _telemetryProviderForPidLoad;
    if (provider == null) return;
    if (_isLoadingLocalParameters && !provider.isFcParamsLoadingForUi) {
      _loadParametersToLocalCache();
    }
  }

  /// 加载参数到本地缓存（一次性加载，避免频繁的UI重建）
  void _loadParametersToLocalCache() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;

      final loadStartTime = DateTime.now();
      debugPrint(
          '⏱️ [PID设置] 开始加载参数到本地缓存: ${loadStartTime.millisecondsSinceEpoch}');

      final provider = Provider.of<TelemetryProvider>(context, listen: false);

      // 如果正在加载参数（全量或子页按名），且尚无可用缓存，才阻塞本地拷贝
      if (provider.isFcParamsLoadingForUi &&
          !provider.dtuFullParameterCacheReady &&
          provider.parameters.length < 10) {
        setState(() {
          _isLoadingLocalParameters = true;
        });
        return;
      }

      // 如果参数为空或很少，请求参数列表
      if (provider.isConnected && !_hasRequestedParameters) {
        if (provider.parameters.isEmpty || provider.parameters.length < 10) {
          debugPrint('📋 [PID设置] 参数为空或很少，请求参数...');
          if (ConnectionService().currentType == ConnectionType.dtuCloud) {
            provider.requestFcScreenParameters(
              FcSettingsScreenId.pid,
              mavType: provider.telemetryData.mavType,
            );
          } else {
            provider.requestParameterList();
          }
          _hasRequestedParameters = true;
          setState(() {
            _isLoadingLocalParameters = true;
          });
          return;
        }
      }

      // 如果参数已加载，更新本地缓存
      if (provider.parameters.isNotEmpty) {
        final paramCount = provider.parameters.length;
        final copyStartTime = DateTime.now();

        final ap = provider.telemetryData.autopilotType;
        final mavType = provider.telemetryData.mavType;
        Map<String, double> loaded;
        if (ap == MavlinkCommandBuilder.MAV_AUTOPILOT_PX4) {
          loaded = {};
          for (final entry in provider.parameters.entries) {
            if (_isPidRelatedParameter(entry.key.toString())) {
              loaded[entry.key] = entry.value.toDouble();
            }
          }
          for (final name
              in Px4ParamManifest.forScreen(FcSettingsScreenId.pid, mavType)) {
            if (provider.parameters.containsKey(name)) {
              loaded[name] = provider.parameters[name]!.toDouble();
            }
          }
        } else {
          loaded = Map<String, double>.from(provider.parameters
              .map((key, value) => MapEntry(key, value.toDouble())));
        }

        setState(() {
          _localParameters = loaded;
          _originalParameters = Map<String, double>.from(_localParameters);
          _localMavType = mavType;
          _isLoadingLocalParameters = false;
        });

        final copyEndTime = DateTime.now();
        final copyDuration = copyEndTime.difference(copyStartTime);
        final loadEndTime = DateTime.now();
        final loadDuration = loadEndTime.difference(loadStartTime);
        debugPrint(
            '⏱️ [PID设置] 已加载 $paramCount 个参数到本地缓存，复制耗时: ${copyDuration.inMilliseconds}ms，总耗时: ${loadDuration.inMilliseconds}ms');
      }
    });
  }

  @override
  void dispose() {
    _telemetryProviderForPidLoad
        ?.removeListener(_onTelemetryProviderForPidLoad);
    _aiContextRegistry?.unregister(this);
    // 清理参数控制器和焦点节点
    for (final controller in _parameterControllers.values) {
      controller.dispose();
    }
    _parameterControllers.clear();
    for (final focusNode in _parameterFocusNodes.values) {
      focusNode.dispose();
    }
    _parameterFocusNodes.clear();
    // 清理参数名缓存
    _actualParamNameCache.clear();
    super.dispose();
  }

  ScreenContext? _buildAiScreenContext() {
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final Map<String, double> source = Map.from(_localParameters);
    for (final e in _pendingPidParameters.entries) {
      source[e.key] = e.value;
    }
    if (source.isEmpty) {
      for (final entry in provider.parameters.entries) {
        if (_isPidRelatedParameter(entry.key.toString()) &&
            entry.value != null &&
            entry.value is num) {
          source[entry.key.toString()] = (entry.value as num).toDouble();
        }
      }
    } else {
      source.removeWhere((key, _) => !_isPidRelatedParameter(key));
    }
    if (source.isEmpty) return null;
    return ScreenContext(
      type: ScreenType.flightControlPID,
      name: AppText.ui('飞控设置 - PID设置'),
      description: AppText.ui('基础 PID 与垂起（VTOL）PID 相关参数'),
      relatedParameters: source,
    );
  }

  /// 检查参数名是否是PID相关参数
  bool _isPidRelatedParameter(String paramName) {
    // PID相关参数前缀
    final pidPrefixes = [
      'ATC_', 'Q_', 'RATE_', 'ANGLE_', 'RLL_', 'PTCH_', 'YAW_',
      'THR_', 'LOITER_', 'VEL_', 'PSC_', 'ACCEL_', 'RLL2SRV_',
      'PTCH2SRV_', 'YAW2SRV_', 'Q_ENABLE',
      // 固定翼 PID 页：L1 / TECS / 混控 / 空速 / 滤波等（原列表未覆盖会导致按名刷新不同步）
      'TECS_', 'NAVL1_', 'KFF_', 'TRIM_', 'ROLL_', 'ARSPD_', 'INS_',
      'WPNAV_', 'AUTOTUNE_', 'TUNE_', 'LOIT_',
      // PX4
      'MC_', 'FW_', 'EKF2_', 'MPC_', 'NPFG_',
    ];
    return pidPrefixes.any((prefix) => paramName.startsWith(prefix));
  }

  /// 从飞控刷新当前界面用到的 PID 参数（仅请求 PID 相关参数，不拉全量，与 MP 逻辑一致）
  /// 策略与 quick_settings 垂起/固定翼刷新一致：清 pending、失效缓存、按名请求、最小等待+轮询、二次同步。
  Future<void> _refreshPidParametersFromFc() async {
    if (!mounted) return;
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    if (!provider.isConnected) {
      CustomAlert.showError(
          context, AppLocalizations.of(context)!.notConnectedCannotRefresh,
          duration: const Duration(seconds: 2));
      return;
    }
    if (provider.isCrsfProtocol) {
      CustomAlert.showError(context,
          'Current protocol does not support name-based parameter refresh',
          duration: const Duration(seconds: 2));
      return;
    }
    final manifestNames = _pidPageParamNames(provider);
    final localPidKeys = _localParameters.keys.where(_isPidRelatedParameter);
    // 刷新集 = 本页 manifest（页面实际渲染的参数，强制重读）+ 缓存里缺失的 PID 键（补缺）。
    // 不再把缓存中 400~600 个 PID 前缀键全部失效重读：BLE 按名请求要发 60s 以上，
    // 而这些键本页并不显示，刚才也已随全量拉参取到过。
    final pidParamNames = <String>{...manifestNames, ...localPidKeys}.toList()
      ..sort();
    if (pidParamNames.isEmpty) {
      if (ConnectionService().currentType == ConnectionType.dtuCloud) {
        provider.requestFcScreenParameters(
          FcSettingsScreenId.pid,
          mavType: provider.telemetryData.mavType,
        );
      } else {
        provider.requestParameterList();
      }
      return;
    }
    // 进度与「未回包」统计只针对刷新前确实存在的参数：
    // manifest 里可能留有本固件已删除的旧参数名（如 4.7 去掉的 RLL2SRV_*），
    // 它们永远不会回包，计入进度会让进度条停在 8x% 并误报未回包。
    final existingBefore = provider.parameters.keys.toSet();
    final waitNames =
        pidParamNames.where(existingBefore.contains).toList();
    final progressNames = waitNames.isEmpty ? pidParamNames : waitNames;

    setState(() {
      _pidNamedRefreshBusy = true;
      _pidNamedRefreshTotal = progressNames.length;
      _pidNamedRefreshReceived = 0;
    });

    void tickProgress() =>
        _reportPidNamedRefreshProgress(provider, progressNames);

    // 按当前链路节奏估算等待上限（BLE 分批发送远慢于原来的 25ms/个假设）
    final pacing = provider.fcParamByNamePacing;
    int waitMsFor(int count) =>
        (provider.estimateByNameRequestMs(count) + 8000).clamp(8000, 180000);

    var unreceived = 0;
    try {
      _pendingPidParameters.clear();
      // 只失效本页 manifest 的参数（强制从飞控重读），其余缓存键保留，
      // 避免刷新时把页面读成一片空白。
      provider.invalidateParametersByNames(
        manifestNames.isEmpty ? pidParamNames : manifestNames,
      );
      provider.requestParametersByNames(pidParamNames);
      tickProgress();
      await _waitForParamsOrTimeout(
        provider,
        progressNames,
        maxWaitMs: waitMsFor(progressNames.length),
        staggerMsPerParam: pacing.staggerMs,
        extraMarginMs: 1500,
        onProgress: tickProgress,
      );
      if (!mounted) return;
      _syncLocalPidFromProvider(provider, pidParamNames);
      await Future.delayed(const Duration(milliseconds: 150));
      if (!mounted) return;
      _syncLocalPidFromProvider(provider, pidParamNames);

      // 首轮未回包的名字再补发一轮（BLE 丢包常见），仍缺的只提示、不阻塞页面。
      final missing = progressNames
          .where((name) => !provider.parameters.containsKey(name))
          .toList();
      if (missing.isNotEmpty && provider.isConnected) {
        provider.requestParametersByNames(missing);
        await _waitForParamsOrTimeout(
          provider,
          missing,
          maxWaitMs: waitMsFor(missing.length),
          staggerMsPerParam: pacing.staggerMs,
          extraMarginMs: 1500,
          onProgress: tickProgress,
        );
        if (!mounted) return;
        _syncLocalPidFromProvider(provider, pidParamNames);
      }
      _pidLocalCacheGeneration++;
      unreceived = progressNames
          .where((name) => !provider.parameters.containsKey(name))
          .length;
    } finally {
      if (mounted) {
        setState(() {
          _pidNamedRefreshBusy = false;
          _pidNamedRefreshTotal = 0;
          _pidNamedRefreshReceived = 0;
        });
      }
    }
    if (unreceived > 0 && mounted) {
      CustomAlert.showWarning(
        context,
        '$unreceived ${AppText.tr('个参数未回包，可再点一次刷新', 'parameters did not return, tap Refresh again')}',
        duration: const Duration(seconds: 3),
      );
    }
  }

  /// 本页（PID）在 manifest 中声明的参数名，用于本地快照为空时按名补拉。
  List<String> _pidPageParamNames(TelemetryProvider provider) {
    final mavType = provider.telemetryData.mavType;
    if (provider.telemetryData.autopilotType ==
        MavlinkCommandBuilder.MAV_AUTOPILOT_PX4) {
      return Px4ParamManifest.forScreen(FcSettingsScreenId.pid, mavType);
    }
    return FcSettingsParamManifest.forScreen(FcSettingsScreenId.pid, mavType);
  }

  void _reportPidNamedRefreshProgress(
      TelemetryProvider provider, List<String> paramNames) {
    if (!mounted || !_pidNamedRefreshBusy) return;
    final received =
        paramNames.where((k) => provider.parameters.containsKey(k)).length;
    if (received != _pidNamedRefreshReceived) {
      setState(() => _pidNamedRefreshReceived = received);
    }
  }

  void _syncLocalPidFromProvider(
      TelemetryProvider provider, List<String> pidParamNames) {
    for (final name in pidParamNames) {
      if (_pendingPidParameters.containsKey(name)) continue;
      final v = provider.parameters[name];
      if (v != null) {
        final value = v.toDouble();
        _localParameters[name] = value;
        _originalParameters[name] = value;
      }
    }
  }

  /// 先等错发完毕再轮询至键齐全或超时（与 quick_settings._waitForParamsOrTimeout 一致）
  Future<void> _waitForParamsOrTimeout(
    TelemetryProvider provider,
    List<String> paramNames, {
    int maxWaitMs = 2000,
    int staggerMsPerParam = _paramRequestStaggerMs,
    int extraMarginMs = _paramRefreshExtraMarginMs,
    void Function()? onProgress,
  }) async {
    if (paramNames.isEmpty) return;
    final start = DateTime.now();
    final deadline = start.add(Duration(milliseconds: maxWaitMs));
    final idealMin = paramNames.length * staggerMsPerParam + extraMarginMs;
    final cap = maxWaitMs - _paramRefreshPollReserveMs;
    final minWaitMs = idealMin <= cap ? idealMin : (cap > 0 ? cap : 0);
    await Future.delayed(Duration(milliseconds: minWaitMs));
    if (!mounted) return;
    onProgress?.call();

    const stepMs = 100;
    while (DateTime.now().isBefore(deadline)) {
      final params = provider.parameters;
      final missing = paramNames.where((n) => !params.containsKey(n)).toList();
      if (missing.isEmpty) {
        onProgress?.call();
        return;
      }
      onProgress?.call();
      await Future.delayed(const Duration(milliseconds: stepMs));
      if (!mounted) return;
    }
  }

  /// 将待保存的 PID 参数批量写入飞控（仅在手点“保存”时调用）
  Future<void> _savePendingPidParameters() async {
    if (_pendingPidParameters.isEmpty || _isSavingPidParameters || !mounted)
      return;
    setState(() => _isSavingPidParameters = true);
    final toSave = Map<String, double>.from(_pendingPidParameters);
    int successCount = 0;
    int failCount = 0;
    for (final entry in toSave.entries) {
      final paramName = entry.key;
      final value = entry.value;
      try {
        final success = await widget.setParameterSync(paramName, value);
        if (!mounted) break;
        if (success) {
          _savingParameters[paramName] = DateTime.now();
          _localParameters[paramName] = value;
          _originalParameters[paramName] = value;
          successCount++;
          await Future.delayed(const Duration(milliseconds: 150));
        } else {
          failCount++;
        }
      } catch (_) {
        if (mounted) failCount++;
      }
    }
    if (mounted) {
      for (final key in toSave.keys) {
        _pendingPidParameters.remove(key);
      }
      setState(() => _isSavingPidParameters = false);
      final localizations = AppLocalizations.of(context)!;
      if (failCount > 0 && successCount == 0) {
        CustomAlert.showError(
            context, localizations.parameterSetFailed(toSave.keys.first),
            duration: const Duration(seconds: 2));
      } else if (failCount > 0) {
        CustomAlert.showError(context,
            '${localizations.parameterSetFailed(toSave.keys.first)} ($failCount)',
            duration: const Duration(seconds: 2));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // 优化：使用Selector只监听PID相关参数变化，并降低刷新频率
    return Selector<TelemetryProvider, _PidSettingsSelectorState>(
      selector: (context, provider) {
        // 只选择PID相关参数和必要的状态
        final allParameters = provider.parameters;
        final pidParameters = <String, double>{};

        for (final entry in allParameters.entries) {
          if (_isPidRelatedParameter(entry.key)) {
            pidParameters[entry.key] = entry.value.toDouble();
          }
        }

        return _PidSettingsSelectorState(
          pidParameters: pidParameters,
          isLoading: provider.isLoadingParameters,
          isConnected: provider.isConnected,
          mavType: provider.telemetryData.mavType,
          localCacheGeneration: _pidLocalCacheGeneration,
        );
      },
      shouldRebuild: (prev, next) {
        if (prev.localCacheGeneration != next.localCacheGeneration) return true;
        // 检查PID参数是否变化
        if (prev.isLoading != next.isLoading) return true;
        if (prev.isConnected != next.isConnected) return true;
        if (prev.mavType != next.mavType) return true;
        if (prev.pidParameters.length != next.pidParameters.length) return true;

        // 检查PID参数值是否变化（使用阈值避免微小变化）
        for (final entry in next.pidParameters.entries) {
          final paramName = entry.key;
          final nextValue = entry.value;
          final prevValue = prev.pidParameters[paramName];

          if (prevValue == null || (prevValue - nextValue).abs() > 0.0001) {
            return true;
          }
        }

        return false;
      },
      builder: (context, state, child) {
        // 不再实时从 provider 合并 PID 参数到 _localParameters（与 MP 一致：仅点“刷新”时从飞控拉取当前界面用到的参数）
        // 更新mavType（如果需要）
        if (state.mavType != _localMavType) {
          _localMavType = state.mavType;
        }

        final providerForCheck =
            Provider.of<TelemetryProvider>(context, listen: false);
        final isPx4 = providerForCheck.telemetryData.autopilotType ==
            MavlinkCommandBuilder.MAV_AUTOPILOT_PX4;
        if (isPx4) {
          return _buildPx4PidSettings();
        }

        // 使用本地缓存，刷新由“刷新”按钮触发
        final qEnable = _localParameters['Q_ENABLE']?.toInt() ?? 0;
        final hasQEnable = qEnable == 1;

        const int mavTypeFixedWing = 1;
        final bool isFixedWing = _localMavType == mavTypeFixedWing;

        final tabCount = isFixedWing ? (hasQEnable ? 2 : 1) : 2;
        final ColorScheme glass = Theme.of(context).colorScheme;

        return DefaultTabController(
          length: tabCount,
          initialIndex: _pidTabIndex.clamp(0, tabCount - 1),
          child: SizedBox.expand(
            child: Column(
              mainAxisSize: MainAxisSize.max,
              children: [
                Container(
                  decoration:
                      AgcSurface.inputCard(context, radius: AgcRadius.sm),
                  child: SizedBox(
                    height: 40,
                    child: TabBar(
                      isScrollable: false,
                      tabAlignment: TabAlignment.fill,
                      dividerColor: Colors.transparent,
                      indicatorColor: AgcStatus.info,
                      labelColor: glass.onSurface,
                      unselectedLabelColor: glass.onSurfaceVariant,
                      labelStyle: const TextStyle(
                        fontSize: AgcType.bodySmall,
                        fontWeight: FontWeight.w500,
                      ),
                      unselectedLabelStyle: const TextStyle(
                        fontSize: AgcType.bodySmall,
                      ),
                      labelPadding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 4),
                      onTap: (index) {
                        setState(() {
                          _pidTabIndex = index;
                        });
                      },
                      tabs: [
                        Tab(
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.tune, size: 16),
                              const SizedBox(width: 6),
                              Builder(
                                builder: (context) {
                                  final localizations =
                                      AppLocalizations.of(context)!;
                                  return Text(isFixedWing
                                      ? localizations.basicPid
                                      : localizations.basicTuning);
                                },
                              ),
                            ],
                          ),
                        ),
                        if (tabCount > 1)
                          Tab(
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.flight_takeoff, size: 16),
                                const SizedBox(width: 6),
                                Builder(
                                  builder: (context) {
                                    final localizations =
                                        AppLocalizations.of(context)!;
                                    return Text(isFixedWing
                                        ? localizations.quadplanePid
                                        : localizations.extendedTuning);
                                  },
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      TabBarView(
                        physics: _pidNamedRefreshBusy
                            ? const NeverScrollableScrollPhysics()
                            : null,
                        children: [
                          _buildBasicPidSettings(),
                          if (tabCount > 1) _buildQuadplanePidSettings(),
                        ],
                      ),
                      _buildPidNamedRefreshOverlay(context),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// 按名刷新参数时的半透明遮罩 + 环形/条形进度（参数多时等待时间长，避免误以为假死）
  Widget _buildPidNamedRefreshOverlay(BuildContext context) {
    if (!_pidNamedRefreshBusy) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final ColorScheme glass = Theme.of(context).colorScheme;
    final isLight = theme.brightness == Brightness.light;
    final total = _pidNamedRefreshTotal;
    final received = _pidNamedRefreshReceived;
    final progress = total > 0 ? (received / total).clamp(0.0, 1.0) : 0.0;
    // 浅色下毛玻璃 controlBackground 过透，叠在黑遮罩上会像「深色弹窗」；改用实底 surface + 浅遮罩
    final scrimColor = isLight
        ? Colors.black.withValues(alpha: 0.18)
        : Colors.black.withValues(alpha: 0.38);
    final titleColor = isLight ? scheme.onSurface : glass.onSurface;
    final bodyColor =
        isLight ? scheme.onSurfaceVariant : glass.onSurfaceVariant;
    final borderColor = isLight
        ? scheme.outlineVariant.withValues(alpha: 0.65)
        : glass.outlineVariant.withValues(alpha: 0.35);
    final trackColor = isLight
        ? scheme.surfaceContainerHighest.withValues(alpha: 0.8)
        : glass.outlineVariant.withValues(alpha: 0.25);
    final progressBody = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 42,
          height: 42,
          child: CircularProgressIndicator(
            strokeWidth: 3.2,
            color: scheme.primary,
          ),
        ),
        const SizedBox(height: 18),
        Text(
          l10n.refreshingParameters,
          style: TextStyle(
            color: titleColor,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        Text(
          l10n.pidNamedRefreshSubtitle,
          style: TextStyle(
            color: bodyColor,
            fontSize: AgcType.bodySmall,
            height: 1.4,
          ),
          textAlign: TextAlign.center,
        ),
        if (total > 0) ...[
          const SizedBox(height: 18),
          ClipRRect(
            borderRadius: BorderRadius.circular(AgcRadius.xs),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 6,
              backgroundColor: trackColor,
              color: scheme.primary,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            l10n.pidNamedRefreshProgress(received, total),
            style: TextStyle(
              color: bodyColor,
              fontSize: 13,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ],
    );
    return Positioned.fill(
      child: AbsorbPointer(
        child: Material(
          color: scrimColor,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: isLight
                  ? Card(
                      elevation: 3,
                      shadowColor: Colors.black26,
                      color: scheme.surface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AgcRadius.md),
                        side: BorderSide(color: borderColor),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 22, vertical: 22),
                        child: progressBody,
                      ),
                    )
                  : AgcFlatMissionPanel(
                      borderRadius: AgcRadius.md,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 22, vertical: 22),
                      child: progressBody,
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBasicPidSettings() {
    // 使用本地缓存，避免频繁的UI重建；本地快照为空但 provider 已有参数时兜底直读，
    // 避免「飞控明明有参数、页面却整页显示加载中/0%」。
    final provider = Provider.of<TelemetryProvider>(context);
    final Map<String, dynamic> parameters = _localParameters.isNotEmpty
        ? _localParameters
        : Map<String, dynamic>.from(provider.parameters);
    // 只有本地一个可用参数都没有时才整页遮罩。BLE 的「子页按名补参」是增量补缺
    // （isLoadingFcScreenParameters 最长挂 45s），不能拿它挡住已经拿到的缓存。
    final isLoading = parameters.isEmpty &&
        (_isLoadingLocalParameters || provider.isFcParamsLoadingForUi);
    const int mavTypeFixedWing = 1;
    final bool isFixedWing = _localMavType == mavTypeFixedWing;

    // 如果参数为空或正在加载，显示加载提示
    if (parameters.isEmpty || isLoading) {
      return fcSettingsLazyScroll(
        padding: const EdgeInsets.all(16),
        sections: [
          Builder(
            builder: (context) {
              final localizations = AppLocalizations.of(context)!;
              final ColorScheme glass = Theme.of(context).colorScheme;
              final provider =
                  Provider.of<TelemetryProvider>(context, listen: false);
              return Row(
                children: [
                  Text(
                    isFixedWing
                        ? localizations.fixedWingPidSettings
                        : localizations.basicTuning,
                    style: TextStyle(
                      color: glass.onSurface,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: provider.isConnected && !_pidNamedRefreshBusy
                        ? () async {
                            await _refreshPidParametersFromFc();
                          }
                        : null,
                    child: Text(localizations.refresh),
                  ),
                  TextButton(onPressed: null, child: Text(localizations.save)),
                ],
              );
            },
          ),
          const SizedBox(height: 32),
          Center(
            child: FlightControlParameterLoadingColumn(
              loadingMessage:
                  AppLocalizations.of(context)!.refreshingParameters,
              message: AppLocalizations.of(context)!
                  .noConnectionCannotLoadParameters,
              messageColor: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      );
    }

    // 显示参数加载状态和刷新按钮
    final parameterCount = parameters.length;

    return RepaintBoundary(
      child: Builder(
        builder: (context) {
          final isSmallScreen = MediaQuery.sizeOf(context).width < 480;
          final isNarrowScreen = FcSettingsUi.isLayoutNarrow(context);

          return fcSettingsLazyScroll(
            padding:
                EdgeInsets.all(isNarrowScreen ? (isSmallScreen ? 20 : 18) : 16),
            sections: [
              Builder(
                builder: (context) {
                  final localizations = AppLocalizations.of(context)!;
                  final ColorScheme glass = Theme.of(context).colorScheme;
                  final provider =
                      Provider.of<TelemetryProvider>(context, listen: false);
                  return Row(
                    children: [
                      Text(
                        isFixedWing
                            ? localizations.fixedWingPidSettings
                            : localizations.basicTuning,
                        style: TextStyle(
                          color: glass.onSurface,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const Spacer(),
                      TextButton(
                        onPressed: provider.isConnected && !_pidNamedRefreshBusy
                            ? () async {
                                await _refreshPidParametersFromFc();
                              }
                            : null,
                        child: Text(localizations.refresh),
                      ),
                      TextButton(
                        onPressed: (_pendingPidParameters.isEmpty ||
                                _isSavingPidParameters ||
                                _pidNamedRefreshBusy)
                            ? null
                            : () async {
                                await _savePendingPidParameters();
                              },
                        child: Text(
                          _isSavingPidParameters
                              ? localizations.inavAdvTuningSaveBusy
                              : localizations.save,
                        ),
                      ),
                    ],
                  );
                },
              ),
              if (!isFixedWing) ...[
                const SizedBox(height: 8),
                Text(
                  AppLocalizations.of(context)!.debugSettingsDescription,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: AgcType.bodySmall,
                  ),
                ),
              ],
              SizedBox(height: isNarrowScreen ? (isSmallScreen ? 24 : 20) : 16),
              if (isFixedWing) ...[
                // 4.7+ 时间常数 / 角速率；4.5～4.6 仍为 P/I/D（可同时存在）
                if (_planeShowsModernAttitude(parameters)) ...[
                  _buildResponsivePidRow(
                    context: context,
                    children: [
                      _buildPlaneAttitudeSection(
                        title: _t(
                          zh: AppText.ui('横滚姿态（4.7+）'),
                          en: 'Roll attitude (4.7+)',
                        ),
                        icon: Icons.screen_rotation,
                        fields: [
                          (
                            label: _t(zh: '时间常数', en: 'TCONST'),
                            param: 'RLL2SRV_TCONST',
                          ),
                          (
                            label: _t(zh: '最大角速率', en: 'RMAX'),
                            param: 'RLL2SRV_RMAX',
                          ),
                          (
                            label: _t(zh: '最大角加速度', en: 'ACCEL'),
                            param: 'RLL2SRV_ACCEL',
                          ),
                        ],
                        parameters: parameters,
                      ),
                      _buildPlaneAttitudeSection(
                        title: _t(
                          zh: AppText.ui('俯仰姿态（4.7+）'),
                          en: 'Pitch attitude (4.7+)',
                        ),
                        icon: Icons.swap_vert,
                        fields: [
                          (
                            label: _t(zh: '时间常数', en: 'TCONST'),
                            param: 'PTCH2SRV_TCONST',
                          ),
                          (
                            label: _t(zh: '抬头速率', en: 'RMAX up'),
                            param: 'PTCH2SRV_RMAX_UP',
                          ),
                          (
                            label: _t(zh: '低头速率', en: 'RMAX dn'),
                            param: 'PTCH2SRV_RMAX_DN',
                          ),
                          (
                            label: _t(zh: '最大角加速度', en: 'ACCEL'),
                            param: 'PTCH2SRV_ACCEL',
                          ),
                        ],
                        parameters: parameters,
                      ),
                      _buildServoYawSection(
                        title: AppLocalizations.of(context)!.servoYaw,
                        yawToRollParam: 'YAW2SRV_RLL',
                        intParam: 'YAW2SRV_INT',
                        dampParam: 'YAW2SRV_DAMP',
                        intMaxParam: 'YAW2SRV_IMAX',
                        parameters: parameters,
                      ),
                    ],
                    spacing: isNarrowScreen ? (isSmallScreen ? 20 : 16) : 12,
                  ),
                  SizedBox(
                      height: isNarrowScreen ? (isSmallScreen ? 24 : 20) : 16),
                ],
                if (_planeShowsLegacyServoPid(parameters)) ...[
                  _buildResponsivePidRow(
                    context: context,
                    children: [
                      _buildServoPidSectionWithFallback(
                        title: AppLocalizations.of(context)!.servoRollPid,
                        pParam: 'RLL2SRV_P',
                        pFallback: ['RLL_RATE_P'],
                        iParam: 'RLL2SRV_I',
                        iFallback: ['RLL_RATE_I'],
                        dParam: 'RLL2SRV_D',
                        dFallback: ['RLL_RATE_D'],
                        intMaxParam: 'RLL2SRV_IMAX',
                        intMaxFallback: ['RLL_RATE_IMAX'],
                        parameters: parameters,
                      ),
                      _buildServoPidSectionWithFallback(
                        title: AppLocalizations.of(context)!.servoPitchPid,
                        pParam: 'PTCH2SRV_P',
                        pFallback: ['PTCH_RATE_P'],
                        iParam: 'PTCH2SRV_I',
                        iFallback: ['PTCH_RATE_I'],
                        dParam: 'PTCH2SRV_D',
                        dFallback: ['PTCH_RATE_D'],
                        intMaxParam: 'PTCH2SRV_IMAX',
                        intMaxFallback: ['PTCH_RATE_IMAX'],
                        parameters: parameters,
                      ),
                      if (!_planeShowsModernAttitude(parameters))
                        _buildServoYawSection(
                          title: AppLocalizations.of(context)!.servoYaw,
                          yawToRollParam: 'YAW2SRV_RLL',
                          intParam: 'YAW2SRV_INT',
                          dampParam: 'YAW2SRV_DAMP',
                          intMaxParam: 'YAW2SRV_IMAX',
                          parameters: parameters,
                        ),
                    ],
                    spacing: isNarrowScreen ? (isSmallScreen ? 20 : 16) : 12,
                  ),
                  SizedBox(
                      height: isNarrowScreen ? (isSmallScreen ? 24 : 20) : 16),
                ],
                // 第二行：L1控制、TECS、其它混合
                _buildResponsivePidRow(
                  context: context,
                  children: [
                    _buildL1ControlSection(parameters),
                    _buildTecsSection(parameters),
                    _buildOtherMixSection(parameters),
                  ],
                  spacing: isNarrowScreen ? (isSmallScreen ? 20 : 16) : 12,
                ),
                SizedBox(
                    height: isNarrowScreen ? (isSmallScreen ? 24 : 20) : 16),
                // 第三行：油门、导航角度、空速
                _buildResponsivePidRow(
                  context: context,
                  children: [
                    _buildThrottleSection(parameters),
                    _buildNavigationAngleSection(parameters),
                    _buildAirspeedSection(parameters),
                  ],
                  spacing: isNarrowScreen ? (isSmallScreen ? 20 : 16) : 12,
                ),
              ] else ...[
                // 多旋翼模式：显示QGC风格的基本调参界面
                // 基本调整：5个滑块
                _buildBasicTuningSliders(parameters),
                const SizedBox(height: 24),
                // 自动调参和飞行中调参
                _buildResponsiveRow(
                  context: context,
                  children: [
                    _buildAutoTuningSection(parameters),
                    _buildInFlightTuningSection(parameters),
                  ],
                  spacing: 16,
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  // 格式化PID参数值：根据参数类型和值自动确定小数位数
  // MP的MavlinkNumericUpDown会根据Increment和实际值的小数位数自动确定显示精度
  // 参考MP源码第103-106行：如果实际值的小数位数更多，会使用实际值的小数位数
  String _formatPidParameterValue(double value, {String? paramName}) {
    // 如果是整数，直接显示整数
    if (value == value.roundToDouble()) {
      return value.toInt().toString();
    }

    // 对于所有参数，根据实际值的小数位数自动确定显示精度（最多5位，与MP保持一致）
    // MP会根据实际值的小数位数显示，而不是固定的小数位数
    String valueStr = value.toString();
    if (valueStr.contains('.')) {
      String decimalPart = valueStr.split('.')[1];
      // 去除尾部的0，但至少保留1位小数
      decimalPart = decimalPart.replaceAll(RegExp(r'0+$'), '');
      if (decimalPart.isEmpty) {
        return value.toInt().toString();
      }
      // 最多显示5位小数（MP的默认行为）
      int decimalPlaces = decimalPart.length.clamp(1, 5);
      return value.toStringAsFixed(decimalPlaces);
    }
    return value.toInt().toString();
  }

  String _displayPidLabel(String label) {
    switch (label) {
      case 'P':
        return _t(zh: '比例 (P)', en: 'P');
      case 'I':
        return _t(zh: '积分 (I)', en: 'I');
      case 'D':
        return _t(zh: '微分 (D)', en: 'D');
      default:
        return label;
    }
  }

  /// 构建PID输入框（支持fallback参数）
  Widget _buildPidInputFieldWithFallback({
    required String label,
    required String primaryParam,
    required List<String> fallbackParams,
    required Map<String, dynamic> parameters,
    required double defaultValue,
  }) {
    // 使用缓存键来标识这个参数组
    final cacheKey = '$primaryParam:${fallbackParams.join(",")}';

    // 查找实际存在的参数名称（优先使用缓存）
    String? actualParamName;

    // 如果缓存中存在且参数仍然存在，使用缓存的参数名
    if (_actualParamNameCache.containsKey(cacheKey)) {
      final cachedName = _actualParamNameCache[cacheKey]!;
      if (parameters.containsKey(cachedName)) {
        actualParamName = cachedName;
      } else {
        // 缓存的参数名已不存在，清除缓存并重新查找
        _actualParamNameCache.remove(cacheKey);
      }
    }

    // 如果缓存中没有或缓存失效，重新查找
    if (actualParamName == null) {
      if (parameters.containsKey(primaryParam)) {
        actualParamName = primaryParam;
      } else {
        for (final fallback in fallbackParams) {
          if (fallback.isNotEmpty && parameters.containsKey(fallback)) {
            actualParamName = fallback;
            break;
          }
        }
      }

      // 缓存找到的参数名
      if (actualParamName != null) {
        _actualParamNameCache[cacheKey] = actualParamName;
      }
    }

    // 参考MP源码：如果所有参数都不存在，不显示该参数
    // MP源码：if (!MainV2.comPort.MAV.param.ContainsKey(item.paramname)) return;
    if (actualParamName == null) {
      return const SizedBox.shrink();
    }

    // 使用找到的参数名构建输入框
    return _buildPidInputField(
      label: label,
      paramName: actualParamName,
      parameters: parameters,
    );
  }

  /// 构建精致的section容器装饰
  BoxDecoration _buildRefinedSectionDecoration({bool isNarrowScreen = false}) =>
      FcSettingsUi.sectionDecoration(context);

  /// 构建section标题（带图标容器）
  Widget _buildSectionTitle({
    required String title,
    IconData? icon,
    bool isNarrowScreen = false,
    Color? accentColor,
  }) {
    return FcSettingsSectionTitle(
      title: title,
      icon: icon,
      accentColor: accentColor,
      compact: isNarrowScreen,
      showTitle: true,
    );
  }

  /// 响应式布局：根据屏幕宽度选择Row或Column
  Widget _buildResponsiveRow({
    required List<Widget> children,
    double breakpoint = 600,
    double spacing = 8,
    required BuildContext context,
  }) {
    final isSmallScreen = MediaQuery.sizeOf(context).width < 480;
    final isNarrowScreen = FcSettingsUi.isLayoutNarrow(context, breakpoint: breakpoint);

    if (isNarrowScreen) {
      // 手机：垂直布局
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children.asMap().entries.map((entry) {
          if (entry.key > 0) {
            return Padding(
              padding: EdgeInsets.only(top: isSmallScreen ? 16 : spacing),
              child: entry.value,
            );
          }
          return entry.value;
        }).toList(),
      );
    } else {
      // 平板/桌面：横向布局
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children.asMap().entries.map((entry) {
          if (entry.key > 0) {
            return Expanded(
              child: Padding(
                padding: EdgeInsets.only(left: spacing),
                child: entry.value,
              ),
            );
          }
          return Expanded(child: entry.value);
        }).toList(),
      );
    }
  }

  /// 响应式布局：用于PID参数组（多个Expanded的Row）
  /// 根据屏幕宽度动态调整每行显示的数量（类似快速设置-垂起设置）
  Widget _buildResponsivePidRow({
    required List<Widget> children,
    double breakpoint = 600,
    double spacing = 12,
    required BuildContext context,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final itemsPerRow = FcSettingsUi.itemsPerRowForWidth(
          constraints.maxWidth,
          context,
        ).clamp(1, children.length);

        final rows = <List<Widget>>[];
        for (int i = 0; i < children.length; i += itemsPerRow) {
          final end = (i + itemsPerRow < children.length)
              ? i + itemsPerRow
              : children.length;
          rows.add(children.sublist(i, end));
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: rows.asMap().entries.map((entry) {
            final rowIndex = entry.key;
            final row = entry.value;
            final isLastRow = rowIndex == rows.length - 1;

            if (itemsPerRow == 1) {
              return Padding(
                padding: EdgeInsets.only(bottom: isLastRow ? 0 : spacing),
                child: row.first,
              );
            }

            return Padding(
              padding: EdgeInsets.only(bottom: isLastRow ? 0 : spacing),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: List.generate(itemsPerRow, (index) {
                  if (index < row.length) {
                    final isLastInRow = index == row.length - 1;
                    return Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(
                          right: isLastInRow ? 0 : spacing,
                        ),
                        child: row[index],
                      ),
                    );
                  }
                  return const Expanded(child: SizedBox());
                }),
              ),
            );
          }).toList(),
        );
      },
    );
  }

  /// 构建PID输入框（支持参数控制器管理，防止输入时被刷新）
  /// 使用“手动保存”模式：仅更新待保存，写入飞控由右上角“保存”按钮触发。
  Widget _buildPidInputField({
    required String label,
    required String paramName,
    required Map<String, dynamic> parameters,
  }) {
    if (!parameters.containsKey(paramName)) {
      return const SizedBox.shrink();
    }
    // 显示值优先用待保存，否则用本地缓存（与 _localParameters 一致）
    final rawValue = _pendingPidParameters[paramName] ??
        parameters[paramName]?.toDouble() ??
        0.0;
    final needsScale = _needsScaleConversion(paramName);
    final scale = needsScale ? _getScaleValue(paramName) : 1.0;
    final displayValue = needsScale ? rawValue / scale : rawValue;
    return _PidInputFieldWidget(
      label: _displayPidLabel(label),
      paramName: paramName,
      currentValue: displayValue,
      rawValue: rawValue,
      needsScale: needsScale,
      scale: scale,
      displayEpoch: _pidLocalCacheGeneration,
      setParameterSync: widget.setParameterSync,
      formatValue: (value) =>
          _formatPidParameterValue(value, paramName: paramName),
      writeToFcOnBlur: false,
      onValueChanged: (name, newValue) {
        setState(() => _pendingPidParameters[name] = newValue);
      },
    );
  }

  /// 检查参数是否需要scale转换（参考MP源码ConfigArduplane.cs）
  bool _needsScaleConversion(String paramName) {
    // MP源码中，以下参数使用scale转换：
    // 固定翼IMAX参数使用scale=100：
    // RLL2SRV_IMAX.setup(0, 0, 100, 0, ...)
    // PTCH2SRV_IMAX.setup(0, 0, 100, 0, ...)
    // YAW2SRV_IMAX.setup(0, 0, 100, 0, ...)
    // 垂起IMAX参数也使用scale=100（参考图片对比：MP显示0.500，我们显示1，说明需要除以100）
    // Q_A_RAT_RLL_IMAX, Q_A_RAT_PIT_IMAX, Q_A_RAT_YAW_IMAX
    // 油门加速度IMAX使用scale=10：
    // THR_ACCEL_IMAX.setup(0, 0, 10, 1f, ...) (参考ConfigArducopter.cs第124行)
    // 悬停速率IMAX也使用scale=10：
    // LOITER_LAT_IMAX.setup(0, 0, 10, 1f, ...) (参考ConfigArducopter.cs第71行)
    return paramName == 'RLL2SRV_IMAX' ||
        paramName == 'RLL_RATE_IMAX' ||
        paramName == 'PTCH2SRV_IMAX' ||
        paramName == 'PTCH_RATE_IMAX' ||
        paramName == 'YAW2SRV_IMAX' ||
        paramName == 'Q_A_RAT_RLL_IMAX' ||
        paramName == 'Q_A_RAT_PIT_IMAX' ||
        paramName == 'Q_A_RAT_YAW_IMAX' ||
        paramName == 'ATC_RAT_RLL_IMAX' ||
        paramName == 'ATC_RAT_PIT_IMAX' ||
        paramName == 'ATC_RAT_YAW_IMAX' ||
        paramName == 'THR_ACCEL_IMAX' ||
        paramName == 'ACCEL_Z_IMAX' ||
        paramName == 'PSC_ACCZ_IMAX' ||
        paramName == 'Q_P_ACCZ_IMAX' ||
        paramName == 'Q_P_VELXY_IMAX' ||
        paramName == 'LOITER_LAT_IMAX' ||
        paramName == 'VEL_XY_IMAX' ||
        paramName == 'PSC_VELXY_IMAX';
  }

  /// 获取参数的scale值（用于显示和保存时的转换）
  double _getScaleValue(String paramName) {
    // THR_ACCEL_IMAX及其fallback参数使用scale=10
    // 悬停速率IMAX及其fallback参数也使用scale=10
    if (paramName == 'THR_ACCEL_IMAX' ||
        paramName == 'ACCEL_Z_IMAX' ||
        paramName == 'PSC_ACCZ_IMAX' ||
        paramName == 'Q_P_ACCZ_IMAX' ||
        paramName == 'Q_P_VELXY_IMAX' ||
        paramName == 'LOITER_LAT_IMAX' ||
        paramName == 'VEL_XY_IMAX' ||
        paramName == 'PSC_VELXY_IMAX') {
      return 10.0;
    }
    // 其他IMAX参数使用scale=100
    return 100.0;
  }

  /// PX4 专用 PID 设置页：基于 Px4ParamManifest 渲染 MC_*/FW_*/MPC_* 等参数。
  /// 隐藏所有 ArduPilot 特定布局（ATC_*、Q_*、RLL2SRV_* 等）。
  Widget _buildPx4PidSettings() {
    final provider = Provider.of<TelemetryProvider>(context);
    final Map<String, dynamic> parameters = _localParameters.isNotEmpty
        ? _localParameters
        : Map<String, dynamic>.from(provider.parameters);
    // 同 ArduPilot 分支：只有完全没有参数时才整页遮罩，子页补参不挡已有缓存
    final isLoading = parameters.isEmpty &&
        (_isLoadingLocalParameters || provider.isFcParamsLoadingForUi);
    final mavType = _localMavType ?? 0;
    const ap = MavlinkCommandBuilder.MAV_AUTOPILOT_PX4;

    if (parameters.isEmpty || isLoading) {
      return fcSettingsLazyScroll(
        padding: const EdgeInsets.all(16),
        sections: [
          Builder(
            builder: (context) {
              final localizations = AppLocalizations.of(context)!;
              final ColorScheme glass = Theme.of(context).colorScheme;
              final provider =
                  Provider.of<TelemetryProvider>(context, listen: false);
              return Row(
                children: [
                  Text(
                    localizations.basicTuning,
                    style: TextStyle(
                      color: glass.onSurface,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: provider.isConnected && !_pidNamedRefreshBusy
                        ? () async {
                            await _refreshPidParametersFromFc();
                          }
                        : null,
                    child: Text(localizations.refresh),
                  ),
                  TextButton(onPressed: null, child: Text(localizations.save)),
                ],
              );
            },
          ),
          const SizedBox(height: 32),
          Center(
            child: FlightControlParameterLoadingColumn(
              loadingMessage:
                  AppLocalizations.of(context)!.refreshingParameters,
              message: AppLocalizations.of(context)!
                  .noConnectionCannotLoadParameters,
              messageColor: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      );
    }

    // 从 manifest 获取 PX4 PID 参数列表
    final pidNames =
        Px4ParamManifest.forScreen(FcSettingsScreenId.pid, mavType);

    // 简单分组：Rate / Attitude / Velocity / Other
    final rateParams = pidNames
        .where((n) =>
            n.toUpperCase().contains('RATE') ||
            n.toUpperCase().contains('YAWRATE') ||
            n.toUpperCase().contains('ROLLRATE') ||
            n.toUpperCase().contains('PITCHRATE'))
        .toList();
    final attitudeParams = pidNames
        .where((n) =>
            (n.startsWith('MC_ROLL') ||
                n.startsWith('MC_PITCH') ||
                n.startsWith('MC_YAW')) &&
            !n.toUpperCase().contains('RATE'))
        .toList();
    final velPosParams = pidNames
        .where((n) => n.startsWith('MPC_') || n == 'SYS_VEHICLE_RESP')
        .toList();
    final otherParams = pidNames
        .where((n) =>
            !rateParams.contains(n) &&
            !attitudeParams.contains(n) &&
            !velPosParams.contains(n))
        .toList();

    return RepaintBoundary(
      child: Builder(
        builder: (context) {
          final ColorScheme glass = Theme.of(context).colorScheme;
          final provider =
              Provider.of<TelemetryProvider>(context, listen: false);
          return fcSettingsLazyScroll(
            padding: const EdgeInsets.all(16),
            sections: [
              Row(
                children: [
                  Text(
                    AppText.ui('PX4 PID / 调参'),
                    style: TextStyle(
                      color: glass.onSurface,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: provider.isConnected && !_pidNamedRefreshBusy
                        ? () async {
                            await _refreshPidParametersFromFc();
                          }
                        : null,
                    child: Text(AppLocalizations.of(context)!.refresh),
                  ),
                  TextButton(
                    onPressed: (_pendingPidParameters.isEmpty ||
                            _isSavingPidParameters ||
                            _pidNamedRefreshBusy)
                        ? null
                        : () async {
                            await _savePendingPidParameters();
                          },
                    child: Text(
                      _isSavingPidParameters
                          ? AppLocalizations.of(context)!.inavAdvTuningSaveBusy
                          : AppLocalizations.of(context)!.save,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                AppText.ui('参数来自 PX4 manifest（MC_* / FW_* / MPC_*）。修改后点击保存。'),
                style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
              ),
              const SizedBox(height: 16),
              if (rateParams.isNotEmpty) ...[
                _buildPx4PidGroup(
                    context, AppText.ui('Rate (角速率)'), rateParams, parameters),
                const SizedBox(height: 12),
              ],
              if (attitudeParams.isNotEmpty) ...[
                _buildPx4PidGroup(
                    context, AppText.ui('Attitude (姿态)'), attitudeParams, parameters),
                const SizedBox(height: 12),
              ],
              if (velPosParams.isNotEmpty) ...[
                _buildPx4PidGroup(
                    context, 'Velocity / Position', velPosParams, parameters),
                const SizedBox(height: 12),
              ],
              if (otherParams.isNotEmpty) ...[
                _buildPx4PidGroup(context, 'Other', otherParams, parameters),
              ],
              if (pidNames.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    AppLocalizations.of(context)!.fcPx4ParamsNotLoaded,
                    style: TextStyle(color: glass.onSurfaceVariant),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildPx4PidGroup(BuildContext context, String title,
      List<String> names, Map<String, dynamic> parameters) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final visibleNames = names.where((n) => parameters.containsKey(n)).toList();
    if (visibleNames.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title,
            style: TextStyle(
                color: glass.onSurface,
                fontSize: 14,
                fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        ...visibleNames.map((n) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: _buildPidInputField(
                label: n,
                paramName: n,
                parameters: parameters,
              ),
            )),
      ],
    );
  }

  Widget _buildQuadplanePidSettings() {
    // 使用本地缓存，避免频繁的UI重建
    final parameters = _localParameters;
    final provider = Provider.of<TelemetryProvider>(context);
    final isLoading =
        _isLoadingLocalParameters ||
            (provider.isLoadingFcScreenParameters &&
                !provider.dtuFullParameterCacheReady);
    const int mavTypeFixedWing = 1;
    final bool isFixedWing = _localMavType == mavTypeFixedWing;

    // 如果参数为空或正在加载，显示加载提示
    if (parameters.isEmpty || isLoading) {
      return fcSettingsLazyScroll(
        padding: const EdgeInsets.all(16),
        sections: [
          Builder(
            builder: (context) {
              final localizations = AppLocalizations.of(context)!;
              final ColorScheme glass = Theme.of(context).colorScheme;
              final provider =
                  Provider.of<TelemetryProvider>(context, listen: false);
              return Row(
                children: [
                  Text(
                    isFixedWing
                        ? localizations.quadplanePid
                        : localizations.extendedTuning,
                    style: TextStyle(
                      color: glass.onSurface,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: provider.isConnected && !_pidNamedRefreshBusy
                        ? () async {
                            await _refreshPidParametersFromFc();
                          }
                        : null,
                    child: Text(localizations.refresh),
                  ),
                  TextButton(onPressed: null, child: Text(localizations.save)),
                ],
              );
            },
          ),
          const SizedBox(height: 32),
          Center(
            child: FlightControlParameterLoadingColumn(
              loadingMessage:
                  AppLocalizations.of(context)!.refreshingParameters,
              message: AppLocalizations.of(context)!
                  .noConnectionCannotLoadParameters,
              messageColor: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      );
    }

    // 显示参数加载状态
    final parameterCount = parameters.length;

    return fcSettingsLazyScroll(
      padding: const EdgeInsets.all(16),
      sections: [
        Builder(
          builder: (context) {
            final localizations = AppLocalizations.of(context)!;
            final ColorScheme glass = Theme.of(context).colorScheme;
            final provider =
                Provider.of<TelemetryProvider>(context, listen: false);
            return Row(
              children: [
                Text(
                  isFixedWing
                      ? localizations.quadplanePid
                      : localizations.extendedTuning,
                  style: TextStyle(
                    color: glass.onSurface,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Spacer(),
                TextButton(
                  onPressed: provider.isConnected && !_pidNamedRefreshBusy
                      ? () async {
                          await _refreshPidParametersFromFc();
                        }
                      : null,
                  child: Text(localizations.refresh),
                ),
                TextButton(
                  onPressed: (_pendingPidParameters.isEmpty ||
                          _isSavingPidParameters ||
                          _pidNamedRefreshBusy)
                      ? null
                      : () async {
                          await _savePendingPidParameters();
                        },
                  child: Text(
                    _isSavingPidParameters
                        ? localizations.inavAdvTuningSaveBusy
                        : localizations.save,
                  ),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 16),
        Builder(
          builder: (context) {
            final isSmallScreen = MediaQuery.sizeOf(context).width < 480;
            final isNarrowScreen = FcSettingsUi.isLayoutNarrow(context);

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isFixedWing) ...[
                  // 固定翼模式：显示垂起PID
                  // 第一行：自稳PID和悬停PID
                  _buildResponsivePidRow(
                    context: context,
                    children: [
                      _buildAnglePidSectionWithFallback(
                        title: AppLocalizations.of(context)!.stabilizeRoll,
                        pParam: 'ATC_ANG_RLL_P',
                        accelMaxParam: 'ATC_ACCEL_R_MAX',
                        parameters: parameters,
                      ),
                      _buildAnglePidSectionWithFallback(
                        title: AppLocalizations.of(context)!.stabilizePitch,
                        pParam: 'ATC_ANG_PIT_P',
                        accelMaxParam: 'ATC_ACCEL_P_MAX',
                        parameters: parameters,
                      ),
                      _buildAnglePidSectionWithFallback(
                        title: AppLocalizations.of(context)!.stabilizeYaw,
                        pParam: 'ATC_ANG_YAW_P',
                        accelMaxParam: 'ATC_ACCEL_Y_MAX',
                        parameters: parameters,
                      ),
                      _buildHoverPidSectionWithFallback(
                        title: AppLocalizations.of(context)!.hoverPid,
                        pParam: 'HLD_LAT_P',
                        inputTcParam: 'ATC_INPUT_TC',
                        parameters: parameters,
                      ),
                    ],
                    spacing: 12,
                  ),
                  const SizedBox(height: 16),
                  // 锁定Pitch和Roll值的复选框
                  Builder(
                    builder: (context) {
                      final pitchP = parameters['ATC_ANG_PIT_P']?.toDouble() ??
                          parameters['Q_A_ANG_PIT_P']?.toDouble() ??
                          0.0;
                      final rollP = parameters['ATC_ANG_RLL_P']?.toDouble() ??
                          parameters['Q_A_ANG_RLL_P']?.toDouble() ??
                          0.0;
                      final isLocked = (pitchP - rollP).abs() < 0.001;

                      return Row(
                        children: [
                          Checkbox(
                            value: isLocked,
                            onChanged: (value) async {
                              if (value == true) {
                                final rollPValue = parameters['ATC_ANG_RLL_P']
                                        ?.toDouble() ??
                                    parameters['Q_A_ANG_RLL_P']?.toDouble() ??
                                    0.0;
                                String? pitchParamName;
                                if (parameters.containsKey('ATC_ANG_PIT_P')) {
                                  pitchParamName = 'ATC_ANG_PIT_P';
                                } else if (parameters
                                    .containsKey('Q_A_ANG_PIT_P')) {
                                  pitchParamName = 'Q_A_ANG_PIT_P';
                                }

                                if (pitchParamName != null) {
                                  // 同时写入飞控和更新本地缓存
                                  final paramName =
                                      pitchParamName; // 用于null检查后的访问

                                  // 标记参数正在保存，防止被provider刷新覆盖
                                  _savingParameters[paramName] = DateTime.now();

                                  final success = await widget.setParameterSync(
                                      paramName, rollPValue);
                                  if (success) {
                                    setState(() {
                                      _localParameters[paramName] = rollPValue;
                                      _originalParameters[paramName] =
                                          rollPValue;
                                    });
                                    debugPrint(
                                        '✅ [PID设置] 锁定功能：参数保存成功: $paramName = $rollPValue');
                                  } else {
                                    // 保存失败，移除保存标记
                                    _savingParameters.remove(paramName);
                                  }
                                }
                              }
                              setState(() {
                                _lockPitchRoll = value ?? false;
                              });
                            },
                            activeColor: AgcStatus.info,
                          ),
                          Text(
                            AppLocalizations.of(context)!.lockPitchAndRoll,
                            style: TextStyle(
                                color: Theme.of(context).colorScheme.onSurface,
                                fontSize: AgcType.bodySmall),
                          ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 16),
                  // 第二行：速率PID
                  _buildResponsivePidRow(
                    context: context,
                    children: [
                      _buildRatePidSectionWithFallback(
                        title: _t(zh: '横滚速率', en: 'Roll Rate'),
                        pParam: 'Q_A_RAT_RLL_P',
                        iParam: 'Q_A_RAT_RLL_I',
                        dParam: 'Q_A_RAT_RLL_D',
                        iMaxParam: 'Q_A_RAT_RLL_IMAX',
                        flteParam: 'Q_A_RAT_RLL_FLTE',
                        fltdParam: 'Q_A_RAT_RLL_FLTD',
                        flttParam: 'Q_A_RAT_RLL_FLTT',
                        parameters: parameters,
                      ),
                      _buildRatePidSectionWithFallback(
                        title: _t(zh: '俯仰速率', en: 'Pitch Rate'),
                        pParam: 'Q_A_RAT_PIT_P',
                        iParam: 'Q_A_RAT_PIT_I',
                        dParam: 'Q_A_RAT_PIT_D',
                        iMaxParam: 'Q_A_RAT_PIT_IMAX',
                        flteParam: 'Q_A_RAT_PIT_FLTE',
                        fltdParam: 'Q_A_RAT_PIT_FLTD',
                        flttParam: 'Q_A_RAT_PIT_FLTT',
                        parameters: parameters,
                      ),
                      _buildRatePidSectionWithFallback(
                        title: _t(zh: '偏航速率', en: 'Yaw Rate'),
                        pParam: 'Q_A_RAT_YAW_P',
                        iParam: 'Q_A_RAT_YAW_I',
                        dParam: 'Q_A_RAT_YAW_D',
                        iMaxParam: 'Q_A_RAT_YAW_IMAX',
                        flteParam: 'Q_A_RAT_YAW_FLTE',
                        fltdParam: 'Q_A_RAT_YAW_FLTD',
                        flttParam: 'Q_A_RAT_YAW_FLTT',
                        parameters: parameters,
                      ),
                    ],
                    spacing: 12,
                  ),
                  const SizedBox(height: 12),
                  // 悬停速率
                  _buildResponsivePidRow(
                    context: context,
                    children: [
                      _buildHoverRatePidSectionWithFallback(
                        title: AppLocalizations.of(context)!.hoverRate,
                        pParam: 'Q_P_VELXY_P',
                        iParam: 'Q_P_VELXY_I',
                        dParam: 'Q_P_VELXY_D',
                        iMaxParam: 'Q_P_VELXY_IMAX',
                        parameters: parameters,
                      ),
                    ],
                    spacing: 12,
                  ),
                  const SizedBox(height: 12),
                  // Basic Filters
                  _buildBasicFiltersSection(parameters),
                  const SizedBox(height: 16),
                  // 第三行：油门加速度、油门速率、高度保持、航点导航
                  _buildResponsivePidRow(
                    context: context,
                    children: [
                      _buildThrottleAccelSection(parameters),
                      _buildThrottleRateSection(parameters),
                      _buildAltitudeHoldSection(parameters),
                      _buildWaypointNavSection(parameters),
                    ],
                    spacing: 12,
                  ),
                ] else ...[
                  // 多旋翼模式：显示扩展调参
                  // 第一行：自稳PID和悬停PID
                  _buildResponsivePidRow(
                    context: context,
                    children: [
                      _buildAnglePidSection(
                        title: AppLocalizations.of(context)!.stabilizeRoll,
                        pParam: 'ATC_ANG_RLL_P',
                        accelMaxParam: 'ATC_ACCEL_RLL_MAX',
                        parameters: parameters,
                      ),
                      _buildAnglePidSection(
                        title: AppLocalizations.of(context)!.stabilizePitch,
                        pParam: 'ATC_ANG_PIT_P',
                        accelMaxParam: 'ATC_ACCEL_PIT_MAX',
                        parameters: parameters,
                      ),
                      _buildAnglePidSection(
                        title: AppLocalizations.of(context)!.stabilizeYaw,
                        pParam: 'ATC_ANG_YAW_P',
                        accelMaxParam: 'ATC_ACCEL_YAW_MAX',
                        parameters: parameters,
                      ),
                      // 根据Mission Planner源码，多旋翼悬停PID使用HLD_LAT_P和ATC_INPUT_TC
                      // 如果参数不存在，则隐藏该组件
                      (parameters.containsKey('HLD_LAT_P') ||
                              parameters.containsKey('POS_XY_P') ||
                              parameters.containsKey('PSC_POSXY_P') ||
                              parameters.containsKey('Q_P_POSXY_P') ||
                              parameters.containsKey('ATC_INPUT_TC') ||
                              parameters.containsKey('Q_A_INPUT_TC'))
                          ? _buildHoverPidSectionWithFallback(
                              title: AppLocalizations.of(context)!.hoverPid,
                              pParam: 'HLD_LAT_P',
                              inputTcParam: 'ATC_INPUT_TC',
                              parameters: parameters,
                            )
                          : const SizedBox.shrink(),
                    ],
                    spacing: 12,
                  ),
                  const SizedBox(height: 16),
                  // 锁定Pitch和Roll值的复选框
                  Row(
                    children: [
                      Checkbox(
                        value: _lockPitchRoll,
                        onChanged: (value) async {
                          if (value == true) {
                            // 当勾选时，将Roll的值同步到Pitch
                            final rollPValue =
                                parameters['ATC_ANG_RLL_P']?.toDouble() ?? 0.0;
                            if (parameters.containsKey('ATC_ANG_PIT_P')) {
                              // 标记参数正在保存，防止被provider刷新覆盖
                              _savingParameters['ATC_ANG_PIT_P'] =
                                  DateTime.now();

                              // 同时写入飞控和更新本地缓存
                              final success = await widget.setParameterSync(
                                  'ATC_ANG_PIT_P', rollPValue);
                              if (success) {
                                setState(() {
                                  _localParameters['ATC_ANG_PIT_P'] =
                                      rollPValue;
                                  _originalParameters['ATC_ANG_PIT_P'] =
                                      rollPValue;
                                });
                                debugPrint(
                                    '✅ [PID设置] 锁定功能：参数保存成功: ATC_ANG_PIT_P = $rollPValue');
                              } else {
                                // 保存失败，移除保存标记
                                _savingParameters.remove('ATC_ANG_PIT_P');
                              }
                            }
                          }
                          setState(() {
                            _lockPitchRoll = value ?? false;
                          });
                        },
                        activeColor: AgcStatus.info,
                      ),
                      Text(
                        AppLocalizations.of(context)!.lockPitchAndRoll,
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.onSurface,
                            fontSize: AgcType.bodySmall),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  // 第二行：速率PID
                  _buildResponsivePidRow(
                    context: context,
                    children: [
                      _buildRatePidSection(
                        title: _t(zh: '横滚速率', en: 'Roll Rate'),
                        pParam: 'ATC_RAT_RLL_P',
                        iParam: 'ATC_RAT_RLL_I',
                        dParam: 'ATC_RAT_RLL_D',
                        iMaxParam: 'ATC_RAT_RLL_IMAX',
                        flteParam: 'ATC_RAT_RLL_FLTE',
                        fltdParam: 'ATC_RAT_RLL_FLTD',
                        flttParam: 'ATC_RAT_RLL_FLTT',
                        parameters: parameters,
                        // 根据Mission Planner源码，支持fallback参数
                        pFallback: ['RATE_RLL_P', 'Q_A_RAT_RLL_P'],
                        iFallback: ['RATE_RLL_I', 'Q_A_RAT_RLL_I'],
                        dFallback: ['RATE_RLL_D', 'Q_A_RAT_RLL_D'],
                        iMaxFallback: ['RATE_RLL_IMAX', 'Q_A_RAT_RLL_IMAX'],
                        flteFallback: [
                          'RATE_RLL_FILT',
                          'ATC_RAT_RLL_FILT',
                          'Q_A_RAT_RLL_FLTE'
                        ],
                        fltdFallback: ['Q_A_RAT_RLL_FLTD'],
                        flttFallback: ['Q_A_RAT_RLL_FLTT'],
                      ),
                      _buildRatePidSection(
                        title: _t(zh: '俯仰速率', en: 'Pitch Rate'),
                        pParam: 'ATC_RAT_PIT_P',
                        iParam: 'ATC_RAT_PIT_I',
                        dParam: 'ATC_RAT_PIT_D',
                        iMaxParam: 'ATC_RAT_PIT_IMAX',
                        flteParam: 'ATC_RAT_PIT_FLTE',
                        fltdParam: 'ATC_RAT_PIT_FLTD',
                        flttParam: 'ATC_RAT_PIT_FLTT',
                        parameters: parameters,
                        // 根据Mission Planner源码，支持fallback参数
                        pFallback: ['RATE_PIT_P', 'Q_A_RAT_PIT_P'],
                        iFallback: ['RATE_PIT_I', 'Q_A_RAT_PIT_I'],
                        dFallback: ['RATE_PIT_D', 'Q_A_RAT_PIT_D'],
                        iMaxFallback: ['RATE_PIT_IMAX', 'Q_A_RAT_PIT_IMAX'],
                        flteFallback: [
                          'RATE_PIT_FILT',
                          'ATC_RAT_PIT_FILT',
                          'Q_A_RAT_PIT_FLTE'
                        ],
                        fltdFallback: ['Q_A_RAT_PIT_FLTD'],
                        flttFallback: ['Q_A_RAT_PIT_FLTT'],
                      ),
                      _buildRatePidSection(
                        title: _t(zh: '偏航速率', en: 'Yaw Rate'),
                        pParam: 'ATC_RAT_YAW_P',
                        iParam: 'ATC_RAT_YAW_I',
                        dParam: 'ATC_RAT_YAW_D',
                        iMaxParam: 'ATC_RAT_YAW_IMAX',
                        flteParam: 'ATC_RAT_YAW_FLTE',
                        fltdParam: 'ATC_RAT_YAW_FLTD',
                        flttParam: 'ATC_RAT_YAW_FLTT',
                        parameters: parameters,
                        // 根据Mission Planner源码，支持fallback参数
                        pFallback: ['RATE_YAW_P', 'Q_A_RAT_YAW_P'],
                        iFallback: ['RATE_YAW_I', 'Q_A_RAT_YAW_I'],
                        dFallback: ['RATE_YAW_D', 'Q_A_RAT_YAW_D'],
                        iMaxFallback: ['RATE_YAW_IMAX', 'Q_A_RAT_YAW_IMAX'],
                        flteFallback: [
                          'RATE_YAW_FILT',
                          'ATC_RAT_YAW_FILT',
                          'Q_A_RAT_YAW_FLTE'
                        ],
                        fltdFallback: ['Q_A_RAT_YAW_FLTD'],
                        flttFallback: ['Q_A_RAT_YAW_FLTT'],
                      ),
                      _buildHoverRatePidSection(
                        title: AppLocalizations.of(context)!.hoverRate,
                        pParam: 'THR_RATE_P',
                        iParam: 'THR_RATE_I',
                        dParam: 'THR_RATE_D',
                        iMaxParam: 'THR_RATE_IMAX',
                        parameters: parameters,
                      ),
                    ],
                    spacing: 12,
                  ),
                  const SizedBox(height: 16),
                  // Basic Filters
                  _buildBasicFiltersSection(parameters),
                  const SizedBox(height: 16),
                  // 第三行：油门加速度、油门速率、高度保持、航点导航
                  _buildResponsivePidRow(
                    context: context,
                    children: [
                      _buildThrottleAccelSection(parameters),
                      _buildThrottleRateSection(parameters),
                      _buildAltitudeHoldSection(parameters),
                      _buildWaypointNavSection(parameters),
                    ],
                    spacing: 12,
                  ),
                ],
              ],
            );
          },
        ),
      ],
    );
  }

  // ============================================
  // PID设置辅助方法（固定翼）
  // ============================================

  bool _planeShowsLegacyServoPid(Map<String, dynamic> parameters) {
    return parameters.containsKey('RLL2SRV_P') ||
        parameters.containsKey('RLL_RATE_P') ||
        parameters.containsKey('PTCH2SRV_P') ||
        parameters.containsKey('PTCH_RATE_P');
  }

  bool _planeShowsModernAttitude(Map<String, dynamic> parameters) {
    return parameters.containsKey('RLL2SRV_TCONST') ||
        parameters.containsKey('PTCH2SRV_TCONST') ||
        (!_planeShowsLegacyServoPid(parameters) && parameters.isNotEmpty);
  }

  Widget _buildPlaneAttitudeSection({
    required String title,
    required IconData icon,
    required List<({String label, String param})> fields,
    required Map<String, dynamic> parameters,
  }) {
    final visible = fields.where((f) => parameters.containsKey(f.param)).toList();
    if (visible.isEmpty) {
      return const SizedBox.shrink();
    }
    return Builder(
      builder: (context) {
        final isSmallScreen = MediaQuery.sizeOf(context).width < 480;
        final isNarrowScreen = FcSettingsUi.isLayoutNarrow(context);
        return Container(
          padding:
              EdgeInsets.all(isNarrowScreen ? (isSmallScreen ? 18 : 16) : 12),
          decoration:
              _buildRefinedSectionDecoration(isNarrowScreen: isNarrowScreen),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildSectionTitle(
                title: title,
                icon: icon,
                isNarrowScreen: isNarrowScreen,
              ),
              SizedBox(height: isNarrowScreen ? (isSmallScreen ? 18 : 16) : 12),
              ...visible.map((f) => Padding(
                    padding: EdgeInsets.only(
                      bottom: isNarrowScreen ? (isSmallScreen ? 12 : 8) : 8,
                    ),
                    child: _buildPidInputField(
                      label: f.label,
                      paramName: f.param,
                      parameters: parameters,
                    ),
                  )),
            ],
          ),
        );
      },
    );
  }

  /// 构建舵机PID参数组（支持fallback参数）
  Widget _buildServoPidSectionWithFallback({
    required String title,
    required String pParam,
    required List<String> pFallback,
    required String iParam,
    required List<String> iFallback,
    required String dParam,
    required List<String> dFallback,
    required String intMaxParam,
    required List<String> intMaxFallback,
    required Map<String, dynamic> parameters,
  }) {
    // 查找实际存在的参数名称
    String actualPParam = pParam;
    if (!parameters.containsKey(pParam) && pFallback.isNotEmpty) {
      try {
        actualPParam = pFallback.firstWhere((p) => parameters.containsKey(p));
      } catch (e) {
        actualPParam = pParam;
      }
    }

    String actualIParam = iParam;
    if (!parameters.containsKey(iParam) && iFallback.isNotEmpty) {
      try {
        actualIParam = iFallback.firstWhere((p) => parameters.containsKey(p));
      } catch (e) {
        actualIParam = iParam;
      }
    }

    String actualDParam = dParam;
    if (!parameters.containsKey(dParam) && dFallback.isNotEmpty) {
      try {
        actualDParam = dFallback.firstWhere((p) => parameters.containsKey(p));
      } catch (e) {
        actualDParam = dParam;
      }
    }

    String actualIntMaxParam = intMaxParam;
    if (!parameters.containsKey(intMaxParam) && intMaxFallback.isNotEmpty) {
      try {
        actualIntMaxParam =
            intMaxFallback.firstWhere((p) => parameters.containsKey(p));
      } catch (e) {
        actualIntMaxParam = intMaxParam;
      }
    }

    // 检查参数是否存在（至少有一个参数存在才显示）
    final hasAnyParam = parameters.containsKey(actualPParam) ||
        parameters.containsKey(actualIParam) ||
        parameters.containsKey(actualDParam) ||
        parameters.containsKey(actualIntMaxParam);

    if (!hasAnyParam) {
      return const SizedBox.shrink();
    }

    return _buildServoPidSection(
      title: title,
      pParam: actualPParam,
      iParam: actualIParam,
      dParam: actualDParam,
      intMaxParam: actualIntMaxParam,
      parameters: parameters,
    );
  }

  /// 构建舵机PID参数组
  Widget _buildServoPidSection({
    required String title,
    required String pParam,
    required String iParam,
    required String dParam,
    required String intMaxParam,
    required Map<String, dynamic> parameters,
  }) {
    return Builder(
      builder: (context) {
        final isSmallScreen = MediaQuery.sizeOf(context).width < 480;
        final isNarrowScreen = FcSettingsUi.isLayoutNarrow(context);

        return Container(
          padding:
              EdgeInsets.all(isNarrowScreen ? (isSmallScreen ? 18 : 16) : 12),
          decoration:
              _buildRefinedSectionDecoration(isNarrowScreen: isNarrowScreen),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildSectionTitle(
                title: title,
                icon: Icons.settings_input_component,
                isNarrowScreen: isNarrowScreen,
              ),
              SizedBox(height: isNarrowScreen ? (isSmallScreen ? 18 : 16) : 12),
              _buildResponsiveRow(
                context: context,
                children: [
                  _buildPidInputField(
                    label: 'P',
                    paramName: pParam,
                    parameters: parameters,
                  ),
                  _buildPidInputField(
                    label: 'I',
                    paramName: iParam,
                    parameters: parameters,
                  ),
                ],
                spacing: isNarrowScreen ? (isSmallScreen ? 16 : 12) : 8,
              ),
              SizedBox(height: isNarrowScreen ? (isSmallScreen ? 16 : 12) : 8),
              _buildResponsiveRow(
                context: context,
                children: [
                  _buildPidInputField(
                    label: 'D',
                    paramName: dParam,
                    parameters: parameters,
                  ),
                  _buildPidInputField(
                    label: _t(zh: '积分上限 (INT_MAX)', en: 'INT_MAX'),
                    paramName: intMaxParam,
                    parameters: parameters,
                  ),
                ],
                spacing: isNarrowScreen ? (isSmallScreen ? 16 : 12) : 8,
              ),
            ],
          ),
        );
      },
    );
  }

  /// 构建舵机Yaw参数组
  Widget _buildServoYawSection({
    required String title,
    required String yawToRollParam,
    required String intParam,
    required String dampParam,
    required String intMaxParam,
    required Map<String, dynamic> parameters,
  }) {
    return Builder(
      builder: (context) {
        final isSmallScreen = MediaQuery.sizeOf(context).width < 480;
        final isNarrowScreen = FcSettingsUi.isLayoutNarrow(context);

        return Container(
          padding:
              EdgeInsets.all(isNarrowScreen ? (isSmallScreen ? 18 : 16) : 12),
          decoration:
              _buildRefinedSectionDecoration(isNarrowScreen: isNarrowScreen),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildSectionTitle(
                title: title,
                icon: Icons.compass_calibration,
                isNarrowScreen: isNarrowScreen,
              ),
              SizedBox(height: isNarrowScreen ? (isSmallScreen ? 18 : 16) : 12),
              _buildResponsiveRow(
                context: context,
                children: [
                  _buildPidInputField(
                    label: _t(zh: '偏航到横滚', en: 'Yaw to Roll'),
                    paramName: yawToRollParam,
                    parameters: parameters,
                  ),
                  _buildPidInputField(
                    label: _t(zh: '积分 (INT)', en: 'INT'),
                    paramName: intParam,
                    parameters: parameters,
                  ),
                ],
                spacing: isNarrowScreen ? (isSmallScreen ? 16 : 12) : 8,
              ),
              SizedBox(height: isNarrowScreen ? (isSmallScreen ? 16 : 12) : 8),
              _buildResponsiveRow(
                context: context,
                children: [
                  _buildPidInputField(
                    label: _t(zh: '阻尼 (DAMP)', en: 'DAMP'),
                    paramName: dampParam,
                    parameters: parameters,
                  ),
                  _buildPidInputField(
                    label: _t(zh: '积分上限 (INT_MAX)', en: 'INT_MAX'),
                    paramName: intMaxParam,
                    parameters: parameters,
                  ),
                ],
                spacing: isNarrowScreen ? (isSmallScreen ? 16 : 12) : 8,
              ),
            ],
          ),
        );
      },
    );
  }

  /// 构建L1控制参数组
  Widget _buildL1ControlSection(Map<String, dynamic> parameters) {
    return Builder(
      builder: (context) {
        final isSmallScreen = MediaQuery.sizeOf(context).width < 480;
        final isNarrowScreen = FcSettingsUi.isLayoutNarrow(context);

        return Container(
          padding:
              EdgeInsets.all(isNarrowScreen ? (isSmallScreen ? 18 : 16) : 12),
          decoration:
              _buildRefinedSectionDecoration(isNarrowScreen: isNarrowScreen),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildSectionTitle(
                title:
                    _t(zh: 'L1 控制 - 转向控制', en: 'L1 Control - Steering Control'),
                icon: Icons.navigation,
                isNarrowScreen: isNarrowScreen,
              ),
              SizedBox(height: isNarrowScreen ? (isSmallScreen ? 18 : 16) : 12),
              _buildResponsiveRow(
                context: context,
                children: [
                  _buildPidInputField(
                    label: AppLocalizations.of(context)!.period,
                    paramName: 'NAVL1_PERIOD',
                    parameters: parameters,
                  ),
                  _buildPidInputField(
                    label: AppLocalizations.of(context)!.damping,
                    paramName: 'NAVL1_DAMPING',
                    parameters: parameters,
                  ),
                ],
                spacing: isNarrowScreen ? (isSmallScreen ? 16 : 12) : 8,
              ),
            ],
          ),
        );
      },
    );
  }

  /// 构建TECS参数组
  Widget _buildTecsSection(Map<String, dynamic> parameters) {
    return Builder(
      builder: (context) {
        final isSmallScreen = MediaQuery.sizeOf(context).width < 480;
        final isNarrowScreen = FcSettingsUi.isLayoutNarrow(context);

        return Container(
          padding:
              EdgeInsets.all(isNarrowScreen ? (isSmallScreen ? 18 : 16) : 12),
          decoration:
              _buildRefinedSectionDecoration(isNarrowScreen: isNarrowScreen),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildSectionTitle(
                title: _t(zh: 'TECS 能量控制', en: 'TECS'),
                icon: Icons.vertical_align_center,
                isNarrowScreen: isNarrowScreen,
              ),
              SizedBox(height: isNarrowScreen ? (isSmallScreen ? 18 : 16) : 12),
              _buildResponsiveRow(
                context: context,
                children: [
                  _buildPidInputField(
                    label: AppLocalizations.of(context)!.maxClimbMs,
                    paramName: 'TECS_CLMB_MAX',
                    parameters: parameters,
                  ),
                  _buildPidInputField(
                    label: AppLocalizations.of(context)!.minDescent,
                    paramName: 'TECS_SINK_MIN',
                    parameters: parameters,
                  ),
                ],
                spacing: isNarrowScreen ? (isSmallScreen ? 16 : 12) : 8,
              ),
              SizedBox(height: isNarrowScreen ? (isSmallScreen ? 16 : 12) : 8),
              _buildResponsiveRow(
                context: context,
                children: [
                  _buildPidInputField(
                    label: AppLocalizations.of(context)!.maxDescent,
                    paramName: 'TECS_SINK_MAX',
                    parameters: parameters,
                  ),
                  _buildPidInputField(
                    label: AppLocalizations.of(context)!.pitchSuppression,
                    paramName: 'TECS_PTCH_DAMP',
                    parameters: parameters,
                  ),
                ],
                spacing: isNarrowScreen ? (isSmallScreen ? 16 : 12) : 8,
              ),
              SizedBox(height: isNarrowScreen ? (isSmallScreen ? 16 : 12) : 8),
              _buildPidInputField(
                label: AppLocalizations.of(context)!.timeConstant,
                paramName: 'TECS_TIME_CONST',
                parameters: parameters,
              ),
            ],
          ),
        );
      },
    );
  }

  /// 构建其它混合参数组
  Widget _buildOtherMixSection(Map<String, dynamic> parameters) {
    // MP源码：KFF_PTCH2THR支持fallback: KFF_THR2PTCH
    final kffPtch2Thr = parameters['KFF_PTCH2THR']?.toDouble() ??
        parameters['KFF_THR2PTCH']?.toDouble() ??
        0.0;

    return Builder(
      builder: (context) {
        final isSmallScreen = MediaQuery.sizeOf(context).width < 480;
        final isNarrowScreen = FcSettingsUi.isLayoutNarrow(context);

        return Container(
          padding:
              EdgeInsets.all(isNarrowScreen ? (isSmallScreen ? 18 : 16) : 12),
          decoration:
              _buildRefinedSectionDecoration(isNarrowScreen: isNarrowScreen),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildSectionTitle(
                title: AppLocalizations.of(context)!.otherMix,
                icon: Icons.blur_on,
                isNarrowScreen: isNarrowScreen,
              ),
              SizedBox(height: isNarrowScreen ? (isSmallScreen ? 18 : 16) : 12),
              _buildResponsiveRow(
                context: context,
                children: [
                  _buildPidInputFieldWithFallback(
                    label: AppLocalizations.of(context)!.pTo,
                    primaryParam: 'KFF_PTCH2THR',
                    fallbackParams: [
                      'KFF_THR2PTCH'
                    ], // MP源码支持fallback: KFF_THR2PTCH
                    parameters: parameters,
                    defaultValue: kffPtch2Thr,
                  ),
                  _buildPidInputField(
                    label: AppLocalizations.of(context)!.rudderMix,
                    paramName: 'KFF_RDDRMIX',
                    parameters: parameters,
                  ),
                ],
                spacing: isNarrowScreen ? (isSmallScreen ? 16 : 12) : 8,
              ),
            ],
          ),
        );
      },
    );
  }

  /// 构建油门参数组
  Widget _buildThrottleSection(Map<String, dynamic> parameters) {
    return Builder(
      builder: (context) {
        final isSmallScreen = MediaQuery.sizeOf(context).width < 480;
        final isNarrowScreen = FcSettingsUi.isLayoutNarrow(context);

        return Container(
          padding:
              EdgeInsets.all(isNarrowScreen ? (isSmallScreen ? 18 : 16) : 12),
          decoration:
              _buildRefinedSectionDecoration(isNarrowScreen: isNarrowScreen),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildSectionTitle(
                title: AppLocalizations.of(context)!.throttle0To100,
                icon: Icons.speed,
                isNarrowScreen: isNarrowScreen,
              ),
              SizedBox(height: isNarrowScreen ? (isSmallScreen ? 18 : 16) : 12),
              _buildResponsiveRow(
                context: context,
                children: [
                  _buildPidInputField(
                    label: AppLocalizations.of(context)!.cruise,
                    paramName: 'TRIM_THROTTLE',
                    parameters: parameters,
                  ),
                  _buildPidInputField(
                    label: AppLocalizations.of(context)!.min,
                    paramName: 'THR_MIN',
                    parameters: parameters,
                  ),
                ],
                spacing: isNarrowScreen ? (isSmallScreen ? 16 : 12) : 8,
              ),
              SizedBox(height: isNarrowScreen ? (isSmallScreen ? 16 : 12) : 8),
              _buildResponsiveRow(
                context: context,
                children: [
                  _buildPidInputField(
                    label: AppLocalizations.of(context)!.max,
                    paramName: 'THR_MAX',
                    parameters: parameters,
                  ),
                  _buildPidInputField(
                    label: AppLocalizations.of(context)!.rotationRate,
                    paramName: 'THR_SLEWRATE',
                    parameters: parameters,
                  ),
                ],
                spacing: isNarrowScreen ? (isSmallScreen ? 16 : 12) : 8,
              ),
            ],
          ),
        );
      },
    );
  }

  /// 构建导航角度参数组
  Widget _buildNavigationAngleSection(Map<String, dynamic> parameters) {
    // Mission Planner使用ROLL_LIMIT_DEG, PTCH_LIM_MIN_DEG, PTCH_LIM_MAX_DEG
    // 尝试多个可能的参数名称
    final rollLimit = parameters['ROLL_LIMIT_DEG']?.toDouble() ??
        parameters['LIM_ROLL_CD']?.toDouble() ??
        parameters['ROLL_LIMIT_CD']?.toDouble() ??
        0.0;
    final pitchMax = parameters['PTCH_LIM_MAX_DEG']?.toDouble() ??
        parameters['LIM_PITCH_MAX']?.toDouble() ??
        parameters['PTCH_LIM_MAX']?.toDouble() ??
        0.0;
    final pitchMin = parameters['PTCH_LIM_MIN_DEG']?.toDouble() ??
        parameters['LIM_PITCH_MIN']?.toDouble() ??
        parameters['PTCH_LIM_MIN']?.toDouble() ??
        0.0;

    return Builder(
      builder: (context) {
        final isSmallScreen = MediaQuery.sizeOf(context).width < 480;
        final isNarrowScreen = FcSettingsUi.isLayoutNarrow(context);

        return Container(
          padding:
              EdgeInsets.all(isNarrowScreen ? (isSmallScreen ? 18 : 16) : 12),
          decoration:
              _buildRefinedSectionDecoration(isNarrowScreen: isNarrowScreen),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildSectionTitle(
                title: AppLocalizations.of(context)!.navigationAngle,
                icon: Icons.explore,
                isNarrowScreen: isNarrowScreen,
              ),
              SizedBox(height: isNarrowScreen ? (isSmallScreen ? 18 : 16) : 12),
              _buildResponsiveRow(
                context: context,
                children: [
                  _buildPidInputFieldWithFallback(
                    label: AppLocalizations.of(context)!.turnMax,
                    primaryParam: 'ROLL_LIMIT_DEG',
                    fallbackParams: ['LIM_ROLL_CD', 'ROLL_LIMIT_CD'],
                    parameters: parameters,
                    defaultValue: rollLimit,
                  ),
                  _buildPidInputFieldWithFallback(
                    label: AppLocalizations.of(context)!.maxPitch,
                    primaryParam: 'PTCH_LIM_MAX_DEG',
                    fallbackParams: ['LIM_PITCH_MAX', 'PTCH_LIM_MAX'],
                    parameters: parameters,
                    defaultValue: pitchMax,
                  ),
                ],
                spacing: isNarrowScreen ? (isSmallScreen ? 16 : 12) : 8,
              ),
              SizedBox(height: isNarrowScreen ? (isSmallScreen ? 16 : 12) : 8),
              _buildPidInputFieldWithFallback(
                label: AppLocalizations.of(context)!.minPitch,
                primaryParam: 'PTCH_LIM_MIN_DEG',
                fallbackParams: ['LIM_PITCH_MIN', 'PTCH_LIM_MIN'],
                parameters: parameters,
                defaultValue: pitchMin,
              ),
            ],
          ),
        );
      },
    );
  }

  /// 构建空速参数组
  Widget _buildAirspeedSection(Map<String, dynamic> parameters) {
    // MP源码：TRIM_ARSPD_CM为主参数，AIRSPEED_CRUISE为fallback
    // ARSPD_FBW_MIN (或AIRSPEED_MIN), ARSPD_FBW_MAX (或AIRSPEED_MAX)
    final cruise = parameters['TRIM_ARSPD_CM']?.toDouble() ??
        parameters['AIRSPEED_CRUISE']?.toDouble() ??
        0.0;
    final fbwMin = parameters['ARSPD_FBW_MIN']?.toDouble() ??
        parameters['AIRSPEED_MIN']?.toDouble() ??
        0.0;
    final fbwMax = parameters['ARSPD_FBW_MAX']?.toDouble() ??
        parameters['AIRSPEED_MAX']?.toDouble() ??
        0.0;

    return Builder(
      builder: (context) {
        final isSmallScreen = MediaQuery.sizeOf(context).width < 480;
        final isNarrowScreen = FcSettingsUi.isLayoutNarrow(context);

        return Container(
          padding:
              EdgeInsets.all(isNarrowScreen ? (isSmallScreen ? 18 : 16) : 12),
          decoration:
              _buildRefinedSectionDecoration(isNarrowScreen: isNarrowScreen),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildSectionTitle(
                title: AppLocalizations.of(context)!.airspeedMs,
                icon: Icons.airplanemode_active,
                isNarrowScreen: isNarrowScreen,
              ),
              SizedBox(height: isNarrowScreen ? (isSmallScreen ? 18 : 16) : 12),
              _buildResponsiveRow(
                context: context,
                children: [
                  _buildPidInputFieldWithFallback(
                    label: AppLocalizations.of(context)!.cruise,
                    primaryParam: 'TRIM_ARSPD_CM', // MP源码使用TRIM_ARSPD_CM为主参数
                    fallbackParams: [
                      'AIRSPEED_CRUISE'
                    ], // MP源码使用AIRSPEED_CRUISE为fallback
                    parameters: parameters,
                    defaultValue: cruise,
                  ),
                  _buildPidInputFieldWithFallback(
                    label: _t(zh: 'FBW 最小空速', en: 'FBW Min'),
                    primaryParam: 'AIRSPEED_MIN',
                    fallbackParams: ['ARSPD_FBW_MIN'],
                    parameters: parameters,
                    defaultValue: fbwMin,
                  ),
                ],
                spacing: isNarrowScreen ? (isSmallScreen ? 16 : 12) : 8,
              ),
              SizedBox(height: isNarrowScreen ? (isSmallScreen ? 16 : 12) : 8),
              _buildResponsiveRow(
                context: context,
                children: [
                  _buildPidInputFieldWithFallback(
                    label: _t(zh: 'FBW 最大空速', en: 'FBW Max'),
                    primaryParam: 'AIRSPEED_MAX',
                    fallbackParams: ['ARSPD_FBW_MAX'],
                    parameters: parameters,
                    defaultValue: fbwMax,
                  ),
                  _buildPidInputField(
                    label: AppLocalizations.of(context)!.ratio,
                    paramName: 'ARSPD_RATIO',
                    parameters: parameters,
                  ),
                ],
                spacing: isNarrowScreen ? (isSmallScreen ? 16 : 12) : 8,
              ),
            ],
          ),
        );
      },
    );
  }

  // ============================================
  // PID设置辅助方法（多旋翼）
  // ============================================

  /// 构建基本调参滑块（5个滑块，对应QGC界面）
  Widget _buildBasicTuningSliders(Map<String, dynamic> parameters) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Builder(
          builder: (context) {
            final localizations = AppLocalizations.of(context)!;
            return Text(
              localizations.basicAdjustment,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurface,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            );
          },
        ),
        const SizedBox(height: 16),
        // 参考QGC ArduPilot调参界面：5个滑块
        // 1. 横滚/俯仰灵敏度 (Roll/Pitch Sensitivity) - 使用ATC_RAT_RLL_P，范围0.08-0.4
        _buildTuningSliderWithDescription(
          label: AppLocalizations.of(context)!.rollPitchSensitivity,
          description:
              AppLocalizations.of(context)!.rollPitchSensitivityDescription,
          primaryParam: 'ATC_RAT_RLL_P',
          fallbackParams: ['RATE_RLL_P'],
          parameters: parameters,
          min: 0.08,
          max: 0.4,
          step: 0.02,
          decimalPlaces: 3,
          onValueChanged: (value) {
            // 同步更新Roll I、Pitch P和I值（参考QGC实现）
            if (parameters.containsKey('ATC_RAT_RLL_I')) {
              widget.setParameterSync('ATC_RAT_RLL_I', value);
            }
            if (parameters.containsKey('ATC_RAT_PIT_P')) {
              widget.setParameterSync('ATC_RAT_PIT_P', value);
            }
            if (parameters.containsKey('ATC_RAT_PIT_I')) {
              widget.setParameterSync('ATC_RAT_PIT_I', value);
            }
          },
        ),
        const SizedBox(height: 16),
        // 2. 爬升灵敏度 (Climb Sensitivity) - 使用PSC_ACCZ_P，范围0.03-1.0
        _buildTuningSliderWithDescription(
          label: AppLocalizations.of(context)!.climbSensitivity,
          description:
              AppLocalizations.of(context)!.climbSensitivityDescription,
          primaryParam: 'PSC_ACCZ_P',
          fallbackParams: ['THR_ACCEL_P', 'ACCEL_Z_P'],
          parameters: parameters,
          min: 0.03,
          max: 1.0,
          step: 0.05,
          decimalPlaces: 3,
          onValueChanged: (value) {
            // 同步更新Climb I值（参考QGC实现：I = P * 2）
            if (parameters.containsKey('PSC_ACCZ_I')) {
              widget.setParameterSync('PSC_ACCZ_I', value * 2);
            }
          },
        ),
        const SizedBox(height: 16),
        // 3. 遥控横滚/俯仰感度 (RC Roll/Pitch Feel) - 使用ATC_INPUT_TC
        _buildTuningSliderWithDescription(
          label: AppLocalizations.of(context)!.rcRollPitchSensitivity,
          description:
              AppLocalizations.of(context)!.rcRollPitchSensitivityDescription,
          primaryParam: 'ATC_INPUT_TC',
          fallbackParams: ['RC_FEEL_RP'],
          parameters: parameters,
        ),
        const SizedBox(height: 16),
        // 4. 解锁时旋转 (Spin While Armed) - MOT_SPIN_ARM 0～1（与 MP/Quick 一致）
        _buildTuningSliderWithDescription(
          label: AppLocalizations.of(context)!.spinWhenArmed,
          description: AppLocalizations.of(context)!.spinWhenArmedDescription,
          primaryParam: 'MOT_SPIN_ARM',
          fallbackParams: [],
          parameters: parameters,
          min: 0.0,
          max: 1.0,
          step: 0.01,
          decimalPlaces: 2,
        ),
        const SizedBox(height: 16),
        // 5. 最小推力 (Minimum Thrust) - MOT_SPIN_MIN 0～1（勿与 THR_MIN 混用）
        _buildTuningSliderWithDescription(
          label: AppLocalizations.of(context)!.minThrust,
          description: AppLocalizations.of(context)!.minThrustDescription,
          primaryParam: 'MOT_SPIN_MIN',
          fallbackParams: [],
          parameters: parameters,
          min: 0.0,
          max: 1.0,
          step: 0.01,
          decimalPlaces: 2,
        ),
      ],
    );
  }

  /// 构建带描述的调参滑块（对应QGC界面风格）
  Widget _buildTuningSliderWithDescription({
    required String label,
    required String description,
    required String primaryParam,
    required List<String> fallbackParams,
    required Map<String, dynamic> parameters,
    double? min,
    double? max,
    double? step,
    int? decimalPlaces,
    void Function(double)? onValueChanged,
  }) {
    // 查找实际存在的参数名称
    String? actualParamName;
    if (parameters.containsKey(primaryParam)) {
      actualParamName = primaryParam;
    } else {
      for (final fallback in fallbackParams) {
        if (parameters.containsKey(fallback)) {
          actualParamName = fallback;
          break;
        }
      }
    }

    // 如果所有参数都不存在，不显示该滑块
    if (actualParamName == null) {
      return const SizedBox.shrink();
    }

    return _buildTuningSliderWithDescriptionImpl(
      label: label,
      description: description,
      paramName: actualParamName,
      parameters: parameters,
      min: min,
      max: max,
      step: step,
      decimalPlaces: decimalPlaces,
      onValueChanged: onValueChanged,
    );
  }

  /// 构建带描述的调参滑块实现
  Widget _buildTuningSliderWithDescriptionImpl({
    required String label,
    required String description,
    required String paramName,
    required Map<String, dynamic> parameters,
    double? min,
    double? max,
    double? step,
    int? decimalPlaces,
    void Function(double)? onValueChanged,
  }) {
    final rawFirmware =
        (_localParameters[paramName] ?? parameters[paramName])?.toDouble() ??
            0.0;
    final isThrustFraction =
        ApParamUnitSpec.thrustNormalizedFractionParams.contains(paramName);

    // 根据参数类型设置合理的范围（参考QGC/MP 配置）
    double actualMin = min ?? 0.0;
    double actualMax = max ?? 100.0;
    int actualDecimalPlaces = decimalPlaces ?? 3;
    double? resolvedStep = step;

    if (min == null || max == null) {
      if (paramName == 'ATC_INPUT_TC') {
        actualMin = 0.0;
        actualMax = 1.0;
        actualDecimalPlaces = 2;
        resolvedStep ??= 0.01;
      } else if (paramName.contains('RATE_RLL_P') ||
          paramName.contains('ATC_RAT_RLL_P')) {
        actualMin = 0.08;
        actualMax = 0.4;
        resolvedStep ??= 0.02;
        actualDecimalPlaces = 3;
      } else if (paramName == 'PSC_ACCZ_P' ||
          paramName == 'THR_ACCEL_P' ||
          paramName == 'ACCEL_Z_P') {
        actualMin = 0.03;
        actualMax = 1.0;
        resolvedStep ??= 0.05;
        actualDecimalPlaces = 3;
      } else if (paramName == 'MOT_SPIN_ARM' || paramName == 'MOT_SPIN_MIN') {
        actualMin = 0.0;
        actualMax = 1.0;
        resolvedStep ??= 0.01;
        actualDecimalPlaces = 2;
      } else if (paramName == 'THR_MIN') {
        actualMin = 0.0;
        actualMax = 100.0;
        actualDecimalPlaces = 1;
      } else if (paramName == 'RC_FEEL_RP') {
        actualMin = 0.0;
        actualMax = 100.0;
        actualDecimalPlaces = 2;
      }
    }

    final actualStep = resolvedStep ?? (actualMax - actualMin) / 100;

    final displayValue = isThrustFraction
        ? ApParamUnitSpec.firmwareToUi(
            paramName,
            rawFirmware,
            isPlaneContext: false,
            uses47OnFc: false,
            readFrom47Name: false,
          )
        : rawFirmware;
    final sliderValue = displayValue.clamp(actualMin, actualMax);

    // 计算 divisions（勿强行 clamp 到 ≥10，避免小范围滑块刻度与步长不一致）
    final divisions =
        ((actualMax - actualMin) / actualStep).round().clamp(1, 200);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurface,
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          description,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontSize: AgcType.bodySmall,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Slider(
                value: sliderValue,
                min: actualMin,
                max: actualMax,
                divisions: divisions,
                label: sliderValue.toStringAsFixed(actualDecimalPlaces),
                onChanged: (value) {
                  // 将值对齐到步长（UI 空间）
                  final alignedUi =
                      ((value - actualMin) / actualStep).round() * actualStep +
                          actualMin;
                  final uiValue = alignedUi.clamp(actualMin, actualMax);
                  final firmwareValue = isThrustFraction
                      ? ApParamUnitSpec.uiToLegacyCanonical(paramName, uiValue)
                          .clamp(0.0, 1.0)
                      : uiValue;

                  setState(() {
                    _localParameters[paramName] = firmwareValue;
                  });
                  widget.setParameterSync(paramName, firmwareValue);

                  if (onValueChanged != null) {
                    onValueChanged(firmwareValue);
                  }
                },
              ),
            ),
            const SizedBox(width: 12),
            SizedBox(
              width: 60,
              child: Text(
                sliderValue.toStringAsFixed(actualDecimalPlaces),
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: AgcType.bodySmall,
                ),
                textAlign: TextAlign.right,
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// 构建调参滑块（支持fallback参数）
  Widget _buildTuningSliderWithFallback({
    required String label,
    required String primaryParam,
    required List<String> fallbackParams,
    required Map<String, dynamic> parameters,
  }) {
    // 查找实际存在的参数名称
    String? actualParamName;
    if (parameters.containsKey(primaryParam)) {
      actualParamName = primaryParam;
    } else {
      for (final fallback in fallbackParams) {
        if (parameters.containsKey(fallback)) {
          actualParamName = fallback;
          break;
        }
      }
    }

    // 如果所有参数都不存在，不显示该滑块
    if (actualParamName == null) {
      return const SizedBox.shrink();
    }

    return _buildTuningSlider(
      label: label,
      paramName: actualParamName,
      parameters: parameters,
    );
  }

  /// 构建调参滑块
  Widget _buildTuningSlider({
    required String label,
    required String paramName,
    required Map<String, dynamic> parameters,
  }) {
    final currentValue = parameters[paramName]?.toDouble() ?? 0.0;
    // 根据参数类型设置合理的范围（参考MP XML配置）
    // RC_FEEL_RP: 0-100, RATE_RLL_P: 0.08-0.4, THR_MID: 200-800, THR_ACCEL_P: 0.3-1
    double min = 0.0;
    double max = 10.0;

    // 根据参数名称设置特定范围
    if (paramName == 'RC_FEEL_RP') {
      min = 0.0;
      max = 100.0;
    } else if (paramName.contains('RATE_RLL_P') ||
        paramName.contains('ATC_RAT_RLL_P')) {
      min = 0.08;
      max = 0.4;
    } else if (paramName == 'THR_MID') {
      min = 200.0;
      max = 800.0;
    } else if (paramName == 'THR_ACCEL_P' || paramName == 'ACCEL_Z_P') {
      min = 0.3;
      max = 1.0;
    }

    final ColorScheme glass = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: TextStyle(
                  color: glass.onSurface,
                  fontSize: AgcType.bodySmall,
                  fontWeight: FontWeight.w500),
            ),
            Text(
              currentValue.toStringAsFixed(2),
              style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
            ),
          ],
        ),
        Slider(
          value: currentValue.clamp(min, max),
          min: min,
          max: max,
          divisions: 100,
          label: currentValue.toStringAsFixed(2),
          onChanged: (value) {
            widget.setParameterSync(paramName, value);
          },
        ),
      ],
    );
  }

  /// 构建自动调参区域（对应QGC界面）
  Widget _buildAutoTuningSection(Map<String, dynamic> parameters) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    // 获取自动调参轴掩码（AUTOTUNE_AXES）
    final autotuneAxes = parameters['AUTOTUNE_AXES']?.toInt() ?? 0;
    final rollEnabled = (autotuneAxes & 1) != 0; // bit 0 = Roll
    final pitchEnabled = (autotuneAxes & 2) != 0; // bit 1 = Pitch
    final yawEnabled = (autotuneAxes & 4) != 0; // bit 2 = Yaw

    // 查找自动调参开关通道（参考QGC实现：查找RC7_OPTION到RC12_OPTION，值为17）
    const int autoTuneOption = 17; // ArduPilot中自动调参的选项值
    int autoTuneSwitchChannelIndex = 0; // 0表示None，1-6表示通道7-12

    for (int channel = 7; channel <= 12; channel++) {
      final optionParam = 'RC${channel}_OPTION';
      final optionValue = parameters[optionParam]?.toInt() ?? 0;
      if (optionValue == autoTuneOption) {
        autoTuneSwitchChannelIndex = channel - 6; // 转换为1-6
        break;
      }
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: AgcSurface.inputCard(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Builder(
            builder: (context) => Text(
              AppLocalizations.of(context)!.autoTuning,
              style: TextStyle(
                color: glass.onSurface,
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(height: 12),
          // 需要自动调参的轴
          Text(
            AppLocalizations.of(context)!.autoTuningAxis,
            style: TextStyle(
              color: glass.onSurfaceVariant,
              fontSize: AgcType.bodySmall,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: CheckboxListTile(
                  title: Text(_t(zh: '横滚', en: 'Roll'),
                      style: TextStyle(color: glass.onSurface, fontSize: AgcType.bodySmall)),
                  value: rollEnabled,
                  onChanged: (value) {
                    final newAxes = value == true
                        ? (autotuneAxes | 1)
                        : (autotuneAxes & ~1);
                    setState(() {
                      _localParameters['AUTOTUNE_AXES'] = newAxes.toDouble();
                    });
                    widget.setParameterSync(
                        'AUTOTUNE_AXES', newAxes.toDouble());
                  },
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              Expanded(
                child: CheckboxListTile(
                  title: Text(_t(zh: '俯仰', en: 'Pitch'),
                      style: TextStyle(color: glass.onSurface, fontSize: AgcType.bodySmall)),
                  value: pitchEnabled,
                  onChanged: (value) {
                    final newAxes = value == true
                        ? (autotuneAxes | 2)
                        : (autotuneAxes & ~2);
                    setState(() {
                      _localParameters['AUTOTUNE_AXES'] = newAxes.toDouble();
                    });
                    widget.setParameterSync(
                        'AUTOTUNE_AXES', newAxes.toDouble());
                  },
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              Expanded(
                child: CheckboxListTile(
                  title: Text(_t(zh: '偏航', en: 'Yaw'),
                      style: TextStyle(color: glass.onSurface, fontSize: AgcType.bodySmall)),
                  value: yawEnabled,
                  onChanged: (value) {
                    final newAxes = value == true
                        ? (autotuneAxes | 4)
                        : (autotuneAxes & ~4);
                    setState(() {
                      _localParameters['AUTOTUNE_AXES'] = newAxes.toDouble();
                    });
                    widget.setParameterSync(
                        'AUTOTUNE_AXES', newAxes.toDouble());
                  },
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // 自动调参开关通道（参考QGC实现）
          Text(
            AppLocalizations.of(context)!.autoTuningSwitchChannel,
            style: TextStyle(
              color: glass.onSurfaceVariant,
              fontSize: AgcType.bodySmall,
            ),
          ),
          const SizedBox(height: 8),
          _buildAutoTuneChannelDropdown(
            currentIndex: autoTuneSwitchChannelIndex,
            parameters: parameters,
          ),
        ],
      ),
    );
  }

  /// 构建自动调参通道下拉菜单（参考QGC实现）
  Widget _buildAutoTuneChannelDropdown({
    required int currentIndex,
    required Map<String, dynamic> parameters,
  }) {
    const int autoTuneOption = 17; // ArduPilot中自动调参的选项值
    final ColorScheme glass = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return DropdownButtonFormField<int>(
      value: currentIndex >= 0 && currentIndex <= 6 ? currentIndex : null,
      decoration: InputDecoration(
        labelText: AppLocalizations.of(context)!.channel,
        labelStyle: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
        filled: true,
        // 黑色UI下下拉框本体背景不要透明
        fillColor: isDark
            ? AppTheme.darkDropdownFieldBackground
            : glass.surfaceContainerHighest,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: BorderSide(color: glass.outlineVariant.withOpacity(0.3)),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
      style: TextStyle(color: glass.onSurface, fontSize: AgcType.bodySmall),
      // 下拉菜单弹出层背景：暗色模式下必须不透明
      dropdownColor: AppTheme.dropdownMenuBackground(context),
      items: [
        DropdownMenuItem<int>(
          value: 0,
          child: Text(_t(zh: '无', en: 'None')),
        ),
        ...List.generate(6, (index) {
          final channel = index + 7; // 通道7-12
          return DropdownMenuItem<int>(
            value: index + 1,
            child: Text('${AppLocalizations.of(context)!.channel}$channel'),
          );
        }),
      ],
      onChanged: (value) async {
        if (value == null) return;

        // 首先清除所有通道的自动调参选项（参考QGC实现）
        for (int channel = 7; channel <= 12; channel++) {
          final optionParam = 'RC${channel}_OPTION';
          if (parameters.containsKey(optionParam)) {
            final currentOption = parameters[optionParam]?.toInt() ?? 0;
            if (currentOption == autoTuneOption) {
              await widget.setParameterSync(optionParam, 0.0);
              setState(() {
                _localParameters[optionParam] = 0.0;
              });
            }
          }
        }

        // 设置新通道的自动调参选项
        if (value > 0) {
          final channel = value + 6; // 转换为通道7-12
          final optionParam = 'RC${channel}_OPTION';
          if (parameters.containsKey(optionParam)) {
            await widget.setParameterSync(
                optionParam, autoTuneOption.toDouble());
            setState(() {
              _localParameters[optionParam] = autoTuneOption.toDouble();
            });
          }
        }
      },
    );
  }

  /// 构建通道下拉菜单
  Widget _buildChannelDropdown({
    required String paramName,
    required Map<String, dynamic> parameters,
    required String label,
  }) {
    final currentValue = parameters[paramName]?.toInt() ?? 0;
    final channels = List.generate(16, (index) => index + 1);
    final ColorScheme glass = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return DropdownButtonFormField<int>(
      value: currentValue > 0 && currentValue <= 16 ? currentValue : null,
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
        filled: true,
        // 黑色UI下下拉框本体背景不要透明
        fillColor: isDark
            ? AppTheme.darkDropdownFieldBackground
            : glass.surfaceContainerHighest,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: BorderSide(color: glass.outlineVariant.withOpacity(0.3)),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
      style: TextStyle(color: glass.onSurface, fontSize: AgcType.bodySmall),
      // 下拉菜单弹出层背景：暗色模式下必须不透明
      dropdownColor: AppTheme.dropdownMenuBackground(context),
      items: [
        DropdownMenuItem<int>(
          value: null,
          child: Text(_t(zh: '无', en: 'None')),
        ),
        ...channels.map((channel) => DropdownMenuItem<int>(
              value: channel,
              child: Text('${AppLocalizations.of(context)!.channel}$channel'),
            )),
      ],
      onChanged: (value) {
        if (value != null) {
          setState(() {
            _localParameters[paramName] = value.toDouble();
          });
          widget.setParameterSync(paramName, value.toDouble());
        }
      },
    );
  }

  /// 构建TUNE选项下拉菜单（参考QGC实现：通道6选项）
  Widget _buildTuneOptionDropdown({
    required int currentValue,
    required Map<String, dynamic> parameters,
  }) {
    // TUNE参数是通道6的选项值，需要显示为下拉菜单
    // 这里简化处理，直接显示数值输入或下拉菜单
    // 实际应该根据ArduPilot的TUNE选项列表来显示

    final ColorScheme glass = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return DropdownButtonFormField<int>(
      value: currentValue > 0 ? currentValue : null,
      decoration: InputDecoration(
        labelText: AppLocalizations.of(context)!.channel,
        labelStyle: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
        filled: true,
        // 黑色UI下下拉框本体背景不要透明
        fillColor: isDark
            ? AppTheme.darkDropdownFieldBackground
            : glass.surfaceContainerHighest,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: BorderSide(color: glass.outlineVariant.withOpacity(0.3)),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
      style: TextStyle(color: glass.onSurface, fontSize: AgcType.bodySmall),
      // 下拉菜单弹出层背景：暗色模式下必须不透明
      dropdownColor: AppTheme.dropdownMenuBackground(context),
      items: [
        DropdownMenuItem<int>(
          value: null,
          child: Text(_t(zh: '无', en: 'None')),
        ),
        // 这里应该列出所有可用的TUNE选项，简化处理显示常见选项
        ...List.generate(50, (index) {
          final option = index + 1;
          return DropdownMenuItem<int>(
            value: option,
            child: Text('${AppLocalizations.of(context)!.option}$option'),
          );
        }),
      ],
      onChanged: (value) {
        if (value != null) {
          setState(() {
            _localParameters['TUNE'] = value.toDouble();
          });
          widget.setParameterSync('TUNE', value.toDouble());
        } else {
          setState(() {
            _localParameters['TUNE'] = 0.0;
          });
          widget.setParameterSync('TUNE', 0.0);
        }
      },
    );
  }

  /// 构建飞行中调参区域（对应QGC界面）
  Widget _buildInFlightTuningSection(Map<String, dynamic> parameters) {
    // 获取TUNE参数（通道6选项）
    final tuneValue = parameters['TUNE']?.toInt() ?? 0;
    final tuneMin = parameters['TUNE_MIN']?.toDouble() ?? 0.0;
    final tuneMax = parameters['TUNE_MAX']?.toDouble() ?? 32767.0;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: AgcSurface.inputCard(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Builder(
            builder: (context) => Text(
              AppLocalizations.of(context)!.inFlightTuning,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurface,
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(height: 12),
          // 通道选项6 (调参) - 使用TUNE参数
          Text(
            AppLocalizations.of(context)!.channelOption6Tuning,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: AgcType.bodySmall,
            ),
          ),
          const SizedBox(height: 8),
          _buildTuneOptionDropdown(
            currentValue: tuneValue,
            parameters: parameters,
          ),
          const SizedBox(height: 16),
          // 最小和最大输入框（参考QGC实现：使用TUNE_MIN和TUNE_MAX）
          Row(
            children: [
              Expanded(
                child: _buildPidInputField(
                  label: AppLocalizations.of(context)!.min,
                  paramName: 'TUNE_MIN',
                  parameters: parameters,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildPidInputField(
                  label: AppLocalizations.of(context)!.max,
                  paramName: 'TUNE_MAX',
                  parameters: parameters,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ============================================
  // 垂起PID和扩展调参辅助方法
  // ============================================

  /// 构建自稳PID参数组（用于多旋翼）
  /// 根据Mission Planner源码，支持fallback参数：STB_* -> ATC_ANG_*, Q_A_ANG_*
  Widget _buildAnglePidSection({
    required String title,
    required String pParam,
    required String accelMaxParam,
    required Map<String, dynamic> parameters,
  }) {
    // 根据Mission Planner源码，自稳PID支持fallback：
    // STB_PIT_P -> ATC_ANG_PIT_P, Q_A_ANG_PIT_P
    // STB_RLL_P -> ATC_ANG_RLL_P, Q_A_ANG_RLL_P
    // STB_YAW_P -> ATC_ANG_YAW_P, Q_A_ANG_YAW_P
    List<String> getFallbackP(String primaryParam) {
      if (primaryParam == 'ATC_ANG_RLL_P') {
        return ['STB_RLL_P', 'Q_A_ANG_RLL_P'];
      } else if (primaryParam == 'ATC_ANG_PIT_P') {
        return ['STB_PIT_P', 'Q_A_ANG_PIT_P'];
      } else if (primaryParam == 'ATC_ANG_YAW_P') {
        return ['STB_YAW_P', 'Q_A_ANG_YAW_P'];
      }
      return [];
    }

    // ACCEL_MAX参数支持fallback
    List<String> getFallbackAccelMax(String primaryParam) {
      if (primaryParam == 'ATC_ACCEL_RLL_MAX') {
        return ['ATC_ACCEL_R_MAX', 'Q_A_ACCEL_R_MAX'];
      } else if (primaryParam == 'ATC_ACCEL_PIT_MAX') {
        return ['ATC_ACCEL_P_MAX', 'Q_A_ACCEL_P_MAX'];
      } else if (primaryParam == 'ATC_ACCEL_YAW_MAX') {
        return ['ATC_ACCEL_Y_MAX', 'Q_A_ACCEL_Y_MAX'];
      }
      return [];
    }

    return Builder(
      builder: (context) {
        final isSmallScreen = MediaQuery.sizeOf(context).width < 480;
        final isNarrowScreen = FcSettingsUi.isLayoutNarrow(context);

        return Container(
          padding:
              EdgeInsets.all(isNarrowScreen ? (isSmallScreen ? 18 : 16) : 12),
          decoration:
              _buildRefinedSectionDecoration(isNarrowScreen: isNarrowScreen),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildSectionTitle(
                title: title,
                icon: Icons.tune,
                isNarrowScreen: isNarrowScreen,
              ),
              SizedBox(height: isNarrowScreen ? (isSmallScreen ? 18 : 16) : 12),
              _buildResponsiveRow(
                context: context,
                children: [
                  _buildPidInputFieldWithFallback(
                    label: 'P',
                    primaryParam: pParam,
                    fallbackParams: getFallbackP(pParam),
                    parameters: parameters,
                    defaultValue: 0.0,
                  ),
                  _buildPidInputFieldWithFallback(
                    label: _t(zh: '最大加速度 (ACCEL MAX)', en: 'ACCEL MAX'),
                    primaryParam: accelMaxParam,
                    fallbackParams: getFallbackAccelMax(accelMaxParam),
                    parameters: parameters,
                    defaultValue: 0.0,
                  ),
                ],
                spacing: isNarrowScreen ? (isSmallScreen ? 16 : 12) : 8,
              ),
            ],
          ),
        );
      },
    );
  }

  /// 构建自稳PID参数组（支持fallback，用于固定翼垂起）
  Widget _buildAnglePidSectionWithFallback({
    required String title,
    required String pParam,
    required String accelMaxParam,
    required Map<String, dynamic> parameters,
  }) {
    // 根据Mission Planner源码，固定翼垂起可能使用Q_A_ANG_*和Q_A_ACCEL_*参数
    // ATC_ANG_RLL_P -> Q_A_ANG_RLL_P, STB_RLL_P
    // ATC_ACCEL_R_MAX -> Q_A_ACCEL_R_MAX
    String getFallbackP(String primaryParam) {
      if (primaryParam.startsWith('ATC_ANG_')) {
        final suffix = primaryParam.substring(8); // 获取 RLL_P, PIT_P, YAW_P
        final fallbacks = [
          'Q_A_ANG_$suffix',
          'STB_${suffix.substring(0, 3)}_P'
        ];
        for (final fallback in fallbacks) {
          if (parameters.containsKey(fallback)) {
            return fallback;
          }
        }
        return 'Q_A_ANG_$suffix';
      }
      return '';
    }

    String getFallbackAccelMax(String primaryParam) {
      if (primaryParam.startsWith('ATC_ACCEL_')) {
        final suffix = primaryParam.substring(10); // 获取 R_MAX, P_MAX, Y_MAX
        return 'Q_A_ACCEL_$suffix';
      }
      return '';
    }

    // 获取参数值（尝试主参数和fallback参数）
    double getParamValue(
        String primaryParam, String Function(String) getFallback) {
      if (parameters.containsKey(primaryParam)) {
        return parameters[primaryParam]?.toDouble() ?? 0.0;
      }
      final fallback = getFallback(primaryParam);
      if (fallback.isNotEmpty && parameters.containsKey(fallback)) {
        return parameters[fallback]?.toDouble() ?? 0.0;
      }
      // 尝试其他可能的fallback
      if (primaryParam.startsWith('ATC_ANG_')) {
        final suffix = primaryParam.substring(8);
        final altFallback = 'STB_${suffix.substring(0, 3)}_P';
        if (parameters.containsKey(altFallback)) {
          return parameters[altFallback]?.toDouble() ?? 0.0;
        }
      }
      return 0.0;
    }

    final pValue = getParamValue(pParam, getFallbackP);
    final accelMaxValue = getParamValue(accelMaxParam, getFallbackAccelMax);

    return Builder(
      builder: (context) {
        final isSmallScreen = MediaQuery.sizeOf(context).width < 480;
        final isNarrowScreen = FcSettingsUi.isLayoutNarrow(context);

        return Container(
          padding:
              EdgeInsets.all(isNarrowScreen ? (isSmallScreen ? 18 : 16) : 12),
          decoration:
              _buildRefinedSectionDecoration(isNarrowScreen: isNarrowScreen),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildSectionTitle(
                title: title,
                icon: Icons.tune,
                isNarrowScreen: isNarrowScreen,
              ),
              SizedBox(height: isNarrowScreen ? (isSmallScreen ? 18 : 16) : 12),
              _buildResponsiveRow(
                context: context,
                children: [
                  _buildPidInputFieldWithFallback(
                    label: 'P',
                    primaryParam: pParam,
                    fallbackParams: [getFallbackP(pParam)]
                        .where((p) => p.isNotEmpty)
                        .toList(),
                    parameters: parameters,
                    defaultValue: pValue,
                  ),
                  _buildPidInputFieldWithFallback(
                    label: _t(zh: '最大加速度 (ACCEL MAX)', en: 'ACCEL MAX'),
                    primaryParam: accelMaxParam,
                    fallbackParams: [getFallbackAccelMax(accelMaxParam)]
                        .where((p) => p.isNotEmpty)
                        .toList(),
                    parameters: parameters,
                    defaultValue: accelMaxValue,
                  ),
                ],
                spacing: isNarrowScreen ? (isSmallScreen ? 16 : 12) : 8,
              ),
            ],
          ),
        );
      },
    );
  }

  /// 构建悬停PID参数组（P和INPUT TC）
  Widget _buildHoverPidSection({
    required String title,
    required String pParam,
    required String inputTcParam,
    required Map<String, dynamic> parameters,
  }) {
    return Builder(
      builder: (context) {
        final isSmallScreen = MediaQuery.sizeOf(context).width < 480;
        final isNarrowScreen = FcSettingsUi.isLayoutNarrow(context);

        return Container(
          padding:
              EdgeInsets.all(isNarrowScreen ? (isSmallScreen ? 18 : 16) : 12),
          decoration:
              _buildRefinedSectionDecoration(isNarrowScreen: isNarrowScreen),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildSectionTitle(
                title: title,
                icon: Icons.flight_takeoff,
                isNarrowScreen: isNarrowScreen,
              ),
              SizedBox(height: isNarrowScreen ? (isSmallScreen ? 18 : 16) : 12),
              _buildResponsiveRow(
                context: context,
                children: [
                  _buildPidInputField(
                    label: 'P',
                    paramName: pParam,
                    parameters: parameters,
                  ),
                  _buildPidInputField(
                    label: _t(zh: '输入时间常数 (INPUT TC)', en: 'INPUT TC'),
                    paramName: inputTcParam,
                    parameters: parameters,
                  ),
                ],
                spacing: isNarrowScreen ? (isSmallScreen ? 16 : 12) : 8,
              ),
            ],
          ),
        );
      },
    );
  }

  /// 构建悬停PID参数组（支持fallback，用于固定翼垂起）
  Widget _buildHoverPidSectionWithFallback({
    required String title,
    required String pParam,
    required String inputTcParam,
    required Map<String, dynamic> parameters,
  }) {
    // 根据Mission Planner源码，HLD_LAT_P支持fallback: POS_XY_P, PSC_POSXY_P, Q_P_POSXY_P
    double getHldLatPValue() {
      if (parameters.containsKey('HLD_LAT_P')) {
        return parameters['HLD_LAT_P']?.toDouble() ?? 0.0;
      }
      for (final fallback in ['POS_XY_P', 'PSC_POSXY_P', 'Q_P_POSXY_P']) {
        if (parameters.containsKey(fallback)) {
          return parameters[fallback]?.toDouble() ?? 0.0;
        }
      }
      return 0.0;
    }

    // 根据Mission Planner源码，ATC_INPUT_TC支持fallback Q_A_INPUT_TC
    double getInputTcValue() {
      if (parameters.containsKey('ATC_INPUT_TC')) {
        return parameters['ATC_INPUT_TC']?.toDouble() ?? 0.0;
      }
      if (parameters.containsKey('Q_A_INPUT_TC')) {
        return parameters['Q_A_INPUT_TC']?.toDouble() ?? 0.0;
      }
      return 0.0;
    }

    final pValue = pParam == 'HLD_LAT_P'
        ? getHldLatPValue()
        : (parameters[pParam]?.toDouble() ?? 0.0);
    final inputTcValue = getInputTcValue();

    return Builder(
      builder: (context) {
        final isSmallScreen = MediaQuery.sizeOf(context).width < 480;
        final isNarrowScreen = FcSettingsUi.isLayoutNarrow(context);

        return Container(
          padding:
              EdgeInsets.all(isNarrowScreen ? (isSmallScreen ? 18 : 16) : 12),
          decoration:
              _buildRefinedSectionDecoration(isNarrowScreen: isNarrowScreen),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildSectionTitle(
                title: title,
                icon: Icons.flight_takeoff,
                isNarrowScreen: isNarrowScreen,
              ),
              SizedBox(height: isNarrowScreen ? (isSmallScreen ? 18 : 16) : 12),
              _buildResponsiveRow(
                context: context,
                children: [
                  _buildPidInputFieldWithFallback(
                    label: 'P',
                    primaryParam: pParam,
                    fallbackParams: pParam == 'HLD_LAT_P'
                        ? ['POS_XY_P', 'PSC_POSXY_P', 'Q_P_POSXY_P']
                        : [],
                    parameters: parameters,
                    defaultValue: pValue,
                  ),
                  _buildPidInputFieldWithFallback(
                    label: _t(zh: '输入时间常数 (INPUT TC)', en: 'INPUT TC'),
                    primaryParam: inputTcParam,
                    fallbackParams:
                        inputTcParam == 'ATC_INPUT_TC' ? ['Q_A_INPUT_TC'] : [],
                    parameters: parameters,
                    defaultValue: inputTcValue,
                  ),
                ],
                spacing: isNarrowScreen ? (isSmallScreen ? 16 : 12) : 8,
              ),
            ],
          ),
        );
      },
    );
  }

  /// 构建速率PID参数组（P, I, D, I Max, FLTE, FLTD, FLTT）
  /// 支持fallback参数（参考Mission Planner实现）
  Widget _buildRatePidSection({
    required String title,
    required String pParam,
    required String iParam,
    required String dParam,
    required String iMaxParam,
    required String flteParam,
    required String fltdParam,
    required String flttParam,
    required Map<String, dynamic> parameters,
    List<String>? pFallback,
    List<String>? iFallback,
    List<String>? dFallback,
    List<String>? iMaxFallback,
    List<String>? flteFallback,
    List<String>? fltdFallback,
    List<String>? flttFallback,
  }) {
    return Builder(
      builder: (context) {
        final isSmallScreen = MediaQuery.sizeOf(context).width < 480;
        final isNarrowScreen = FcSettingsUi.isLayoutNarrow(context);

        return Container(
          padding:
              EdgeInsets.all(isNarrowScreen ? (isSmallScreen ? 18 : 16) : 12),
          decoration:
              _buildRefinedSectionDecoration(isNarrowScreen: isNarrowScreen),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildSectionTitle(
                title: title,
                icon: Icons.speed,
                isNarrowScreen: isNarrowScreen,
              ),
              SizedBox(height: isNarrowScreen ? (isSmallScreen ? 18 : 16) : 12),
              // 第一行：P, I, D
              // 在手机端，对于3列输入框，使用2列布局
              isNarrowScreen && isSmallScreen
                  ? Column(
                      children: [
                        _buildResponsiveRow(
                          context: context,
                          children: [
                            pFallback != null && pFallback.isNotEmpty
                                ? _buildPidInputFieldWithFallback(
                                    label: 'P',
                                    primaryParam: pParam,
                                    fallbackParams: pFallback,
                                    parameters: parameters,
                                    defaultValue: 0.0,
                                  )
                                : _buildPidInputField(
                                    label: 'P',
                                    paramName: pParam,
                                    parameters: parameters,
                                  ),
                            iFallback != null && iFallback.isNotEmpty
                                ? _buildPidInputFieldWithFallback(
                                    label: 'I',
                                    primaryParam: iParam,
                                    fallbackParams: iFallback,
                                    parameters: parameters,
                                    defaultValue: 0.0,
                                  )
                                : _buildPidInputField(
                                    label: 'I',
                                    paramName: iParam,
                                    parameters: parameters,
                                  ),
                          ],
                          spacing: 12,
                        ),
                        SizedBox(height: 12),
                        dFallback != null && dFallback.isNotEmpty
                            ? _buildPidInputFieldWithFallback(
                                label: 'D',
                                primaryParam: dParam,
                                fallbackParams: dFallback,
                                parameters: parameters,
                                defaultValue: 0.0,
                              )
                            : _buildPidInputField(
                                label: 'D',
                                paramName: dParam,
                                parameters: parameters,
                              ),
                      ],
                    )
                  : _buildResponsiveRow(
                      context: context,
                      children: [
                        pFallback != null && pFallback.isNotEmpty
                            ? _buildPidInputFieldWithFallback(
                                label: 'P',
                                primaryParam: pParam,
                                fallbackParams: pFallback,
                                parameters: parameters,
                                defaultValue: 0.0,
                              )
                            : _buildPidInputField(
                                label: 'P',
                                paramName: pParam,
                                parameters: parameters,
                              ),
                        iFallback != null && iFallback.isNotEmpty
                            ? _buildPidInputFieldWithFallback(
                                label: 'I',
                                primaryParam: iParam,
                                fallbackParams: iFallback,
                                parameters: parameters,
                                defaultValue: 0.0,
                              )
                            : _buildPidInputField(
                                label: 'I',
                                paramName: iParam,
                                parameters: parameters,
                              ),
                        _buildPidInputField(
                          label: 'D',
                          paramName: dParam,
                          parameters: parameters,
                        ),
                      ],
                      spacing: isNarrowScreen ? (isSmallScreen ? 12 : 10) : 8,
                    ),
              SizedBox(height: isNarrowScreen ? (isSmallScreen ? 16 : 12) : 8),
              // 第二行：I Max, FLTE, FLTD, FLTT
              // 在手机端，对于4列输入框，使用2列布局
              isNarrowScreen && isSmallScreen
                  ? Column(
                      children: [
                        _buildResponsiveRow(
                          context: context,
                          children: [
                            iMaxFallback != null && iMaxFallback.isNotEmpty
                                ? _buildPidInputFieldWithFallback(
                                    label: _t(zh: '积分上限 (I Max)', en: 'I Max'),
                                    primaryParam: iMaxParam,
                                    fallbackParams: iMaxFallback,
                                    parameters: parameters,
                                    defaultValue: 0.0,
                                  )
                                : _buildPidInputField(
                                    label: _t(zh: '积分上限 (I Max)', en: 'I Max'),
                                    paramName: iMaxParam,
                                    parameters: parameters,
                                  ),
                            flteFallback != null && flteFallback.isNotEmpty
                                ? _buildPidInputFieldWithFallback(
                                    label: _t(zh: '误差滤波 (FLTE)', en: 'FLTE'),
                                    primaryParam: flteParam,
                                    fallbackParams: flteFallback,
                                    parameters: parameters,
                                    defaultValue: 0.0,
                                  )
                                : _buildPidInputField(
                                    label: _t(zh: '误差滤波 (FLTE)', en: 'FLTE'),
                                    paramName: flteParam,
                                    parameters: parameters,
                                  ),
                          ],
                          spacing: 12,
                        ),
                        SizedBox(height: 12),
                        _buildResponsiveRow(
                          context: context,
                          children: [
                            fltdFallback != null && fltdFallback.isNotEmpty
                                ? _buildPidInputFieldWithFallback(
                                    label: _t(zh: '微分滤波 (FLTD)', en: 'FLTD'),
                                    primaryParam: fltdParam,
                                    fallbackParams: fltdFallback,
                                    parameters: parameters,
                                    defaultValue: 0.0,
                                  )
                                : _buildPidInputField(
                                    label: _t(zh: '微分滤波 (FLTD)', en: 'FLTD'),
                                    paramName: fltdParam,
                                    parameters: parameters,
                                  ),
                            flttFallback != null && flttFallback.isNotEmpty
                                ? _buildPidInputFieldWithFallback(
                                    label: _t(zh: '目标滤波 (FLTT)', en: 'FLTT'),
                                    primaryParam: flttParam,
                                    fallbackParams: flttFallback,
                                    parameters: parameters,
                                    defaultValue: 0.0,
                                  )
                                : _buildPidInputField(
                                    label: _t(zh: '目标滤波 (FLTT)', en: 'FLTT'),
                                    paramName: flttParam,
                                    parameters: parameters,
                                  ),
                          ],
                          spacing: 12,
                        ),
                      ],
                    )
                  : _buildResponsiveRow(
                      context: context,
                      children: [
                        iMaxFallback != null && iMaxFallback.isNotEmpty
                            ? _buildPidInputFieldWithFallback(
                                label: _t(zh: '积分上限 (I Max)', en: 'I Max'),
                                primaryParam: iMaxParam,
                                fallbackParams: iMaxFallback,
                                parameters: parameters,
                                defaultValue: 0.0,
                              )
                            : _buildPidInputField(
                                label: _t(zh: '积分上限 (I Max)', en: 'I Max'),
                                paramName: iMaxParam,
                                parameters: parameters,
                              ),
                        flteFallback != null && flteFallback.isNotEmpty
                            ? _buildPidInputFieldWithFallback(
                                label: _t(zh: '误差滤波 (FLTE)', en: 'FLTE'),
                                primaryParam: flteParam,
                                fallbackParams: flteFallback,
                                parameters: parameters,
                                defaultValue: 0.0,
                              )
                            : _buildPidInputField(
                                label: _t(zh: '误差滤波 (FLTE)', en: 'FLTE'),
                                paramName: flteParam,
                                parameters: parameters,
                              ),
                        fltdFallback != null && fltdFallback.isNotEmpty
                            ? _buildPidInputFieldWithFallback(
                                label: _t(zh: '微分滤波 (FLTD)', en: 'FLTD'),
                                primaryParam: fltdParam,
                                fallbackParams: fltdFallback,
                                parameters: parameters,
                                defaultValue: 0.0,
                              )
                            : _buildPidInputField(
                                label: _t(zh: '微分滤波 (FLTD)', en: 'FLTD'),
                                paramName: fltdParam,
                                parameters: parameters,
                              ),
                        flttFallback != null && flttFallback.isNotEmpty
                            ? _buildPidInputFieldWithFallback(
                                label: _t(zh: '目标滤波 (FLTT)', en: 'FLTT'),
                                primaryParam: flttParam,
                                fallbackParams: flttFallback,
                                parameters: parameters,
                                defaultValue: 0.0,
                              )
                            : _buildPidInputField(
                                label: _t(zh: '目标滤波 (FLTT)', en: 'FLTT'),
                                paramName: flttParam,
                                parameters: parameters,
                              ),
                      ],
                      spacing: isNarrowScreen ? (isSmallScreen ? 12 : 10) : 8,
                    ),
            ],
          ),
        );
      },
    );
  }

  /// 构建速率PID参数组（支持fallback，用于固定翼垂起）
  Widget _buildRatePidSectionWithFallback({
    required String title,
    required String pParam,
    required String iParam,
    required String dParam,
    required String iMaxParam,
    required String flteParam,
    required String fltdParam,
    required String flttParam,
    required Map<String, dynamic> parameters,
  }) {
    // 根据Mission Planner源码，Q_A_RAT_*参数支持ATC_RAT_*作为fallback
    String getFallbackParam(String primaryParam) {
      if (primaryParam.startsWith('Q_A_RAT_')) {
        return primaryParam.replaceFirst('Q_A_RAT_', 'ATC_RAT_');
      }
      return '';
    }

    // 获取参数值（尝试主参数和fallback参数）
    double getParamValue(String primaryParam) {
      if (parameters.containsKey(primaryParam)) {
        return parameters[primaryParam]?.toDouble() ?? 0.0;
      }
      final fallback = getFallbackParam(primaryParam);
      if (fallback.isNotEmpty && parameters.containsKey(fallback)) {
        return parameters[fallback]?.toDouble() ?? 0.0;
      }
      return 0.0;
    }

    final pValue = getParamValue(pParam);
    final iValue = getParamValue(iParam);
    final dValue = getParamValue(dParam);
    final iMaxValue = getParamValue(iMaxParam);
    final flteValue = getParamValue(flteParam);
    final fltdValue = getParamValue(fltdParam);
    final flttValue = getParamValue(flttParam);

    return Builder(
      builder: (context) {
        final isSmallScreen = MediaQuery.sizeOf(context).width < 480;
        final isNarrowScreen = FcSettingsUi.isLayoutNarrow(context);

        return Container(
          padding:
              EdgeInsets.all(isNarrowScreen ? (isSmallScreen ? 18 : 16) : 12),
          decoration:
              _buildRefinedSectionDecoration(isNarrowScreen: isNarrowScreen),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildSectionTitle(
                title: title,
                icon: Icons.speed,
                isNarrowScreen: isNarrowScreen,
              ),
              SizedBox(height: isNarrowScreen ? (isSmallScreen ? 18 : 16) : 12),
              // 第一行：P, I, D
              // 在手机端，对于3列输入框，使用2列布局
              isNarrowScreen && isSmallScreen
                  ? Column(
                      children: [
                        _buildResponsiveRow(
                          context: context,
                          children: [
                            _buildPidInputFieldWithFallback(
                              label: 'P',
                              primaryParam: pParam,
                              fallbackParams: [getFallbackParam(pParam)]
                                  .where((p) => p.isNotEmpty)
                                  .toList(),
                              parameters: parameters,
                              defaultValue: pValue,
                            ),
                            _buildPidInputFieldWithFallback(
                              label: 'I',
                              primaryParam: iParam,
                              fallbackParams: [getFallbackParam(iParam)]
                                  .where((p) => p.isNotEmpty)
                                  .toList(),
                              parameters: parameters,
                              defaultValue: iValue,
                            ),
                          ],
                          spacing: 12,
                        ),
                        SizedBox(height: 12),
                        _buildPidInputFieldWithFallback(
                          label: 'D',
                          primaryParam: dParam,
                          fallbackParams: [getFallbackParam(dParam)]
                              .where((p) => p.isNotEmpty)
                              .toList(),
                          parameters: parameters,
                          defaultValue: dValue,
                        ),
                      ],
                    )
                  : _buildResponsiveRow(
                      context: context,
                      children: [
                        _buildPidInputFieldWithFallback(
                          label: 'P',
                          primaryParam: pParam,
                          fallbackParams: [getFallbackParam(pParam)]
                              .where((p) => p.isNotEmpty)
                              .toList(),
                          parameters: parameters,
                          defaultValue: pValue,
                        ),
                        _buildPidInputFieldWithFallback(
                          label: 'I',
                          primaryParam: iParam,
                          fallbackParams: [getFallbackParam(iParam)]
                              .where((p) => p.isNotEmpty)
                              .toList(),
                          parameters: parameters,
                          defaultValue: iValue,
                        ),
                        _buildPidInputFieldWithFallback(
                          label: 'D',
                          primaryParam: dParam,
                          fallbackParams: [getFallbackParam(dParam)]
                              .where((p) => p.isNotEmpty)
                              .toList(),
                          parameters: parameters,
                          defaultValue: dValue,
                        ),
                      ],
                      spacing: isNarrowScreen ? (isSmallScreen ? 12 : 10) : 8,
                    ),
              SizedBox(height: isNarrowScreen ? (isSmallScreen ? 16 : 12) : 8),
              // 第二行：I Max, FLTE (2列布局)
              _buildResponsiveRow(
                context: context,
                children: [
                  _buildPidInputFieldWithFallback(
                    label: _t(zh: '积分上限 (I Max)', en: 'I Max'),
                    primaryParam: iMaxParam,
                    fallbackParams: [getFallbackParam(iMaxParam)]
                        .where((p) => p.isNotEmpty)
                        .toList(),
                    parameters: parameters,
                    defaultValue: iMaxValue,
                  ),
                  _buildPidInputFieldWithFallback(
                    label: _t(zh: '误差滤波 (FLTE)', en: 'FLTE'),
                    primaryParam: flteParam,
                    fallbackParams: [getFallbackParam(flteParam)]
                        .where((p) => p.isNotEmpty)
                        .toList(),
                    parameters: parameters,
                    defaultValue: flteValue,
                  ),
                ],
                spacing: isNarrowScreen ? (isSmallScreen ? 16 : 12) : 8,
              ),
              SizedBox(height: isNarrowScreen ? (isSmallScreen ? 16 : 12) : 8),
              // 第三行：FLTD, FLTT (2列布局)
              _buildResponsiveRow(
                context: context,
                children: [
                  _buildPidInputFieldWithFallback(
                    label: _t(zh: '微分滤波 (FLTD)', en: 'FLTD'),
                    primaryParam: fltdParam,
                    fallbackParams: [getFallbackParam(fltdParam)]
                        .where((p) => p.isNotEmpty)
                        .toList(),
                    parameters: parameters,
                    defaultValue: fltdValue,
                  ),
                  _buildPidInputFieldWithFallback(
                    label: _t(zh: '目标滤波 (FLTT)', en: 'FLTT'),
                    primaryParam: flttParam,
                    fallbackParams: [getFallbackParam(flttParam)]
                        .where((p) => p.isNotEmpty)
                        .toList(),
                    parameters: parameters,
                    defaultValue: flttValue,
                  ),
                ],
                spacing: isNarrowScreen ? (isSmallScreen ? 16 : 12) : 8,
              ),
            ],
          ),
        );
      },
    );
  }

  /// 构建悬停速率PID参数组（P, I, D, I Max）
  /// 根据Mission Planner源码，支持fallback参数
  Widget _buildHoverRatePidSection({
    required String title,
    required String pParam,
    required String iParam,
    required String dParam,
    required String iMaxParam,
    required Map<String, dynamic> parameters,
  }) {
    // 根据Mission Planner源码，THR_RATE_P支持fallback: VEL_Z_P, PSC_VELZ_P, Q_P_VELZ_P
    // THR_RATE_I, THR_RATE_D, THR_RATE_IMAX可能也有对应的fallback
    List<String> getFallbackParams(String primaryParam) {
      if (primaryParam == 'THR_RATE_P') {
        return ['VEL_Z_P', 'PSC_VELZ_P', 'Q_P_VELZ_P'];
      } else if (primaryParam == 'THR_RATE_I') {
        return ['VEL_Z_I', 'PSC_VELZ_I', 'Q_P_VELZ_I'];
      } else if (primaryParam == 'THR_RATE_D') {
        return ['VEL_Z_D', 'PSC_VELZ_D', 'Q_P_VELZ_D'];
      } else if (primaryParam == 'THR_RATE_IMAX') {
        return ['VEL_Z_IMAX', 'PSC_VELZ_IMAX', 'Q_P_VELZ_IMAX'];
      }
      return [];
    }

    return Builder(
      builder: (context) {
        final isSmallScreen = MediaQuery.sizeOf(context).width < 480;
        final isNarrowScreen = FcSettingsUi.isLayoutNarrow(context);

        return Container(
          padding:
              EdgeInsets.all(isNarrowScreen ? (isSmallScreen ? 18 : 16) : 12),
          decoration:
              _buildRefinedSectionDecoration(isNarrowScreen: isNarrowScreen),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildSectionTitle(
                title: title,
                icon: Icons.speed,
                isNarrowScreen: isNarrowScreen,
              ),
              SizedBox(height: isNarrowScreen ? (isSmallScreen ? 18 : 16) : 12),
              _buildResponsiveRow(
                context: context,
                children: [
                  _buildPidInputFieldWithFallback(
                    label: 'P',
                    primaryParam: pParam,
                    fallbackParams: getFallbackParams(pParam),
                    parameters: parameters,
                    defaultValue: 0.0,
                  ),
                  _buildPidInputFieldWithFallback(
                    label: 'I',
                    primaryParam: iParam,
                    fallbackParams: getFallbackParams(iParam),
                    parameters: parameters,
                    defaultValue: 0.0,
                  ),
                  _buildPidInputFieldWithFallback(
                    label: 'D',
                    primaryParam: dParam,
                    fallbackParams: getFallbackParams(dParam),
                    parameters: parameters,
                    defaultValue: 0.0,
                  ),
                  _buildPidInputFieldWithFallback(
                    label: _t(zh: '积分上限 (I Max)', en: 'I Max'),
                    primaryParam: iMaxParam,
                    fallbackParams: getFallbackParams(iMaxParam),
                    parameters: parameters,
                    defaultValue: 0.0,
                  ),
                ],
                spacing: isNarrowScreen ? (isSmallScreen ? 16 : 12) : 8,
              ),
            ],
          ),
        );
      },
    );
  }

  /// 构建悬停速率PID参数组（用于固定翼垂起，支持fallback参数）
  Widget _buildHoverRatePidSectionWithFallback({
    required String title,
    required String pParam,
    required String iParam,
    required String dParam,
    required String iMaxParam,
    required Map<String, dynamic> parameters,
  }) {
    // 获取参数值（尝试主参数和fallback参数）
    double getParamValue(String primaryParam, List<String> fallbackParams) {
      if (parameters.containsKey(primaryParam)) {
        final value = parameters[primaryParam]?.toDouble();
        if (value != null) {
          return value;
        }
      }
      for (final fallback in fallbackParams) {
        if (parameters.containsKey(fallback)) {
          final value = parameters[fallback]?.toDouble();
          if (value != null) {
            return value;
          }
        }
      }
      return 0.0;
    }

    final pValue =
        getParamValue(pParam, ['LOITER_LAT_P', 'VEL_XY_P', 'PSC_VELXY_P']);
    final iValue =
        getParamValue(iParam, ['LOITER_LAT_I', 'VEL_XY_I', 'PSC_VELXY_I']);
    final dValue = getParamValue(dParam, ['LOITER_LAT_D', 'PSC_VELXY_D']);
    final iMaxValue = getParamValue(
        iMaxParam, ['LOITER_LAT_IMAX', 'VEL_XY_IMAX', 'PSC_VELXY_IMAX']);

    return Builder(
      builder: (context) {
        final isSmallScreen = MediaQuery.sizeOf(context).width < 480;
        final isNarrowScreen = FcSettingsUi.isLayoutNarrow(context);

        return Container(
          padding:
              EdgeInsets.all(isNarrowScreen ? (isSmallScreen ? 18 : 16) : 12),
          decoration:
              _buildRefinedSectionDecoration(isNarrowScreen: isNarrowScreen),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildSectionTitle(
                title: title,
                icon: Icons.speed,
                isNarrowScreen: isNarrowScreen,
              ),
              SizedBox(height: isNarrowScreen ? (isSmallScreen ? 18 : 16) : 12),
              _buildResponsiveRow(
                children: [
                  _buildPidInputFieldWithFallback(
                    label: 'P',
                    primaryParam: pParam,
                    fallbackParams: ['LOITER_LAT_P', 'VEL_XY_P', 'PSC_VELXY_P'],
                    parameters: parameters,
                    defaultValue: pValue,
                  ),
                  _buildPidInputFieldWithFallback(
                    label: 'I',
                    primaryParam: iParam,
                    fallbackParams: ['LOITER_LAT_I', 'VEL_XY_I', 'PSC_VELXY_I'],
                    parameters: parameters,
                    defaultValue: iValue,
                  ),
                  _buildPidInputFieldWithFallback(
                    label: 'D',
                    primaryParam: dParam,
                    fallbackParams: ['LOITER_LAT_D', 'PSC_VELXY_D'],
                    parameters: parameters,
                    defaultValue: dValue,
                  ),
                  _buildPidInputFieldWithFallback(
                    label: _t(zh: '积分上限 (I Max)', en: 'I Max'),
                    primaryParam: iMaxParam,
                    fallbackParams: [
                      'LOITER_LAT_IMAX',
                      'VEL_XY_IMAX',
                      'PSC_VELXY_IMAX'
                    ],
                    parameters: parameters,
                    defaultValue: iMaxValue,
                  ),
                ],
                spacing: isNarrowScreen ? 12 : 8,
                context: context,
              ),
            ],
          ),
        );
      },
    );
  }

  /// 构建Basic Filters参数组（Gyro和Accel）
  Widget _buildBasicFiltersSection(Map<String, dynamic> parameters) {
    return Builder(
      builder: (context) {
        final isSmallScreen = MediaQuery.sizeOf(context).width < 480;
        final isNarrowScreen = FcSettingsUi.isLayoutNarrow(context);

        return Container(
          padding:
              EdgeInsets.all(isNarrowScreen ? (isSmallScreen ? 18 : 16) : 12),
          decoration:
              _buildRefinedSectionDecoration(isNarrowScreen: isNarrowScreen),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildSectionTitle(
                title: _t(zh: '基础滤波', en: 'Basic Filters'),
                icon: Icons.filter_alt,
                isNarrowScreen: isNarrowScreen,
              ),
              SizedBox(height: isNarrowScreen ? (isSmallScreen ? 18 : 16) : 12),
              _buildResponsiveRow(
                context: context,
                children: [
                  _buildPidInputFieldWithFallback(
                    label: _t(zh: '陀螺仪滤波', en: 'Gyro'),
                    primaryParam: 'INS_GYRO_FILTER',
                    fallbackParams: ['INS_GYRO_FILT'],
                    parameters: parameters,
                    defaultValue: parameters['INS_GYRO_FILTER']?.toDouble() ??
                        parameters['INS_GYRO_FILT']?.toDouble() ??
                        0.0,
                  ),
                  _buildPidInputFieldWithFallback(
                    label: _t(zh: '加速度计滤波', en: 'Accel'),
                    primaryParam: 'INS_ACCEL_FILTER',
                    fallbackParams: ['INS_ACCEL_FILT'],
                    parameters: parameters,
                    defaultValue: parameters['INS_ACCEL_FILTER']?.toDouble() ??
                        parameters['INS_ACCEL_FILT']?.toDouble() ??
                        0.0,
                  ),
                ],
                spacing: isNarrowScreen ? (isSmallScreen ? 16 : 12) : 8,
              ),
            ],
          ),
        );
      },
    );
  }

  /// 构建油门加速度参数组
  Widget _buildThrottleAccelSection(Map<String, dynamic> parameters) {
    // 根据Mission Planner源码，THR_ACCEL_*支持多个fallback
    double getThrAccelValue(String suffix) {
      final primary = 'THR_ACCEL_$suffix';
      if (parameters.containsKey(primary)) {
        return parameters[primary]?.toDouble() ?? 0.0;
      }
      for (final fallback in [
        'ACCEL_Z_$suffix',
        'PSC_ACCZ_$suffix',
        'Q_P_ACCZ_$suffix'
      ]) {
        if (parameters.containsKey(fallback)) {
          return parameters[fallback]?.toDouble() ?? 0.0;
        }
      }
      return 0.0;
    }

    final pValue = getThrAccelValue('P');
    final iValue = getThrAccelValue('I');
    final dValue = getThrAccelValue('D');
    final iMaxValue = getThrAccelValue('IMAX');

    return Builder(
      builder: (context) {
        final isSmallScreen = MediaQuery.sizeOf(context).width < 480;
        final isNarrowScreen = FcSettingsUi.isLayoutNarrow(context);

        return Container(
          padding:
              EdgeInsets.all(isNarrowScreen ? (isSmallScreen ? 18 : 16) : 12),
          decoration:
              _buildRefinedSectionDecoration(isNarrowScreen: isNarrowScreen),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildSectionTitle(
                title: AppLocalizations.of(context)!.throttleAcceleration,
                icon: Icons.speed,
                isNarrowScreen: isNarrowScreen,
              ),
              SizedBox(height: isNarrowScreen ? (isSmallScreen ? 18 : 16) : 12),
              Row(
                children: [
                  Expanded(
                    child: _buildPidInputFieldWithFallback(
                      label: 'P',
                      primaryParam: 'THR_ACCEL_P',
                      fallbackParams: ['ACCEL_Z_P', 'PSC_ACCZ_P', 'Q_P_ACCZ_P'],
                      parameters: parameters,
                      defaultValue: pValue,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildPidInputFieldWithFallback(
                      label: 'I',
                      primaryParam: 'THR_ACCEL_I',
                      fallbackParams: ['ACCEL_Z_I', 'PSC_ACCZ_I', 'Q_P_ACCZ_I'],
                      parameters: parameters,
                      defaultValue: iValue,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _buildPidInputFieldWithFallback(
                      label: 'D',
                      primaryParam: 'THR_ACCEL_D',
                      fallbackParams: ['ACCEL_Z_D', 'PSC_ACCZ_D', 'Q_P_ACCZ_D'],
                      parameters: parameters,
                      defaultValue: dValue,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildPidInputFieldWithFallback(
                      label: _t(zh: '积分上限 (I Max)', en: 'I Max'),
                      primaryParam: 'THR_ACCEL_IMAX',
                      fallbackParams: [
                        'ACCEL_Z_IMAX',
                        'PSC_ACCZ_IMAX',
                        'Q_P_ACCZ_IMAX'
                      ],
                      parameters: parameters,
                      defaultValue: iMaxValue,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ); // closes Container return statement
      }, // closes builder function
    ); // closes Builder widget and return statement
  }

  /// 构建油门速率参数组
  Widget _buildThrottleRateSection(Map<String, dynamic> parameters) {
    // 根据Mission Planner源码，THR_RATE_P支持多个fallback
    double getThrRatePValue() {
      if (parameters.containsKey('THR_RATE_P')) {
        return parameters['THR_RATE_P']?.toDouble() ?? 0.0;
      }
      for (final fallback in ['VEL_Z_P', 'PSC_VELZ_P', 'Q_VELZ_P']) {
        if (parameters.containsKey(fallback)) {
          return parameters[fallback]?.toDouble() ?? 0.0;
        }
      }
      return 0.0;
    }

    final pValue = getThrRatePValue();

    return Builder(
      builder: (context) {
        final isSmallScreen = MediaQuery.sizeOf(context).width < 480;
        final isNarrowScreen = FcSettingsUi.isLayoutNarrow(context);

        return Container(
          padding:
              EdgeInsets.all(isNarrowScreen ? (isSmallScreen ? 18 : 16) : 12),
          decoration:
              _buildRefinedSectionDecoration(isNarrowScreen: isNarrowScreen),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildSectionTitle(
                title: AppLocalizations.of(context)!.throttleRate,
                icon: Icons.speed,
                isNarrowScreen: isNarrowScreen,
              ),
              SizedBox(height: isNarrowScreen ? (isSmallScreen ? 18 : 16) : 12),
              Row(
                children: [
                  Expanded(
                    child: _buildPidInputFieldWithFallback(
                      label: 'P',
                      primaryParam: 'THR_RATE_P',
                      fallbackParams: ['VEL_Z_P', 'PSC_VELZ_P', 'Q_VELZ_P'],
                      parameters: parameters,
                      defaultValue: pValue,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _buildPidInputField(
                      label: AppLocalizations.of(context)!.min,
                      paramName: 'THR_MIN',
                      parameters: parameters,
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  /// 构建高度保持参数组
  Widget _buildAltitudeHoldSection(Map<String, dynamic> parameters) {
    // 根据Mission Planner源码，THR_ALT_P支持多个fallback
    double getThrAltPValue() {
      if (parameters.containsKey('THR_ALT_P')) {
        return parameters['THR_ALT_P']?.toDouble() ?? 0.0;
      }
      for (final fallback in [
        'POS_Z_P',
        'PSC_POSZ_P',
        'Q_P_POSZ_P',
        'ALT_HOLD_RTL'
      ]) {
        if (parameters.containsKey(fallback)) {
          return parameters[fallback]?.toDouble() ?? 0.0;
        }
      }
      return 0.0;
    }

    final pValue = getThrAltPValue();

    return Builder(
      builder: (context) {
        final isSmallScreen = MediaQuery.sizeOf(context).width < 480;
        final isNarrowScreen = FcSettingsUi.isLayoutNarrow(context);

        return Container(
          padding:
              EdgeInsets.all(isNarrowScreen ? (isSmallScreen ? 18 : 16) : 12),
          decoration:
              _buildRefinedSectionDecoration(isNarrowScreen: isNarrowScreen),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildSectionTitle(
                title: AppLocalizations.of(context)!.altitudeHold,
                icon: Icons.height,
                isNarrowScreen: isNarrowScreen,
              ),
              SizedBox(height: isNarrowScreen ? (isSmallScreen ? 18 : 16) : 12),
              Row(
                children: [
                  Expanded(
                    child: _buildPidInputFieldWithFallback(
                      label: 'P',
                      primaryParam: 'THR_ALT_P',
                      fallbackParams: [
                        'POS_Z_P',
                        'PSC_POSZ_P',
                        'Q_P_POSZ_P',
                        'ALT_HOLD_RTL'
                      ],
                      parameters: parameters,
                      defaultValue: pValue,
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  /// 构建航点导航参数组
  Widget _buildWaypointNavSection(Map<String, dynamic> parameters) {
    // 根据Mission Planner源码，WPNAV_*支持多个fallback
    double getWpNavValue(String primaryParam, List<String> fallbackParams) {
      if (parameters.containsKey(primaryParam)) {
        return parameters[primaryParam]?.toDouble() ?? 0.0;
      }
      for (final fallback in fallbackParams) {
        if (parameters.containsKey(fallback)) {
          return parameters[fallback]?.toDouble() ?? 0.0;
        }
      }
      return 0.0;
    }

    final speedValue = getWpNavValue('WPNAV_SPEED', ['Q_WP_SPEED']);
    final radiusValue = getWpNavValue('WPNAV_RADIUS', ['Q_WP_RADIUS']);
    final speedUpValue = getWpNavValue('WPNAV_SPEED_UP', ['Q_WP_SPEED_UP']);
    final speedDnValue = getWpNavValue('WPNAV_SPEED_DN', ['Q_WP_SPEED_DN']);
    final loiterSpeedValue =
        getWpNavValue('WPNAV_LOITER_SPEED', ['LOIT_SPEED', 'Q_LOIT_SPEED']);

    return Builder(
      builder: (context) {
        final isSmallScreen = MediaQuery.sizeOf(context).width < 480;
        final isNarrowScreen = FcSettingsUi.isLayoutNarrow(context);

        return Container(
          padding:
              EdgeInsets.all(isNarrowScreen ? (isSmallScreen ? 18 : 16) : 12),
          decoration:
              _buildRefinedSectionDecoration(isNarrowScreen: isNarrowScreen),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildSectionTitle(
                title: AppLocalizations.of(context)!.waypointNavigationCms,
                icon: Icons.navigation,
                isNarrowScreen: isNarrowScreen,
              ),
              SizedBox(height: isNarrowScreen ? (isSmallScreen ? 18 : 16) : 12),
              Row(
                children: [
                  Expanded(
                    child: _buildPidInputFieldWithFallback(
                      label: AppLocalizations.of(context)!.speed,
                      primaryParam: 'WPNAV_SPEED',
                      fallbackParams: ['Q_WP_SPEED'],
                      parameters: parameters,
                      defaultValue: speedValue,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildPidInputFieldWithFallback(
                      label: AppLocalizations.of(context)!.radius,
                      primaryParam: 'WPNAV_RADIUS',
                      fallbackParams: ['Q_WP_RADIUS'],
                      parameters: parameters,
                      defaultValue: radiusValue,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _buildPidInputFieldWithFallback(
                      label: AppLocalizations.of(context)!.climbSpeed,
                      primaryParam: 'WPNAV_SPEED_UP',
                      fallbackParams: ['Q_WP_SPEED_UP'],
                      parameters: parameters,
                      defaultValue: speedUpValue,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildPidInputFieldWithFallback(
                      label: AppLocalizations.of(context)!.descentSpeed,
                      primaryParam: 'WPNAV_SPEED_DN',
                      fallbackParams: ['Q_WP_SPEED_DN'],
                      parameters: parameters,
                      defaultValue: speedDnValue,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _buildPidInputFieldWithFallback(
                      label: AppLocalizations.of(context)!.loiterSpeed,
                      primaryParam: 'WPNAV_LOITER_SPEED',
                      fallbackParams: ['LOIT_SPEED', 'Q_LOIT_SPEED'],
                      parameters: parameters,
                      defaultValue: loiterSpeedValue,
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

/// 独立的PID输入框Widget，用于防止父widget重建时刷新输入框
class _PidInputFieldWidget extends StatefulWidget {
  final String label;
  final String paramName;
  final double currentValue; // 显示值（已Applyscale转换）
  final double rawValue; // 原始参数值（用于更新检测）
  final bool needsScale; // 是否需要scale转换
  final double scale; // scale值（100或10，参考MP源码）
  final Future<bool> Function(String, double) setParameterSync;
  final String Function(double) formatValue;
  final void Function(String, double) onValueChanged; // 更新本地缓存的回调
  /// 为 false 时：失焦/回车仅更新待保存，不写入飞控（需用户点击“保存”按钮）
  final bool writeToFcOnBlur;

  /// 与 [PidSettings._pidLocalCacheGeneration] 同步；变化时表示飞控已刷新，强制更新输入框文案。
  final int displayEpoch;

  const _PidInputFieldWidget({
    required this.label,
    required this.paramName,
    required this.currentValue,
    required this.rawValue,
    required this.needsScale,
    required this.scale,
    this.displayEpoch = 0,
    required this.setParameterSync,
    required this.formatValue,
    required this.onValueChanged,
    this.writeToFcOnBlur = true,
  });

  @override
  State<_PidInputFieldWidget> createState() => _PidInputFieldWidgetState();
}

class _PidInputFieldWidgetState extends State<_PidInputFieldWidget> {
  late TextEditingController _controller;
  late FocusNode _focusNode;
  double _lastValue = 0.0;
  bool _isUserEditing = false; // 标记用户是否正在编辑

  @override
  void initState() {
    super.initState();
    _lastValue = widget.currentValue;
    _controller = TextEditingController(
      text: widget.formatValue(widget.currentValue),
    );
    _focusNode = FocusNode();

    // 监听焦点变化，在失去焦点时更新值
    _focusNode.addListener(_onFocusChange);
  }

  @override
  void didUpdateWidget(_PidInputFieldWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!mounted) return;

    if (widget.displayEpoch != oldWidget.displayEpoch) {
      _isUserEditing = false;
      _lastValue = widget.currentValue;
      final newValueStr = widget.formatValue(widget.currentValue);
      if (_controller.text != newValueStr) {
        _controller.text = newValueStr;
      }
      return;
    }

    // 只有在输入框未聚焦、用户没有正在编辑且原始值真正改变时才更新
    // 使用rawValue进行比较，因为currentValue可能因为scale转换而不同
    if (!_focusNode.hasFocus &&
        !_isUserEditing &&
        (widget.rawValue - oldWidget.rawValue).abs() > 0.0001) {
      _lastValue = widget.currentValue;
      final newValueStr = widget.formatValue(widget.currentValue);
      if (_controller.text != newValueStr) {
        _controller.text = newValueStr;
      }
    }
  }

  void _onFocusChange() {
    if (!mounted) return;
    // writeToFcOnBlur 模式下由 onEditingComplete/onSubmitted 负责保存，避免竞态覆盖
    if (widget.writeToFcOnBlur) return;
    // 当失去焦点时，检查值是否需要更新
    if (!_focusNode.hasFocus) {
      // 只有在用户没有正在编辑时，才检查是否需要更新
      // 如果用户正在编辑，onEditingComplete会处理保存和重置标志
      if (!_isUserEditing) {
        // 先保存用户输入的值
        final userInputValue = double.tryParse(_controller.text.trim());
        if (userInputValue != null) {
          // 如果需要scale转换，将显示值转换为参数值
          final paramValue = widget.needsScale
              ? userInputValue * widget.scale
              : userInputValue;
          // 将参数值转换回显示值
          final displayValue =
              widget.needsScale ? paramValue / widget.scale : paramValue;
          _lastValue = displayValue;
        }

        // 然后检查是否需要更新（只有当provider的值与用户输入的值不同时才更新）
        // 使用currentValue（已经Apply了scale转换的显示值）
        if ((widget.currentValue - _lastValue).abs() > 0.0001) {
          _lastValue = widget.currentValue;
          final newValueStr = widget.formatValue(widget.currentValue);
          if (_controller.text != newValueStr) {
            _controller.text = newValueStr;
          }
        }
      }
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChange);
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 使用MediaQuery而不是LayoutBuilder，避免与IntrinsicHeight冲突
    final isSmallScreen = MediaQuery.sizeOf(context).width < 480;
    final isNarrowScreen = FcSettingsUi.isLayoutNarrow(context);

    final field = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          widget.label,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurface,
            fontSize: 14,
          ),
        ),
        SizedBox(height: isNarrowScreen ? (isSmallScreen ? 6 : 5) : 4),
        TextField(
          controller: _controller,
          focusNode: _focusNode,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurface,
            fontSize: isNarrowScreen ? (isSmallScreen ? 16 : 15) : 12,
          ),
          decoration: InputDecoration(
            filled: true,
            fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AgcRadius.sm),
              borderSide: BorderSide(
                  color: Theme.of(context)
                      .colorScheme
                      .outlineVariant
                      .withValues(alpha: 0.3)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AgcRadius.sm),
              borderSide: BorderSide(
                  color: Theme.of(context)
                      .colorScheme
                      .outlineVariant
                      .withValues(alpha: 0.3)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AgcRadius.sm),
              borderSide: const BorderSide(color: AgcStatus.info, width: 2),
            ),
            contentPadding: EdgeInsets.symmetric(
              horizontal: isNarrowScreen ? (isSmallScreen ? 16 : 14) : 8,
              vertical: isNarrowScreen ? (isSmallScreen ? 14 : 12) : 8,
            ),
          ),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (value) {
            _isUserEditing = true;
            // 手动保存模式：每次输入都回写待保存，便于点击“保存”时能拿到当前值
            if (!widget.writeToFcOnBlur) {
              final displayValue = double.tryParse(value.trim());
              if (displayValue != null) {
                final paramValue = widget.needsScale
                    ? displayValue * widget.scale
                    : displayValue;
                widget.onValueChanged(widget.paramName, paramValue);
              }
            }
          },
          onSubmitted: (value) async {
            if (!mounted) return;
            _isUserEditing = true;
            final displayValue = double.tryParse(value.trim());
            if (displayValue != null) {
              final paramValue = widget.needsScale
                  ? displayValue * widget.scale
                  : displayValue;
              if (!widget.writeToFcOnBlur) {
                widget.onValueChanged(widget.paramName, paramValue);
                _lastValue = displayValue;
                if (mounted) {
                  _isUserEditing = false;
                  _focusNode.unfocus();
                }
                return;
              }
              final fieldContext = context;
              final parameterSetFailedMessage =
                  AppLocalizations.of(fieldContext)!
                      .parameterSetFailed(widget.paramName);
              final parameterSaveExceptionMessage =
                  AppLocalizations.of(fieldContext)!.parameterSaveException;
              try {
                debugPrint(
                    '💾 [PID设置] 实时保存参数: ${widget.paramName} = $paramValue (显示值: $displayValue, scale: ${widget.needsScale ? widget.scale : 1.0})');
                final success =
                    await widget.setParameterSync(widget.paramName, paramValue);
                if (!fieldContext.mounted) return;
                if (success) {
                  widget.onValueChanged(widget.paramName, paramValue);
                  _lastValue = displayValue;
                  debugPrint(
                      '✅ [PID设置] 参数保存成功并已写入飞控: ${widget.paramName} = $paramValue');
                } else {
                  _controller.text = widget.formatValue(_lastValue);
                  CustomAlert.showError(fieldContext, parameterSetFailedMessage,
                      duration: const Duration(seconds: 2));
                }
              } catch (e) {
                debugPrint(
                    '❌ [PID设置] 参数保存异常: ${widget.paramName} = $paramValue, 错误: $e');
                if (!fieldContext.mounted) return;
                _controller.text = widget.formatValue(_lastValue);
                CustomAlert.showError(
                    fieldContext, '$parameterSaveExceptionMessage: $e',
                    duration: const Duration(seconds: 2));
              }
            } else {
              if (mounted) _controller.text = widget.formatValue(_lastValue);
            }
            if (mounted) {
              _isUserEditing = false;
              _focusNode.unfocus();
            }
          },
          onEditingComplete: () async {
            if (!mounted) return;
            _isUserEditing = true;
            final value = _controller.text;
            final displayValue = double.tryParse(value.trim());
            if (displayValue != null) {
              final paramValue = widget.needsScale
                  ? displayValue * widget.scale
                  : displayValue;
              if (!widget.writeToFcOnBlur) {
                widget.onValueChanged(widget.paramName, paramValue);
                _lastValue = displayValue;
                if (mounted) _isUserEditing = false;
                return;
              }
              final fieldContext = context;
              final parameterSetFailedMessage =
                  AppLocalizations.of(fieldContext)!
                      .parameterSetFailed(widget.paramName);
              final parameterSaveExceptionMessage =
                  AppLocalizations.of(fieldContext)!.parameterSaveException;
              try {
                debugPrint(
                    '💾 [PID设置] 失去焦点保存参数: ${widget.paramName} = $paramValue (显示值: $displayValue, scale: ${widget.needsScale ? widget.scale : 1.0})');
                final success =
                    await widget.setParameterSync(widget.paramName, paramValue);
                if (!fieldContext.mounted) return;
                if (success) {
                  widget.onValueChanged(widget.paramName, paramValue);
                  _lastValue = displayValue;
                  debugPrint(
                      '✅ [PID设置] 参数保存成功并已写入飞控: ${widget.paramName} = $paramValue');
                } else {
                  _controller.text = widget.formatValue(_lastValue);
                  CustomAlert.showError(fieldContext, parameterSetFailedMessage,
                      duration: const Duration(seconds: 2));
                }
              } catch (e) {
                debugPrint(
                    '❌ [PID设置] 参数保存异常: ${widget.paramName} = $paramValue, 错误: $e');
                if (!fieldContext.mounted) return;
                _controller.text = widget.formatValue(_lastValue);
                CustomAlert.showError(
                    fieldContext, '$parameterSaveExceptionMessage: $e',
                    duration: const Duration(seconds: 2));
              }
            } else {
              if (mounted) _controller.text = widget.formatValue(_lastValue);
            }
            if (mounted) _isUserEditing = false;
          },
        ),
      ],
    );
    if (isNarrowScreen) {
      return ParameterTile(
        label: widget.label,
        dirty: false,
        child: field.children[2],
      );
    }
    return field;
  }
}
