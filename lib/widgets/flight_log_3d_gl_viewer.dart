import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_gl/flutter_gl.dart';
import 'package:vector_math/vector_math_64.dart' as vm;
import '../services/flight_log_replay_service.dart';
import '../models/flight_log_entry.dart';
import '../services/terrain_service.dart';
import '../services/terrain_processor.dart';
import '../services/flutter_gl_service.dart';
import '../services/opengl_render_service.dart';
import '../services/camera_controller.dart';
import '../models/terrain_data.dart';
import 'flight_log_3d_gl_viewer_base.dart';
import 'package:latlong2/latlong.dart';
import '../utils/app_text.dart';
import '../theme/agc_tokens.dart';

/// Flutter GL 3D查看器
/// 参考Mission Planner的OpenGLtest2.cs实现
/// 使用flutter_gl进行OpenGL ES渲染
class FlightLog3DGLViewer extends FlightLog3DGLViewerBase {
  const FlightLog3DGLViewer({
    super.key,
    required super.replayService,
    super.currentEntry,
  });

  @override
  State<FlightLog3DGLViewer> createState() => _FlightLog3DGLViewerState();
}

class _FlightLog3DGLViewerState
    extends FlightLog3DGLViewerBaseState<FlightLog3DGLViewer>
    with WidgetsBindingObserver {
  FlutterGlService? _glService;
  OpenGLRenderService? _renderService;
  CameraController? _cameraController;
  int? _textureId;
  bool _hasLoggedTextureInfo = false; // 是否已打印纹理信息（避免重复日志）

  String _t({required String zh, required String en}) =>
      AppText.pick(context, zh: zh, en: en);

  @override
  dynamic getRenderService() => _renderService;

  @override
  void initState() {
    super.initState();
    // 添加Apply生命周期监听
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    // 移除Apply生命周期监听
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    debugPrint('🔄 [FlightLog3DGLViewer] Apply生命周期变化: $state');
    debugPrint('   当前时间: ${DateTime.now()}');
    debugPrint('   纹理ID: $_textureId');
    debugPrint('   GL服务状态: ${_glService?.isInitialized}');
    debugPrint('   渲染服务状态: ${_renderService != null}');

    // 如果Apply进入后台，可能需要暂停渲染
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      debugPrint('   ⚠️ Apply进入后台，渲染可能暂停');
    } else if (state == AppLifecycleState.resumed) {
      debugPrint('   ✅ Apply恢复，渲染继续');
    } else if (state == AppLifecycleState.detached) {
      debugPrint('   ⚠️ Apply分离，准备清理资源');
    }

    super.didChangeAppLifecycleState(state);
  }

  @override
  Future<void> initializeGL() async {
    try {
      debugPrint('🔄 [FlightLog3DGLViewer] 开始初始化Flutter GL...');

      // 初始化Flutter GL服务
      _glService = FlutterGlService();

      // 获取屏幕尺寸（使用mounted检查确保context可用）
      if (!mounted) {
        throw Exception('Widget未挂载，无法获取屏幕尺寸');
      }

      final mediaQuery = MediaQuery.maybeOf(context);
      if (mediaQuery == null) {
        // 如果MediaQuery不可用，使用默认值
        debugPrint('⚠️ [FlightLog3DGLViewer] MediaQuery不可用，使用默认尺寸');
        await _glService!.initialize(
          width: 1920,
          height: 1080,
          dpr: 1.0,
          antialias: true,
          alpha: false,
        );
      } else {
        final size = mediaQuery.size;
        final dpr = mediaQuery.devicePixelRatio;
        final width = (size.width * dpr).round();
        final height = (size.height * dpr).round();

        await _glService!.initialize(
          width: width,
          height: height,
          dpr: dpr,
          antialias: true,
          alpha: false,
        );
      }

      // 获取纹理ID
      _textureId = _glService!.textureId;
      debugPrint('✅ [FlightLog3DGLViewer] 获取到纹理ID: $_textureId');
      if (_textureId == null) {
        throw Exception('无法获取纹理ID');
      }

      // 平台特定提示
      if (Platform.isWindows) {
        debugPrint(
            '💡 [FlightLog3DGLViewer] Windows平台：如果3D视图显示黑屏，尝试使用 --no-enable-impeller 运行');
      } else if (Platform.isAndroid) {
        debugPrint(
            '💡 [FlightLog3DGLViewer] Android平台：如果3D视图显示异常，检查设备OpenGL ES版本');
      }

      // 立即触发setState以确保Texture widget使用正确的textureId
      if (mounted) {
        setState(() {
          // textureId已设置，触发重建
        });
      }

      // 初始化渲染服务
      _renderService = OpenGLRenderService(_glService!);
      await _renderService!.initialize();

      // 初始化相机控制器
      _cameraController = CameraController();
      _renderService!.setCameraController(_cameraController!);

      // 初始化地形服务
      try {
        await TerrainService.instance.initialize();
        debugPrint('✅ [FlightLog3DGLViewer] 地形服务初始化成功');
      } catch (e) {
        debugPrint('⚠️ [FlightLog3DGLViewer] 地形服务初始化失败: $e');
      }

      // 聚焦到轨迹（如果有）
      final entries = widget.replayService.entries;
      if (entries.isNotEmpty) {
        _cameraController!.focusOnTrajectory(entries);
      }

      // 启动渲染循环
      _renderService!.startRenderLoop();

      debugPrint('✅ [FlightLog3DGLViewer] Flutter GL初始化完成');
    } catch (e, stackTrace) {
      debugPrint('❌ [FlightLog3DGLViewer] Flutter GL初始化失败: $e');
      debugPrint('堆栈跟踪: $stackTrace');
      rethrow;
    }
  }

  @override
  Future<TerrainRegion?> loadTerrainRegion({
    required double minLat,
    required double maxLat,
    required double minLon,
    required double maxLon,
  }) async {
    try {
      // 优先尝试从本地DEM文件加载（如果配置了本地DEM目录）
      TerrainRegion? terrainRegion;

      // 尝试使用TerrainProcessor从本地DEM加载
      try {
        final terrainProcessor = TerrainProcessor();
        terrainRegion = await terrainProcessor.loadTerrainFromDem(
          minLat: minLat,
          maxLat: maxLat,
          minLon: minLon,
          maxLon: maxLon,
          resolution: 30, // 使用较低分辨率以提高性能
        );

        if (terrainRegion != null) {
          debugPrint('✅ [FlightLog3DGLViewer] 从本地DEM文件加载地形成功');
        }
      } catch (e) {
        debugPrint('⚠️ [FlightLog3DGLViewer] 从本地DEM加载失败: $e');
        debugPrint('   将回退到在线API');
      }

      // 如果本地DEM加载失败，回退到在线API（但设置较短的超时时间）
      if (terrainRegion == null) {
        debugPrint('🔄 [FlightLog3DGLViewer] 尝试从在线API获取地形数据...');
        try {
          terrainRegion = await TerrainService.instance
              .getTerrainRegion(
            minLat: minLat,
            maxLat: maxLat,
            minLon: minLon,
            maxLon: maxLon,
            zoomLevel: 15.0,
          )
              .timeout(
            const Duration(seconds: 5), // 缩短超时时间，避免长时间等待
            onTimeout: () {
              debugPrint('⚠️ [FlightLog3DGLViewer] 在线API请求超时（5秒）');
              throw TimeoutException('在线API请求超时', const Duration(seconds: 5));
            },
          );
        } catch (e) {
          debugPrint('❌ [FlightLog3DGLViewer] 在线API获取失败: $e');
          // 如果在线API也失败，返回null，使用默认高程（0）
          debugPrint('💡 [FlightLog3DGLViewer] 将使用默认高程（0米）显示地形');
          return null;
        }
      }

      // 如果渲染服务已初始化，加载地形到GPU
      if (_renderService != null && terrainRegion != null) {
        _renderService!.loadTerrain(terrainRegion);
      }

      return terrainRegion;
    } catch (e) {
      debugPrint('❌ [FlightLog3DGLViewer] 加载地形区域失败: $e');
      return null;
    }
  }

  @override
  void updateAircraftPosition(FlightLogEntry entry) {
    if (_cameraController != null) {
      _cameraController!.followAircraft(entry);
    }
  }

  @override
  void setTrajectory(List<FlightLogEntry> entries) {
    if (_cameraController != null && entries.isNotEmpty) {
      _cameraController!.focusOnTrajectory(entries);
    }

    // 转换轨迹点到3D坐标
    if (_renderService != null && entries.isNotEmpty) {
      final trajectoryPoints = <vm.Vector3>[];
      const scale = 111000.0; // 1度约等于111km
      final firstEntry = entries.first;
      final centerLat = firstEntry.latitude;
      final centerLon = firstEntry.longitude;

      for (final entry in entries) {
        if (entry.latitude == 0.0 && entry.longitude == 0.0) {
          continue;
        }

        final x = (entry.longitude - centerLon) * scale;
        final y = entry.altitude;
        final z = -(entry.latitude - centerLat) * scale;

        trajectoryPoints.add(vm.Vector3(x, y, z));
      }

      _renderService!.setTrajectoryPoints(trajectoryPoints);
    }
  }

  @override
  void renderFrame() {
    _renderService?.renderFrame();
  }

  @override
  void disposeGL() {
    _renderService?.dispose();
    _glService?.dispose();
    _renderService = null;
    _glService = null;
    _cameraController = null;
  }

  @override
  Widget build(BuildContext context) {
    if (hasError) {
      return buildErrorWidget();
    }

    if (!isInitialized) {
      return buildLoadingWidget();
    }

    // 如果纹理ID可用，显示Flutter GL纹理
    if (_textureId != null && _glService != null) {
      // 调试：验证textureId
      final currentTextureId = _glService!.textureId;
      if (_textureId != currentTextureId) {
        debugPrint(
            '⚠️ [FlightLog3DGLViewer] textureId不匹配: 本地=$_textureId, 服务=$currentTextureId');
        // 如果textureId不匹配，使用服务中的最新值
        _textureId = currentTextureId;
      }

      // 首次构建时打印详细信息（使用实例变量避免重复日志）
      if (!_hasLoggedTextureInfo) {
        debugPrint('🎨 [FlightLog3DGLViewer] 构建Texture widget');
        debugPrint('   纹理ID: $_textureId');
        debugPrint('   服务纹理ID: ${_glService!.textureId}');
        debugPrint('   GL服务初始化: ${_glService!.isInitialized}');
        debugPrint('   ⚠️ 如果屏幕是黑色，可能是Impeller渲染器问题');
        debugPrint('   💡 尝试使用 --no-enable-impeller 运行Apply');
        debugPrint('   💡 命令：flutter run --no-enable-impeller');
        debugPrint('   📍 [调试] Texture widget构建完成，等待渲染...');
        _hasLoggedTextureInfo = true;
      }

      return Stack(
        children: [
          // Flutter GL纹理显示（确保填充整个区域）
          SizedBox.expand(
            child: Texture(
              textureId: _textureId!,
              // 添加调试信息
              key: ValueKey('flutter_gl_texture_$_textureId'),
            ),
          ),

          // 信息面板
          Positioned(
            top: 10,
            left: 10,
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Theme.of(context)
                    .colorScheme
                    .surface
                    .withValues(alpha: 0.85),
                borderRadius: BorderRadius.circular(AgcRadius.xs),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _t(zh: '三维视图', en: 'Flutter GL 3D View'),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurface,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _t(
                        zh: '状态: ${isInitialized ? "已初始化" : "初始化中"}',
                        en: 'Status: ${isInitialized ? "Initialized" : "Initializing"}'),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontSize: AgcType.bodySmall,
                    ),
                  ),
                  if (terrainRegion != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      _t(
                          zh: '${AppText.ui('地形: ')}${terrainRegion!.resolutionX}${'x'}${terrainRegion!.resolutionY}',
                          en: 'Terrain: ${terrainRegion!.resolutionX}x${terrainRegion!.resolutionY}'),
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

    // 如果纹理不可用，显示占位界面
    return buildPlaceholderWidget();
  }
}
