import 'dart:async';
import 'package:flutter/material.dart';
import '../services/flight_log_replay_service.dart';
import '../models/flight_log_entry.dart';
import '../models/terrain_data.dart';
import 'package:latlong2/latlong.dart';
import '../utils/app_text.dart';
import '../theme/agc_tokens.dart';

/// Flutter GL 3D查看器抽象基类
/// 定义所有平台实现的通用接口
abstract class FlightLog3DGLViewerBase extends StatefulWidget {
  final FlightLogReplayService replayService;
  final FlightLogEntry? currentEntry;

  const FlightLog3DGLViewerBase({
    super.key,
    required this.replayService,
    this.currentEntry,
  });
}

/// Flutter GL 3D查看器状态抽象基类
abstract class FlightLog3DGLViewerBaseState<T extends FlightLog3DGLViewerBase>
    extends State<T> {
  bool _isInitialized = false;
  bool _hasError = false;
  String? _errorMessage;
  TerrainRegion? _terrainRegion;
  bool _isLoadingTerrain = false;

  String _t({required String zh, required String en}) =>
      AppText.pick(context, zh: zh, en: en);

  /// 是否已初始化
  bool get isInitialized => _isInitialized;

  /// 是否有错误
  bool get hasError => _hasError;

  /// 错误消息
  String? get errorMessage => _errorMessage;

  /// 地形区域
  TerrainRegion? get terrainRegion => _terrainRegion;

  /// 是否正在加载地形
  bool get isLoadingTerrain => _isLoadingTerrain;

  /// 获取渲染服务（子类实现）
  /// 用于将地形数据传递给渲染服务
  dynamic getRenderService();

  @override
  void initState() {
    super.initState();
    // 延迟初始化，确保context已准备好
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initialize();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 注意：不在didChangeDependencies中初始化，避免重复初始化
    // 初始化已在initState的postFrameCallback中处理
  }

  /// 初始化GL查看器（平台特定实现）
  Future<void> _initialize() async {
    if (_isInitialized || _hasError) {
      return; // 避免重复初始化
    }

    try {
      debugPrint('🔄 [FlightLog3DGLViewer] 开始初始化...');

      // 调用平台特定的初始化
      await initializeGL();

      // 加载地形数据（如果有当前条目）
      if (widget.currentEntry != null) {
        await _loadTerrainForEntry(widget.currentEntry!);
      }

      if (!mounted) return;
      setState(() {
        _isInitialized = true;
        _hasError = false;
      });
      debugPrint('✅ [FlightLog3DGLViewer] 初始化完成');
    } catch (e, stackTrace) {
      debugPrint('❌ [FlightLog3DGLViewer] 初始化失败: $e');
      debugPrint('堆栈跟踪: $stackTrace');
      if (!mounted) return;
      setState(() {
        _hasError = true;
        _errorMessage = '${AppText.ui('初始化失败: ')}${e}';
      });
    }
  }

  /// 平台特定的GL初始化（子类实现）
  Future<void> initializeGL();

  /// 为当前条目加载地形数据
  Future<void> _loadTerrainForEntry(FlightLogEntry entry) async {
    if (entry.latitude == 0.0 && entry.longitude == 0.0) {
      return;
    }

    if (!mounted) return;
    setState(() {
      _isLoadingTerrain = true;
    });

    try {
      // 计算地形区域（以当前位置为中心，扩展一定范围）
      const range = 0.01; // 约1km范围
      final minLat = entry.latitude - range;
      final maxLat = entry.latitude + range;
      final minLon = entry.longitude - range;
      final maxLon = entry.longitude + range;

      // 加载地形数据（这可能会触发文件拷贝，需要异步处理）
      // 使用超时保护，避免大文件拷贝时无限等待
      debugPrint('🔄 [FlightLog3DGLViewerBase] 开始加载地形区域...');
      final terrainRegion = await loadTerrainRegion(
        minLat: minLat,
        maxLat: maxLat,
        minLon: minLon,
        maxLon: maxLon,
      ).timeout(
        const Duration(minutes: 2), // 大文件拷贝可能需要较长时间，设置2分钟超时
        onTimeout: () {
          debugPrint('⚠️ [FlightLog3DGLViewerBase] 加载地形超时（2分钟）');
          return null;
        },
      );

      if (!mounted) return;

      // 关键修复：将地形数据传递给渲染服务
      // 这样渲染服务才能生成几何体并上传到GPU
      final renderService = getRenderService();
      if (renderService != null && terrainRegion != null) {
        renderService.loadTerrain(terrainRegion);
        debugPrint('✅ [FlightLog3DGLViewerBase] 地形数据已传递给渲染服务');
      }

      if (!mounted) return;
      setState(() {
        _terrainRegion = terrainRegion;
        _isLoadingTerrain = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoadingTerrain = false;
        _errorMessage = '${AppText.ui('加载地形数据失败: ')}${e}';
      });
    }
  }

  /// 加载地形区域（子类可以重写以使用DEM数据）
  Future<TerrainRegion?> loadTerrainRegion({
    required double minLat,
    required double maxLat,
    required double minLon,
    required double maxLon,
  }) async {
    // 默认实现：使用TerrainService
    // 子类可以重写以使用本地DEM文件
    return null; // 暂时返回null，后续实现
  }

  /// 更新飞机位置（子类实现）
  void updateAircraftPosition(FlightLogEntry entry) {
    // 子类实现
  }

  /// 设置轨迹数据（子类实现）
  void setTrajectory(List<FlightLogEntry> entries) {
    // 子类实现
  }

  /// 渲染场景（子类实现）
  void renderFrame() {
    // 子类实现
  }

  /// 清理资源（子类实现）
  void disposeGL() {
    // 子类实现
  }

  @override
  void didUpdateWidget(covariant T oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.currentEntry != oldWidget.currentEntry &&
        widget.currentEntry != null) {
      _loadTerrainForEntry(widget.currentEntry!);
    }
  }

  @override
  void dispose() {
    disposeGL();
    super.dispose();
  }

  /// 构建错误界面
  Widget buildErrorWidget() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error_outline, color: Colors.red, size: 48),
          const SizedBox(height: 16),
          Text(
            _t(zh: '3D视图加载失败', en: 'Failed to load 3D view'),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          Text(
            _errorMessage ?? _t(zh: '未知错误', en: 'Unknown error'),
            style: Theme.of(context).textTheme.bodyMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: () {
              setState(() {
                _hasError = false;
                _errorMessage = null;
              });
              _initialize();
            },
            child: Text(_t(zh: '重试', en: 'Retry')),
          ),
        ],
      ),
    );
  }

  /// 构建加载界面
  Widget buildLoadingWidget() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 16),
          Text(_t(zh: '正在初始化 3D 视图...', en: 'Initializing 3D view...')),
        ],
      ),
    );
  }

  /// 构建占位界面（用于未实现的情况）
  Widget buildPlaceholderWidget() {
    return Stack(
      children: [
        // 占位：显示地形信息
        Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.terrain, size: 64, color: Colors.blue),
              const SizedBox(height: 16),
              Text(
                _t(zh: 'Flutter GL 3D视图', en: 'Flutter GL 3D View'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              if (_isLoadingTerrain)
                Text(_t(zh: '正在加载地形数据...', en: 'Loading terrain data...'))
              else if (_terrainRegion != null)
                Text(
                  _t(
                      zh: '地形区域: ${_terrainRegion!.latRange.toStringAsFixed(4)}° x ${_terrainRegion!.lonRange.toStringAsFixed(4)}°\n分辨率: ${_terrainRegion!.resolutionX}x${_terrainRegion!.resolutionY}',
                      en: 'Terrain region: ${_terrainRegion!.latRange.toStringAsFixed(4)}° x ${_terrainRegion!.lonRange.toStringAsFixed(4)}°\nResolution: ${_terrainRegion!.resolutionX}x${_terrainRegion!.resolutionY}'),
                  textAlign: TextAlign.center,
                )
              else
                Text(_t(zh: '等待飞行数据...', en: 'Waiting for flight data...')),
              const SizedBox(height: 16),
              if (widget.currentEntry != null)
                Text(
                  _t(
                      zh: '位置: ${widget.currentEntry!.latitude.toStringAsFixed(6)}, ${widget.currentEntry!.longitude.toStringAsFixed(6)}\n高度: ${widget.currentEntry!.altitude.toStringAsFixed(1)}m',
                      en: 'Position: ${widget.currentEntry!.latitude.toStringAsFixed(6)}, ${widget.currentEntry!.longitude.toStringAsFixed(6)}\nAltitude: ${widget.currentEntry!.altitude.toStringAsFixed(1)}m'),
                  textAlign: TextAlign.center,
                ),
            ],
          ),
        ),

        // 信息面板
        Positioned(
          top: 10,
          left: 10,
          child: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color:
                  Theme.of(context).colorScheme.surface.withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(AgcRadius.xs),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _t(zh: 'Flutter GL 3D视图', en: 'Flutter GL 3D View'),
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _t(
                      zh: '状态: ${_isInitialized ? "已初始化" : "初始化中"}',
                      en: 'Status: ${_isInitialized ? "Initialized" : "Initializing"}'),
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: AgcType.bodySmall,
                  ),
                ),
                if (_terrainRegion != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    _t(
                        zh: '${AppText.ui('地形: ')}${_terrainRegion!.resolutionX}${'x'}${_terrainRegion!.resolutionY}',
                        en: 'Terrain: ${_terrainRegion!.resolutionX}x${_terrainRegion!.resolutionY}'),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontSize: AgcType.bodySmall,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_hasError) {
      return buildErrorWidget();
    }

    if (!_isInitialized) {
      return buildLoadingWidget();
    }

    // 子类实现具体的渲染
    return buildPlaceholderWidget();
  }
}
