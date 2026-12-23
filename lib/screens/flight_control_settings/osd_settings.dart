import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/telemetry_provider.dart';
import '../../utils/flight_control_settings_scope.dart';
import '../../services/fc_settings_param_manifest.dart';
import '../../services/connection_service.dart';
import '../../services/storage_service.dart';
import '../../protocol/mavlink_command_builder.dart';
import '../../widgets/synced_numeric_text_field.dart';
import '../../widgets/osd_text_widget.dart';
import '../../widgets/osd_font_renderer.dart';
import '../../widgets/osd_global_settings.dart';
import '../../widgets/osd_warning_settings.dart';
import '../../utils/custom_alert.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../../config/app_theme.dart';
import '../../widgets/parameter_load_circular_indicator.dart';
import '../../models/screen_context.dart';
import '../../providers/ai_context_registry_provider.dart';
import '../../models/osd_config.dart';
import '../../theme/agc_tokens.dart';
import '../../widgets/flight_control/fc_settings_ui.dart';
import '../../utils/osd_coordinate_helper.dart';
import '../../utils/app_text.dart';
import '../../utils/osd_canvas_layout.dart';

/// OSD预设数据类
class OsdPreset {
  final String id;
  final String name;
  final String description;
  final bool isHdLayout; // true=高清(60x22), false=非高清(30x16)
  final Map<String, Map<String, int>> items; // itemKey -> {en: 1, x: X, y: Y}
  final bool isCustom; // 是否为用户自定义预设

  const OsdPreset({
    required this.id,
    required this.name,
    required this.description,
    required this.isHdLayout,
    required this.items,
    this.isCustom = false,
  });

  /// 转换为Map（用于保存）
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'description': description,
      'isHdLayout': isHdLayout,
      'items': items,
      'isCustom': true,
    };
  }

  /// 从Map创建（用于加载）
  factory OsdPreset.fromJson(Map<String, dynamic> json) {
    return OsdPreset(
      id: json['id'] as String,
      name: json['name'] as String,
      description: json['description'] as String? ?? '',
      isHdLayout: json['isHdLayout'] as bool? ?? true,
      items: (json['items'] as Map<String, dynamic>).map(
        (key, value) => MapEntry(key, Map<String, int>.from(value as Map)),
      ),
      isCustom: json['isCustom'] as bool? ?? true,
    );
  }
}

/// OSD设置状态数据（用于Selector优化性能）
class _OsdSettingsSelectorState {
  final Set<String> osdParamNames; // 只保存OSD参数名集合，而不是所有参数值
  final bool isLoading;

  _OsdSettingsSelectorState({
    required this.osdParamNames,
    required this.isLoading,
  });
}

/// OSD预览状态数据（用于Selector优化性能）
class _OsdPreviewState {
  final bool osd1Enable;
  final int txtRes;

  _OsdPreviewState({
    required this.osd1Enable,
    required this.txtRes,
  });
}

/// OSD设置Widget
class OsdSettings extends StatefulWidget {
  final Future<bool> Function(String, double) setParameterSync;

  /// 跳转到「快速设置 → 图传设置」，便于按图传类型配置 OSD。
  final VoidCallback? onOpenVideoTransmitterSettings;

  const OsdSettings({
    super.key,
    required this.setParameterSync,
    this.onOpenVideoTransmitterSettings,
  });

  @override
  State<OsdSettings> createState() => _OsdSettingsState();
}

class _OsdSettingsState extends State<OsdSettings>
    with SingleTickerProviderStateMixin {
  /// 在 initState 缓存：dispose 阶段 element 已停用，
  /// `context.read` 会抛「Looking up a deactivated widget's ancestor」，
  /// 被 catch 吞掉后 `unregister` 其实没执行，注册表会一直持有已销毁页面。
  AiContextRegistryProvider? _aiContextRegistry;

  String _t({required String zh, required String en}) =>
      AppText.pick(context, zh: zh, en: en);

  final Map<String, TextEditingController> _osdInputControllers = {};
  final Map<String, FocusNode> _osdInputFocusNodes = {};
  final Map<String, VoidCallback?> _osdEditingCompleteCallbacks =
      {}; // 存储每个参数的最新回调
  final Set<String> _osdFocusListenersAdded = {}; // 跟踪已添加监听器的参数
  final GlobalKey _osdPreviewKey = GlobalKey();
  final Map<String, Map<String, int>> _osdTempPositions = {};
  // 本地状态缓存，用于立即更新UI（修复复选框无法勾选的问题）
  final Map<String, bool> _osdItemEnabledCache = {};
  bool _hasOsdChanges = false;
  bool _osdShowNames = false;
  String? _selectedOsdItemKey;
  bool _showGrid = false; // 是否显示网格背景（用于调试）
  bool _hasSyncedAfterParamLoad = false; // 标记是否已在参数加载后同步过缓存

  // OSD设置更新节流机制（降低刷新频率）
  Timer? _osdUpdateTimer;
  Map<String, dynamic>? _pendingParameters;
  bool? _pendingIsLoading;
  static const Duration _osdUpdateThrottle =
      Duration(milliseconds: 1000); // OSD设置1000ms更新一次（1秒1次）
  static const Duration _osdPreviewDebounce = Duration(milliseconds: 300);

  Map<String, dynamic>? _debouncedPreviewParameters;
  Timer? _osdPreviewDebounceTimer;

  // Tab控制器 - 用于切换OSD屏幕1-4、全局设置、警告设置
  late TabController _tabController;

  // 当前选中的OSD屏幕（1-4）
  int _currentScreen = 1;

  /// 窄屏底部面板：0=项目开关，1=位置设置。
  int _narrowPanelTab = 0;

  /// 专注画布：隐藏设置栏，让画布占满整个内容区。
  bool _osdToolsCollapsed = false;

  /// 预览画布固定 16:9（与图传/眼镜画幅一致）；HD 只影响字符网格密度。
  static const double _osdPreviewAspectRatio = kOsdPreviewAspectRatio;

  String _osdCacheKey(int screenNum, String itemKey) =>
      OsdCoordinateHelper.cacheKey(screenNum, itemKey);

  static Size _fitOsdPreviewSize(
    double maxWidth,
    double maxHeight,
  ) {
    if (maxWidth <= 0 || maxHeight <= 0) return Size.zero;
    var w = maxWidth;
    var h = w / _osdPreviewAspectRatio;
    if (h > maxHeight) {
      h = maxHeight;
      w = h * _osdPreviewAspectRatio;
    }
    return Size(w, h);
  }

  /// OSD 字符宽度：按格子等比缩放，保持 12:18 字形比例。
  static double _osdGlyphWidth(double cellWidth, double cellHeight) {
    final scaleW = cellWidth / 12.0;
    final scaleH = cellHeight / 18.0;
    return 12.0 * (scaleW < scaleH ? scaleW : scaleH);
  }

  TextStyle _osdPreviewLabelStyle(
    double cellWidth,
    double cellHeight, {
    FontWeight fontWeight = FontWeight.normal,
  }) {
    return TextStyle(
      color: Colors.white,
      fontSize: _osdGlyphWidth(cellWidth, cellHeight),
      fontFamily: 'monospace',
      fontWeight: fontWeight,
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
        '⏱️ [OSD设置] initState开始: ${initStartTime.millisecondsSinceEpoch}');

    // 初始化TabController - 7个标签页: 屏幕1-4 + 全局设置 + 警告设置 + 屏幕切换
    _tabController = TabController(length: 7, vsync: this);
    _tabController.addListener(_handleTabChange);

    // 预加载OSD字体（异步，不阻塞）
    OsdFontRenderer.loadFont().catchError((error) {
      debugPrint('⚠️ [OSD设置] 字体加载失败: $error');
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        context.read<AiContextRegistryProvider>().register(
              ownerToken: this,
              builder: _buildAiScreenContext,
            );
      } catch (e) {
        debugPrint('⚠️ [OSD设置] 注册 AiContextRegistryProvider 失败: $e');
      }
    });

    final initEndTime = DateTime.now();
    final initDuration = initEndTime.difference(initStartTime);
    debugPrint('⏱️ [OSD设置] initState完成，耗时: ${initDuration.inMilliseconds}ms');
  }

  /// 处理Tab切换事件
  void _handleTabChange() {
    if (!_tabController.indexIsChanging) {
      setState(() {
        // 前4个标签是屏幕1-4
        if (_tabController.index < 4) {
          _currentScreen = _tabController.index + 1;
          _selectedOsdItemKey = null;
        }
      });
    }
  }

  @override
  void dispose() {
    _osdPreviewDebounceTimer?.cancel();
    _tabController.removeListener(_handleTabChange);
    _tabController.dispose();
    _aiContextRegistry?.unregister(this);
    for (final controller in _osdInputControllers.values) {
      controller.dispose();
    }
    _osdInputControllers.clear();
    for (final focusNode in _osdInputFocusNodes.values) {
      focusNode.dispose();
    }
    _osdInputFocusNodes.clear();
    _osdUpdateTimer?.cancel();
    super.dispose();
  }

  ScreenContext? _buildAiScreenContext() {
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final parameters = provider.parameters;
    final related = <String, double>{};
    for (final entry in parameters.entries) {
      final key = entry.key.toString().toUpperCase();
      // 包含OSD1-OSD4和所有OSD全局参数
      if ((key.startsWith('OSD1_') ||
              key.startsWith('OSD2_') ||
              key.startsWith('OSD3_') ||
              key.startsWith('OSD4_') ||
              key.startsWith('OSD_')) &&
          entry.value != null &&
          entry.value is num) {
        related[entry.key.toString()] = (entry.value as num).toDouble();
      }
    }
    for (final e in _osdInputControllers.entries) {
      final text = e.value.text.trim();
      if (text.isEmpty) continue;
      final value = double.tryParse(text);
      if (value != null) related[e.key] = value;
    }
    if (related.isEmpty) return null;
    return ScreenContext(
      type: ScreenType.flightControlOSD,
      name: AppText.ui('飞控设置 - OSD设置'),
      description: AppText.ui('OSD 显示开关、位置与屏幕相关参数（支持OSD1-OSD4）'),
      relatedParameters: related,
    );
  }

  /// 节流更新OSD设置参数（降低刷新频率）
  void _throttledUpdateOsdParameters(
      Map<String, dynamic> parameters, bool isLoading) {
    _pendingParameters = parameters;
    _pendingIsLoading = isLoading;

    // 取消之前的定时器
    _osdUpdateTimer?.cancel();

    // 启动新的定时器，延迟更新
    _osdUpdateTimer = Timer(_osdUpdateThrottle, () {
      if (mounted) {
        setState(() {
          // 触发UI更新
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Selector<TelemetryProvider, _OsdSettingsSelectorState>(
      selector: (context, provider) {
        final osdParamNames = FcSettingsParamManifest.forScreen(
          FcSettingsScreenId.osd,
          provider.telemetryData.mavType,
        ).toSet();
        return _OsdSettingsSelectorState(
          osdParamNames: osdParamNames,
          isLoading: provider.isLoadingParameters,
        );
      },
      shouldRebuild: (prev, next) {
        final screenContext = context;
        // 检查参数是否变化
        if (prev.isLoading != next.isLoading) {
          // 参数加载状态变化时，如果从加载中变为加载完成，需要同步缓存
          if (prev.isLoading &&
              !next.isLoading &&
              next.osdParamNames.isNotEmpty) {
            // 参数加载完成，延迟一段时间确保所有参数都已接收，然后同步缓存
            _hasSyncedAfterParamLoad = false; // 重置同步标记
            // 延迟500ms，确保所有OSD参数都已接收到
            Future.delayed(const Duration(milliseconds: 500), () {
              if (screenContext.mounted && !_hasSyncedAfterParamLoad) {
                final currentProvider = Provider.of<TelemetryProvider>(
                    screenContext,
                    listen: false);
                _syncOsdCacheFromParameters(currentProvider.parameters);
                _hasSyncedAfterParamLoad = true; // 标记已同步
              }
            });
          }
          return true;
        }
        // 第一层优化：只检查OSD参数名集合是否变化（参数名集合变化时重建，用于显示/隐藏输入框）
        if (prev.osdParamNames.length != next.osdParamNames.length) {
          // OSD参数数量变化，如果参数已加载完成且数量足够，延迟同步
          if (!next.isLoading &&
              next.osdParamNames.length >= 10 &&
              !_hasSyncedAfterParamLoad) {
            Future.delayed(const Duration(milliseconds: 1000), () {
              if (screenContext.mounted && !_hasSyncedAfterParamLoad) {
                final currentProvider = Provider.of<TelemetryProvider>(
                    screenContext,
                    listen: false);
                _syncOsdCacheFromParameters(currentProvider.parameters);
                _hasSyncedAfterParamLoad = true;
              }
            });
          }
          return true;
        }
        // 检查参数名集合是否变化（用于显示/隐藏参数输入框）
        if (!prev.osdParamNames.containsAll(next.osdParamNames) ||
            !next.osdParamNames.containsAll(prev.osdParamNames)) {
          return true;
        }
        // 参数值的变化由内层Selector处理（第二层优化），这里不需要检查
        return false;
      },
      builder: (context, selectorState, child) {
        final provider = Provider.of<TelemetryProvider>(context, listen: false);
        final ColorScheme glass = Theme.of(context).colorScheme;
        final isLoading = selectorState.isLoading;

        // 从provider获取OSD参数值（用于构建UI）
        final osdParameters = <String, dynamic>{};
        for (final paramName in selectorState.osdParamNames) {
          final paramValue = provider.parameters[paramName];
          if (paramValue != null) {
            osdParameters[paramName] = paramValue;
          }
        }

        // 使用节流更新OSD参数（降低刷新频率）
        _throttledUpdateOsdParameters(osdParameters, isLoading);

        // 使用缓存的参数或当前参数
        final parameters = _pendingParameters ?? osdParameters;
        final isLoadingDisplay = _pendingIsLoading ?? isLoading;

        // 如果参数已加载完成且缓存未同步，延迟同步（确保所有参数都已接收）
        if (!isLoadingDisplay &&
            parameters.isNotEmpty &&
            !_hasSyncedAfterParamLoad) {
          final screenContext = context;
          // 检查是否有OSD参数
          if (selectorState.osdParamNames.isNotEmpty) {
            // 延迟同步，确保所有OSD参数都已接收（延迟更长时间，确保参数稳定）
            Future.delayed(const Duration(milliseconds: 1500), () {
              if (screenContext.mounted && !_hasSyncedAfterParamLoad) {
                final currentProvider = Provider.of<TelemetryProvider>(
                    screenContext,
                    listen: false);
                final currentParams = currentProvider.parameters;
                // 再次检查OSD参数数量，确保已加载足够
                final osdParamCount = currentParams.keys
                    .where((k) => k.toString().startsWith('OSD1_'))
                    .length;
                if (osdParamCount >= 10) {
                  // 至少应该有10个OSD参数（OSD1_ENABLE + 其他）
                  _syncOsdCacheFromParameters(currentParams);
                  _hasSyncedAfterParamLoad = true;
                }
              }
            });
          }
        }

        // 如果已连接但OSD参数为空，自动请求参数列表
        // 只有在参数加载完成且OSD参数仍然为空时才请求（避免重复请求）
        if (provider.isConnected &&
            selectorState.osdParamNames.isEmpty &&
            !isLoadingDisplay) {
          // 检查是否所有参数都已加载完成（通过检查provider中是否有其他参数）
          final hasAnyParameters = provider.parameters.isNotEmpty;
          if (hasAnyParameters) {
            // 有参数但OSD参数为空，说明飞控可能没有OSD功能，或者参数名不匹配
            // 不自动请求，让用户手动刷新
            debugPrint('⚠️ [OSD设置] 已连接且有参数，但OSD参数为空（可能不支持OSD功能）');
          } else {
            // 没有任何参数，可能是参数还未加载，自动请求
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) {
                debugPrint('📤 [OSD设置] 参数为空，按需请求 OSD 参数...');
                provider.requestParamsForFcUi(FcSettingsScreenId.osd);
              }
            });
          }
        }

        // 检查参数是否已加载
        // 如果正在加载，显示加载提示
        if (isLoadingDisplay ||
            (provider.isDtuCloudLink &&
                provider.isConnected &&
                parameters.isEmpty &&
                provider.isLoadingFcScreenParameters &&
                !provider.dtuFullParameterCacheReady)) {
          return Center(
            child: FlightControlParameterLoadingColumn(
              loadingMessage:
                  AppLocalizations.of(context)!.refreshingParameters,
              message: AppLocalizations.of(context)!.refreshingParameters,
              messageColor: glass.onSurfaceVariant,
            ),
          );
        }

        // 即使没有OSD参数，也显示界面（参数为空时使用空Map，界面会显示默认值或空状态）
        // 如果已连接但OSD参数为空，显示提示信息，但不阻止界面显示
        final hasAnyParameters = provider.parameters.isNotEmpty;
        final showNoOsdWarning = provider.isConnected &&
            selectorState.osdParamNames.isEmpty &&
            hasAnyParameters;

        final isMobileLayout = MediaQuery.sizeOf(context).width < 600;

        return SizedBox.expand(
          child: Container(
            padding: EdgeInsets.all(isMobileLayout ? 4 : 8),
            child: Column(
              children: [
                // 如果已连接但OSD参数为空，显示警告横幅（但不阻止界面显示）
                if (showNoOsdWarning)
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: AgcStatus.warning.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(AgcRadius.sm),
                      border: Border.all(
                        color: AgcStatus.warning.withOpacity(0.5),
                        width: 1,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.info_outline,
                          color: AgcStatus.warning.withOpacity(0.9),
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _t(
                                zh: AppText.ui(
                                    '飞控可能不支持 OSD，或 OSD 参数尚未加载完成。页面仍可继续使用。'),
                                en: 'The flight controller may not support OSD, or OSD parameters are not loaded. The page can still be used.'),
                            style: TextStyle(
                              color: glass.onSurface,
                              fontSize: AgcType.bodySmall,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                // TabBar - OSD屏幕和功能切换
                _buildResponsiveTabBar(glass),
                SizedBox(height: isMobileLayout ? 4 : 8),
                // TabBarView - 各标签页内容
                Expanded(
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      // 屏幕1-4 - OSD元素编辑
                      _buildScreenEditor(1, parameters, provider),
                      _buildScreenEditor(2, parameters, provider),
                      _buildScreenEditor(3, parameters, provider),
                      _buildScreenEditor(4, parameters, provider),
                      // 全局设置
                      OsdGlobalSettings(
                        provider: provider,
                        setParameterSync: widget.setParameterSync,
                      ),
                      // 警告级别
                      OsdWarningSettings(
                        provider: provider,
                        setParameterSync: widget.setParameterSync,
                      ),
                      // 屏幕切换设置
                      _buildScreenSwitchSettings(parameters, provider),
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

  /// 构建单个 OSD 屏幕的编辑器界面。
  ///
  /// 三档布局共用「常驻开关条 + 独立滚动内容 + 常驻操作条」：
  /// - rail：桌面宽屏，预览在左、设置栏固定在右；
  /// - stacked：平板 / 中宽横屏，预览在上、设置区横向分栏在下；
  /// - compact：手机 / 竖屏，预览在上、Tab 切换内容在下。
  /// 不再用 flex 按比例硬切内容卡片（旧实现会裁掉按钮行并互相压叠）。
  Widget _buildScreenEditor(int screenNum, Map<String, dynamic> parameters,
      TelemetryProvider provider) {
    Widget scrollWrapper(Widget child) {
      return NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification is ScrollStartNotification) {
            FlightControlSettingsScope.isScrolling.value = true;
          } else if (notification is ScrollEndNotification) {
            FlightControlSettingsScope.isScrolling.value = false;
          }
          return false;
        },
        child: child,
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final portrait =
            MediaQuery.orientationOf(context) == Orientation.portrait;
        final mode = osdPaneModeFor(
          width: constraints.maxWidth,
          height: constraints.maxHeight,
          portrait: portrait,
        );
        final layout = resolveOsdCanvasLayout(
          width: constraints.maxWidth,
          height: constraints.maxHeight,
          mode: mode,
          toolsCollapsed: _osdToolsCollapsed,
        );

        // 画布始终占主轴剩余的全部空间；设置栏只拿「不影响画布面积」的富余。
        // 极小窗口下 toolsExtent 会退到 0，此时自动隐藏设置栏。
        final tools = (_osdToolsCollapsed || layout.toolsExtent <= 0)
            ? null
            : _buildOsdSettingsRail(screenNum, parameters, provider,
                mode: mode);
        final preview = _buildOsdPreviewForScreen(
          screenNum,
          parameters,
          provider,
          compactChrome: mode == OsdPaneMode.compact,
        );

        if (mode == OsdPaneMode.rail) {
          return scrollWrapper(
            Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: preview),
                if (tools != null) ...[
                  const SizedBox(width: kOsdPaneGap),
                  SizedBox(width: layout.toolsExtent, child: tools),
                ],
              ],
            ),
          );
        }

        return scrollWrapper(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: preview),
              if (tools != null) ...[
                const SizedBox(height: kOsdPaneGap),
                SizedBox(height: layout.toolsExtent, child: tools),
              ],
            ],
          ),
        );
      },
    );
  }

  /// 设置栏：开关条与操作条是固定区，中间内容区独立滚动，互不抢高度。
  Widget _buildOsdSettingsRail(
    int screenNum,
    Map<String, dynamic> parameters,
    TelemetryProvider provider, {
    required OsdPaneMode mode,
  }) {
    final bottomInset = mode == OsdPaneMode.compact
        ? MediaQuery.of(context).padding.bottom
        : 0.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildOsdToggleStrip(screenNum),
        const SizedBox(height: 6),
        Expanded(
          child: _buildOsdRailContent(screenNum, parameters, provider, mode),
        ),
        const SizedBox(height: 6),
        Padding(
          padding: EdgeInsets.only(bottom: bottomInset),
          child: _buildOsdActionBar(screenNum, parameters, provider),
        ),
      ],
    );
  }

  /// 内容区：宽屏上下两块（各自有界）、中屏左右并排、窄屏 Tab 切换。
  Widget _buildOsdRailContent(
    int screenNum,
    Map<String, dynamic> parameters,
    TelemetryProvider provider,
    OsdPaneMode mode,
  ) {
    switch (mode) {
      case OsdPaneMode.rail:
        return LayoutBuilder(
          builder: (context, constraints) {
            final coordsHeight =
                (constraints.maxHeight * 0.42).clamp(90.0, 160.0).toDouble();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _buildOsdItemOptionsForScreen(
                      screenNum, parameters, provider),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  height: coordsHeight,
                  child: _buildOsdItemCoordinatesForScreen(
                      screenNum, parameters, provider),
                ),
              ],
            );
          },
        );
      case OsdPaneMode.stacked:
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              flex: 3,
              child: _buildOsdItemOptionsForScreen(
                  screenNum, parameters, provider),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: _buildOsdItemCoordinatesForScreen(
                  screenNum, parameters, provider),
            ),
          ],
        );
      case OsdPaneMode.compact:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 28,
              child: Row(
                children: [
                  Expanded(
                    child: _buildNarrowOsdTabChip(
                      selected: _narrowPanelTab == 0,
                      label: _t(zh: '项目开关', en: 'Items'),
                      onTap: () => setState(() => _narrowPanelTab = 0),
                      glass: Theme.of(context).colorScheme,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _buildNarrowOsdTabChip(
                      selected: _narrowPanelTab == 1,
                      label: _t(zh: '位置设置', en: 'Position'),
                      onTap: () => setState(() => _narrowPanelTab = 1),
                      glass: Theme.of(context).colorScheme,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            Expanded(
              child: IndexedStack(
                index: _narrowPanelTab,
                children: [
                  _buildOsdItemOptionsForScreen(
                      screenNum, parameters, provider),
                  _buildOsdItemCoordinatesForScreen(
                      screenNum, parameters, provider),
                ],
              ),
            ),
          ],
        );
    }
  }

  Widget _buildNarrowOsdTabChip({
    required bool selected,
    required String label,
    required VoidCallback onTap,
    required ColorScheme glass,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected
                ? glass.primary.withValues(alpha: 0.12)
                : glass.surfaceContainerHighest.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: selected
                  ? glass.primary.withValues(alpha: 0.45)
                  : glass.outlineVariant.withValues(alpha: 0.35),
            ),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: selected ? glass.primary : glass.onSurfaceVariant,
              fontSize: 11,
              fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
            ),
          ),
        ),
      ),
    );
  }

  /// 为指定OSD屏幕构建预览（支持OSD1-OSD4）
  Widget _buildOsdPreviewForScreen(
    int screenNum,
    Map<String, dynamic> parameters,
    TelemetryProvider provider, {
    bool compactChrome = false,
  }) {
    final enableParam = 'OSD${screenNum}_ENABLE';
    final txtResParam = 'OSD${screenNum}_TXT_RES';

    int previewParamSignature(Map<String, dynamic> params) {
      final prefix = 'OSD${screenNum}_';
      return Object.hashAll(
        params.entries
            .where((e) => e.key.toString().startsWith(prefix))
            .map((e) => Object.hash(e.key, e.value)),
      );
    }

    void schedulePreviewParams(Map<String, dynamic> params) {
      void apply() {
        if (!mounted) return;
        final nextSig = previewParamSignature(params);
        final prevSig = _debouncedPreviewParameters == null
            ? null
            : previewParamSignature(_debouncedPreviewParameters!);
        if (nextSig != prevSig) {
          setState(() => _debouncedPreviewParameters = params);
        }
      }

      _osdPreviewDebounceTimer?.cancel();
      // 不能在 Selector builder 内同步 setState，须延迟到当前帧 build 结束之后
      final delay = FlightControlSettingsScope.isScrolling.value
          ? _osdPreviewDebounce
          : Duration.zero;
      _osdPreviewDebounceTimer = Timer(delay, apply);
    }

    return Selector<TelemetryProvider, _OsdPreviewState>(
      selector: (context, provider) {
        final osdEnable = (provider.parameters[enableParam]?.toInt() ??
                (screenNum == 1 ? 1 : 0)) !=
            0;
        final txtRes = provider.parameters[txtResParam]?.toInt() ?? 1;
        return _OsdPreviewState(
          osd1Enable: osdEnable,
          txtRes: txtRes,
        );
      },
      shouldRebuild: (prev, next) {
        return prev.osd1Enable != next.osd1Enable || prev.txtRes != next.txtRes;
      },
      builder: (context, previewState, child) {
        final osdEnable = previewState.osd1Enable;
        final txtRes = previewState.txtRes;
        final isHdLayout = txtRes == 1;

        final currentProvider =
            Provider.of<TelemetryProvider>(context, listen: false);
        final currentParameters = currentProvider.parameters;
        schedulePreviewParams(currentParameters);
        final previewParameters =
            _debouncedPreviewParameters ?? currentParameters;

        return RepaintBoundary(
          child: Container(
            decoration: BoxDecoration(
              color: const Color(0xFF3A3A3A),
              borderRadius: BorderRadius.circular(AgcRadius.sm),
              border: Border.all(
                color: Colors.white.withOpacity(0.3),
                width: 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 标题栏
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: compactChrome ? 8 : 12,
                    vertical: compactChrome ? 4 : 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.1),
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(8),
                      topRight: Radius.circular(8),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.video_label,
                        color: Colors.white,
                        size: compactChrome ? 16 : 20,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _t(zh: 'OSD$screenNum', en: 'OSD$screenNum'),
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: compactChrome ? 12 : 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const Spacer(),
                      Switch(
                        value: osdEnable,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        onChanged: (value) async {
                          final success = await widget.setParameterSync(
                              enableParam, value ? 1.0 : 0.0);
                          if (success) {
                            await _saveOsdParametersToEeprom();
                          }
                        },
                        activeColor: AgcStatus.info,
                      ),
                      IconButton(
                        tooltip: _osdToolsCollapsed
                            ? _t(zh: '展开设置栏', en: 'Show settings')
                            : _t(zh: '最大化画布', en: 'Maximize canvas'),
                        onPressed: () => setState(
                            () => _osdToolsCollapsed = !_osdToolsCollapsed),
                        icon: Icon(
                          _osdToolsCollapsed
                              ? Icons.fullscreen_exit
                              : Icons.fullscreen,
                          color: Colors.white,
                          size: compactChrome ? 16 : 18,
                        ),
                        padding: EdgeInsets.zero,
                        constraints:
                            const BoxConstraints(minWidth: 28, minHeight: 28),
                        visualDensity: VisualDensity.compact,
                      ),
                      if (_osdToolsCollapsed && _hasOsdChanges) ...[
                        IconButton(
                          tooltip: AppLocalizations.of(context)!.write,
                          onPressed: () => _confirmApplyOsdChanges(),
                          icon: const Icon(Icons.save,
                              color: AgcStatus.info, size: 16),
                          padding: EdgeInsets.zero,
                          constraints:
                              const BoxConstraints(minWidth: 28, minHeight: 28),
                          visualDensity: VisualDensity.compact,
                        ),
                        IconButton(
                          tooltip: AppLocalizations.of(context)!.cancel,
                          onPressed: () => _cancelOsdChanges(),
                          icon: const Icon(Icons.undo,
                              color: AgcStatus.warning, size: 16),
                          padding: EdgeInsets.zero,
                          constraints:
                              const BoxConstraints(minWidth: 28, minHeight: 28),
                          visualDensity: VisualDensity.compact,
                        ),
                      ],
                      if (!compactChrome) ...[
                        const SizedBox(width: 8),
                        Text(
                          _t(
                              zh: '${'OSD'}${screenNum}${AppText.ui(' 已启用')}',
                              en: 'OSD$screenNum Enabled'),
                          style: const TextStyle(
                              color: Colors.white70, fontSize: AgcType.bodySmall),
                        ),
                      ],
                    ],
                  ),
                ),
                // OSD 画布：在可用区域内 contain 最大 16:9，不变形
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final size = _fitOsdPreviewSize(
                          constraints.maxWidth,
                          constraints.maxHeight,
                        );
                        return Center(
                          child: SizedBox(
                            width: size.width,
                            height: size.height,
                            child: _buildOsdPreviewCanvas(
                              screenNum: screenNum,
                              previewParameters: previewParameters,
                              currentParameters: currentParameters,
                              provider: currentProvider,
                              isHdLayout: isHdLayout,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildOsdPreviewCanvas({
    required int screenNum,
    required Map<String, dynamic> previewParameters,
    required Map<String, dynamic> currentParameters,
    required TelemetryProvider provider,
    required bool isHdLayout,
  }) {
    final gridWidth = isHdLayout ? 60 : 30;
    final gridHeight = isHdLayout ? 22 : 16;

    return DragTarget<String>(
      onAcceptWithDetails: (details) {
        final itemKey = details.data;
        if (!_isOsdItemEnabled(currentParameters, screenNum, itemKey)) {
          _toggleOsdItemForScreen(
              screenNum, currentParameters, itemKey, true, provider);
        }
      },
      builder: (context, candidateData, rejectedData) {
        return Container(
          key: screenNum == _currentScreen ? _osdPreviewKey : null,
          decoration: BoxDecoration(
            color: const Color(0xFF2A2A2A),
            borderRadius: BorderRadius.circular(AgcRadius.xs),
            border: Border.all(
              color: candidateData.isNotEmpty
                  ? AgcStatus.info.withOpacity(0.5)
                  : Colors.white.withOpacity(0.2),
              width: candidateData.isNotEmpty ? 2 : 1,
            ),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final cellWidth = constraints.maxWidth / gridWidth;
              final cellHeight = constraints.maxHeight / gridHeight;

              return Stack(
                children: [
                  if (_showGrid)
                    CustomPaint(
                      size: Size(constraints.maxWidth, constraints.maxHeight),
                      painter: _GridPainter(
                        cellWidth: cellWidth,
                        cellHeight: cellHeight,
                        gridWidth: gridWidth,
                        gridHeight: gridHeight,
                      ),
                    ),
                  Center(
                    child: CustomPaint(
                      size: Size(constraints.maxWidth, constraints.maxHeight),
                      painter: _CrosshairPainter(),
                    ),
                  ),
                  _buildOsdItemsOnPreview(
                    screenNum,
                    previewParameters,
                    constraints.maxWidth,
                    constraints.maxHeight,
                    gridWidth,
                    gridHeight,
                    isHdLayout,
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }

  /// 常驻开关条：三个编辑器选项 + 图传设置入口。
  /// Wrap 自然换行，任何宽度下都不会与下方卡片争高度。
  Widget _buildOsdToggleStrip(int screenNum) {
    final txtResParam = 'OSD${screenNum}_TXT_RES';
    final scheme = Theme.of(context).colorScheme;

    Widget toggle({
      required bool value,
      required String label,
      required ValueChanged<bool?> onChanged,
    }) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Checkbox(
            value: value,
            onChanged: onChanged,
            activeColor: AgcStatus.info,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            visualDensity: VisualDensity.compact,
          ),
          Text(
            label,
            style: TextStyle(color: scheme.onSurface, fontSize: AgcType.bodySmall),
          ),
        ],
      );
    }

    return Semantics(
      container: true,
      label: AppLocalizations.of(context)!.editorOptions,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: FcSettingsUi.sectionDecoration(context),
        child: Wrap(
          spacing: 6,
          runSpacing: 0,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            toggle(
              value: _osdShowNames,
              label: AppLocalizations.of(context)!.displayName,
              onChanged: (value) =>
                  setState(() => _osdShowNames = value ?? false),
            ),
            Selector<TelemetryProvider, int?>(
              key: ValueKey(txtResParam),
              selector: (context, provider) =>
                  provider.parameters[txtResParam]?.toInt(),
              shouldRebuild: (prev, next) => prev != next,
              builder: (context, paramValue, child) => toggle(
                value: (paramValue ?? 1) == 1,
                label: AppLocalizations.of(context)!.hdLayout,
                onChanged: (value) => widget.setParameterSync(
                    txtResParam, value == true ? 1.0 : 0.0),
              ),
            ),
            toggle(
              value: _showGrid,
              label: AppLocalizations.of(context)!.showGrid,
              onChanged: (value) => setState(() => _showGrid = value ?? false),
            ),
            if (widget.onOpenVideoTransmitterSettings != null)
              TextButton.icon(
                onPressed: widget.onOpenVideoTransmitterSettings,
                icon: const Icon(Icons.videocam_outlined, size: 14),
                label: Text(
                  AppLocalizations.of(context)!.videoTransmissionSettings,
                  style: const TextStyle(fontSize: 11),
                ),
                style: TextButton.styleFrom(
                  foregroundColor: AgcStatus.info,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  minimumSize: const Size(0, 28),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// 常驻操作条：预设 / 清空 / 写入（/ 取消），内容区滚动时不消失。
  Widget _buildOsdActionBar(int screenNum, Map<String, dynamic> parameters,
      TelemetryProvider provider) {
    Widget actionButton({
      required String label,
      required Color background,
      required VoidCallback onPressed,
    }) {
      return Expanded(
        child: ElevatedButton(
          onPressed: onPressed,
          style: ElevatedButton.styleFrom(
            backgroundColor: background,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 6),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: Text(
            label,
            maxLines: 1,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: AgcType.bodySmall),
          ),
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_hasOsdChanges)
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Text(
              AppLocalizations.of(context)!.unsavedChanges,
              style: const TextStyle(
                color: AgcStatus.warning,
                fontSize: 11,
              ),
            ),
          ),
        Row(
          children: [
            actionButton(
              label: AppLocalizations.of(context)!.preset,
              background: AgcStatus.info.withOpacity(0.7),
              onPressed: () => _showOsdPresetDialog(parameters, provider),
            ),
            const SizedBox(width: 6),
            actionButton(
              label: AppLocalizations.of(context)!.clearAll,
              background: AgcSpaceColors.textTertiary,
              onPressed: () =>
                  _clearAllOsdItems(screenNum, parameters, provider),
            ),
            const SizedBox(width: 6),
            actionButton(
              label: AppLocalizations.of(context)!.write,
              background: _hasOsdChanges
                  ? AgcStatus.info
                  : AgcStatus.info.withOpacity(0.6),
              onPressed: () async {
                if (_hasOsdChanges) {
                  await _confirmApplyOsdChanges();
                } else {
                  CustomAlert.showInfo(
                    context,
                    _t(zh: '当前没有未保存改动', en: 'No unsaved changes'),
                    duration: const Duration(seconds: 1),
                  );
                }
              },
            ),
            if (_hasOsdChanges) ...[
              const SizedBox(width: 6),
              actionButton(
                label: AppLocalizations.of(context)!.cancel,
                background: AgcStatus.danger,
                onPressed: () => _cancelOsdChanges(),
              ),
            ],
          ],
        ),
      ],
    );
  }

  /// 构建响应式TabBar，在手机端使用更紧凑的设计
  Widget _buildResponsiveTabBar(ColorScheme glass) {
    final screenWidth = MediaQuery.of(context).size.width;
    final isMobile = FcSettingsUi.isLayoutNarrow(context, breakpoint: 600);
    final isSmallPhone = screenWidth < 400;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(isMobile ? 6 : 8),
        border: Border.all(
          color: glass.outlineVariant.withValues(alpha: 0.55),
          width: 0.5,
        ),
      ),
      child: TabBar(
        controller: _tabController,
        isScrollable: true,
        indicator: BoxDecoration(
          color: glass.primary.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(isMobile ? 4 : 6),
          border: Border.all(
            color: glass.outlineVariant.withValues(alpha: 0.45),
            width: 0.5,
          ),
        ),
        indicatorSize: TabBarIndicatorSize.tab,
        labelColor: glass.onSurface,
        unselectedLabelColor: glass.onSurfaceVariant,
        dividerColor: Colors.transparent,
        labelStyle: TextStyle(
          fontSize: isSmallPhone ? 11 : (isMobile ? 12 : 13),
          fontWeight: FontWeight.w500,
        ),
        unselectedLabelStyle: TextStyle(
          fontSize: isSmallPhone ? 11 : (isMobile ? 12 : 13),
          fontWeight: FontWeight.normal,
        ),
        padding: EdgeInsets.symmetric(
          horizontal: isMobile ? 4 : 8,
          vertical: isMobile ? 4 : 6,
        ),
        labelPadding: EdgeInsets.symmetric(
          horizontal: isSmallPhone ? 6 : (isMobile ? 10 : 12),
          vertical: isMobile ? 3 : 6,
        ),
        tabs: [
          _buildTab(Icons.screen_share, _t(zh: '屏幕1', en: 'Screen 1'), isMobile,
              isSmallPhone),
          _buildTab(Icons.screen_share, _t(zh: '屏幕2', en: 'Screen 2'), isMobile,
              isSmallPhone),
          _buildTab(Icons.screen_share, _t(zh: '屏幕3', en: 'Screen 3'), isMobile,
              isSmallPhone),
          _buildTab(Icons.screen_share, _t(zh: '屏幕4', en: 'Screen 4'), isMobile,
              isSmallPhone),
          _buildTab(Icons.settings, _t(zh: '全局', en: 'Global'), isMobile,
              isSmallPhone),
          _buildTab(Icons.warning_amber, _t(zh: '告警', en: 'Warnings'), isMobile,
              isSmallPhone),
          _buildTab(Icons.switch_left, _t(zh: '屏幕切换', en: 'Screen Switch'),
              isMobile, isSmallPhone),
        ],
      ),
    );
  }

  /// 构建单个Tab，根据屏幕尺寸调整样式（图标在左，文字在右）
  Widget _buildTab(
      IconData icon, String label, bool isMobile, bool isSmallPhone) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    if (isSmallPhone) {
      // 小屏幕手机：只显示文字，无图标
      return Tab(
        child: Text(
          label,
          style: TextStyle(fontSize: 11),
        ),
        height: 28,
      );
    } else {
      // 手机/桌面/平板：图标在左，文字在右（水平排列）
      final iconSize = isMobile ? 13.0 : 15.0;
      final fontSize = isMobile ? 11.0 : 12.5;
      final height = isMobile ? 26.0 : 30.0;
      return Tab(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Icon(icon, size: iconSize, color: glass.onSurface),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(fontSize: fontSize),
            ),
          ],
        ),
        height: height,
      );
    }
  }

  /// 构建屏幕切换设置界面（OSD_CHAN, OSD_SW_METHOD, 事件屏幕等）
  Widget _buildScreenSwitchSettings(
      Map<String, dynamic> parameters, TelemetryProvider provider) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final screenWidth = MediaQuery.of(context).size.width;
    final isMobile = FcSettingsUi.isLayoutNarrow(context, breakpoint: 600);

    return SingleChildScrollView(
      padding: EdgeInsets.all(isMobile ? 8 : 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 屏幕切换通道设置
          _buildSection(
            title: _t(zh: '屏幕切换设置', en: 'Screen Switching Settings'),
            glass: glass,
            maxGridColumns: 2,
            gridChildAspectRatio: 3.2,
            children: [
              _buildDropdownSetting(
                label: _t(
                    zh: AppText.ui('OSD_CHAN - 屏幕切换通道'),
                    en: 'OSD_CHAN - screen switch channel'),
                value: parameters['OSD_CHAN']?.toInt() ?? 0,
                options: [
                  _DropdownOption(
                      value: 0,
                      label: _t(zh: '禁用', en: 'Disabled'),
                      description:
                          _t(zh: '不使用通道切屏', en: 'No channel-based switching')),
                  _DropdownOption(
                      value: 5,
                      label: _t(zh: '通道 5', en: 'Channel 5'),
                      description: _t(zh: '通道5', en: 'Chan5')),
                  _DropdownOption(
                      value: 6,
                      label: _t(zh: '通道 6', en: 'Channel 6'),
                      description: _t(zh: '通道6', en: 'Chan6')),
                  _DropdownOption(
                      value: 7,
                      label: _t(zh: '通道 7', en: 'Channel 7'),
                      description: _t(zh: '通道7', en: 'Chan7')),
                  _DropdownOption(
                      value: 8,
                      label: _t(zh: '通道 8', en: 'Channel 8'),
                      description: _t(zh: '通道8', en: 'Chan8')),
                  _DropdownOption(
                      value: 9,
                      label: _t(zh: '通道 9', en: 'Channel 9'),
                      description: _t(zh: '通道9', en: 'Chan9')),
                  _DropdownOption(
                      value: 10,
                      label: _t(zh: '通道 10', en: 'Channel 10'),
                      description: _t(zh: '通道10', en: 'Chan10')),
                  _DropdownOption(
                      value: 11,
                      label: _t(zh: '通道 11', en: 'Channel 11'),
                      description: _t(zh: '通道11', en: 'Chan11')),
                  _DropdownOption(
                      value: 12,
                      label: _t(zh: '通道 12', en: 'Channel 12'),
                      description: _t(zh: '通道12', en: 'Chan12')),
                  _DropdownOption(
                      value: 13,
                      label: _t(zh: '通道 13', en: 'Channel 13'),
                      description: _t(zh: '通道13', en: 'Chan13')),
                  _DropdownOption(
                      value: 14,
                      label: _t(zh: '通道 14', en: 'Channel 14'),
                      description: _t(zh: '通道14', en: 'Chan14')),
                  _DropdownOption(
                      value: 15,
                      label: _t(zh: '通道 15', en: 'Channel 15'),
                      description: _t(zh: '通道15', en: 'Chan15')),
                  _DropdownOption(
                      value: 16,
                      label: _t(zh: '通道 16', en: 'Channel 16'),
                      description: _t(zh: '通道16', en: 'Chan16')),
                ],
                onChanged: (value) =>
                    widget.setParameterSync('OSD_CHAN', value.toDouble()),
              ),
              _buildDropdownSetting(
                label: _t(
                    zh: AppText.ui('OSD_SW_METHOD - 切换方式'),
                    en: 'OSD_SW_METHOD - switch method'),
                value: parameters['OSD_SW_METHOD']?.toInt() ?? 0,
                options: OsdSwMethodOption.options
                    .map((o) => _DropdownOption(
                        value: o.value,
                        label: o.label,
                        description: o.description))
                    .toList(),
                onChanged: (value) =>
                    widget.setParameterSync('OSD_SW_METHOD', value.toDouble()),
              ),
            ],
            isGrid: !isMobile,
          ),

          const SizedBox(height: 8),

          // 事件触发屏幕设置
          _buildSection(
            title: _t(zh: '事件触发屏幕', en: 'Event Trigger Screens'),
            glass: glass,
            maxGridColumns: 3,
            gridChildAspectRatio: 3.2,
            children: [
              _buildDropdownSetting(
                label: _t(
                    zh: AppText.ui('OSD_ARM_SCR - 解锁后显示'),
                    en: 'OSD_ARM_SCR - show when armed'),
                value: parameters['OSD_ARM_SCR']?.toInt() ?? 0,
                options: OsdEventScreenOption.options
                    .map((o) => _DropdownOption(value: o.value, label: o.label))
                    .toList(),
                onChanged: (value) =>
                    widget.setParameterSync('OSD_ARM_SCR', value.toDouble()),
              ),
              _buildDropdownSetting(
                label: _t(
                    zh: AppText.ui('OSD_DSARM_SCR - 未解锁时显示'),
                    en: 'OSD_DSARM_SCR - show when disarmed'),
                value: parameters['OSD_DSARM_SCR']?.toInt() ?? 0,
                options: OsdEventScreenOption.options
                    .map((o) => _DropdownOption(value: o.value, label: o.label))
                    .toList(),
                onChanged: (value) =>
                    widget.setParameterSync('OSD_DSARM_SCR', value.toDouble()),
              ),
              _buildDropdownSetting(
                label: _t(
                    zh: AppText.ui('OSD_FS_SCR - 失控保护时显示'),
                    en: 'OSD_FS_SCR - show during failsafe'),
                value: parameters['OSD_FS_SCR']?.toInt() ?? 0,
                options: OsdEventScreenOption.options
                    .map((o) => _DropdownOption(value: o.value, label: o.label))
                    .toList(),
                onChanged: (value) =>
                    widget.setParameterSync('OSD_FS_SCR', value.toDouble()),
              ),
            ],
            isGrid: !isMobile,
          ),

          const SizedBox(height: 8),

          // 各屏幕PWM范围设置（用于PWM范围选择屏幕）- 2x2网格布局更紧凑
          _buildSection(
            title: _t(
                zh: AppText.ui('屏幕 PWM 范围（用于 PWM 区间切屏）'),
                en: 'Screen PWM Ranges (for PWM range selection)'),
            glass: glass,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (int i = 1; i <= 4; i++)
                    SizedBox(
                      width: isMobile ? double.infinity : 260,
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(8, 8, 8, 6),
                        decoration: BoxDecoration(
                          color: glass.surface.withValues(alpha: 0.5),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _t(zh: 'OSD$i PWM 范围', en: 'OSD$i PWM range'),
                              style: TextStyle(
                                color: glass.onSurface,
                                fontSize: AgcType.bodySmall,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Expanded(
                                  child: _buildNumberInput(
                                    label: _t(zh: '最小', en: 'Min'),
                                    value: parameters['OSD${i}_CHAN_MIN']
                                            ?.toInt() ??
                                        0,
                                    min: 0,
                                    max: 2200,
                                    onChanged: (value) =>
                                        widget.setParameterSync(
                                            'OSD${i}_CHAN_MIN',
                                            value.toDouble()),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: _buildNumberInput(
                                    label: _t(zh: '最大', en: 'Max'),
                                    value: parameters['OSD${i}_CHAN_MAX']
                                            ?.toInt() ??
                                        0,
                                    min: 0,
                                    max: 2200,
                                    onChanged: (value) =>
                                        widget.setParameterSync(
                                            'OSD${i}_CHAN_MAX',
                                            value.toDouble()),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ],
            isGrid: false,
          ),
        ],
      ),
    );
  }

  /// 为指定OSD屏幕构建项目坐标设置（支持OSD1-OSD4）
  Widget _buildOsdItemCoordinatesForScreen(
    int screenNum,
    Map<String, dynamic> parameters,
    TelemetryProvider provider, {
    bool flexible = true,
  }) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final osdItems = _getOsdItemsList();

    // 确定要显示的项：如果有选中的项就显示选中的，否则显示第一个项
    String? itemKeyToShow;
    String? itemNameToShow;

    if (_selectedOsdItemKey != null) {
      // 如果选中了某个项，检查该项是否存在
      final selectedItem = osdItems.firstWhere(
        (item) => item['key'] == _selectedOsdItemKey,
        orElse: () => {},
      );
      if (selectedItem.isNotEmpty) {
        itemKeyToShow = _selectedOsdItemKey;
        itemNameToShow = selectedItem['name'] as String;
      }
    }

    // 如果没有选中的项或选中的项不存在，使用第一个项
    if (itemKeyToShow == null && osdItems.isNotEmpty) {
      itemKeyToShow = osdItems[0]['key'] as String;
      itemNameToShow = osdItems[0]['name'] as String;
    }

    return FcSettingsSectionCard(
      title: _t(
          zh: '${'OSD'}${screenNum}${AppText.ui(' 项位置设置')}',
          en: 'OSD$screenNum item position settings'),
      showTitle: true,
      padding: EdgeInsets.zero,
      margin: EdgeInsets.zero,
      children: [
        if (flexible)
          Expanded(
            child: itemKeyToShow == null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Text(
                        AppLocalizations.of(context)!.noAvailableOsdItems,
                        style: TextStyle(
                          color: glass.onSurfaceVariant,
                          fontSize: AgcType.bodySmall,
                        ),
                      ),
                    ),
                  )
                : SingleChildScrollView(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    child: _buildOsdItemCoordinateRowForScreen(
                        screenNum,
                        itemKeyToShow,
                        itemNameToShow ?? '',
                        parameters,
                        provider),
                  ),
          )
        else if (itemKeyToShow == null)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              AppLocalizations.of(context)!.noAvailableOsdItems,
              style: TextStyle(
                color: glass.onSurfaceVariant,
                fontSize: AgcType.bodySmall,
              ),
            ),
          )
        else
          SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: _buildOsdItemCoordinateRowForScreen(screenNum, itemKeyToShow,
                itemNameToShow ?? '', parameters, provider),
          ),
      ],
    );
  }

  /// 构建单个OSD项目的坐标设置行（支持OSD1-OSD4）
  Widget _buildOsdItemCoordinateRowForScreen(
      int screenNum,
      String itemKey,
      String itemName,
      Map<String, dynamic> parameters,
      TelemetryProvider provider) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final enParam = 'OSD${screenNum}_${itemKey}_EN';
    final xParam = 'OSD${screenNum}_${itemKey}_X';
    final yParam = 'OSD${screenNum}_${itemKey}_Y';

    final cacheKey = _osdCacheKey(screenNum, itemKey);

    // 优先使用本地缓存，如果没有则从parameters读取
    final enValue = _osdItemEnabledCache.containsKey(cacheKey)
        ? _osdItemEnabledCache[cacheKey]!
        : ((parameters[enParam]?.toInt() ?? 0) != 0);

    // 优先使用临时位置（参数坐标），如果没有则使用参数中的位置
    int xValue, yValue;
    if (_osdTempPositions.containsKey(cacheKey)) {
      xValue = _osdTempPositions[cacheKey]!['x']!;
      yValue = _osdTempPositions[cacheKey]!['y']!;
    } else {
      xValue = parameters[xParam]?.toInt() ?? 0;
      yValue = parameters[yParam]?.toInt() ?? 0;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        // 关键修复：浅色主题的 controlBackground 是“黑色 0.08”，不能再把 alpha 提高到 0.65（会变成深灰块）
        color: isDark
            ? glass.surfaceContainerHighest.withValues(alpha: 0.65)
            : glass.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AgcRadius.xs),
        border: Border.all(
          color: glass.outlineVariant.withValues(alpha: 0.2),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 项目名称
          Text(
            itemName,
            style: TextStyle(
              color: glass.onSurface,
              fontSize: AgcType.bodySmall,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          // EN复选框
          // 第二层优化：使用独立的Selector，只监听单个参数的值
          Selector<TelemetryProvider, int?>(
            key: ValueKey(enParam),
            selector: (context, provider) {
              return provider.parameters[enParam]?.toInt();
            },
            shouldRebuild: (prev, next) => prev != next,
            builder: (context, paramValue, child) {
              // 优先使用本地缓存，如果没有则使用参数值
              final effectiveEnabled =
                  _osdItemEnabledCache.containsKey(cacheKey)
                      ? _osdItemEnabledCache[cacheKey]!
                      : ((paramValue ?? 0) != 0);
              return Row(
                children: [
                  Text(
                    AppLocalizations.of(context)!.enable,
                    style:
                        TextStyle(color: glass.onSurfaceVariant, fontSize: 11),
                  ),
                  const SizedBox(width: 8),
                  Checkbox(
                    value: effectiveEnabled,
                    onChanged: (value) {
                      final currentProvider = Provider.of<TelemetryProvider>(
                          context,
                          listen: false);
                      _toggleOsdItemForScreen(
                          screenNum,
                          currentProvider.parameters,
                          itemKey,
                          value ?? false,
                          currentProvider);
                    },
                    activeColor: AgcStatus.info,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 2),
          // X坐标
          Row(
            children: [
              Text(
                AppLocalizations.of(context)!.xCoordinate,
                style: TextStyle(color: glass.onSurfaceVariant, fontSize: 11),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 70,
                child: Selector<TelemetryProvider, int?>(
                  key: ValueKey(xParam),
                  selector: (context, provider) {
                    return provider.parameters[xParam]?.toInt();
                  },
                  shouldRebuild: (prev, next) {
                    // 如果输入框有焦点，不重建（避免打断用户输入）
                    final focusNode = _osdInputFocusNodes[xParam];
                    if (focusNode != null && focusNode.hasFocus) return false;
                    return prev != next;
                  },
                  builder: (context, paramValue, child) {
                    // 优先使用临时位置，如果没有则使用参数值
                    final effectiveValue =
                        _osdTempPositions.containsKey(cacheKey)
                            ? _osdTempPositions[cacheKey]!['x']
                            : (paramValue ?? xValue);
                    return _buildOsdCoordinateInput(
                      paramName: xParam,
                      currentValue: effectiveValue ?? 0,
                      onSubmitted: (value) {
                        // 手动输入时也更新临时位置，不直接写入飞控
                        final numValue = int.tryParse(value.trim());
                        if (numValue != null) {
                          // 获取网格大小限制
                          final provider = Provider.of<TelemetryProvider>(
                              context,
                              listen: false);
                          final txtRes = provider
                                  .parameters['OSD${screenNum}_TXT_RES']
                                  ?.toInt() ??
                              1;
                          final isHdLayout = txtRes == 1;
                          final maxX =
                              isHdLayout ? 59 : 29; // HD: 0-59, 非HD: 0-29

                          // 验证并限制坐标范围
                          final clampedX = numValue.clamp(0, maxX);

                          // 获取当前的Y坐标（优先使用临时位置）
                          int currentY;
                          if (_osdTempPositions.containsKey(cacheKey)) {
                            currentY = _osdTempPositions[cacheKey]!['y']!;
                          } else {
                            currentY =
                                provider.parameters[yParam]?.toInt() ?? 0;
                          }
                          // 更新临时位置
                          _updateOsdItemPositionTemp(
                              screenNum, itemKey, clampedX, currentY);
                        }
                      },
                      onEditingComplete: () {
                        // 失去焦点时也更新临时位置
                        final controller = _osdInputControllers[xParam];
                        if (controller != null) {
                          final value = controller.text;
                          final numValue = int.tryParse(value.trim());
                          if (numValue != null) {
                            // 获取网格大小限制
                            final provider = Provider.of<TelemetryProvider>(
                                context,
                                listen: false);
                            final txtRes = provider
                                    .parameters['OSD${screenNum}_TXT_RES']
                                    ?.toInt() ??
                                1;
                            final isHdLayout = txtRes == 1;
                            final maxX =
                                isHdLayout ? 59 : 29; // HD: 0-59, 非HD: 0-29

                            // 验证并限制坐标范围
                            final clampedX = numValue.clamp(0, maxX);

                            // 获取当前的Y坐标（优先使用临时位置）
                            int currentY;
                            if (_osdTempPositions.containsKey(cacheKey)) {
                              currentY = _osdTempPositions[cacheKey]!['y']!;
                            } else {
                              currentY =
                                  provider.parameters[yParam]?.toInt() ?? 0;
                            }
                            // 更新临时位置
                            _updateOsdItemPositionTemp(
                                screenNum, itemKey, clampedX, currentY);
                          }
                        }
                      },
                    );
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          // Y坐标
          Row(
            children: [
              Text(
                AppLocalizations.of(context)!.yCoordinate,
                style: TextStyle(color: glass.onSurfaceVariant, fontSize: 11),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 70,
                child: Selector<TelemetryProvider, int?>(
                  key: ValueKey(yParam),
                  selector: (context, provider) {
                    return provider.parameters[yParam]?.toInt();
                  },
                  shouldRebuild: (prev, next) {
                    // 如果输入框有焦点，不重建（避免打断用户输入）
                    final focusNode = _osdInputFocusNodes[yParam];
                    if (focusNode != null && focusNode.hasFocus) return false;
                    return prev != next;
                  },
                  builder: (context, paramValue, child) {
                    // 优先使用临时位置，如果没有则使用参数值
                    final effectiveValue =
                        _osdTempPositions.containsKey(cacheKey)
                            ? _osdTempPositions[cacheKey]!['y']
                            : (paramValue ?? yValue);
                    return _buildOsdCoordinateInput(
                      paramName: yParam,
                      currentValue: effectiveValue ?? 0,
                      onSubmitted: (value) {
                        // 手动输入时也更新临时位置，不直接写入飞控
                        final numValue = int.tryParse(value.trim());
                        if (numValue != null) {
                          // 获取网格大小限制
                          final provider = Provider.of<TelemetryProvider>(
                              context,
                              listen: false);
                          final txtRes = provider
                                  .parameters['OSD${screenNum}_TXT_RES']
                                  ?.toInt() ??
                              1;
                          final isHdLayout = txtRes == 1;
                          final maxY =
                              isHdLayout ? 21 : 15; // HD: 0-21, 非HD: 0-15

                          // 验证并限制坐标范围
                          final clampedY = numValue.clamp(0, maxY);

                          // 获取当前的X坐标（优先使用临时位置）
                          int currentX;
                          if (_osdTempPositions.containsKey(cacheKey)) {
                            currentX = _osdTempPositions[cacheKey]!['x']!;
                          } else {
                            currentX =
                                provider.parameters[xParam]?.toInt() ?? 0;
                          }
                          // 更新临时位置
                          _updateOsdItemPositionTemp(
                              screenNum, itemKey, currentX, clampedY);
                        }
                      },
                      onEditingComplete: () {
                        // 失去焦点时也更新临时位置
                        final controller = _osdInputControllers[yParam];
                        if (controller != null) {
                          final value = controller.text;
                          final numValue = int.tryParse(value.trim());
                          if (numValue != null) {
                            // 获取网格大小限制
                            final provider = Provider.of<TelemetryProvider>(
                                context,
                                listen: false);
                            final txtRes = provider
                                    .parameters['OSD${screenNum}_TXT_RES']
                                    ?.toInt() ??
                                1;
                            final isHdLayout = txtRes == 1;
                            final maxY =
                                isHdLayout ? 21 : 15; // HD: 0-21, 非HD: 0-15

                            // 验证并限制坐标范围
                            final clampedY = numValue.clamp(0, maxY);

                            // 获取当前的X坐标（优先使用临时位置）
                            int currentX;
                            if (_osdTempPositions.containsKey(cacheKey)) {
                              currentX = _osdTempPositions[cacheKey]!['x']!;
                            } else {
                              currentX =
                                  provider.parameters[xParam]?.toInt() ?? 0;
                            }
                            // 更新临时位置
                            _updateOsdItemPositionTemp(
                                screenNum, itemKey, currentX, clampedY);
                          }
                        }
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// 构建OSD坐标输入框（使用缓存的controller，防止输入时被刷新）
  /// 支持实时显示拖动时的临时位置
  Widget _buildOsdCoordinateInput({
    required String paramName,
    required int currentValue,
    required Function(String) onSubmitted,
    VoidCallback? onEditingComplete,
  }) {
    // 获取或创建controller
    if (!_osdInputControllers.containsKey(paramName)) {
      _osdInputControllers[paramName] = TextEditingController(
        text: currentValue.toString(),
      );
    }

    // 获取或创建焦点节点
    if (!_osdInputFocusNodes.containsKey(paramName)) {
      _osdInputFocusNodes[paramName] = FocusNode();
    }

    final controller = _osdInputControllers[paramName]!;
    final focusNode = _osdInputFocusNodes[paramName]!;

    // 更新或存储 onEditingComplete 回调
    _osdEditingCompleteCallbacks[paramName] = onEditingComplete;

    // 如果尚未添加监听器，则添加焦点监听器
    if (!_osdFocusListenersAdded.contains(paramName)) {
      focusNode.addListener(() {
        // 当失去焦点时调用最新的 onEditingComplete 回调
        if (!focusNode.hasFocus) {
          final callback = _osdEditingCompleteCallbacks[paramName];
          if (callback != null) {
            callback();
          }
        }
      });
      _osdFocusListenersAdded.add(paramName);
    }

    // 更新controller值（如果参数已更新且输入框未聚焦）
    if (!focusNode.hasFocus) {
      final newValueStr = currentValue.toString();
      if (controller.text != newValueStr) {
        controller.text = newValueStr;
      }
    }

    return TextField(
      controller: controller,
      focusNode: focusNode,
      style: TextStyle(
          color: Theme.of(context).colorScheme.onSurface, fontSize: AgcType.bodySmall),
      keyboardType: TextInputType.number,
      decoration: InputDecoration(
        filled: true,
        // 坐标输入框背景保持透明（白色主题下避免发灰），文字颜色由 textPrimary 决定（白色主题为黑色）
        fillColor: Colors.transparent,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AgcRadius.xs),
          borderSide: BorderSide(
              color: Theme.of(context)
                  .colorScheme
                  .outlineVariant
                  .withValues(alpha: 0.3)),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      ),
      onSubmitted: onSubmitted,
      onEditingComplete: onEditingComplete,
    );
  }

  void _applyOsdChanges() async {
    if (!_hasOsdChanges && _osdTempPositions.isEmpty) return;

    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final parameters = provider.parameters;

    debugPrint('💾 [OSD设置] 开始写入OSD布局，临时位置项数: ${_osdTempPositions.length}');

    // 关键修复：处理所有临时位置中的项（用户拖动过的项）
    // 这是主要的数据源，确保所有拖动过的项都能正确写入
    final List<({int screenNum, String itemKey, int x, int y})> itemsToWrite =
        [];

    // 先收集所有需要写入的项（临时位置中的项）
    for (var entry in _osdTempPositions.entries) {
      final parsed = OsdCoordinateHelper.parseCacheKey(entry.key);
      if (parsed == null) continue;
      final position = entry.value;
      itemsToWrite.add((
        screenNum: parsed.screenNum,
        itemKey: parsed.itemKey,
        x: position['x']!,
        y: position['y']!,
      ));
      debugPrint(
          '📋 [OSD设置] 准备写入项: OSD${parsed.screenNum}_${parsed.itemKey} -> X=${position['x']}, Y=${position['y']}');
    }

    // 如果临时位置为空，但仍然有变更标记，检查是否有新启用的项需要初始化位置
    if (itemsToWrite.isEmpty && _hasOsdChanges) {
      debugPrint('⚠️ [OSD设置] 临时位置为空，但标记有变更，检查是否有新启用的项');
      final osdItems = _getOsdItemsList();
      final screenNum = _currentScreen;
      for (var item in osdItems) {
        final itemKey = item['key'] as String;
        final xParam = 'OSD${screenNum}_${itemKey}_X';
        final yParam = 'OSD${screenNum}_${itemKey}_Y';

        // 检查该项是否刚启用且位置为(0,0)
        final isEnabled = _isOsdItemEnabled(parameters, screenNum, itemKey);
        if (isEnabled) {
          final currentX = parameters[xParam]?.toInt() ?? 0;
          final currentY = parameters[yParam]?.toInt() ?? 0;
          if (currentX == 0 && currentY == 0) {
            // 新启用的项，给一个默认位置（右上角，避免与其他项重叠）
            final txtRes = parameters['OSD${screenNum}_TXT_RES']?.toInt() ?? 1;
            final isHdLayout = txtRes == 1;
            final defaultX = isHdLayout ? 55 : 25; // 右上角附近
            final defaultY = isHdLayout ? 2 : 1;
            itemsToWrite.add((
              screenNum: screenNum,
              itemKey: itemKey,
              x: defaultX,
              y: defaultY,
            ));
            debugPrint(
                '🔧 [OSD设置] 新启用项，设置默认位置: OSD${screenNum}_$itemKey -> X=$defaultX, Y=$defaultY');
          }
        }
      }
    }

    // 写入所有需要写入的项
    bool allSuccess = true;
    for (var entry in itemsToWrite) {
      final osdEnable = (parameters['OSD${entry.screenNum}_ENABLE']?.toInt() ??
              (entry.screenNum == 1 ? 1 : 0)) !=
          0;
      if (!osdEnable) {
        debugPrint(
            '⚠️ [OSD设置] 警告：OSD${entry.screenNum}_ENABLE 未启用，位置参数已写入但可能不会显示');
      }

      final success = await _writeOsdItemPosition(
          entry.screenNum, entry.itemKey, entry.x, entry.y, parameters);
      if (!success) {
        allSuccess = false;
        debugPrint('❌ [OSD设置] 项写入失败: OSD${entry.screenNum}_${entry.itemKey}');
      }
    }

    if (!allSuccess) {
      debugPrint('⚠️ [OSD设置] 部分项写入失败，请检查连接');
    }

    // 延迟200ms后保存到EEPROM，确保所有参数写入完成
    await Future.delayed(const Duration(milliseconds: 200));

    // 保存参数到EEPROM，确保重启后不丢失
    await _saveOsdParametersToEeprom();

    if (!mounted) return;
    setState(() {
      _osdTempPositions.clear();
      _hasOsdChanges = false;
    });

    if (mounted) {
      final currentEnable =
          (parameters['OSD${_currentScreen}_ENABLE']?.toInt() ??
                  (_currentScreen == 1 ? 1 : 0)) !=
              0;
      final message = allSuccess
          ? (currentEnable
              ? _t(zh: 'OSD 布局已保存到 EEPROM', en: 'OSD layout saved to EEPROM')
              : _t(
                  zh: AppText.ui('OSD 布局已保存，但当前屏幕 OSD 未启用，请先开启 OSD 显示。'),
                  en:
                      'OSD layout saved, but the current screen OSD is disabled. Please enable OSD display first.'))
          : _t(
              zh: AppText.ui('OSD 布局保存完成，但部分项目写入失败，请检查连接。'),
              en: 'OSD layout save finished, but some items may have failed to write. Please check the connection.');
      CustomAlert.showSuccess(context, message,
          duration: const Duration(seconds: 2));
    }
  }

  /// 写入单个OSD项的位置参数（辅助方法，确保EN、X、Y按顺序写入）
  /// 返回是否成功写入
  Future<bool> _writeOsdItemPosition(int screenNum, String itemKey, int x,
      int y, Map<String, dynamic> parameters) async {
    final cacheKey = _osdCacheKey(screenNum, itemKey);
    final enParam = 'OSD${screenNum}_${itemKey}_EN';
    final xParam = 'OSD${screenNum}_${itemKey}_X';
    final yParam = 'OSD${screenNum}_${itemKey}_Y';

    try {
      // 先确保该项Enabled（如果未启用，先启用它）
      final currentEnValue = (parameters[enParam]?.toInt() ?? 0);
      if (currentEnValue == 0) {
        debugPrint('🔧 [OSD设置] 写入位置前先启用项: OSD${screenNum}_$itemKey');
        final enableSuccess = await widget.setParameterSync(enParam, 1.0);
        if (enableSuccess) {
          // 更新本地UI缓存（参数缓存已由setParameterSync内部更新）
          if (!mounted) return false;
          setState(() {
            _osdItemEnabledCache[cacheKey] = true;
          });
          // 启用后短暂等待，确保飞控处理完成，然后立即写入XY
          await Future.delayed(const Duration(milliseconds: 50));
        } else {
          debugPrint('❌ [OSD设置] 启用项失败: OSD${screenNum}_$itemKey，跳过位置参数写入');
          return false; // 如果启用失败，返回失败
        }
      }

      // 紧接着写入位置参数（必须在EN启用后立即写入，不要间隔太久）
      debugPrint('📝 [OSD设置] 写入项位置: OSD${screenNum}_$itemKey -> X=$x, Y=$y');

      // 写入X坐标（setParameterSync内部会调用provider.updateParameter更新缓存）
      final xSuccess = await widget.setParameterSync(xParam, x.toDouble());
      if (!xSuccess) {
        debugPrint('❌ [OSD设置] X坐标写入失败: OSD${screenNum}_$itemKey');
        return false;
      }

      // 短暂等待，确保X写入完成
      await Future.delayed(const Duration(milliseconds: 30));

      // X写入成功后，立即写入Y（setParameterSync内部会调用provider.updateParameter更新缓存）
      final ySuccess = await widget.setParameterSync(yParam, y.toDouble());
      if (!ySuccess) {
        debugPrint('❌ [OSD设置] Y坐标写入失败: OSD${screenNum}_$itemKey');
        return false;
      }

      debugPrint('✅ [OSD设置] 项位置写入完成: OSD${screenNum}_$itemKey -> X=$x, Y=$y');
      // 注意：参数缓存已由setParameterSync内部通过provider.updateParameter更新，无需手动修改

      // 每个项的所有参数写入完成后，稍等片刻再处理下一项
      await Future.delayed(const Duration(milliseconds: 50));

      return true;
    } catch (e) {
      debugPrint('❌ [OSD设置] 写入项位置异常: $itemKey, 错误: $e');
      return false;
    }
  }

  /// 保存OSD参数到EEPROM（确保重启后不丢失）
  Future<void> _saveOsdParametersToEeprom() async {
    final connectionService = ConnectionService();
    if (!connectionService.isConnected) {
      debugPrint('⚠️ [OSD设置] 未连接，无法保存参数到EEPROM');
      return;
    }

    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final fcT = provider.resolveMavlinkAutopilotCommandTarget();
    final targetSystem = fcT.$1;
    final targetComponent = fcT.$2;

    // 延迟500ms后保存，确保参数写入完成（ArduPilot参数写入需要一定时间）
    // 参考：Mission Planner和QGC通常延迟200-500ms
    await Future.delayed(const Duration(milliseconds: 500));

    debugPrint('💾 [OSD设置] 开始保存参数到EEPROM...');
    final success = await MavlinkCommandBuilder.saveParametersToEeprom(
      connectionService,
      targetSystem,
      targetComponent,
    );

    if (success) {
      debugPrint('✅ [OSD设置] 保存参数到EEPROM命令已发送，请等待飞控确认');
      // 再延迟200ms，确保命令已发送
      await Future.delayed(const Duration(milliseconds: 200));
    } else {
      debugPrint('❌ [OSD设置] 保存参数到EEPROM命令发送失败，重启后可能丢失');
    }
  }

  /// 在预览区域构建OSD项
  Widget _buildOsdItemsOnPreview(
      int screenNum,
      Map<String, dynamic> parameters,
      double previewWidth,
      double previewHeight,
      int gridWidth,
      int gridHeight,
      bool isHdLayout) {
    final List<Widget> items = [];
    final maxX = isHdLayout ? 59 : 29;

    // 计算网格单元大小
    final cellWidth = previewWidth / gridWidth;
    final cellHeight = previewHeight / gridHeight;

    Widget buildOsdItemContent({
      required String itemKey,
      FontWeight fontWeight = FontWeight.normal,
      double opacity = 1.0,
    }) {
      final child = _osdShowNames
          ? Text(
              _getOsdItemName(itemKey),
              style: _osdPreviewLabelStyle(
                cellWidth,
                cellHeight,
                fontWeight: fontWeight,
              ),
            )
          : OsdTextWidget(
              itemKey: itemKey,
              cellWidth: cellWidth,
              cellHeight: cellHeight,
              // ArduPilot OSD 走 Mission Planner 字符码表，不能用 INAV .mcm。
              useMcmFont: false,
            );
      if (opacity >= 1.0) return child;
      return Opacity(opacity: opacity, child: child);
    }

    // 定义所有OSD项及其默认位置
    final osdItems = _getOsdItemsList();

    for (var item in osdItems) {
      final itemKey = item['key'] as String;
      final enabled = _isOsdItemEnabled(parameters, screenNum, itemKey);
      if (enabled) {
        // 优先使用临时位置（参数坐标），如果没有则使用参数中的位置
        int paramX, paramY;
        final cacheKey = _osdCacheKey(screenNum, itemKey);
        if (_osdTempPositions.containsKey(cacheKey)) {
          paramX = _osdTempPositions[cacheKey]!['x']!;
          paramY = _osdTempPositions[cacheKey]!['y']!;
        } else {
          paramX = _getOsdItemX(parameters, screenNum, itemKey);
          paramY = _getOsdItemY(parameters, screenNum, itemKey);
        }

        final visualX = OsdCoordinateHelper.paramToVisualX(paramX, itemKey);

        items.add(
          Positioned(
            left: visualX.toDouble() * cellWidth,
            top: paramY.toDouble() * cellHeight,
            child: Draggable(
              feedback: Material(
                color: Colors.transparent,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFF3A3A3A),
                    borderRadius: BorderRadius.circular(2),
                    border: Border.all(
                      color: Colors.white.withOpacity(0.3),
                      width: 1,
                    ),
                  ),
                  child: buildOsdItemContent(itemKey: itemKey),
                ),
              ),
              childWhenDragging: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFF3A3A3A).withOpacity(0.5),
                  borderRadius: BorderRadius.circular(2),
                ),
                child: buildOsdItemContent(itemKey: itemKey, opacity: 0.5),
              ),
              onDragEnd: (details) {
                // 使用GlobalKey获取预览区域的RenderBox
                final RenderBox? previewBox = _osdPreviewKey.currentContext
                    ?.findRenderObject() as RenderBox?;
                if (previewBox != null && previewBox.hasSize) {
                  // 将全局坐标转换为预览区域的本地坐标
                  final localPosition =
                      previewBox.globalToLocal(details.offset);

                  // 获取预览区域的实际尺寸
                  final actualWidth = previewBox.size.width;
                  final actualHeight = previewBox.size.height;

                  // 确保坐标在预览区域内
                  final clampedX = localPosition.dx.clamp(0.0, actualWidth);
                  final clampedY = localPosition.dy.clamp(0.0, actualHeight);

                  // 重新计算cellWidth和cellHeight（使用实际尺寸）
                  final actualCellWidth = actualWidth / gridWidth;
                  final actualCellHeight = actualHeight / gridHeight;

                  // 视觉网格坐标（与 MP 一致使用 floor）
                  final visualX = (clampedX / actualCellWidth)
                      .floor()
                      .clamp(0, gridWidth - 1);
                  final gridY = (clampedY / actualCellHeight)
                      .floor()
                      .clamp(0, gridHeight - 1);

                  // 转换为飞控参数坐标（锚点）
                  final paramX =
                      OsdCoordinateHelper.visualToParamX(visualX, itemKey)
                          .clamp(0, maxX);

                  // 更新临时位置（延迟写入）
                  _updateOsdItemPositionTemp(screenNum, itemKey, paramX, gridY);
                }
              },
              child: GestureDetector(
                onTap: () {
                  // 点击OSD项时，自动选中该项并显示其坐标
                  setState(() {
                    _selectedOsdItemKey = itemKey;
                  });
                },
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(2),
                    border: (_selectedOsdItemKey == itemKey)
                        ? Border.all(
                            color: AgcStatus.info.withOpacity(0.8),
                            width: 2,
                          )
                        : null,
                  ),
                  child: buildOsdItemContent(
                    itemKey: itemKey,
                    fontWeight: (_selectedOsdItemKey == itemKey)
                        ? FontWeight.bold
                        : FontWeight.normal,
                  ),
                ),
              ),
            ),
          ),
        );
      }
    }

    return Stack(children: items);
  }

  void _cancelOsdChanges() {
    setState(() {
      _osdTempPositions.clear();
      _hasOsdChanges = false;
    });

    CustomAlert.showInfo(
        context, AppLocalizations.of(context)!.osdLayoutChangesCancelled,
        duration: const Duration(seconds: 1));
  }

  /// 确认写入OSD变更
  Future<void> _confirmApplyOsdChanges() async {
    if (!_hasOsdChanges) return;

    // 显示确认对话框
    final screenContext = context;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        final ColorScheme glass = Theme.of(context).colorScheme;
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return AlertDialog(
          backgroundColor:
              isDark ? glass.surfaceContainerHighest : Colors.white,
          surfaceTintColor: Colors.transparent,
          title: Text(
            AppLocalizations.of(context)!.confirmWrite,
            style: TextStyle(color: glass.onSurface),
          ),
          content: Text(
            AppLocalizations.of(context)!
                .confirmWriteOsdPositions(_osdTempPositions.length),
            style: TextStyle(color: glass.onSurfaceVariant),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(
                AppLocalizations.of(context)!.cancel,
                style: TextStyle(color: glass.onSurfaceVariant),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(
                AppLocalizations.of(context)!.confirm,
                style: const TextStyle(color: AgcStatus.info),
              ),
            ),
          ],
        );
      },
    );

    if (confirmed == true) {
      _applyOsdChanges();
    }
  }

  /// 为指定OSD屏幕构建项目选项列表（支持OSD1-OSD4）
  Widget _buildOsdItemOptionsForScreen(int screenNum,
      Map<String, dynamic> parameters, TelemetryProvider provider) {
    final osdItems = _getOsdItemsList();
    final glass = Theme.of(context).colorScheme;

    return Container(
      decoration: FcSettingsUi.sectionDecoration(context),
      padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _t(zh: 'OSD$screenNum 项目开关', en: 'OSD$screenNum item options'),
            style: TextStyle(
              color: glass.onSurface,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Expanded(
            child: _buildOsdItemOptionsList(
              screenNum: screenNum,
              osdItems: osdItems,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOsdItemOptionsList({
    required int screenNum,
    required List<Map<String, dynamic>> osdItems,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = _osdItemOptionsColumns(constraints.maxWidth);
        const gap = 6.0;
        const rowGap = 4.0;

        if (cols == 1) {
          return ListView.builder(
            itemCount: osdItems.length,
            itemBuilder: (context, index) {
              final item = osdItems[index];
              return Padding(
                padding: const EdgeInsets.only(bottom: rowGap),
                child: _buildOsdItemOptionTile(
                  screenNum: screenNum,
                  itemKey: item['key']!,
                  itemName: item['name']!,
                ),
              );
            },
          );
        }

        final itemWidth = (constraints.maxWidth - gap * (cols - 1)) / cols;
        final rows = <Widget>[];
        for (var i = 0; i < osdItems.length; i += cols) {
          if (i > 0) rows.add(const SizedBox(height: rowGap));
          final rowChildren = <Widget>[];
          for (var c = 0; c < cols && i + c < osdItems.length; c++) {
            if (c > 0) rowChildren.add(const SizedBox(width: gap));
            final item = osdItems[i + c];
            rowChildren.add(
              SizedBox(
                width: itemWidth,
                child: _buildOsdItemOptionTile(
                  screenNum: screenNum,
                  itemKey: item['key']!,
                  itemName: item['name']!,
                ),
              ),
            );
          }
          rows.add(
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: rowChildren,
            ),
          );
        }
        return ListView(children: rows);
      },
    );
  }

  Widget _buildOsdItemOptionTile({
    required int screenNum,
    required String itemKey,
    required String itemName,
  }) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final enParam = 'OSD${screenNum}_${itemKey}_EN';

    return Selector<TelemetryProvider, int?>(
      key: ValueKey(enParam),
      selector: (context, provider) {
        return provider.parameters[enParam]?.toInt();
      },
      shouldRebuild: (prev, next) => prev != next,
      builder: (context, paramValue, child) {
        final cacheKey = _osdCacheKey(screenNum, itemKey);
        final enabled = _osdItemEnabledCache.containsKey(cacheKey)
            ? _osdItemEnabledCache[cacheKey]!
            : ((paramValue ?? 0) != 0);

        return InkWell(
          onTap: () {
            setState(() {
              _selectedOsdItemKey = itemKey;
            });
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            decoration: BoxDecoration(
              color: (_selectedOsdItemKey == itemKey)
                  ? AgcStatus.info.withValues(alpha: 0.3)
                  : (enabled
                      ? AgcStatus.info.withValues(alpha: 0.2)
                      : Colors.transparent),
              borderRadius: BorderRadius.circular(AgcRadius.xs),
              border: Border.all(
                color: (_selectedOsdItemKey == itemKey)
                    ? AgcStatus.info
                    : (enabled
                        ? AgcStatus.info.withValues(alpha: 0.5)
                        : glass.outlineVariant.withValues(alpha: 0.3)),
                width: (_selectedOsdItemKey == itemKey) ? 2 : 1,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Checkbox(
                    value: enabled,
                    onChanged: (value) {
                      final currentProvider = Provider.of<TelemetryProvider>(
                        context,
                        listen: false,
                      );
                      _toggleOsdItemForScreen(
                        screenNum,
                        currentProvider.parameters,
                        itemKey,
                        value ?? false,
                        currentProvider,
                      );
                    },
                    activeColor: AgcStatus.info,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    visualDensity: VisualDensity.compact,
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: _buildOsdItemNameDisplay(itemName, itemKey),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// 构建OSD项名称显示（中文在上，英文在下，减小宽度）
  Widget _buildOsdItemNameDisplay(String itemName, String itemKey) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    // 解析名称格式："中文 (英文)" 或 "英文 (英文)" 或只有"英文"
    String chineseName = '';
    String englishName = '';

    // 尝试提取括号内的英文部分
    final match = RegExp(r'^(.+?)\s*\(([^)]+)\)$').firstMatch(itemName);
    if (match != null) {
      final beforeBracket = match.group(1)?.trim() ?? '';
      final inBracket = match.group(2)?.trim() ?? '';

      // 如果括号前后的内容相同（如"HDOP (HDOP)"），只显示一个
      if (beforeBracket == inBracket ||
          beforeBracket.toUpperCase() == inBracket.toUpperCase()) {
        englishName = inBracket;
        chineseName = '';
      } else {
        // 判断括号前是中文还是英文（简单判断：如果包含中文字符则认为是中文）
        final hasChinese = RegExp(r'[\u4e00-\u9fa5]').hasMatch(beforeBracket);
        if (hasChinese) {
          chineseName = beforeBracket;
          englishName = inBracket;
        } else {
          // 如果括号前也是英文，只显示括号内的英文
          englishName = inBracket;
          chineseName = '';
        }
      }
    } else {
      // 如果没有括号，整个名称作为英文
      englishName = itemName;
    }

    final isSelected = _selectedOsdItemKey == itemKey;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // 中文名称（上方）
        if (chineseName.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 1),
            child: Text(
              chineseName,
              style: TextStyle(
                color: glass.onSurface,
                fontSize: 11,
                height: 1.2,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        // 英文名称（下方）
        Text(
          englishName,
          style: TextStyle(
            color: chineseName.isNotEmpty
                ? glass.onSurfaceVariant
                : glass.onSurface,
            fontSize: chineseName.isNotEmpty ? 9 : 11,
            height: 1.2,
            fontWeight: isSelected ? FontWeight.w500 : FontWeight.normal,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }

  /// 从参数中同步OSD缓存（用于参数刷新后重建缓存）
  void _syncOsdCacheFromParameters(Map<String, dynamic> parameters) {
    debugPrint('🔄 [OSD设置] 参数刷新完成，同步OSD缓存...');

    // 检查是否有OSD参数（至少应该有OSD1_ENABLE）
    final osdParamKeys =
        parameters.keys.where((k) => k.toString().startsWith('OSD1_')).toList();
    if (osdParamKeys.isEmpty) {
      debugPrint('⚠️ [OSD设置] 参数中暂无OSD参数，跳过同步（可能参数还在加载中）');
      return;
    }

    // 检查是否有足够多的OSD参数（至少应该有OSD1_ENABLE和一些常见的OSD参数）
    // 如果只有很少的OSD参数，可能还在加载中
    if (osdParamKeys.length < 3) {
      debugPrint('⚠️ [OSD设置] OSD参数数量过少(${osdParamKeys.length})，可能还在加载中，延迟同步');
      // 延迟一段时间后再次尝试同步
      Future.delayed(const Duration(milliseconds: 800), () {
        if (mounted) {
          final provider =
              Provider.of<TelemetryProvider>(context, listen: false);
          _syncOsdCacheFromParameters(provider.parameters);
        }
      });
      return;
    }

    debugPrint('📋 [OSD设置] 检测到 ${osdParamKeys.length} 个OSD1参数，开始同步...');

    final osdItems = _getOsdItemsList();
    int enabledCount = 0;
    int positionCount = 0;

    setState(() {
      // 清除旧缓存
      _osdItemEnabledCache.clear();
      _osdTempPositions.clear();

      // 从新参数中重建 OSD1–OSD4 缓存
      for (var screenNum = 1; screenNum <= 4; screenNum++) {
        for (var item in osdItems) {
          final itemKey = item['key'] as String;
          final cacheKey = _osdCacheKey(screenNum, itemKey);
          final enParam = 'OSD${screenNum}_${itemKey}_EN';
          final xParam = 'OSD${screenNum}_${itemKey}_X';
          final yParam = 'OSD${screenNum}_${itemKey}_Y';

          // 检查EN参数是否存在
          if (!parameters.containsKey(enParam)) {
            _osdItemEnabledCache[cacheKey] = false;
            continue;
          }

          // 更新启用状态缓存
          final enabled = (parameters[enParam]?.toInt() ?? 0) != 0;
          _osdItemEnabledCache[cacheKey] = enabled;

          if (enabled) {
            enabledCount++;

            // 检查X和Y参数是否存在，如果存在则更新位置
            if (parameters.containsKey(xParam) &&
                parameters.containsKey(yParam)) {
              final x = parameters[xParam]?.toInt() ?? 0;
              final y = parameters[yParam]?.toInt() ?? 0;

              // 记录参数坐标（即使x或y为0也是有效位置）
              _osdTempPositions[cacheKey] = {'x': x, 'y': y};
              positionCount++;
            }
          }
        }
      }

      // 标记为无变更（因为是从飞控读取的）
      _hasOsdChanges = false;
    });

    debugPrint(
        '✅ [OSD设置] 已同步 ${_osdItemEnabledCache.length} 个OSD项的缓存（启用: $enabledCount, 有位置: $positionCount）');
  }

  bool _isOsdItemEnabled(
      Map<String, dynamic> parameters, int screenNum, String itemKey) {
    final cacheKey = _osdCacheKey(screenNum, itemKey);
    // 优先使用本地缓存，如果没有则从parameters读取
    if (_osdItemEnabledCache.containsKey(cacheKey)) {
      return _osdItemEnabledCache[cacheKey]!;
    }
    final enParam = 'OSD${screenNum}_${itemKey}_EN';
    final enabled = (parameters[enParam]?.toInt() ?? 0) != 0;
    // 初始化缓存
    _osdItemEnabledCache[cacheKey] = enabled;
    return enabled;
  }

  /// 切换OSD项目启用状态（使用当前活动屏幕）
  void _toggleOsdItem(Map<String, dynamic> parameters, String itemKey,
      bool enabled, TelemetryProvider provider) async {
    _toggleOsdItemForScreen(
        _currentScreen, parameters, itemKey, enabled, provider);
  }

  /// 为指定OSD屏幕切换项目启用状态（支持OSD1-OSD4）
  void _toggleOsdItemForScreen(int screenNum, Map<String, dynamic> parameters,
      String itemKey, bool enabled, TelemetryProvider provider) async {
    final cacheKey = _osdCacheKey(screenNum, itemKey);
    // 立即更新本地UI缓存，确保复选框立即响应
    setState(() {
      // 更新本地缓存（参数缓存将由setParameterSync内部更新）
      _osdItemEnabledCache[cacheKey] = enabled;
    });

    // 异步同步到飞控（不阻塞UI）
    widget
        .setParameterSync('OSD${screenNum}_${itemKey}_EN', enabled ? 1.0 : 0.0)
        .then((success) async {
      if (mounted) {
        if (success) {
          // 同步成功，确保UI缓存一致（参数缓存已由setParameterSync内部更新）
          setState(() {
            _osdItemEnabledCache[cacheKey] = enabled;
          });

          // 保存到EEPROM（_saveOsdParametersToEeprom内部已有延迟）
          await _saveOsdParametersToEeprom();
        } else {
          // 同步失败，恢复UI状态（参数缓存保持原值，因为setParameterSync失败时不会更新）
          setState(() {
            _osdItemEnabledCache[cacheKey] = !enabled;
          });
        }
      }
    }).catchError((error) {
      debugPrint('OSD项切换失败: $error');
      // 如果同步失败，恢复UI状态（参数缓存保持原值，因为setParameterSync失败时不会更新）
      if (mounted) {
        setState(() {
          _osdItemEnabledCache[cacheKey] = !enabled;
        });
      }
    });
  }

  /// 获取OSD项的参数 X 坐标（飞控锚点，与 MP 一致）
  int _getOsdItemX(
      Map<String, dynamic> parameters, int screenNum, String itemKey) {
    final paramName = 'OSD${screenNum}_${itemKey}_X';
    return parameters[paramName]?.toInt() ?? 0;
  }

  /// 获取OSD项的参数 Y 坐标
  int _getOsdItemY(
      Map<String, dynamic> parameters, int screenNum, String itemKey) {
    final paramName = 'OSD${screenNum}_${itemKey}_Y';
    return parameters[paramName]?.toInt() ?? 0;
  }

  /// 获取OSD项的名称（用于Show Names模式）
  String? _getLocalizedPresetDescription(
      BuildContext context, String presetId) {
    final localizations = AppLocalizations.of(context);
    switch (presetId) {
      case 'dji_v1_v2':
        return localizations?.osdLayoutDjiV1V2;
      case 'dji_v1_wtfos':
        return localizations?.osdLayoutDjiV1RootWtfos;
      case 'caddx_avatar':
        return localizations?.osdLayoutCaddxAvatar;
      case 'dji_g2':
        return localizations?.osdLayoutDjiG2;
      case 'analog_vtx':
        return localizations?.osdLayoutAnalog;
      default:
        return null;
    }
  }

  String _getLocalizedPresetName(BuildContext context, OsdPreset preset) {
    switch (preset.id) {
      case 'dji_v1_v2':
        return _t(zh: 'DJI 数字图传（V1/V2 眼镜）', en: preset.name);
      case 'dji_v1_wtfos':
        return _t(zh: 'DJI V1 Root WTFOS', en: preset.name);
      case 'caddx_avatar':
        return _t(zh: 'Caddx Avatar 数字图传', en: preset.name);
      case 'dji_g2':
        return _t(zh: 'DJI G2 眼镜', en: preset.name);
      case 'analog_vtx':
        return _t(zh: '模拟图传标准布局', en: preset.name);
      default:
        return preset.name;
    }
  }

  String _getOsdItemName(String itemKey) {
    final osdItems = _getOsdItemsList();
    for (var item in osdItems) {
      if (item['key'] == itemKey) {
        final fullName = item['name'] as String;
        // 提取括号内的英文部分，格式：中文 (英文)
        final match = RegExp(r'\(([^)]+)\)').firstMatch(fullName);
        if (match != null) {
          return match.group(1) ?? itemKey; // 返回括号内的英文
        }
        // 如果没有括号，返回原名称
        return fullName;
      }
    }
    return itemKey;
  }

  /// 更新OSD项临时位置（延迟写入，存储飞控参数坐标）
  /// 拖动时实时更新临时位置，并更新输入框显示
  void _updateOsdItemPositionTemp(int screenNum, String itemKey, int x, int y) {
    final cacheKey = _osdCacheKey(screenNum, itemKey);
    setState(() {
      _osdTempPositions[cacheKey] = {'x': x, 'y': y};
      _hasOsdChanges = true;

      // 实时更新输入框显示（如果该项被选中且输入框没有焦点）
      final xParam = 'OSD${screenNum}_${itemKey}_X';
      final yParam = 'OSD${screenNum}_${itemKey}_Y';

      if (_osdInputControllers.containsKey(xParam)) {
        final xController = _osdInputControllers[xParam]!;
        final xFocusNode = _osdInputFocusNodes[xParam];
        if (xFocusNode != null && !xFocusNode.hasFocus) {
          xController.text = x.toString();
        }
      }

      if (_osdInputControllers.containsKey(yParam)) {
        final yController = _osdInputControllers[yParam]!;
        final yFocusNode = _osdInputFocusNodes[yParam];
        if (yFocusNode != null && !yFocusNode.hasFocus) {
          yController.text = y.toString();
        }
      }
    });
  }

  /// 清除指定屏幕的所有OSD项
  Future<void> _clearAllOsdItems(int screenNum, Map<String, dynamic> parameters,
      TelemetryProvider provider) async {
    // 显示确认对话框
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        final ColorScheme glass = Theme.of(context).colorScheme;
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return AlertDialog(
          backgroundColor:
              isDark ? glass.surfaceContainerHighest : Colors.white,
          surfaceTintColor: Colors.transparent,
          title: Text(
            AppLocalizations.of(context)!.confirmClear,
            style: TextStyle(color: glass.onSurface),
          ),
          content: Text(
            AppLocalizations.of(context)!.clearAllOsdItems,
            style: TextStyle(color: glass.onSurfaceVariant),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(
                AppLocalizations.of(context)!.cancel,
                style: TextStyle(color: glass.onSurfaceVariant),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(
                AppLocalizations.of(context)!.confirm,
                style: const TextStyle(color: AgcStatus.danger),
              ),
            ),
          ],
        );
      },
    );

    if (confirmed != true) return;

    // 清除当前屏幕的临时位置缓存
    if (!mounted) return;
    setState(() {
      _osdTempPositions.removeWhere((key, _) =>
          OsdCoordinateHelper.parseCacheKey(key)?.screenNum == screenNum);
      _hasOsdChanges = _osdTempPositions.isNotEmpty;
    });

    // 清除当前屏幕所有项的启用状态
    final osdItems = _getOsdItemsList();
    for (var item in osdItems) {
      final itemKey = item['key'] as String;
      final cacheKey = _osdCacheKey(screenNum, itemKey);
      await widget.setParameterSync('OSD${screenNum}_${itemKey}_EN', 0.0);
      // 更新本地缓存
      if (!mounted) return;
      setState(() {
        _osdItemEnabledCache[cacheKey] = false;
      });
    }

    // 延迟100ms后保存到EEPROM，确保所有参数写入完成
    await Future.delayed(const Duration(milliseconds: 100));
    await _saveOsdParametersToEeprom();

    if (mounted) {
      CustomAlert.showSuccess(
          context, AppLocalizations.of(context)!.allOsdItemsCleared,
          duration: const Duration(seconds: 1));
    }
  }

  /// 加载自定义OSD预设
  List<OsdPreset> _loadCustomOsdPresets() {
    final storage = StorageService();
    final customPresetsJson = storage.loadCustomOsdPresets();
    return customPresetsJson.map((json) => OsdPreset.fromJson(json)).toList();
  }

  /// 显示OSD预设选择对话框
  Future<void> _showOsdPresetDialog(
      Map<String, dynamic> parameters, TelemetryProvider provider) async {
    final systemPresets = _OsdPresets.getPresets();
    final customPresets = _loadCustomOsdPresets();
    final allPresets = [...systemPresets, ...customPresets];

    final selectedPreset = await showDialog<OsdPreset>(
      context: context,
      builder: (context) {
        final ColorScheme glass = Theme.of(context).colorScheme;
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return AlertDialog(
          backgroundColor:
              isDark ? glass.surfaceContainerHighest : Colors.white,
          surfaceTintColor: Colors.transparent,
          title: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                AppLocalizations.of(context)!.selectOsdPreset,
                style: TextStyle(color: glass.onSurface, fontSize: 16),
              ),
              IconButton(
                icon: const Icon(Icons.add, color: AgcStatus.info, size: 20),
                tooltip: AppLocalizations.of(context)!.saveCurrentLayout,
                onPressed: () async {
                  Navigator.of(context).pop(); // 先关闭预设对话框
                  await _showSaveCustomPresetDialog(parameters, provider);
                },
              ),
            ],
          ),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: allPresets.length +
                  (customPresets.isNotEmpty
                      ? 2
                      : 1), // +1 for divider, +1 for custom section title
              itemBuilder: (context, index) {
                // 显示系统预设标题
                if (index == 0 && systemPresets.isNotEmpty) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      AppLocalizations.of(context)!.systemPreset,
                      style: TextStyle(
                        color: glass.onSurfaceVariant,
                        fontSize: AgcType.bodySmall,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  );
                }

                // 显示自定义预设标题和分隔线
                if (index == systemPresets.length + 1 &&
                    customPresets.isNotEmpty) {
                  return Padding(
                    padding: const EdgeInsets.only(top: 8, bottom: 8),
                    child: Text(
                      AppLocalizations.of(context)!.customPreset,
                      style: TextStyle(
                        color: glass.onSurfaceVariant,
                        fontSize: AgcType.bodySmall,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  );
                }

                // 调整索引以跳过标题
                final presetIndex = index > systemPresets.length
                    ? (index - 2) // 跳过两个标题
                    : (index - 1); // 跳过系统预设标题

                if (presetIndex < 0 || presetIndex >= allPresets.length) {
                  return const SizedBox.shrink();
                }

                final preset = allPresets[presetIndex];
                final isCustom = preset.isCustom;
                final displayPresetName =
                    _getLocalizedPresetName(context, preset);

                return Card(
                  color: isCustom
                      ? AgcStatus.info.withValues(alpha: 0.1)
                      : glass.surfaceContainerHighest,
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    title: Row(
                      children: [
                        Expanded(
                          child: Text(
                            displayPresetName,
                            style:
                                TextStyle(color: glass.onSurface, fontSize: 14),
                          ),
                        ),
                        if (isCustom)
                          IconButton(
                            icon: const Icon(Icons.delete,
                                color: AgcStatus.danger, size: 18),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            onPressed: () async {
                              final confirmed = await showDialog<bool>(
                                context: context,
                                builder: (context) {
                                  final ColorScheme glass =
                                      Theme.of(context).colorScheme;
                                  final isDark = Theme.of(context).brightness ==
                                      Brightness.dark;
                                  return AlertDialog(
                                    backgroundColor: isDark
                                        ? glass.surfaceContainerHighest
                                        : Colors.white,
                                    surfaceTintColor: Colors.transparent,
                                    title: Text(
                                      AppLocalizations.of(context)!
                                          .deletePreset,
                                      style: TextStyle(color: glass.onSurface),
                                    ),
                                    content: Text(
                                      AppLocalizations.of(context)!
                                          .confirmDeletePreset(
                                              displayPresetName),
                                      style: TextStyle(
                                          color: glass.onSurfaceVariant),
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.of(context).pop(false),
                                        child: Text(
                                          AppLocalizations.of(context)!.cancel,
                                          style: TextStyle(
                                              color: glass.onSurfaceVariant),
                                        ),
                                      ),
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.of(context).pop(true),
                                        child: Text(
                                            AppLocalizations.of(context)!
                                                .delete,
                                            style: const TextStyle(
                                                color: AgcStatus.danger)),
                                      ),
                                    ],
                                  );
                                },
                              );

                              if (confirmed == true) {
                                final storage = StorageService();
                                final deleted = await storage
                                    .deleteCustomOsdPreset(preset.id);
                                if (deleted && context.mounted) {
                                  Navigator.of(context).pop(); // 关闭确认对话框
                                  // 使用Future.delayed确保对话框完全关闭后再重新打开
                                  Future.delayed(
                                      const Duration(milliseconds: 100), () {
                                    if (mounted) {
                                      _showOsdPresetDialog(
                                          parameters, provider); // 重新打开对话框刷新列表
                                    }
                                  });
                                }
                              }
                            },
                          ),
                      ],
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 4),
                        Text(
                          _getLocalizedPresetDescription(context, preset.id) ??
                              preset.description,
                          style: TextStyle(
                              color: glass.onSurfaceVariant, fontSize: 11),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Text(
                              preset.isHdLayout
                                  ? AppLocalizations.of(context)!.hdLayout
                                  : AppLocalizations.of(context)!
                                      .standardLayout,
                              style: TextStyle(
                                color: preset.isHdLayout
                                    ? AgcStatus.info
                                    : AgcStatus.warning,
                                fontSize: AgcType.micro,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            if (isCustom) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 4, vertical: 2),
                                decoration: BoxDecoration(
                                  color: AgcStatus.info.withOpacity(0.3),
                                  borderRadius: BorderRadius.circular(AgcRadius.xs),
                                ),
                                child: Text(
                                  AppLocalizations.of(context)!.custom,
                                  style: const TextStyle(
                                      color: AgcStatus.info, fontSize: 9),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                    trailing: Icon(Icons.arrow_forward_ios,
                        color: glass.onSurface
                            .withValues(alpha: isDark ? 0.8 : 0.6),
                        size: 16),
                    onTap: () => Navigator.of(context).pop(preset),
                  ),
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(AppLocalizations.of(context)!.cancel,
                  style: TextStyle(color: glass.onSurfaceVariant)),
            ),
          ],
        );
      },
    );

    if (selectedPreset != null) {
      await _applyOsdPreset(selectedPreset, parameters, provider);
    }
  }

  /// 显示保存自定义预设对话框
  Future<void> _showSaveCustomPresetDialog(
      Map<String, dynamic> parameters, TelemetryProvider provider) async {
    final nameController = TextEditingController();
    final descriptionController = TextEditingController();
    final isHdLayout = (parameters['OSD1_TXT_RES']?.toInt() ?? 0) == 1;

    final screenContext = context;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        final ColorScheme glass = Theme.of(context).colorScheme;
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return AlertDialog(
          backgroundColor:
              isDark ? glass.surfaceContainerHighest : Colors.white,
          surfaceTintColor: Colors.transparent,
          title: Text(
            _t(zh: '保存自定义 OSD 布局', en: 'Save custom OSD layout'),
            style: TextStyle(color: glass.onSurface),
          ),
          content: SizedBox(
            width: 300,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: nameController,
                  style: TextStyle(color: glass.onSurface),
                  decoration: InputDecoration(
                    labelText: _t(zh: '预设名称', en: 'Preset name'),
                    labelStyle: TextStyle(color: glass.onSurfaceVariant),
                    filled: true,
                    fillColor: glass.surfaceContainerHighest,
                    enabledBorder: OutlineInputBorder(
                      borderSide: BorderSide(
                          color: glass.outlineVariant.withValues(alpha: 0.3)),
                      borderRadius: BorderRadius.circular(AgcRadius.xs),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderSide:
                          const BorderSide(color: AgcStatus.info, width: 2),
                      borderRadius: BorderRadius.circular(AgcRadius.xs),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 12),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: descriptionController,
                  style: TextStyle(color: glass.onSurface),
                  decoration: InputDecoration(
                    labelText: _t(zh: '描述（可选）', en: 'Description (optional)'),
                    labelStyle: TextStyle(color: glass.onSurfaceVariant),
                    filled: true,
                    fillColor: glass.surfaceContainerHighest,
                    enabledBorder: OutlineInputBorder(
                      borderSide: BorderSide(
                          color: glass.outlineVariant.withValues(alpha: 0.3)),
                      borderRadius: BorderRadius.circular(AgcRadius.xs),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderSide:
                          const BorderSide(color: AgcStatus.info, width: 2),
                      borderRadius: BorderRadius.circular(AgcRadius.xs),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 12),
                  ),
                  maxLines: 2,
                ),
                const SizedBox(height: 8),
                Text(
                  _t(
                      zh: '布局类型：${isHdLayout ? "高清 (60x22)" : "标准 (30x16)"}',
                      en: 'Layout type: ${isHdLayout ? "HD (60x22)" : "Standard (30x16)"}'),
                  style: TextStyle(
                    color: isHdLayout ? AgcStatus.info : AgcStatus.warning,
                    fontSize: AgcType.bodySmall,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(
                AppLocalizations.of(context)!.cancel,
                style: TextStyle(color: glass.onSurfaceVariant),
              ),
            ),
            TextButton(
              onPressed: () {
                if (nameController.text.trim().isEmpty) {
                  CustomAlert.showError(context,
                      _t(zh: '请输入预设名称', en: 'Please enter a preset name'));
                  return;
                }
                Navigator.of(context).pop(true);
              },
              child: Text(AppLocalizations.of(context)!.save,
                  style: const TextStyle(color: AgcStatus.info)),
            ),
          ],
        );
      },
    );

    if (confirmed != true) return;

    final name = nameController.text.trim();
    final description = descriptionController.text.trim();

    // 收集当前启用的OSD项
    final osdItems = _getOsdItemsList();
    final Map<String, Map<String, int>> items = {};

    for (var item in osdItems) {
      final itemKey = item['key'] as String;
      final cacheKey = _osdCacheKey(_currentScreen, itemKey);
      final isEnabled = _isOsdItemEnabled(parameters, _currentScreen, itemKey);

      if (isEnabled) {
        final x = _getOsdItemX(parameters, _currentScreen, itemKey);
        final y = _getOsdItemY(parameters, _currentScreen, itemKey);
        // 如果项在临时位置中，使用临时位置
        if (_osdTempPositions.containsKey(cacheKey)) {
          final tempPos = _osdTempPositions[cacheKey]!;
          items[itemKey] = {
            'en': 1,
            'x': tempPos['x']!,
            'y': tempPos['y']!,
          };
        } else {
          items[itemKey] = {
            'en': 1,
            'x': x,
            'y': y,
          };
        }
      }
    }

    if (items.isEmpty) {
      if (!screenContext.mounted) return;
      CustomAlert.showWarning(
          screenContext,
          _t(
              zh: AppText.ui('没有启用任何 OSD 项，无法保存预设'),
              en: 'No enabled OSD items, unable to save preset'));
      return;
    }

    // 创建预设ID（使用时间戳）
    final presetId = 'custom_${DateTime.now().millisecondsSinceEpoch}';

    final preset = OsdPreset(
      id: presetId,
      name: name,
      description: description.isEmpty
          ? _t(zh: '用户自定义 OSD 布局', en: 'User-defined OSD layout')
          : description,
      isHdLayout: isHdLayout,
      items: items,
      isCustom: true,
    );

    // 保存到存储
    final storage = StorageService();
    final customPresets = storage.loadCustomOsdPresets();
    customPresets.add(preset.toJson());
    final success = await storage.saveCustomOsdPresets(customPresets);
    if (!screenContext.mounted) return;

    if (success) {
      CustomAlert.showSuccess(
          screenContext, _t(zh: '预设“$name”已保存', en: 'Preset "$name" saved'),
          duration: const Duration(seconds: 1));
    } else {
      CustomAlert.showError(
          screenContext, _t(zh: '保存预设失败', en: 'Failed to save preset'));
    }
  }

  /// ApplyOSD预设
  Future<void> _applyOsdPreset(OsdPreset preset,
      Map<String, dynamic> parameters, TelemetryProvider provider) async {
    final presetName = _getLocalizedPresetName(context, preset);
    // 确认对话框
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        final ColorScheme glass = Theme.of(context).colorScheme;
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return AlertDialog(
          backgroundColor:
              isDark ? glass.surfaceContainerHighest : Colors.white,
          surfaceTintColor: Colors.transparent,
          title: Text(
            _t(zh: '应用预设', en: 'Apply preset'),
            style: TextStyle(color: glass.onSurface),
          ),
          content: Text(
            _t(
                zh: '确定应用预设“$presetName”？\n\n这将会：\n1. 清除当前所有 OSD 项\n2. 应用预设 OSD 布局\n3. 将布局设为 ${preset.isHdLayout ? "高清 (60x22)" : "标准 (30x16)"}',
                en: 'Apply preset "$presetName"?\n\nThis will:\n1. Clear all current OSD items\n2. Apply preset OSD layout\n3. Set layout to ${preset.isHdLayout ? "HD (60x22)" : "Standard (30x16)"}'),
            style: TextStyle(color: glass.onSurfaceVariant),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(
                AppLocalizations.of(context)!.cancel,
                style: TextStyle(color: glass.onSurfaceVariant),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(AppLocalizations.of(context)!.confirm,
                  style: const TextStyle(color: AgcStatus.info)),
            ),
          ],
        );
      },
    );

    if (confirmed != true) return;

    // 显示加载提示
    if (mounted) {
      CustomAlert.showInfo(
          context, _t(zh: '正在应用预设...', en: 'Applying preset...'),
          duration: const Duration(seconds: 1));
    }

    // 设置布局分辨率
    await widget.setParameterSync(
        'OSD1_TXT_RES', preset.isHdLayout ? 1.0 : 0.0);
    await Future.delayed(const Duration(milliseconds: 100));

    // 清除所有现有OSD项
    final osdItems = _getOsdItemsList();
    for (var item in osdItems) {
      final itemKey = item['key'] as String;
      final cacheKey = _osdCacheKey(1, itemKey);
      await widget.setParameterSync('OSD1_${itemKey}_EN', 0.0);
      if (!mounted) return;
      setState(() {
        _osdItemEnabledCache[cacheKey] = false;
      });
    }

    // 清除临时位置
    if (!mounted) return;
    setState(() {
      _osdTempPositions.clear();
    });

    // Apply预设的OSD项
    int successCount = 0;
    int failCount = 0;

    for (var entry in preset.items.entries) {
      final itemKey = entry.key;
      final config = entry.value;
      final en = config['en'] ?? 0;
      final x = config['x'] ?? 0;
      final y = config['y'] ?? 0;

      if (en == 1) {
        try {
          // 启用项
          final enSuccess =
              await widget.setParameterSync('OSD1_${itemKey}_EN', 1.0);
          if (enSuccess) {
            final cacheKey = _osdCacheKey(1, itemKey);
            if (!mounted) return;
            setState(() {
              _osdItemEnabledCache[cacheKey] = true;
            });

            // 短暂等待
            await Future.delayed(const Duration(milliseconds: 30));

            // 设置位置
            final xSuccess = await widget.setParameterSync(
                'OSD1_${itemKey}_X', x.toDouble());
            if (xSuccess) {
              await Future.delayed(const Duration(milliseconds: 20));
              final ySuccess = await widget.setParameterSync(
                  'OSD1_${itemKey}_Y', y.toDouble());

              if (ySuccess) {
                // 记录到临时位置（用于预览）
                if (!mounted) return;
                setState(() {
                  _osdTempPositions[cacheKey] = {'x': x, 'y': y};
                });
                successCount++;
              } else {
                failCount++;
                debugPrint('❌ [OSD预设] Y坐标写入失败: $itemKey');
              }
            } else {
              failCount++;
              debugPrint('❌ [OSD预设] X坐标写入失败: $itemKey');
            }
          } else {
            failCount++;
            debugPrint('❌ [OSD预设] 启用项失败: $itemKey');
          }
        } catch (e) {
          failCount++;
          debugPrint('❌ [OSD预设] Apply项异常: $itemKey, 错误: $e');
        }

        // 每个项之间稍等片刻
        await Future.delayed(const Duration(milliseconds: 40));
      }
    }

    // 保存到EEPROM
    await Future.delayed(const Duration(milliseconds: 200));
    await _saveOsdParametersToEeprom();

    if (!mounted) return;
    setState(() {
      // 预设Apply后，标记为有变更，这样用户可以直接点击写入按钮
      // 虽然已经写入，但设置这个标记可以让写入按钮可用，用户可以选择再次写入或继续编辑
      _hasOsdChanges = true;
    });

    if (mounted) {
      final message = failCount > 0
          ? _t(
              zh:
                  '${AppText.ui('预设已应用：成功 ')}${successCount}${AppText.ui('，失败 ')}${failCount}${AppText.ui('\n\n你可以点击“写入”再次保存')}',
              en:
                  'Preset applied: success $successCount, failed $failCount\n\nYou can click "Write" to save again')
          : _t(
              zh: '${AppText.ui('预设“')}${presetName}${AppText.ui('”已应用并写入 EEPROM\n\n你可以点击“写入”再次保存，或继续编辑')}',
              en: 'Preset "$presetName" applied and saved to EEPROM\n\nYou can click "Write" to save again or continue editing');
      CustomAlert.showSuccess(context, message,
          duration: const Duration(seconds: 3));
    }
  }

  List<Map<String, dynamic>> _getOsdItemsList() {
    return [
      {'key': 'SIDEBARS', 'name': _t(zh: '侧边栏', en: 'SIDEBARS')},
      {'key': 'HDOP', 'name': _t(zh: '水平精度因子', en: 'HDOP')},
      {'key': 'TEMP', 'name': _t(zh: '温度', en: 'TEMP')},
      {'key': 'PITCH', 'name': _t(zh: '俯仰', en: 'PITCH')},
      {'key': 'ROLL', 'name': _t(zh: '横滚', en: 'ROLL')},
      {'key': 'VSPEED', 'name': _t(zh: '垂直速度', en: 'VSPEED')},
      {'key': 'ASPEED', 'name': _t(zh: '空速', en: 'ASPEED')},
      {'key': 'GSPEED', 'name': _t(zh: '地速', en: 'GSPEED')},
      {'key': 'MESSAGE', 'name': _t(zh: '消息', en: 'MESSAGE')},
      {'key': 'WIND', 'name': _t(zh: '风', en: 'WIND')},
      {'key': 'HEADING', 'name': _t(zh: '航向', en: 'HEADING')},
      {'key': 'HOME', 'name': _t(zh: '返航点', en: 'HOME')},
      {'key': 'HORIZON', 'name': _t(zh: '地平线', en: 'HORIZON')},
      {'key': 'COMPASS', 'name': _t(zh: '罗盘', en: 'COMPASS')},
      {'key': 'CURRENT', 'name': _t(zh: '电流', en: 'CURRENT')},
      {'key': 'RSSI', 'name': _t(zh: '信号强度 (RSSI)', en: 'RSSI')},
      {'key': 'BAT_VOLT', 'name': _t(zh: '电池电压', en: 'BAT_VOLT')},
      {'key': 'ALTITUDE', 'name': _t(zh: '高度', en: 'ALTITUDE')},
      {'key': 'AVGCELLV', 'name': _t(zh: '平均单节电压', en: 'AVGCELLV')},
      {'key': 'TER_HGT', 'name': _t(zh: '离地高度', en: 'TER_HGT')},
      {'key': 'DIST', 'name': _t(zh: '距离', en: 'DIST')},
      {'key': 'GPSLONG', 'name': _t(zh: '经度', en: 'GPSLONG')},
      {'key': 'GPSLAT', 'name': _t(zh: '纬度', en: 'GPSLAT')},
      {'key': 'THROTTLE', 'name': _t(zh: '油门', en: 'THROTTLE')},
      {'key': 'BATUSED', 'name': _t(zh: '已用电量', en: 'BATUSED')},
      {'key': 'LINK_Q', 'name': _t(zh: '链路质量', en: 'LINK_Q')},
      {'key': 'RPM', 'name': _t(zh: '转速', en: 'RPM')},
      {'key': 'VTX_PWR', 'name': _t(zh: '图传功率', en: 'VTX_PWR')},
      {'key': 'CURRENT2', 'name': _t(zh: '电流2', en: 'CURRENT2')},
      {'key': 'HOMEDIR', 'name': _t(zh: '返航方向', en: 'HOMEDIR')},
      {'key': 'HOMEDIST', 'name': _t(zh: '返航距离', en: 'HOMEDIST')},
      {'key': 'BAT2_VLT', 'name': _t(zh: '电池2电压', en: 'BAT2_VLT')},
      {'key': 'ATEMP', 'name': _t(zh: '空速温度', en: 'ATEMP')},
      {'key': 'XTRACK', 'name': _t(zh: '航迹偏差', en: 'XTRACK')},
      {'key': 'WAYPOINT', 'name': _t(zh: '航点', en: 'WAYPOINT')},
      {'key': 'ESCAMPS', 'name': _t(zh: '电调电流', en: 'ESCAMPS')},
      {'key': 'ESCRPM', 'name': _t(zh: '电调转速', en: 'ESCRPM')},
      {'key': 'ESCTEMP', 'name': _t(zh: '电调温度', en: 'ESCTEMP')},
      {'key': 'ACRVOLT', 'name': _t(zh: '空速计电压', en: 'ACRVOLT')},
      {'key': 'CALLSIGN', 'name': _t(zh: '呼号', en: 'CALLSIGN')},
      {'key': 'RNGF', 'name': _t(zh: '测距仪', en: 'RNGF')},
      {'key': 'PLUSCODE', 'name': _t(zh: 'PlusCode', en: 'PLUSCODE')},
      {'key': 'FENCE', 'name': _t(zh: '电子围栏', en: 'FENCE')},
      {'key': 'ARMING', 'name': _t(zh: '解锁状态', en: 'ARMING')},
      {'key': 'RESTVOLT', 'name': _t(zh: '静置电压', en: 'RESTVOLT')},
      {'key': 'BATTBAR', 'name': _t(zh: '电量条', en: 'BATTBAR')},
      {'key': 'CELLVOLT', 'name': _t(zh: '单节电压', en: 'CELLVOLT')},
      {'key': 'CRSSHAIR', 'name': _t(zh: '十字准星', en: 'CRSSHAIR')},
      {'key': 'CLK', 'name': _t(zh: '时钟', en: 'CLK')},
      {'key': 'ASPD1', 'name': _t(zh: '空速1', en: 'ASPD1')},
      {'key': 'ASPD2', 'name': _t(zh: '空速2', en: 'ASPD2')},
      {'key': 'BTEMP', 'name': _t(zh: '电池温度', en: 'BTEMP')},
      {'key': 'EFF', 'name': _t(zh: '效率', en: 'EFF')},
      {'key': 'CLIMBEFF', 'name': _t(zh: '爬升效率', en: 'CLIMBEFF')},
      {'key': 'FLTIME', 'name': _t(zh: '飞行时间', en: 'FLTIME')},
      {'key': 'STATS', 'name': _t(zh: '统计', en: 'STATS')},
      {'key': 'POWER', 'name': _t(zh: '功率', en: 'POWER')},
      {'key': 'FLTMODE', 'name': _t(zh: '飞行模式', en: 'FLTMODE')},
      {'key': 'SATS', 'name': _t(zh: '卫星数', en: 'SATS')},
      // 直升机特有OSD项
      {'key': 'COLLECTIVE', 'name': _t(zh: '总距', en: 'COLLECTIVE')},
      {'key': 'ROTOR_RPM', 'name': _t(zh: '主旋翼转速', en: 'ROTOR_RPM')},
      {'key': 'TAIL_RPM', 'name': _t(zh: '尾桨转速', en: 'TAIL_RPM')},
    ];
  }

  // ============== UI Helper Methods ==============

  int _osdSwitchGridColumns(double width, bool isGrid, int maxColumns) {
    if (!isGrid) return 1;
    if (width < 600) return 1;
    if (width >= 1020) return maxColumns.clamp(2, 3);
    return 2.clamp(1, maxColumns);
  }

  int _osdItemOptionsColumns(double width) {
    if (width >= 480) return 3;
    if (width >= 260) return 2;
    return 1;
  }

  Widget _buildSection({
    required String title,
    required ColorScheme glass,
    required List<Widget> children,
    required bool isGrid,
    int maxGridColumns = 2,
    double gridChildAspectRatio = 3.4,
  }) {
    final w = MediaQuery.sizeOf(context).width;
    final cols = _osdSwitchGridColumns(w, isGrid, maxGridColumns);

    return FcSettingsSectionCard(
      title: title,
      showTitle: true,
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
      margin: const EdgeInsets.only(bottom: AgcSpacing.sm),
      children: [
        if (isGrid && cols > 1)
          GridView.count(
            crossAxisCount: cols,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: gridChildAspectRatio,
            children: children,
          )
        else if (isGrid)
          ...children.map((c) => Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: c,
              ))
        else
          ...children,
      ],
    );
  }

  Widget _buildDropdownSetting({
    required String label,
    required int value,
    required List<_DropdownOption> options,
    required Function(int) onChanged,
  }) {
    final ColorScheme glass = Theme.of(context).colorScheme;

    Widget menu({required bool expanded}) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: glass.surface,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: glass.outlineVariant),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<int>(
            value: value,
            isDense: false,
            isExpanded: expanded,
            dropdownColor: AppTheme.dropdownMenuBackground(context),
            style: TextStyle(color: glass.onSurface, fontSize: 13),
            menuMaxHeight: 320,
            items: options.map((option) {
              return DropdownMenuItem<int>(
                value: option.value,
                child: ConstrainedBox(
                  constraints:
                      const BoxConstraints(minWidth: 100, maxWidth: 220),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        option.label,
                        style: const TextStyle(fontSize: 13),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (option.description.isNotEmpty)
                        Text(
                          option.description,
                          style: TextStyle(
                            color: glass.onSurfaceVariant,
                            fontSize: AgcType.micro,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
              );
            }).toList(),
            onChanged: (newValue) {
              if (newValue != null) {
                onChanged(newValue);
              }
            },
          ),
        ),
      );
    }

    String descForSelection() {
      for (final o in options) {
        if (o.value == value) return o.description;
      }
      return '';
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final desc = descForSelection();
        final sideBySide = constraints.maxWidth >= 400;
        final maxDd = (constraints.maxWidth * 0.42).clamp(160.0, 260.0);
        late final Widget core;
        if (!sideBySide) {
          core = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  color: glass.onSurfaceVariant,
                  fontSize: 11,
                ),
              ),
              const SizedBox(height: 4),
              SizedBox(width: double.infinity, child: menu(expanded: true)),
            ],
          );
        } else {
          core = Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: glass.onSurfaceVariant,
                    fontSize: 11,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(width: maxDd, child: menu(expanded: false)),
            ],
          );
        }
        if (desc.isEmpty) return core;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            core,
            const SizedBox(height: 1),
            Text(
              desc,
              style: TextStyle(
                color: glass.onSurfaceVariant,
                fontSize: 9,
                height: 1.2,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        );
      },
    );
  }

  Widget _buildNumberInput({
    required String label,
    required int value,
    int? min,
    int? max,
    required Function(int) onChanged,
  }) {
    final ColorScheme glass = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: glass.onSurfaceVariant,
            fontSize: 11,
          ),
        ),
        const SizedBox(height: 3),
        SyncedIntTextField(
          value: value,
          min: min,
          max: max,
          onChanged: onChanged,
          style: TextStyle(color: glass.onSurface, fontSize: 13),
          decoration: InputDecoration(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            filled: true,
            fillColor: glass.surface,
            isDense: true,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(6),
              borderSide: BorderSide(color: glass.outlineVariant),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(6),
              borderSide: BorderSide(color: glass.outlineVariant),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(6),
              borderSide: BorderSide(color: glass.onSurface),
            ),
          ),
        ),
      ],
    );
  }
}

/// 下拉选项辅助类
class _DropdownOption {
  final int value;
  final String label;
  final String description;

  _DropdownOption({
    required this.value,
    required this.label,
    this.description = '',
  });
}

/// 十字线绘制器（用于OSD预览）
class _CrosshairPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withOpacity(0.1)
      ..strokeWidth = 1.0;

    // 绘制中心十字线
    canvas.drawLine(
      Offset(size.width / 2, 0),
      Offset(size.width / 2, size.height),
      paint,
    );
    canvas.drawLine(
      Offset(0, size.height / 2),
      Offset(size.width, size.height / 2),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// 网格绘制器（用于OSD预览调试，可选）
class _GridPainter extends CustomPainter {
  final double cellWidth;
  final double cellHeight;
  final int gridWidth;
  final int gridHeight;

  _GridPainter({
    required this.cellWidth,
    required this.cellHeight,
    required this.gridWidth,
    required this.gridHeight,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withOpacity(0.05)
      ..strokeWidth = 0.5;

    // 绘制垂直线
    for (int i = 0; i <= gridWidth; i++) {
      final x = i * cellWidth;
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, size.height),
        paint,
      );
    }

    // 绘制水平线
    for (int i = 0; i <= gridHeight; i++) {
      final y = i * cellHeight;
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) {
    if (oldDelegate is! _GridPainter) return true;
    return oldDelegate.cellWidth != cellWidth ||
        oldDelegate.cellHeight != cellHeight ||
        oldDelegate.gridWidth != gridWidth ||
        oldDelegate.gridHeight != gridHeight;
  }
}

/// OSD预设数据类
class _OsdPresets {
  static List<OsdPreset> getPresets() {
    return [
      // 1. DJI数字图传（V1/V2眼镜）- 高清布局
      const OsdPreset(
        id: 'dji_v1_v2',
        name: 'DJI Digital VTX (V1/V2 Goggles)',
        description: 'Standard OSD layout for DJI V1/V2 goggles (HD 60x22).',
        isHdLayout: true,
        items: {
          'HOMEDIR': {'en': 1, 'x': 15, 'y': 13},
          'HOMEDIST': {'en': 1, 'x': 2, 'y': 13},
          'CRSSHAIR': {'en': 1, 'x': 14, 'y': 8},
          'SIDEBARS': {'en': 1, 'x': 15, 'y': 6},
          'PITCH': {'en': 1, 'x': 19, 'y': 14},
          'ROLL': {'en': 1, 'x': 19, 'y': 13},
          'GPSLONG': {'en': 1, 'x': 0, 'y': 0},
          'GPSLAT': {'en': 1, 'x': 0, 'y': 1},
          'VSPEED': {'en': 1, 'x': 23, 'y': 8},
          'GSPEED': {'en': 1, 'x': 4, 'y': 7},
          'MESSAGE': {'en': 1, 'x': 1, 'y': 14},
          'SATS': {'en': 1, 'x': 8, 'y': 14},
          'BATUSED': {'en': 1, 'x': 13, 'y': 14},
          'CURRENT': {'en': 1, 'x': 4, 'y': 8},
          'RSSI': {'en': 1, 'x': 9, 'y': 13},
          'BAT_VOLT': {'en': 1, 'x': 13, 'y': 13},
          'ALTITUDE': {'en': 1, 'x': 21, 'y': 7},
          // 直升机特有OSD项
          'COLLECTIVE': {'en': 1, 'x': 21, 'y': 9},
          'ROTOR_RPM': {'en': 1, 'x': 4, 'y': 9},
          'TAIL_RPM': {'en': 1, 'x': 4, 'y': 10},
        },
      ),

      // 2. DJI V1 root WTFOS - 高清布局
      const OsdPreset(
        id: 'dji_v1_wtfos',
        name: 'DJI V1 root WTFOS',
        description: 'OSD layout for DJI V1 root WTFOS (HD 60x22).',
        isHdLayout: true,
        items: {
          'FLTIME': {'en': 1, 'x': 33, 'y': 17},
          'DIST': {'en': 1, 'x': 5, 'y': 17},
          'PITCH': {'en': 1, 'x': 41, 'y': 15},
          'ROLL': {'en': 1, 'x': 41, 'y': 14},
          'GPSLONG': {'en': 1, 'x': 35, 'y': 1},
          'GPSLAT': {'en': 1, 'x': 35, 'y': 0},
          'VSPEED': {'en': 1, 'x': 41, 'y': 11},
          'COMPASS': {'en': 1, 'x': 26, 'y': 0},
          'THROTTLE': {'en': 1, 'x': 5, 'y': 11},
          'HEADING': {'en': 1, 'x': 25, 'y': 1},
          'HOME': {'en': 1, 'x': 5, 'y': 16},
          'HORIZON': {'en': 1, 'x': 27, 'y': 10},
          'GSPEED': {'en': 1, 'x': 5, 'y': 10},
          'MESSAGE': {'en': 1, 'x': 16, 'y': 6},
          'FLTMODE': {'en': 1, 'x': 34, 'y': 16},
          'SATS': {'en': 1, 'x': 7, 'y': 1},
          'BATUSED': {'en': 1, 'x': 25, 'y': 17},
          'CURRENT': {'en': 1, 'x': 16, 'y': 17},
          'RSSI': {'en': 1, 'x': 16, 'y': 16},
          'BAT_VOLT': {'en': 1, 'x': 25, 'y': 16},
          'ALTITUDE': {'en': 1, 'x': 40, 'y': 10},
          // 直升机特有OSD项
          'COLLECTIVE': {'en': 1, 'x': 40, 'y': 12},
          'ROTOR_RPM': {'en': 1, 'x': 5, 'y': 12},
          'TAIL_RPM': {'en': 1, 'x': 5, 'y': 13},
        },
      ),

      // 3. Caddx阿凡达数字图传 - 高清布局
      const OsdPreset(
        id: 'caddx_avatar',
        name: 'Caddx Avatar Digital VTX',
        description: 'OSD layout for Caddx Avatar digital VTX (HD 60x22).',
        isHdLayout: true,
        items: {
          'FLTIME': {'en': 1, 'x': 31, 'y': 17},
          'DIST': {'en': 1, 'x': 2, 'y': 17},
          'PITCH': {'en': 1, 'x': 47, 'y': 17},
          'ROLL': {'en': 1, 'x': 47, 'y': 16},
          'GPSLONG': {'en': 1, 'x': 41, 'y': 0},
          'GPSLAT': {'en': 1, 'x': 41, 'y': 1},
          'VSPEED': {'en': 1, 'x': 44, 'y': 11},
          'COMPASS': {'en': 1, 'x': 26, 'y': 0},
          'THROTTLE': {'en': 1, 'x': 5, 'y': 11},
          'HEADING': {'en': 1, 'x': 25, 'y': 1},
          'HOME': {'en': 1, 'x': 2, 'y': 16},
          'HORIZON': {'en': 1, 'x': 26, 'y': 10},
          'GSPEED': {'en': 1, 'x': 4, 'y': 10},
          'MESSAGE': {'en': 1, 'x': 19, 'y': 6},
          'FLTMODE': {'en': 1, 'x': 40, 'y': 17},
          'SATS': {'en': 1, 'x': 2, 'y': 0},
          'BATUSED': {'en': 1, 'x': 17, 'y': 17},
          'CURRENT': {'en': 1, 'x': 12, 'y': 17},
          'RSSI': {'en': 1, 'x': 8, 'y': 0},
          'BAT_VOLT': {'en': 1, 'x': 24, 'y': 17},
          'ALTITUDE': {'en': 1, 'x': 43, 'y': 10},
          // 直升机特有OSD项
          'COLLECTIVE': {'en': 1, 'x': 43, 'y': 12},
          'ROTOR_RPM': {'en': 1, 'x': 5, 'y': 12},
          'TAIL_RPM': {'en': 1, 'x': 5, 'y': 13},
        },
      ),

      // 4. DJI G2眼镜 - 高清布局
      const OsdPreset(
        id: 'dji_g2',
        name: 'DJI G2 Goggles',
        description: 'OSD layout for DJI G2 goggles (HD 60x22).',
        isHdLayout: true,
        items: {
          'FLTIME': {'en': 1, 'x': 31, 'y': 17},
          'DIST': {'en': 1, 'x': 5, 'y': 19},
          'PITCH': {'en': 1, 'x': 47, 'y': 16},
          'ROLL': {'en': 1, 'x': 47, 'y': 15},
          'GPSLONG': {'en': 1, 'x': 0, 'y': 0},
          'GPSLAT': {'en': 1, 'x': 40, 'y': 0},
          'VSPEED': {'en': 1, 'x': 41, 'y': 11},
          'COMPASS': {'en': 1, 'x': 26, 'y': 0},
          'THROTTLE': {'en': 1, 'x': 30, 'y': 18},
          'HEADING': {'en': 1, 'x': 25, 'y': 1},
          'HOME': {'en': 1, 'x': 5, 'y': 18},
          'HORIZON': {'en': 1, 'x': 26, 'y': 10},
          'GSPEED': {'en': 1, 'x': 5, 'y': 11},
          'MESSAGE': {'en': 1, 'x': 18, 'y': 7},
          'FLTMODE': {'en': 1, 'x': 25, 'y': 19},
          'SATS': {'en': 1, 'x': 12, 'y': 1},
          'BATUSED': {'en': 1, 'x': 14, 'y': 19},
          'CURRENT': {'en': 1, 'x': 32, 'y': 19},
          'RSSI': {'en': 1, 'x': 14, 'y': 18},
          'BAT_VOLT': {'en': 1, 'x': 24, 'y': 18},
          'ALTITUDE': {'en': 1, 'x': 40, 'y': 10},
          // 直升机特有OSD项
          'COLLECTIVE': {'en': 1, 'x': 40, 'y': 12},
          'ROTOR_RPM': {'en': 1, 'x': 5, 'y': 12},
          'TAIL_RPM': {'en': 1, 'x': 5, 'y': 13},
        },
      ),

      // 5. 模拟图传标准布局 - 非高清布局（30x16）
      const OsdPreset(
        id: 'analog_vtx',
        name: 'Analog VTX Standard Layout',
        description: 'Classic OSD layout for analog VTX (Standard 30x16).',
        isHdLayout: false,
        items: {
          // 顶部信息栏
          'MESSAGE': {'en': 1, 'x': 1, 'y': 0}, // 飞行模式（左上）
          'SATS': {'en': 1, 'x': 8, 'y': 0}, // GPS卫星数（顶部）
          'RSSI': {'en': 1, 'x': 12, 'y': 0}, // 遥控信号（顶部）

          // 左侧信息栏
          'ALTITUDE': {'en': 1, 'x': 0, 'y': 2}, // 高度（左侧）
          'VSPEED': {'en': 1, 'x': 0, 'y': 4}, // 垂直速度（左侧）
          'GSPEED': {'en': 1, 'x': 0, 'y': 6}, // 地速（左侧）
          'DIST': {'en': 1, 'x': 0, 'y': 8}, // 距离（左侧）

          // 右侧信息栏
          'BAT_VOLT': {'en': 1, 'x': 22, 'y': 2}, // 电池电压（右侧）
          'CURRENT': {'en': 1, 'x': 22, 'y': 4}, // 电流（右侧）
          'BATUSED': {'en': 1, 'x': 22, 'y': 6}, // 已用电池（右侧）
          'FLTIME': {'en': 1, 'x': 22, 'y': 8}, // 飞行时间（右侧）

          // 中心区域
          'CRSSHAIR': {'en': 1, 'x': 14, 'y': 7}, // 十字准星（中心）
          'HORIZON': {'en': 1, 'x': 12, 'y': 6}, // 水平仪（中心偏上）

          // 底部信息栏
          'HOME': {'en': 1, 'x': 1, 'y': 14}, // 返航距离（左下）
          'HOMEDIR': {'en': 1, 'x': 8, 'y': 14}, // 返航方向（底部）
          'THROTTLE': {'en': 1, 'x': 15, 'y': 14}, // 油门（底部）
          'HEADING': {'en': 1, 'x': 20, 'y': 14}, // 航向（右下）
          // 直升机特有OSD项
          'COLLECTIVE': {'en': 0, 'x': 22, 'y': 10}, // 总距（默认Disabled，位置紧凑）
          'ROTOR_RPM': {'en': 0, 'x': 0, 'y': 10}, // 旋翼转速（默认Disabled）
          'TAIL_RPM': {'en': 0, 'x': 0, 'y': 11}, // 尾桨转速（默认Disabled）
        },
      ),
    ];
  }
}
