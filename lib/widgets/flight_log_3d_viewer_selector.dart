import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../services/flight_log_replay_service.dart';
import '../models/flight_log_entry.dart';
import 'flight_log_3d_viewer.dart';
import '../screens/dem_terrain_management_screen.dart';
import 'flight_log_3d_gl_viewer.dart';
import 'flight_log_3d_gl_viewer_platform.dart';
import '../utils/app_text.dart';
import '../theme/agc_tokens.dart';

/// 查看器类型
enum ViewerType {
  /// Flutter GL方案（优先）
  flutterGL,

  /// WebView方案（备选）
  webView,
}

/// 3D查看器选择器
/// 自动检测平台能力，选择最佳方案
class FlightLog3DViewerSelector extends StatefulWidget {
  final FlightLogReplayService replayService;
  final VoidCallback? onSwitchToMap; // Switch to map视图的回调

  const FlightLog3DViewerSelector({
    super.key,
    required this.replayService,
    this.onSwitchToMap,
  });

  @override
  State<FlightLog3DViewerSelector> createState() =>
      _FlightLog3DViewerSelectorState();
}

class _FlightLog3DViewerSelectorState extends State<FlightLog3DViewerSelector> {
  ViewerType? _selectedViewer;
  bool _isDetecting = true;
  String? _detectionError;
  int _terrainImageryZoom = 15; // 用户选择：15 粗略、17 精细、18 超清

  String _t({required String zh, required String en}) =>
      AppText.pick(context, zh: zh, en: en);

  @override
  void initState() {
    super.initState();
    _detectBestViewer();
  }

  /// 检测最佳查看器（参考Mission Planner的平台检测）
  Future<void> _detectBestViewer() async {
    setState(() {
      _isDetecting = true;
      _detectionError = null;
    });

    try {
      ViewerType? viewer;

      // 与 INAV 3D 一致：统一使用 WebView（Three.js），避免 Flutter GL 在 Android 闪退、Windows 初始化失败
      if (kIsWeb) {
        viewer = ViewerType.webView;
      } else if (Platform.isAndroid || Platform.isIOS || Platform.isWindows) {
        viewer = ViewerType.webView;
        debugPrint('ℹ️ [ViewerSelector] 使用 WebView 方案（与 INAV 3D 一致）');
      } else {
        viewer = ViewerType.webView;
      }

      setState(() {
        _selectedViewer = viewer;
        _isDetecting = false;
      });
    } catch (e) {
      setState(() {
        _detectionError = '${AppText.ui('检测失败: ')}${e}';
        _selectedViewer = ViewerType.webView; // 默认降级到WebView
        _isDetecting = false;
      });
    }
  }

  /// 检查WebView2是否可用（Windows平台）
  Future<bool> _checkWebView2Available() async {
    if (!Platform.isWindows) {
      return true; // 非Windows平台假设WebView可用
    }

    try {
      // 检查注册表
      final result = await Process.run(
        'powershell',
        [
          '-Command',
          r"Get-ItemProperty -Path 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}' -Name 'pv' -ErrorAction SilentlyContinue | Select-Object -ExpandProperty pv"
        ],
        runInShell: true,
      );

      if (result.exitCode == 0 && result.stdout.toString().trim().isNotEmpty) {
        return true;
      }
    } catch (e) {
      debugPrint('⚠️ [ViewerSelector] WebView2检查失败: $e');
    }

    return false;
  }

  /// 手动切换查看器
  void _switchViewer(ViewerType type) {
    setState(() {
      _selectedViewer = type;
      debugPrint('🔄 [ViewerSelector] 切换到: $type');
    });
  }

  /// 构建查看器（带降级机制）
  Widget _buildViewer() {
    final viewer = _selectedViewer ?? ViewerType.webView;

    if (viewer == ViewerType.flutterGL) {
      // 尝试使用Flutter GL，失败则降级到WebView
      return _buildFlutterGLViewerWithFallback();
    } else {
      return FlightLog3DViewer(
        replayService: widget.replayService,
        onSwitchToMap: widget.onSwitchToMap,
        terrainImageryZoom: _terrainImageryZoom,
        modelName: widget.replayService.suggestedAircraftModelName,
      );
    }
  }

  /// 构建Flutter GL查看器（带降级机制）
  Widget _buildFlutterGLViewerWithFallback() {
    return Builder(
      builder: (context) {
        // 检查平台支持
        if (!FlightLog3DGLViewerPlatform.isPlatformSupported()) {
          debugPrint('⚠️ [ViewerSelector] 当前平台不支持Flutter GL，降级到WebView');
          return FlightLog3DViewer(
            replayService: widget.replayService,
            onSwitchToMap: widget.onSwitchToMap,
            terrainImageryZoom: _terrainImageryZoom,
            modelName: widget.replayService.suggestedAircraftModelName,
          );
        }

        // 尝试创建Flutter GL查看器
        try {
          return FlightLog3DGLViewer(
            replayService: widget.replayService,
            currentEntry: widget.replayService.currentEntry,
          );
        } catch (e) {
          debugPrint('❌ [ViewerSelector] Flutter GL创建失败，降级到WebView: $e');
          // 自动切换到WebView
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              _switchViewer(ViewerType.webView);
            }
          });
          return FlightLog3DViewer(
            replayService: widget.replayService,
            onSwitchToMap: widget.onSwitchToMap,
            terrainImageryZoom: _terrainImageryZoom,
            modelName: widget.replayService.suggestedAircraftModelName,
          );
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isDetecting) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text(_t(zh: '正在检测最佳 3D 查看器...', en: 'Detecting the best 3D viewer...')),
          ],
        ),
      );
    }

    if (_detectionError != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.warning, color: Colors.orange, size: 48),
            const SizedBox(height: 16),
            Text(
              _t(zh: '查看器检测失败', en: 'Viewer detection failed'),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              _detectionError!,
              style: Theme.of(context).textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _detectBestViewer,
              child: Text(_t(zh: '重试', en: 'Retry')),
            ),
          ],
        ),
      );
    }

    return Stack(
      children: [
        // 主查看器（带错误处理和降级机制）
        _buildViewer(),

        // 右上角固定留空，与顶部栏 right: 48 对齐，避免与「地图|3D」重叠
        Positioned(
          top: MediaQuery.of(context).padding.top + 56.0 + 8.0,
          right: 8,
          child: PopupMenuButton<String>(
            icon: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(AgcRadius.xs),
              ),
              child: const Icon(Icons.settings, color: Colors.white, size: 18),
            ),
            onSelected: (value) {
              if (value == 'dem_management') {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (context) => const DemTerrainManagementScreen(),
                  ),
                );
              } else if (value == 'imagery_15' ||
                  value == 'imagery_17' ||
                  value == 'imagery_18') {
                final zoom = value == 'imagery_15'
                    ? 15
                    : (value == 'imagery_17' ? 17 : 18);
                setState(() => _terrainImageryZoom = zoom);
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'dem_management',
                child: Row(
                  children: [
                    const Icon(Icons.terrain, size: 20),
                    const SizedBox(width: 8),
                    Text(_t(zh: '管理地形数据', en: 'Manage terrain data')),
                  ],
                ),
              ),
              const PopupMenuDivider(),
              PopupMenuItem(
                value: 'imagery_15',
                child: Row(
                  children: [
                    Icon(
                      Icons.layers,
                      size: 20,
                      color: _terrainImageryZoom == 15
                          ? Theme.of(context).primaryColor
                          : null,
                    ),
                    const SizedBox(width: 8),
                    Text(_t(zh: '纹理粗略（15）', en: 'Texture coarse (15)')),
                    if (_terrainImageryZoom == 15) ...[
                      const Spacer(),
                      Icon(Icons.check,
                          size: 16, color: Theme.of(context).primaryColor),
                    ],
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'imagery_17',
                child: Row(
                  children: [
                    Icon(
                      Icons.layers,
                      size: 20,
                      color: _terrainImageryZoom == 17
                          ? Theme.of(context).primaryColor
                          : null,
                    ),
                    const SizedBox(width: 8),
                    Text(_t(zh: '纹理精细（17）', en: 'Texture fine (17)')),
                    if (_terrainImageryZoom == 17) ...[
                      const Spacer(),
                      Icon(Icons.check,
                          size: 16, color: Theme.of(context).primaryColor),
                    ],
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'imagery_18',
                child: Row(
                  children: [
                    Icon(
                      Icons.layers,
                      size: 20,
                      color: _terrainImageryZoom == 18
                          ? Theme.of(context).primaryColor
                          : null,
                    ),
                    const SizedBox(width: 8),
                    Text(_t(zh: '纹理超清（18）', en: 'Texture ultra (18)')),
                    if (_terrainImageryZoom == 18) ...[
                      const Spacer(),
                      Icon(Icons.check,
                          size: 16, color: Theme.of(context).primaryColor),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
