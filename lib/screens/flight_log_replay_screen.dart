import 'dart:io';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import '../services/flight_log_replay_service.dart';
import '../models/flight_log_entry.dart';
import '../widgets/flight_log_3d_viewer.dart';
import '../widgets/flight_log_3d_viewer_selector.dart';
import '../widgets/flight_log_parameter_selector.dart';
import '../widgets/flight_log_chart_viewer.dart';
import '../models/flight_log_parameter_config.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../utils/custom_alert.dart';
import 'map_settings_screen.dart';
import '../services/storage_service.dart';
import '../config/app_config.dart';
import '../providers/cached_tile_provider.dart';
import '../utils/coordinate_converter.dart'; // 坐标转换工具
import 'dem_terrain_management_screen.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../config/app_theme.dart';
import '../config/app_breakpoints.dart';
import '../theme/agc_tokens.dart';
import '../widgets/agc/agc.dart';
import '../widgets/flight_mode_dialog.dart';

/// 回放页顶部栏高度，与 3D 浮层安全区一致（3D viewer 使用相同数值）
const double kReplayTopBarHeight = 56.0;

/// 飞行日志回放界面
class FlightLogReplayScreen extends StatefulWidget {
  final File logFile;

  const FlightLogReplayScreen({
    super.key,
    required this.logFile,
  });

  @override
  State<FlightLogReplayScreen> createState() => _FlightLogReplayScreenState();
}

class _FlightLogReplayScreenState extends State<FlightLogReplayScreen> {
  late FlightLogReplayService _replayService;
  StreamSubscription<FlightLogEntry>? _entrySubscription;
  FlightLogEntry? _currentEntry;
  final MapController _mapController = MapController();

  // 飞行路径分段：有效GPS段和无效GPS段
  List<List<LatLng>> _validFlightPathSegments = [];
  List<List<LatLng>> _invalidFlightPathSegments = [];
  LatLng? _takeoffPoint;
  LatLng? _landingPoint;
  bool _isMapInitialized = false;
  bool _followAircraft = false;

  int _currentTabIndex = 0; // 0=地图, 1=3D
  // 3D 回放已开放：复用 INAV 模型与 HTTP 服务加载
  static const bool _enable3DReplay = true;

  // 地图源设置
  MapSourceType _currentMapSource = MapSourceType.tianditu;
  int _currentMapLayerType = 0; // 默认影像图

  // 解析进度状态
  bool _isParsing = false;
  bool _showParseProgress = false; // 是否显示解析进度条（已禁用）
  double _parseProgress = 0.0;
  int _parsedEntries = 0;
  int _totalBytes = 0;
  int _parsedBytes = 0;
  Timer? _parseTimeoutTimer; // 解析超时计时器
  Timer? _parseStatusCheckTimer; // 解析状态检查计时器

  // 参数显示配置
  Set<String> _visibleParameters =
      FlightLogParameterConfig.getDefaultVisibleParameterIds();
  Set<String> _chartParameters = {}; // 图表中显示的参数

  /// 底部遥测横条横向滚动（桌面端滚轮、触控板、滚动条）
  final ScrollController _dataPanelScrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _replayService = FlightLogReplayService();
    _loadMapSource();
    _loadLogFile();
    _setupEntryListener();

    // 启动定期状态检查，确保弹窗不会卡住
    _startParseStatusCheck();
  }

  /// 启动解析状态定期检查
  void _startParseStatusCheck() {
    _parseStatusCheckTimer?.cancel();
    _parseStatusCheckTimer =
        Timer.periodic(const Duration(seconds: 2), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }

      // 如果显示标志为true但解析已完成超过1秒，强制关闭
      if (_showParseProgress && !_isParsing) {
        debugPrint('🔍 [FlightLogReplayScreen] 定期检查：检测到状态不一致，强制关闭弹窗');
        _forceCloseParseProgress();
        timer.cancel();
      }
    });
  }

  /// 加载地图源设置
  Future<void> _loadMapSource() async {
    final storageService = StorageService();
    await storageService.init();
    final savedIndex = storageService.getMapSourceIndex();
    if (savedIndex != null &&
        savedIndex >= 0 &&
        savedIndex < MapSourceType.values.length) {
      if (!mounted) return;
      setState(() {
        _currentMapSource = MapSourceType.values[savedIndex];
      });
    }
  }

  /// 强制关闭解析进度弹窗
  /// [skipSetState] 如果为true，则只设置状态变量而不调用setState（用于dispose阶段）
  void _forceCloseParseProgress({bool skipSetState = false}) {
    if (!mounted && !skipSetState) return;

    debugPrint('🔒 [FlightLogReplayScreen] 强制关闭解析进度弹窗');

    // 如果不在dispose阶段且widget已挂载，则调用setState
    if (!skipSetState && mounted) {
      setState(() {
        _isParsing = false;
        _showParseProgress = false;
      });

      // 确保状态已更新
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          setState(() {
            _isParsing = false;
            _showParseProgress = false;
          });
        }
      });
    } else {
      // 在dispose阶段或widget未挂载时，直接设置状态变量
      _isParsing = false;
      _showParseProgress = false;
    }
  }

  Future<void> _loadLogFile() async {
    // 先清理之前的状态
    _parseTimeoutTimer?.cancel();
    _forceCloseParseProgress();

    // 等待一帧确保状态已更新
    await Future.delayed(const Duration(milliseconds: 50));

    if (!mounted) return;

    setState(() {
      _isParsing = true;
      _showParseProgress = false; // 不显示进度条弹窗
      _parseProgress = 0.0;
      _parsedEntries = 0;
      _totalBytes = 0;
      _parsedBytes = 0;
    });

    // 设置超时保护：如果30秒内没有完成，强制关闭弹窗
    bool isCompleted = false;
    bool hasTimedOut = false;

    _parseTimeoutTimer?.cancel(); // 取消之前的超时计时器
    _parseTimeoutTimer = Timer(const Duration(seconds: 30), () {
      if (!isCompleted && !hasTimedOut && mounted) {
        hasTimedOut = true;
        debugPrint('⏰ [FlightLogReplayScreen] 解析超时（30秒），强制关闭进度弹窗');
        _forceCloseParseProgress();
        if (mounted) {
          CustomAlert.showError(
              context, AppLocalizations.of(context)!.parseTimeout);
        }
      }
    });

    try {
      final success = await _replayService.loadLogFile(
        widget.logFile,
        onProgress: (bytesParsed, totalBytes, entriesCount, progress) {
          if (mounted && !hasTimedOut) {
            setState(() {
              _parsedBytes = bytesParsed;
              _totalBytes = totalBytes;
              _parsedEntries = entriesCount;
              _parseProgress = progress;
            });
          }
        },
      );

      isCompleted = true;
      _parseTimeoutTimer?.cancel();
      _parseTimeoutTimer = null;

      if (mounted && !hasTimedOut) {
        setState(() {
          _isParsing = false;
          _showParseProgress = false; // 解析完成后自动隐藏进度条
        });

        if (success) {
          _buildFlightPathSegments();
          setState(() {});
          // 打开默认到正确位置：路径段已就绪，下一帧后执行一次“适应路径”
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted &&
                _currentTabIndex == 0 &&
                _validFlightPathSegments.isNotEmpty) {
              _fitToPath();
            }
          });
        } else {
          CustomAlert.showError(
              context, AppLocalizations.of(context)!.loadLogFileFailed);
        }
      }
    } catch (e, stackTrace) {
      isCompleted = true;
      _parseTimeoutTimer?.cancel();
      _parseTimeoutTimer = null;
      debugPrint('❌ [FlightLogReplayScreen] 加载日志文件异常: $e');
      debugPrint('堆栈跟踪: $stackTrace');

      if (mounted && !hasTimedOut) {
        _forceCloseParseProgress();
        CustomAlert.showError(
            context, '${AppLocalizations.of(context)!.loadLogFileFailed}: $e');
      }
    }
  }

  /// 构建飞行路径分段（仅存储 WGS84，显示时按当前地图源转换为 GCJ-02 等）
  /// 这样切换高德/天地图时轨迹与飞机位置不会错位
  void _buildFlightPathSegments() {
    _validFlightPathSegments.clear();
    _invalidFlightPathSegments.clear();
    _takeoffPoint = null;
    _landingPoint = null;

    final entries = _replayService.entries;
    if (entries.isEmpty) return;

    List<LatLng> currentValidSegment = [];
    List<LatLng> currentInvalidSegment = [];

    for (int i = 0; i < entries.length; i++) {
      final entry = entries[i];
      final hasValidGps = _isValidGpsEntry(entry);

      if (hasValidGps) {
        final point = LatLng(entry.latitude, entry.longitude);

        if (_takeoffPoint == null) {
          _takeoffPoint = point;
        }
        _landingPoint = point;

        currentValidSegment.add(point);

        if (currentInvalidSegment.isNotEmpty) {
          if (currentInvalidSegment.length > 1) {
            _invalidFlightPathSegments.add(List.from(currentInvalidSegment));
          }
          currentInvalidSegment.clear();
        }
      } else {
        if (currentValidSegment.isNotEmpty) {
          if (currentValidSegment.length > 1) {
            _validFlightPathSegments.add(List.from(currentValidSegment));
          }
          currentValidSegment.clear();
        }
      }
    }

    if (currentValidSegment.length > 1) {
      _validFlightPathSegments.add(currentValidSegment);
    }
    if (currentInvalidSegment.length > 1) {
      _invalidFlightPathSegments.add(currentInvalidSegment);
    }

    debugPrint(
        '📊 [FlightLogReplayScreen] 飞行路径分段: ${_validFlightPathSegments.length}个有效段, ${_invalidFlightPathSegments.length}个无效段');
    if (_takeoffPoint != null) {
      debugPrint(
          '   起飞点(WGS84): ${_takeoffPoint!.latitude}, ${_takeoffPoint!.longitude}');
    }
    if (_landingPoint != null) {
      debugPrint(
          '   降落点(WGS84): ${_landingPoint!.latitude}, ${_landingPoint!.longitude}');
    }
  }

  /// 检查GPS条目是否有效
  bool _isValidGpsEntry(FlightLogEntry entry) {
    // 关键修复：回放日志（尤其是本地JSON记录）可能只包含坐标，但缺少GPS_RAW_INT导致fixType/sats为0
    // 如果按“fixType>=2 && sats>=3”判断，会把整段轨迹判为无效，表现为“回放没数据”

    // 坐标合法性（必须）
    final hasValidCoordinates = entry.latitude >= -90 &&
        entry.latitude <= 90 &&
        entry.longitude >= -180 &&
        entry.longitude <= 180 &&
        (entry.latitude.abs() > 0.0001 && entry.longitude.abs() > 0.0001);

    if (!hasValidCoordinates) return false;

    // GPS锁定信息如果存在则用于增强判断；如果缺失（0），仍允许显示轨迹
    final hasGpsLockInfo = entry.gpsFixType > 0 || entry.satellitesVisible > 0;
    if (!hasGpsLockInfo) return true;

    return entry.gpsFixType >= 2 && entry.satellitesVisible >= 3;
  }

  /// 获取所有飞行条目
  List<FlightLogEntry> get _entries => _replayService.entries;

  void _setupEntryListener() {
    _entrySubscription = _replayService.entryStream.listen((entry) {
      if (!mounted) return;
      setState(() {
        _currentEntry = entry;
      });
      // 仅在地图标签页且跟随模式时移动地图，避免 3D 视图下 MapController 已 dispose 仍被使用
      if (_currentTabIndex != 0) return;
      if (!_followAircraft || _currentEntry == null) return;
      if (!_isValidGpsEntry(_currentEntry!)) return;
      try {
        _mapController.move(
          _smartConvertWgs84ForMap(
              _currentEntry!.latitude, _currentEntry!.longitude),
          _mapController.camera.zoom,
        );
      } catch (_) {
        // MapController 可能已 dispose（如已切到 3D），忽略
      }
    });
  }

  @override
  void dispose() {
    // 强制关闭解析进度弹窗（跳过setState，因为widget正在销毁）
    _forceCloseParseProgress(skipSetState: true);
    _entrySubscription?.cancel();
    _parseTimeoutTimer?.cancel(); // 清理解析超时计时器
    _parseStatusCheckTimer?.cancel(); // 清理状态检查计时器
    _dataPanelScrollController.dispose();
    _mapController.dispose();
    _replayService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isPhoneLayout = AppBreakpoints.isPhone(context);
    return Scaffold(
      backgroundColor: Colors.transparent,
      extendBodyBehindAppBar: true,
      body: Stack(
        children: [
          // 内容区域（地图/3D视图）
          Column(
            children: [
              // 解析进度显示已禁用
              // if (_showParseProgress) _buildParseProgress(),
              // 内容区域
              Expanded(
                child: (_currentTabIndex == 0 || !_enable3DReplay)
                    ? _buildMapView()
                    : _build3DView(),
              ),
            ],
          ),
          // 顶部标题栏和标签页切换（同一行，透明覆盖）
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: _buildTopBar(),
            ),
          ),
          // 底部控制区域：
          // - 手机竖屏：进度条 + 横向控制栏 + 数据面板（避免竖条占半屏）
          // - 平板/桌面：左侧进度+数据，右侧竖直控制栏
          if (!_isParsing)
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                top: false,
                child: isPhoneLayout
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _buildProgressSlider(),
                          _buildControlBar(horizontal: true),
                          _buildDataPanel(),
                        ],
                      )
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _buildProgressSlider(),
                                _buildDataPanel(),
                              ],
                            ),
                          ),
                          _buildControlBar(),
                        ],
                      ),
              ),
            ),
        ],
      ),
    );
  }

  /// 构建顶部栏（参考任务规划界面风格，无背景，透明按钮）
  Widget _buildTopBar() {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      height: kReplayTopBarHeight,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          // 左侧：返回按钮（透明黑背景+高斯模糊）
          _buildIconButtonWithBackground(
            icon: Icons.arrow_back,
            onPressed: () => Navigator.pop(context),
            tooltip: AppLocalizations.of(context)!.back,
          ),
          const SizedBox(width: 8),
          // 标题（白色文字，带阴影以提高可读性）
          Text(
            AppLocalizations.of(context)!.flightLogReplay,
            style: TextStyle(
              color: glass.onSurface,
              fontSize: 18,
              fontWeight: FontWeight.bold,
              shadows: [
                Shadow(
                  color:
                      (isDark ? Colors.black : Colors.white).withOpacity(0.35),
                  blurRadius: 4,
                  offset: Offset(0, 1),
                ),
              ],
            ),
          ),
          // 右侧：标签页切换（留出右 48px 给设置齿轮；窄屏时缩小以防与右侧重叠）
          const Spacer(),
          Flexible(
            child: Padding(
              padding: const EdgeInsets.only(right: 48),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AgcFlatContainer(
                      borderRadius: BorderRadius.circular(AgcRadius.sm),
                      backgroundColor: glass.surfaceContainerHigh,
                      showBorder: true,
                      borderColor: glass.outlineVariant.withOpacity(0.6),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _buildTabButton(
                              0, AppLocalizations.of(context)!.map, Icons.map),
                          if (_enable3DReplay) ...[
                            Container(
                              width: 1,
                              height: 24,
                              color: glass.outlineVariant.withOpacity(0.3),
                            ),
                            _buildTabButton(
                                1,
                                AppLocalizations.of(context)!.view3d,
                                Icons.view_in_ar),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 构建带透明黑背景的图标按钮（参考任务规划界面）
  Widget _buildIconButtonWithBackground({
    required IconData icon,
    required VoidCallback onPressed,
    String? tooltip,
  }) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final button = AgcFlatButton(
      radius: AgcRadius.sm,
      padding: const EdgeInsets.all(8),
      onTap: onPressed,
      child: Icon(icon, color: glass.onSurface, size: 24),
    );

    if (tooltip != null && tooltip.isNotEmpty) {
      return Tooltip(
        message: tooltip,
        child: button,
      );
    }
    return button;
  }

  Widget _buildTabBar() {
    // 已废弃，保留以兼容旧代码
    return const SizedBox.shrink();
  }

  // _buildParseProgress 方法已删除，不再显示解析进度弹窗

  /// 构建标签页按钮（参考任务规划界面风格）
  Widget _buildTabButton(int index, String label, IconData icon) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final isSelected = _currentTabIndex == index;
    return InkWell(
      onTap: () {
        // TODO: 3D回放功能暂时屏蔽，只允许Switch to map视图
        if (index == 1 && !_enable3DReplay) {
          return;
        }
        setState(() {
          _currentTabIndex = index;
        });
      },
      borderRadius: BorderRadius.circular(AgcRadius.sm),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color:
              isSelected ? AgcStatus.info.withOpacity(0.8) : Colors.transparent,
          borderRadius: BorderRadius.circular(AgcRadius.sm),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              color: isSelected ? Colors.white : glass.onSurface,
              size: 18,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: isSelected ? Colors.white : glass.onSurface,
                fontSize: 14,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                letterSpacing: 0.3,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 构建进度条（放在控制栏和数据面板之间）
  Widget _buildProgressSlider() {
    final ColorScheme glass = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(
          left: 16, right: 16, top: 12, bottom: 1.5), // 向下多留一点，减少遮挡
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.transparent, // 背景透明
        borderRadius: BorderRadius.circular(AgcRadius.md),
        // 移除边框和阴影，保持完全透明
      ),
      child: Row(
        children: [
          // 当前时间
          Text(
            _formatTime(_replayService.currentTime),
            style: TextStyle(
              color: glass.onSurface,
              fontSize: AgcType.bodySmall,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(width: 12),
          // 进度条（占用剩余空间）
          Expanded(
            child: Slider(
              value: _replayService.progress,
              onChanged: (value) {
                _replayService.seek(value);
              },
              activeColor: AgcStatus.info,
              inactiveColor: glass.outlineVariant.withOpacity(0.3),
            ),
          ),
          const SizedBox(width: 12),
          // 总时长
          Text(
            _formatTime(_replayService.totalDuration),
            style: TextStyle(
              color: glass.onSurface,
              fontSize: AgcType.bodySmall,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  /// 构建控制栏。
  /// [horizontal] 为 true 时用于手机竖屏，横向排布避免占半屏；
  /// 默认竖直排布用于宽屏右侧。
  Widget _buildControlBar({bool horizontal = false}) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final gap = horizontal ? const SizedBox(width: 2) : const SizedBox(height: 4);
    final children = <Widget>[
      IconButton(
        icon: Icon(Icons.skip_previous, size: 22, color: glass.onSurface),
        onPressed: () => _replayService.seek(0.0),
        tooltip: AppLocalizations.of(context)!.goToStart,
        padding: const EdgeInsets.all(4),
        constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
      ),
      IconButton(
        icon: Icon(
          _replayService.isPlaying ? Icons.pause : Icons.play_arrow,
          size: 28,
          color: glass.onSurface,
        ),
        onPressed: () {
          setState(() {
            if (_replayService.isPlaying) {
              _replayService.pause();
            } else {
              _replayService.play();
            }
          });
        },
        tooltip: _replayService.isPlaying
            ? AppLocalizations.of(context)!.pause
            : AppLocalizations.of(context)!.play,
        padding: const EdgeInsets.all(4),
        constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
      ),
      IconButton(
        icon: Icon(Icons.stop, size: 22, color: glass.onSurface),
        onPressed: () => _replayService.stop(),
        tooltip: AppLocalizations.of(context)!.stop,
        padding: const EdgeInsets.all(4),
        constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
      ),
      gap,
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
          color: Theme.of(context).brightness == Brightness.dark
              ? AppTheme.darkDropdownFieldBackground
              : glass.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(6),
        ),
        child: DropdownButton<double>(
          value: _replayService.playbackSpeed,
          items: [
            DropdownMenuItem(
                value: 0.5,
                child: Text('0.5x',
                    style: TextStyle(color: glass.onSurface, fontSize: AgcType.bodySmall))),
            DropdownMenuItem(
                value: 1.0,
                child: Text('1x',
                    style: TextStyle(color: glass.onSurface, fontSize: AgcType.bodySmall))),
            DropdownMenuItem(
                value: 2.0,
                child: Text('2x',
                    style: TextStyle(color: glass.onSurface, fontSize: AgcType.bodySmall))),
            DropdownMenuItem(
                value: 4.0,
                child: Text('4x',
                    style: TextStyle(color: glass.onSurface, fontSize: AgcType.bodySmall))),
          ],
          onChanged: (value) {
            if (value != null) _replayService.setSpeed(value);
          },
          dropdownColor: AppTheme.dropdownMenuBackground(context),
          style: TextStyle(color: glass.onSurface, fontSize: AgcType.bodySmall),
          underline: const SizedBox.shrink(),
          icon: Icon(Icons.arrow_drop_down, color: glass.onSurface, size: 18),
          isDense: horizontal,
        ),
      ),
      if (_currentTabIndex == 0) ...[
        gap,
        IconButton(
          icon: Icon(
            _followAircraft ? Icons.my_location : Icons.location_searching,
            color: _followAircraft ? AgcStatus.info : glass.onSurface,
            size: 22,
          ),
          onPressed: () => setState(() => _followAircraft = !_followAircraft),
          tooltip: _followAircraft
              ? AppLocalizations.of(context)!.closeFollow
              : AppLocalizations.of(context)!.followAircraft,
          padding: const EdgeInsets.all(4),
          constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
        ),
        IconButton(
          icon: Icon(Icons.fit_screen, size: 22, color: glass.onSurface),
          onPressed: _fitToPath,
          tooltip: AppLocalizations.of(context)!.fitPath,
          padding: const EdgeInsets.all(4),
          constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
        ),
        IconButton(
          icon: Icon(Icons.map, size: 22, color: glass.onSurface),
          onPressed: _showMapSettings,
          tooltip: AppLocalizations.of(context)!.mapSettings,
          padding: const EdgeInsets.all(4),
          constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
        ),
      ],
    ];

    final bar = Container(
      margin: horizontal
          ? const EdgeInsets.fromLTRB(12, 0, 12, 4)
          : const EdgeInsets.only(left: 4, bottom: 4),
      padding: EdgeInsets.symmetric(
        horizontal: horizontal ? 4 : 6,
        vertical: horizontal ? 2 : 6,
      ),
      decoration: BoxDecoration(
        color: glass.surface,
        borderRadius: BorderRadius.circular(10),
      ),
      child: horizontal
          ? SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: children,
              ),
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: children,
            ),
    );

    if (horizontal) {
      return Align(
        alignment: Alignment.center,
        child: bar,
      );
    }
    return bar;
  }

  Widget _buildMapView() {
    // 即使没有当前条目，也显示地图（显示飞行路径）
    bool hasValidGps = false;
    if (_currentEntry != null) {
      // 检查GPS坐标是否有效
      hasValidGps = _currentEntry!.latitude != 0.0 &&
          _currentEntry!.longitude != 0.0 &&
          _currentEntry!.latitude >= -90 &&
          _currentEntry!.latitude <= 90 &&
          _currentEntry!.longitude >= -180 &&
          _currentEntry!.longitude <= 180;
    }

    // 确定地图中心点（WGS84 转当前地图坐标系，高德需转 GCJ-02）
    LatLng centerPoint;
    if (_takeoffPoint != null) {
      centerPoint = _smartConvertWgs84ForMap(
          _takeoffPoint!.latitude, _takeoffPoint!.longitude);
    } else if (_validFlightPathSegments.isNotEmpty &&
        _validFlightPathSegments.first.isNotEmpty) {
      final p = _validFlightPathSegments.first.first;
      centerPoint = _smartConvertWgs84ForMap(p.latitude, p.longitude);
    } else if (_currentEntry != null && hasValidGps) {
      centerPoint = _smartConvertWgs84ForMap(
          _currentEntry!.latitude, _currentEntry!.longitude);
    } else {
      centerPoint = const LatLng(31.4139, 120.7263);
    }

    return FlutterMap(
      mapController: _mapController,
      options: MapOptions(
        initialCenter: centerPoint,
        initialZoom: 17.0,
        minZoom: 3.0,
        maxZoom: 18.0,
        onMapReady: () {
          // 地图准备好后，如果有飞行路径，调整视图以显示整个路径
          if (!_isMapInitialized &&
              _validFlightPathSegments.isNotEmpty &&
              mounted) {
            try {
              // 计算所有有效段的边界
              double? minLat, maxLat, minLon, maxLon;

              for (final segment in _validFlightPathSegments) {
                for (final point in segment) {
                  if (minLat == null || point.latitude < minLat)
                    minLat = point.latitude;
                  if (maxLat == null || point.latitude > maxLat)
                    maxLat = point.latitude;
                  if (minLon == null || point.longitude < minLon)
                    minLon = point.longitude;
                  if (maxLon == null || point.longitude > maxLon)
                    maxLon = point.longitude;
                }
              }

              if (minLat != null &&
                  maxLat != null &&
                  minLon != null &&
                  maxLon != null) {
                final boundsCenter = _smartConvertWgs84ForMap(
                  (minLat + maxLat) / 2,
                  (minLon + maxLon) / 2,
                );

                // 计算缩放级别以适合所有点（留出一些边距）
                final latDiff = maxLat - minLat;
                final lonDiff = maxLon - minLon;
                final maxDiff = latDiff > lonDiff ? latDiff : lonDiff;

                double zoom = 17.0;
                if (maxDiff > 0.001) zoom = 16.0;
                if (maxDiff > 0.005) zoom = 15.0;
                if (maxDiff > 0.01) zoom = 14.0;
                if (maxDiff > 0.05) zoom = 13.0;
                if (maxDiff > 0.1) zoom = 12.0;
                if (maxDiff > 0.5) zoom = 11.0;
                if (maxDiff > 1.0) zoom = 10.0;

                _mapController.move(boundsCenter, zoom);
                _isMapInitialized = true;
              }
            } catch (e) {
              debugPrint('调整地图视图失败: $e');
            }
          }
        },
      ),
      children: [
        // 使用动态地图图层（支持天地图、高德、谷歌）
        ..._buildMapLayers(),
        // 绘制有效GPS段（蓝色实线），显示时按当前地图源转 GCJ-02
        PolylineLayer(
          polylines: _validFlightPathSegments.map<Polyline>((segment) {
            return Polyline(
              points: segment
                  .map((p) => _smartConvertWgs84ForMap(p.latitude, p.longitude))
                  .toList(),
              strokeWidth: 1.5,
              color: AgcStatus.info,
            );
          }).toList(),
        ),
        // 绘制无效GPS段（灰色细线）
        if (_invalidFlightPathSegments.isNotEmpty)
          PolylineLayer(
            polylines: _invalidFlightPathSegments.map<Polyline>((segment) {
              return Polyline(
                points: segment
                    .map((p) =>
                        _smartConvertWgs84ForMap(p.latitude, p.longitude))
                    .toList(),
                strokeWidth: 0.8,
                color: AgcSpaceColors.textTertiary.withOpacity(0.5),
              );
            }).toList(),
          ),
        MarkerLayer(
          markers: [
            if (_takeoffPoint != null)
              Marker(
                point: _smartConvertWgs84ForMap(
                    _takeoffPoint!.latitude, _takeoffPoint!.longitude),
                width: 30,
                height: 30,
                child: Container(
                  decoration: BoxDecoration(
                    color: AgcStatus.success,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2),
                  ),
                  child: const Icon(
                    Icons.flight_takeoff,
                    color: Colors.white,
                    size: 18,
                  ),
                ),
              ),
            if (_landingPoint != null && _landingPoint != _takeoffPoint)
              Marker(
                point: _smartConvertWgs84ForMap(
                    _landingPoint!.latitude, _landingPoint!.longitude),
                width: 30,
                height: 30,
                child: Container(
                  decoration: BoxDecoration(
                    color: AgcStatus.danger,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2),
                  ),
                  child: const Icon(
                    Icons.flight_land,
                    color: Colors.white,
                    size: 18,
                  ),
                ),
              ),
            // 当前位置标记（飞机图标，带方向；根据日志机型固定翼/多旋翼选择图标）
            if (hasValidGps && _currentEntry != null)
              Marker(
                point: _smartConvertWgs84ForMap(
                    _currentEntry!.latitude, _currentEntry!.longitude),
                width: 50,
                height: 50,
                alignment: Alignment.center,
                rotate: true,
                child: Transform.rotate(
                  angle: _currentEntry!.yaw,
                  child: Icon(
                    _replayService.suggestedAircraftModelName == 'flying_wing'
                        ? Icons.airplanemode_active
                        : Icons.smart_toy,
                    color: AgcStatus.danger,
                    size: 40,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _build3DView() {
    return FlightLog3DViewerSelector(
      replayService: _replayService,
      onSwitchToMap: () {
        setState(() {
          _currentTabIndex = 0;
        });
      },
    );
  }

  /// 构建数据面板（底部，精简版）
  Widget _buildDataPanel() {
    if (_currentEntry == null) {
      return const SizedBox.shrink();
    }

    // 根据可见参数动态构建数据项
    final dataItems = <Widget>[];
    for (final paramId in _visibleParameters) {
      final param = FlightLogParameterConfig.getParameterById(paramId);
      if (param == null) continue;

      // 用户已勾选「显示」则始终展示该行：不再用 checkAvailable 静默跳过
      //（否则飞行模式名未解析、或数值合法为 0 时会被误判为「无数据」而不出现在底栏）
      String displayValue;
      if (paramId == 'flightMode') {
        displayValue = _currentEntry!.flightMode.isNotEmpty
            ? FlightModeItem.getDisplayLabelForModeName(
                _currentEntry!.flightMode, context)
            : AppLocalizations.of(context)!.unknown;
      } else if (paramId == 'gpsStatus') {
        displayValue = _getGpsStatusText();
      } else {
        displayValue = param.formatValue(_currentEntry!);
      }

      dataItems.add(_buildDataItem(param.name, displayValue));
      dataItems.add(const SizedBox(width: 12));
    }

    // 添加参数选择按钮
    dataItems.add(
      IconButton(
        icon: Icon(Icons.settings,
            color: Theme.of(context).colorScheme.onSurface, size: 18),
        onPressed: _showParameterSelector,
        tooltip: AppLocalizations.of(context)!.parameterSelection,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(),
      ),
    );

    // 如果有图表参数，添加图表按钮
    if (_chartParameters.isNotEmpty) {
      dataItems.add(const SizedBox(width: 8));
      dataItems.add(
        IconButton(
          icon:
              const Icon(Icons.show_chart, color: AgcStatus.success, size: 18),
          onPressed: _showChart,
          tooltip: AppLocalizations.of(context)!.viewChart,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(),
        ),
      );
    }

    // 末尾留白，避免最后一项贴边被裁切
    dataItems.add(const SizedBox(width: 8));

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 1.5),
      padding: const EdgeInsets.fromLTRB(12, 4, 4, 6),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(8),
          topRight: Radius.circular(8),
        ),
      ),
      // 外层已有 SafeArea，此处不再嵌套，避免竖屏底部双重留白
      child: ClipRect(
        child: Scrollbar(
          controller: _dataPanelScrollController,
          thumbVisibility: true,
          thickness: 4,
          radius: const Radius.circular(3),
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerSignal: (PointerSignalEvent signal) {
              if (signal is! PointerScrollEvent) return;
              final c = _dataPanelScrollController;
              if (!c.hasClients) return;
              // 触控板横向 delta 优先；否则把纵向滚轮映射成横向（Windows 桌面常用）
              final raw = signal.scrollDelta;
              final delta = raw.dx != 0.0 ? raw.dx : raw.dy;
              if (delta == 0.0) return;
              final min = c.position.minScrollExtent;
              final max = c.position.maxScrollExtent;
              final next = (c.offset + delta).clamp(min, max).toDouble();
              c.jumpTo(next);
            },
            child: SingleChildScrollView(
              controller: _dataPanelScrollController,
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics(),
              ),
              child: Row(children: dataItems),
            ),
          ),
        ),
      ),
    );
  }

  /// 显示参数选择对话框
  void _showParameterSelector() {
    showDialog(
      context: context,
      builder: (context) => FlightLogParameterSelector(
        visibleParameters: _visibleParameters,
        chartParameters: _chartParameters,
        onSelectionChanged: (visibleParams, chartParams) {
          setState(() {
            _visibleParameters = visibleParams;
            _chartParameters = chartParams;
          });
        },
      ),
    );
  }

  /// 显示图表
  void _showChart() {
    if (_chartParameters.isEmpty || _entries.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              AppLocalizations.of(context)!.pleaseSelectParameterToDisplay),
          duration: const Duration(seconds: 2),
        ),
      );
      return;
    }

    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (context) => Scaffold(
          backgroundColor: Theme.of(context).colorScheme.surface,
          body: FlightLogChartViewer(
            entries: _entries,
            chartParameterIds: _chartParameters,
          ),
        ),
      ),
    );
  }

  String _getGpsStatusText() {
    if (_currentEntry == null) return 'N/A';
    final localizations = AppLocalizations.of(context)!;
    final fixType = _currentEntry!.gpsFixType;
    switch (fixType) {
      case 0:
        return localizations.noGps;
      case 1:
        return localizations.noLock;
      case 2:
        return localizations.lock2d;
      case 3:
        return localizations.lock3d;
      case 4:
        return localizations.dgps;
      case 5:
        return localizations.rtkFloat;
      case 6:
        return localizations.rtkFixed;
      default:
        return '${localizations.unknown}($fixType)';
    }
  }

  Widget _buildDataItem(String label, String value) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: TextStyle(
            color: glass.onSurfaceVariant,
            fontSize: AgcType.micro,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            color: glass.onSurface,
            fontSize: 14,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  /// 调整地图视图以适合整个飞行路径
  void _fitToPath() {
    if (_validFlightPathSegments.isEmpty) return;
    if (_currentTabIndex != 0) return; // 仅地图页有效，避免 controller 已 dispose
    try {
      // 计算所有有效段的边界
      double? minLat, maxLat, minLon, maxLon;

      for (final segment in _validFlightPathSegments) {
        for (final point in segment) {
          if (minLat == null || point.latitude < minLat)
            minLat = point.latitude;
          if (maxLat == null || point.latitude > maxLat)
            maxLat = point.latitude;
          if (minLon == null || point.longitude < minLon)
            minLon = point.longitude;
          if (maxLon == null || point.longitude > maxLon)
            maxLon = point.longitude;
        }
      }

      if (minLat != null &&
          maxLat != null &&
          minLon != null &&
          maxLon != null) {
        // 添加边距（约10%）
        final latMargin = (maxLat - minLat) * 0.1;
        final lonMargin = (maxLon - minLon) * 0.1;
        minLat -= latMargin;
        maxLat += latMargin;
        minLon -= lonMargin;
        maxLon += lonMargin;

        final boundsCenter = _smartConvertWgs84ForMap(
          (minLat + maxLat) / 2,
          (minLon + maxLon) / 2,
        );

        final latDiff = maxLat - minLat;
        final lonDiff = maxLon - minLon;
        final maxDiff = latDiff > lonDiff ? latDiff : lonDiff;

        double zoom = 17.0;
        if (maxDiff > 0.001) zoom = 16.0;
        if (maxDiff > 0.005) zoom = 15.0;
        if (maxDiff > 0.01) zoom = 14.0;
        if (maxDiff > 0.05) zoom = 13.0;
        if (maxDiff > 0.1) zoom = 12.0;
        if (maxDiff > 0.5) zoom = 11.0;
        if (maxDiff > 1.0) zoom = 10.0;
        if (maxDiff > 5.0) zoom = 9.0;

        _mapController.move(boundsCenter, zoom);
      }
    } catch (e) {
      debugPrint('适应路径失败: $e');
    }
  }

  String _formatTime(double seconds) {
    final duration = Duration(seconds: seconds.toInt());
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    final secs = duration.inSeconds.remainder(60);

    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
    } else {
      return '${minutes.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
    }
  }

  /// 显示地图设置对话框
  void _showMapSettings() async {
    MapSourceType? newMapSource;
    int? newMapLayerType;

    await showDialog(
      context: context,
      barrierDismissible: true,
      builder: (BuildContext dialogContext) {
        return Dialog(
          backgroundColor: Colors.transparent,
          child: Container(
            width: 400,
            constraints: const BoxConstraints(maxHeight: 600),
            child: MapSettingsScreen(
              initialMapSource: _currentMapSource,
              initialMapLayerType: _currentMapLayerType,
              onMapSourceChanged: (MapSourceType source) {
                newMapSource = source;
              },
              onMapLayerTypeChanged: (int layerType) {
                newMapLayerType = layerType;
              },
              onBack: () {
                Navigator.of(dialogContext).pop();
              },
            ),
          ),
        );
      },
    );

    // 对话框关闭后，再更新状态
    if (mounted) {
      setState(() {
        if (newMapSource != null && newMapSource != _currentMapSource) {
          _currentMapSource = newMapSource!;
        }
        if (newMapLayerType != null &&
            newMapLayerType != _currentMapLayerType) {
          final v = newMapLayerType!;
          _currentMapLayerType = v == 2 ? 1 : v;
        }
      });
    }
  }

  /// 构建地图图层
  List<TileLayer> _buildMapLayers() {
    final source = _getMapSourceString();
    final layerType = _getLayerTypeString();
    final storageService = StorageService();
    final isCacheEnabled = storageService.isMapCacheEnabled();

    // 根据设置选择TileProvider
    TileProvider getTileProvider(String source, String layerType) {
      return CachedTileProvider(
        source: source,
        layerType: layerType,
      );
    }

    switch (_currentMapSource) {
      case MapSourceType.tianditu:
        return [
          TileLayer(
            key: ValueKey('base_${_currentMapLayerType}_$isCacheEnabled'),
            urlTemplate: _getTiandituBaseLayerUrl(),
            userAgentPackageName: 'com.agc.groundcontrol',
            maxZoom: 18,
            minZoom: 3,
            tileProvider: getTileProvider(source, layerType),
          ),
          TileLayer(
            key: ValueKey('label_${_currentMapLayerType}_$isCacheEnabled'),
            urlTemplate: _getTiandituLabelLayerUrl(),
            userAgentPackageName: 'com.agc.groundcontrol',
            maxZoom: 18,
            minZoom: 3,
            tileProvider: getTileProvider(source, '${layerType}_label'),
          ),
        ];
      case MapSourceType.google:
        return [
          TileLayer(
            key: ValueKey('google_${_currentMapLayerType}_$isCacheEnabled'),
            urlTemplate: _getGoogleTileUrl(),
            subdomains: const ['0', '1', '2', '3'],
            userAgentPackageName: 'com.agc.groundcontrol',
            maxZoom: 18,
            minZoom: 3,
            tileProvider: getTileProvider(source, layerType),
          ),
        ];
      case MapSourceType.gaode:
        return [
          TileLayer(
            key: ValueKey('gaode_${_currentMapLayerType}_$isCacheEnabled'),
            urlTemplate: _getGaodeTileUrl(),
            subdomains: const ['01', '02', '03', '04'],
            userAgentPackageName: 'com.agc.groundcontrol',
            maxZoom: 18,
            minZoom: 3,
            tileProvider: getTileProvider(source, layerType),
          ),
        ];
    }
  }

  /// 智能坐标转换：根据地图源和坐标位置决定是否转换
  ///
  /// [latitude] 纬度（WGS84，来自飞行日志）
  /// [longitude] 经度（WGS84，来自飞行日志）
  /// 返回：转换后的坐标（如果需要转换）或原始坐标（如果不需要转换）
  ///
  /// 坐标系说明：
  /// - 天地图：使用WGS84坐标系（URL中的_w表示WGS84），不需要转换
  /// - 高德地图：使用GCJ-02坐标系，需要从WGS84转换为GCJ-02
  /// - 谷歌地图：中国境内使用GCJ-02，境外使用WGS84
  LatLng _smartConvertWgs84ForMap(double latitude, double longitude) {
    // 判断坐标是否在中国境内
    final isInChina = longitude >= 73.0 &&
        longitude <= 135.0 &&
        latitude >= 18.0 &&
        latitude <= 54.0;

    switch (_currentMapSource) {
      case MapSourceType.tianditu:
        // 天地图使用WGS84坐标系（URL中的_w表示WGS84），不需要转换
        return LatLng(latitude, longitude);

      case MapSourceType.gaode:
        // 高德地图使用GCJ-02坐标系，需要从WGS84转换为GCJ-02
        return CoordinateConverter.wgs84ToGcj02(longitude, latitude);

      case MapSourceType.google:
        // 谷歌地图：根据坐标位置决定
        if (isInChina) {
          // 中国境内：需要转换为GCJ-02
          return CoordinateConverter.wgs84ToGcj02(longitude, latitude);
        } else {
          // 中国境外：直接使用WGS84，不需要转换
          return LatLng(latitude, longitude);
        }
    }
  }

  // 获取图层类型字符串（用于缓存）
  String _getLayerTypeString() {
    switch (_currentMapLayerType) {
      case 0:
        return 'img'; // 影像图
      case 1:
        return 'vec'; // 矢量图
      default:
        return 'vec';
    }
  }

  // 获取地图源字符串（用于缓存）
  String _getMapSourceString() {
    switch (_currentMapSource) {
      case MapSourceType.tianditu:
        return 'tianditu';
      case MapSourceType.google:
        return 'google';
      case MapSourceType.gaode:
        return 'gaode';
    }
  }

  String _getGoogleTileUrl() {
    final lyrs = _currentMapLayerType == 0 ? 's' : 'm';
    return 'https://mt{s}.google.com/vt/lyrs=$lyrs&x={x}&y={y}&z={z}';
  }

  String _getGaodeTileUrl() {
    if (_currentMapLayerType == 0) {
      return 'https://webst{s}.is.autonavi.com/appmaptile?lang=zh_cn&size=1&scale=1&style=6&x={x}&y={y}&z={z}';
    }
    return 'https://webrd{s}.is.autonavi.com/appmaptile?lang=zh_cn&size=1&scale=1&style=8&x={x}&y={y}&z={z}';
  }

  String _getTiandituBaseLayerUrl() {
    const subdomain = 't0';
    const key = AppConfig.tiandituKey;
    final layerType = _currentMapLayerType == 0 ? 'img' : 'vec';
    return 'https://$subdomain.tianditu.gov.cn/${layerType}_w/wmts?SERVICE=WMTS&REQUEST=GetTile&VERSION=1.0.0&LAYER=$layerType&STYLE=default&TILEMATRIXSET=w&FORMAT=tiles&TILEMATRIX={z}&TILEROW={y}&TILECOL={x}&tk=$key';
  }

  String _getTiandituLabelLayerUrl() {
    const subdomain = 't0';
    const key = AppConfig.tiandituKey;
    final labelType = _currentMapLayerType == 0 ? 'cia' : 'cva';
    return 'https://$subdomain.tianditu.gov.cn/${labelType}_w/wmts?SERVICE=WMTS&REQUEST=GetTile&VERSION=1.0.0&LAYER=$labelType&STYLE=default&TILEMATRIXSET=w&FORMAT=tiles&TILEMATRIX={z}&TILEROW={y}&TILECOL={x}&tk=$key';
  }
}
