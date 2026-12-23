import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:path/path.dart' as path;
import 'package:webview_windows/webview_windows.dart' as wvw;
import '../services/flight_log_replay_service.dart';
import '../models/flight_log_entry.dart';
import '../services/dem_cache_service.dart';
import '../services/dem_download_service.dart';
import '../services/terrain_processor.dart';
import '../models/terrain_data.dart';
import '../config/app_config.dart';
import 'three_d/webview_windows_lifecycle.dart';
import '../utils/webview_macos_compat.dart';
import '../screens/dem_terrain_management_screen.dart';
import '../screens/map_settings_screen.dart';
import '../services/local_asset_http_server.dart';
import '../utils/app_text.dart';
import '../theme/agc_tokens.dart';

/// 与回放页顶部栏高度一致，用于 3D 浮层安全区（勿与 flight_log_replay_screen.kReplayTopBarHeight 不一致）
const double _kReplayTopBarHeight = 56.0;

/// 飞行日志3D查看器
/// 使用WebView加载Three.js场景，飞机模型复用 INAV assets/inav/models/
class FlightLog3DViewer extends StatefulWidget {
  final FlightLogReplayService replayService;
  final VoidCallback? onSwitchToMap; // Switch to map视图的回调
  /// 可选机型名称，与 INAV 一致（如 quad_x, flying_wing），由日志 mavType 推导，传入后调用 setAircraftModel
  final String? modelName;

  /// 贴图层级：15 粗略、17 精细、18 超清，默认 15
  final int terrainImageryZoom;

  const FlightLog3DViewer({
    super.key,
    required this.replayService,
    this.onSwitchToMap,
    this.modelName,
    this.terrainImageryZoom = 15,
  });

  @override
  State<FlightLog3DViewer> createState() => _FlightLog3DViewerState();
}

class _FlightLog3DViewerState extends State<FlightLog3DViewer> {
  WebViewController? _webViewController;
  wvw.WebviewController? _winController;
  StreamSubscription<dynamic>? _winMsgSub;
  StreamSubscription<FlightLogEntry>?
      _entrySubscription; // 订阅回放流，仅用 JS 更新飞机位置，不触发 setState 避免右上角闪烁
  bool _isWebViewReady = false;
  bool _hasError = false;
  String? _errorMessage;
  Timer? _initTimeoutTimer;
  Timer? _pageLoadTimeoutTimer; // 页面加载超时计时器
  Timer? _trajectoryRetry1; // Windows 下轨迹发送重试 1
  Timer? _trajectoryRetry2; // Windows 下轨迹发送重试 2
  int _initRetryCount = 0; // WebView初始化重试计数
  int _errorRetryCount = 0; // 错误重试计数（最多3次）
  int _initGeneration = 0;
  WebResourceErrorType? _lastErrorType; // 记录最后一次错误类型
  bool _firstPersonView = false; // 第一人称视角（机尾向前看）
  Uri? _assetServerBase;
  bool _terrainLoading = false;
  double? _terrainProgress; // 0..100，仅下载阶段有值
  String? _terrainStatusMessage;

  /// 上次地形影像边界与图源，用于按 3D 相机距离动态切换瓦片层级
  double? _lastTerrainMinLat;
  double? _lastTerrainMaxLat;
  double? _lastTerrainMinLon;
  double? _lastTerrainMaxLon;
  bool _lastTerrainUseGcj02 = false;
  double? _lastTerrainGcj02MinLat;
  double? _lastTerrainGcj02MaxLat;
  double? _lastTerrainGcj02MinLon;
  double? _lastTerrainGcj02MaxLon;
  MapSourceType? _lastTerrainMapSource;
  int _lastTerrainImageryZoom = 18;

  /// 贴图加载中（已请求瓦片，收到 imageryApplied 后置为 false）
  bool _terrainImageryLoading = false;

  /// 贴图加载超时：若未收到 imageryApplied 则到时清除“正在加载贴图”状态，避免一直转圈
  static const Duration _terrainImageryLoadingTimeoutDuration =
      Duration(seconds: 20);
  Timer? _terrainImageryLoadingTimeout;

  /// 已下发的机型名，避免重复调用 setAircraftModel 导致“加载模型/已显示”反复切换与画面闪烁
  String? _lastSetAircraftModelName;

  /// 是否在无缓存时弹出地形下载确认（改为 false 可关闭地形自动下载）
  static const bool _terrainAutoDownloadEnabled = false;

  bool get _isWindows => !kIsWeb && Platform.isWindows;
  bool get _controllerAvailable =>
      _webViewController != null || _winController != null;

  String _tf(String zh, String en) {
    final isZh = Localizations.localeOf(context)
        .languageCode
        .toLowerCase()
        .startsWith('zh');
    return isZh ? zh : en;
  }

  @override
  void initState() {
    super.initState();
    // 订阅回放流，仅用 JS 更新飞机位置，不 setState，避免每帧重建导致右上角闪烁
    _entrySubscription = widget.replayService.entryStream.listen((entry) {
      if (_isWebViewReady && _controllerAvailable && mounted) {
        _updateAircraft(entry);
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _initWebView();
    });
  }

  @override
  void didUpdateWidget(covariant FlightLog3DViewer oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 用户在设置中切换贴图层级时，用当前边界重新下发贴图
    if (oldWidget.terrainImageryZoom != widget.terrainImageryZoom &&
        _lastTerrainMinLat != null &&
        _lastTerrainMaxLat != null &&
        _lastTerrainMinLon != null &&
        _lastTerrainMaxLon != null &&
        _controllerAvailable) {
      final zoom = widget.terrainImageryZoom.clamp(15, 18);
      _lastTerrainImageryZoom = zoom;
      setState(() => _terrainImageryLoading = true);
      _startTerrainImageryLoadingTimeout();
      _sendTerrainImagery(
        minLat: _lastTerrainMinLat!,
        maxLat: _lastTerrainMaxLat!,
        minLon: _lastTerrainMinLon!,
        maxLon: _lastTerrainMaxLon!,
        zoom: zoom,
        useGcj02: false,
        mapSource: MapSourceType.tianditu,
      );
    }
  }

  /// 检查Windows上是否已安装WebView2运行时
  Future<Map<String, dynamic>> _checkWebView2Installation() async {
    if (!Platform.isWindows) {
      return {'installed': true, 'version': null, 'method': 'not_windows'};
    }

    try {
      // 方法1: 检查注册表（Evergreen版本）
      final regCheckResult = await Process.run(
        'powershell',
        [
          '-Command',
          r"Get-ItemProperty -Path 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}' -Name 'pv' -ErrorAction SilentlyContinue | Select-Object -ExpandProperty pv"
        ],
        runInShell: true,
      );

      if (regCheckResult.exitCode == 0 &&
          regCheckResult.stdout.toString().trim().isNotEmpty) {
        final version = regCheckResult.stdout.toString().trim();
        debugPrint('✅ [WebView2检查] 在注册表中找到WebView2版本: $version');
        return {
          'installed': true,
          'version': version,
          'method': 'registry',
        };
      }

      // 方法2: 检查文件系统路径
      final commonPaths = [
        r'C:\Program Files (x86)\Microsoft\EdgeWebView\Application',
        r'C:\Program Files\Microsoft\EdgeWebView\Application',
        r'C:\Program Files (x86)\Microsoft\Edge\Application',
      ];

      for (final basePath in commonPaths) {
        final dir = Directory(basePath);
        if (await dir.exists()) {
          final versions = await dir
              .list()
              .where((entity) => entity is Directory)
              .map((entity) => path.basename(entity.path))
              .where((name) => RegExp(r'^\d+\.\d+\.\d+\.\d+').hasMatch(name))
              .toList();

          if (versions.isNotEmpty) {
            versions.sort((a, b) => b.compareTo(a)); // 按版本号降序排序
            final latestVersion = versions.first;
            debugPrint(
                '✅ [WebView2检查] 在文件系统中找到WebView2版本: $latestVersion (路径: $basePath)');
            return {
              'installed': true,
              'version': latestVersion,
              'method': 'filesystem',
              'path': basePath,
            };
          }
        }
      }

      // 方法3: 检查MS Edge安装（Edge浏览器包含WebView2）
      final edgeCheckResult = await Process.run(
        'powershell',
        [
          '-Command',
          r"Get-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Edge\BLBeacon' -Name 'version' -ErrorAction SilentlyContinue | Select-Object -ExpandProperty version"
        ],
        runInShell: true,
      );

      if (edgeCheckResult.exitCode == 0 &&
          edgeCheckResult.stdout.toString().trim().isNotEmpty) {
        final edgeVersion = edgeCheckResult.stdout.toString().trim();
        debugPrint('⚠️ [WebView2检查] 找到Edge浏览器，可能包含WebView2: $edgeVersion');
        // Edge浏览器通常包含WebView2，但不能确定
        return {
          'installed': false, // 不确定，返回false
          'edgeVersion': edgeVersion,
          'method': 'edge_check',
          'note': AppText.ui('Edge浏览器已安装，但WebView2运行时可能未单独安装'),
        };
      }

      debugPrint('❌ [WebView2检查] 未找到WebView2运行时安装');
      return {
        'installed': false,
        'version': null,
        'method': 'none',
      };
    } catch (e, stackTrace) {
      debugPrint('❌ [WebView2检查] 检查过程中出错: $e');
      debugPrint('堆栈跟踪: $stackTrace');
      return {
        'installed': false,
        'version': null,
        'method': 'error',
        'error': e.toString(),
      };
    }
  }

  void _initWebView() async {
    final generation = ++_initGeneration;
    try {
      // Windows：与 INAV 一致使用 webview_windows（WebView2），避免 webview_flutter 初始化失败
      if (_isWindows) {
        final ver = await wvw.WebviewController.getWebViewVersion();
        if (!mounted || generation != _initGeneration) return;
        if (ver == null) {
          if (mounted) {
            setState(() {
              _hasError = true;
              _errorMessage =
                  AppText.ui('WebView2 未安装或不可用，请安装 Microsoft Edge WebView2 运行时');
            });
          }
          return;
        }
        final c = wvw.WebviewController();
        await c.initialize();
        if (!mounted || generation != _initGeneration) {
          c.dispose();
          return;
        }
        _winMsgSub = c.webMessage.listen((event) {
          final String data = event is String
              ? event
              : (event is Map
                  ? (event['data'] ?? event.toString())
                  : event.toString());
          _handleMessageFromPage(data);
        }, onError: (_) {});
        // 在文档创建时注入：页面 load 后发送 pageLoaded，用于验证 WebView2 消息通道是否接通
        try {
          await c.addScriptToExecuteOnDocumentCreated('''
(function(){
  function send(){
    try{
      if(window.chrome&&window.chrome.webview&&typeof window.chrome.webview.postMessage==="function"){
        window.chrome.webview.postMessage(JSON.stringify({type:"pageLoaded",source:"injected"}));
      }
    }catch(e){}
  }
  if(document.readyState==="complete") send();
  else window.addEventListener("load",send);
})();
''');
        } catch (e) {
          debugPrint('⚠️ [FlightLog3DViewer] 注入 pageLoaded 脚本失败: $e');
        }
        // 监听加载错误，便于排查空白问题
        c.onLoadError.listen((err) {
          debugPrint('❌ [FlightLog3DViewer] 页面加载错误: $err');
        });
        final base = await LocalAssetHttpServer.ensureStarted();
        if (!mounted || generation != _initGeneration) {
          c.dispose();
          return;
        }
        _assetServerBase = base;
        final url = base.resolve('assets/flight_log_3d/index.html').toString();
        debugPrint('🔄 [FlightLog3DViewer] 正在加载 3D 页面: $url');
        await c.loadUrl(url);
        if (!mounted || generation != _initGeneration) {
          c.dispose();
          return;
        }
        setState(() => _winController = c);
        _pageLoadTimeoutTimer?.cancel();
        _pageLoadTimeoutTimer = null;
        _initTimeoutTimer?.cancel();
        _initTimeoutTimer = Timer(const Duration(seconds: 3), () {
          if (mounted && !_isWebViewReady) {
            setState(() {
              _isWebViewReady = true;
              _hasError = false;
            });
            _initTimeoutTimer?.cancel();
            // Windows：页面脚本/Three.js 可能尚未就绪，延长首次发送并增加重试，避免 3D 区域空白
            final delayMs = _isWindows ? 2000 : 1000;
            Future.delayed(Duration(milliseconds: delayMs), () {
              if (mounted) {
                _sendFullTrajectory();
                _setAircraftModelIfNeeded();
                if (widget.replayService.currentEntry != null)
                  _updateAircraft(widget.replayService.currentEntry!);
                if (_isWindows) _scheduleTrajectoryRetries();
              }
            });
          }
        });
        return;
      }

      // Android/iOS：webview_flutter
      if (WebViewPlatform.instance == null) {
        debugPrint(
            '⚠️ [FlightLog3DViewer] WebView平台实现未初始化，延迟重试... (重试次数: $_initRetryCount)');
        // 延迟重试（最多重试8次，每次等待时间递增，给更多时间初始化）
        if (_initRetryCount < 8) {
          _initRetryCount++;
          // 递增等待时间：第1次1秒，第2次1.5秒，第3次2秒...最多3秒
          final delayMs =
              (1000 + (_initRetryCount - 1) * 500).clamp(1000, 3000);
          debugPrint(
              '⏳ [FlightLog3DViewer] 将在 ${delayMs}ms 后重试 (第 $_initRetryCount 次)');
          Future.delayed(Duration(milliseconds: delayMs), () {
            if (mounted) {
              _initWebView();
            }
          });
        } else {
          _initRetryCount = 0;
          if (mounted) {
            // 异步检查WebView2状态并设置错误信息
            if (Platform.isWindows) {
              _checkWebView2Installation().then((checkResult) {
                if (mounted) {
                  setState(() {
                    _hasError = true;
                    if (checkResult['installed']) {
                      final version = checkResult['version'] ?? AppText.ui('未知');
                      _errorMessage =
                          '${AppText.ui('WebView2已安装(版本: ')}${version}${AppText.ui(') 但Flutter WebView插件初始化失败\n\n')}' +
                          AppText.ui('这通常表示 webview_flutter_windows 插件未正确注册。\n\n') +
                          AppText.ui('解决方案：\n') +
                          AppText.ui('1. 关闭Apply所有窗口\n') +
                          AppText.ui('2. 运行: flutter pub get\n') +
                          AppText.ui('3. 运行: flutter build windows --release\n') +
                          AppText.ui('4. 重新启动Apply');
                    } else {
                      _errorMessage = AppText.ui('WebView2运行时未安装\n\n') +
                          AppText.ui('请点击下方按钮下载并安装WebView2运行时\n') +
                          AppText.ui('安装完成后请完全重启Apply');
                    }
                  });
                }
              });
            } else {
              setState(() {
                _hasError = true;
                _errorMessage = AppText.ui('WebView初始化失败，请重启Apply');
              });
            }
          }
        }
        return;
      }

      _initRetryCount = 0;
      if (_webViewController != null) {
        debugPrint('🔄 [FlightLog3DViewer] 清理旧的WebView控制器');
        _webViewController = null;
      }

      // 全平台统一通过本地 HTTP 加载（与 INAV 3D 一致），确保 ../inav/setup_3d/js/、../inav/models/ 等相对路径在手机端也能正确加载
      final base = await LocalAssetHttpServer.ensureStarted();
      if (!mounted || generation != _initGeneration) return;
      _assetServerBase = base;
      final url = base.resolve('assets/flight_log_3d/index.html').toString();
      debugPrint('🔄 [FlightLog3DViewer] 通过 HTTP 加载 3D 页面: $url');

      debugPrint('🔄 [FlightLog3DViewer] 创建新的WebView控制器...');
      _webViewController = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted);
      applyWebViewBackgroundColor(
        _webViewController!,
        const Color(0xFF1a1a2e),
      );
      _webViewController!
        ..enableZoom(false)
        ..setNavigationDelegate(
          NavigationDelegate(
            onPageFinished: (String finishedUrl) {
              debugPrint('📄 [FlightLog3DViewer] 页面加载完成: $url');

              // 取消页面加载超时计时器
              _pageLoadTimeoutTimer?.cancel();
              _pageLoadTimeoutTimer = null;

              // 重置错误重试计数（页面加载成功）
              _errorRetryCount = 0;

              // 页面加载完成后，注入一个检查脚本，确保FlutterChannel可用
              _webViewController?.runJavaScript('''
                console.log('📄 页面加载完成，检查FlutterChannel可用性...');
                console.log('FlutterChannel类型:', typeof FlutterChannel);
                console.log('window.FlutterChannel类型:', typeof window.FlutterChannel);
                if (typeof FlutterChannel !== 'undefined') {
                  console.log('✅ FlutterChannel已可用');
                } else {
                  console.warn('⚠️ FlutterChannel未定义');
                }
              ''');

              // 设置两个超时：
              // 1. 3秒后如果还没收到通知，直接显示WebView（快速响应）
              // 2. 8秒后再次检查，确保显示
              _initTimeoutTimer?.cancel();

              // 第一个超时：3秒后直接显示（快速响应）
              _initTimeoutTimer = Timer(const Duration(seconds: 3), () {
                if (mounted && !_isWebViewReady) {
                  debugPrint(
                      '⏰ [FlightLog3DViewer] 3秒内未收到场景就绪消息，直接显示WebView（快速响应）');
                  setState(() {
                    _isWebViewReady = true; // 直接显示，不等待通知
                    _hasError = false;
                  });
                  _initTimeoutTimer?.cancel();
                  _initTimeoutTimer = null;
                  // 延迟发送初始数据，给Three.js一些时间加载
                  // 延迟发送完整轨迹和初始数据，给Three.js一些时间加载
                  Future.delayed(const Duration(milliseconds: 1000), () {
                    if (mounted) {
                      _sendFullTrajectory();
                      _setAircraftModelIfNeeded();
                      if (widget.replayService.currentEntry != null) {
                        _updateAircraft(widget.replayService.currentEntry!);
                      }
                    }
                  });
                }
              });
            },
            onWebResourceError: (WebResourceError error) {
              debugPrint(
                  '❌ [FlightLog3DViewer] WebView资源加载错误: ${error.description}');
              debugPrint('❌ [FlightLog3DViewer] 错误代码: ${error.errorCode}');
              debugPrint('❌ [FlightLog3DViewer] 错误类型: ${error.errorType}');
              debugPrint('❌ [FlightLog3DViewer] 失败URL: ${error.url}');

              // 记录错误类型
              _lastErrorType = error.errorType;

              // 检查是否是网络连接重置错误，且重试次数未超过限制
              final isConnectionError =
                  error.description.contains('ERR_CONNECTION_RESET') ||
                      error.description.contains('ERR_CONNECTION_REFUSED') ||
                      error.description.contains('ERR_CONNECTION_TIMED_OUT') ||
                      error.errorType == WebResourceErrorType.connect ||
                      error.errorType == WebResourceErrorType.timeout ||
                      error.errorType == WebResourceErrorType.hostLookup;

              // 对于某些错误类型，不进行重试（如文件未找到）
              final isNonRetryableError =
                  error.errorType == WebResourceErrorType.fileNotFound ||
                      error.errorType == WebResourceErrorType.badUrl ||
                      error.errorType == WebResourceErrorType.unsupportedScheme;

              if (isNonRetryableError) {
                // 不可重试的错误，立即显示
                if (mounted) {
                  setState(() {
                    _hasError = true;
                    _errorMessage = '${AppText.ui('资源加载失败: ')}${error.description}';
                  });
                }
                return;
              }

              if (isConnectionError && _errorRetryCount < 3) {
                // 自动重试（延迟递增：1秒、2秒、3秒）
                _errorRetryCount++;
                final retryDelay = Duration(seconds: _errorRetryCount);
                debugPrint(
                    '🔄 [FlightLog3DViewer] 检测到连接错误，将在 ${retryDelay.inSeconds} 秒后自动重试 (第 $_errorRetryCount 次/共3次)');

                // 不立即设置错误状态，等待重试
                Future.delayed(retryDelay, () {
                  if (mounted) {
                    debugPrint('🔄 [FlightLog3DViewer] 开始自动重试...');
                    // 重置错误状态后再重试
                    setState(() {
                      _hasError = false;
                      _errorMessage = null;
                      _isWebViewReady = false;
                    });
                    _initWebView();
                  }
                });
                return; // 不立即显示错误，等待重试
              }

              if (mounted) {
                setState(() {
                  _hasError = true;

                  // 根据错误类型提供更具体的错误消息
                  String errorDetail = error.description;
                  String suggestion = '';

                  if (error.description.contains('ERR_CONNECTION_RESET')) {
                    errorDetail = AppText.ui('网络连接被重置 (ERR_CONNECTION_RESET)');
                    suggestion = AppText.ui('可能原因：\n') +
                        AppText.ui('1. 网络连接不稳定\n') +
                        AppText.ui('2. 服务器连接被中断\n') +
                        AppText.ui('3. 防火墙或代理设置问题\n\n') +
                        AppText.ui('建议：\n') +
                        AppText.ui('1. 检查网络连接\n') +
                        AppText.ui('2. 点击"Retry"按钮重新加载\n') +
                        AppText.ui('3. 如果问题持续，尝试Switch to map视图');
                  } else if (error.description.contains('ERR_FILE_NOT_FOUND') ||
                      error.errorType == WebResourceErrorType.fileNotFound) {
                    errorDetail = AppText.ui('文件未找到 (ERR_FILE_NOT_FOUND)');
                    suggestion = AppText.ui('可能原因：\n') +
                        AppText.ui('1. 3D视图资源文件缺失\n') +
                        AppText.ui('2. Apply资源未正确打包\n\n') +
                        AppText.ui('建议：\n') +
                        AppText.ui('1. 重新构建Apply\n') +
                        AppText.ui('2. 检查 assets/flight_log_3d/ 目录是否存在');
                  } else if (error.description
                      .contains('ERR_CONNECTION_REFUSED')) {
                    errorDetail = AppText.ui('连接被拒绝 (ERR_CONNECTION_REFUSED)');
                    suggestion = AppText.ui('可能原因：\n') +
                        AppText.ui('1. CDN服务器无法访问\n') +
                        AppText.ui('2. 网络防火墙阻止连接\n\n') +
                        AppText.ui('建议：\n') +
                        AppText.ui('1. 检查网络连接\n') +
                        AppText.ui('2. 尝试使用VPN或更换网络');
                  } else if (error.description
                      .contains('ERR_CONNECTION_TIMED_OUT')) {
                    errorDetail = AppText.ui('连接超时 (ERR_CONNECTION_TIMED_OUT)');
                    suggestion = AppText.ui('可能原因：\n') +
                        AppText.ui('1. 网络速度过慢\n') +
                        AppText.ui('2. 服务器响应超时\n\n') +
                        AppText.ui('建议：\n') +
                        AppText.ui('1. 检查网络连接速度\n') +
                        AppText.ui('2. 点击"Retry"按钮重新加载');
                  }

                  // Windows平台特殊提示
                  if (Platform.isWindows) {
                    _errorMessage = AppText.ui('Windows平台WebView加载失败\n\n') +
                        '${AppText.ui('错误类型: ')}${errorDetail}${'\n\n'}' +
                        '$suggestion\n\n' +
                        AppText.ui('其他可能原因：\n') +
                        AppText.ui('1. 未安装Microsoft Edge WebView2运行时\n') +
                        AppText.ui('2. WebView插件未正确初始化\n') +
                        AppText.ui('3. 系统不支持WebView2');
                  } else {
                    _errorMessage = '$errorDetail\n\n$suggestion';
                  }
                });
              }
            },
          ),
        )
        ..addJavaScriptChannel(
          'FlutterChannel',
          onMessageReceived: (JavaScriptMessage message) =>
              _handleMessageFromPage(message.message),
        );
      _webViewController!.loadRequest(Uri.parse(url));

      debugPrint('✅ [FlightLog3DViewer] WebView控制器创建成功');

      // 设置页面加载超时（15秒）
      _pageLoadTimeoutTimer?.cancel();
      _pageLoadTimeoutTimer = Timer(const Duration(seconds: 15), () {
        if (mounted &&
            !_isWebViewReady &&
            !_hasError &&
            _webViewController != null) {
          debugPrint('⏰ [FlightLog3DViewer] 页面加载超时（15秒）');
          setState(() {
            _hasError = true;
            _errorMessage = AppText.ui('页面加载超时\n\n') +
                AppText.ui('可能原因：\n') +
                AppText.ui('1. 网络连接缓慢\n') +
                AppText.ui('2. 资源文件加载失败\n') +
                AppText.ui('3. WebView初始化问题\n\n') +
                AppText.ui('建议：\n') +
                AppText.ui('1. 检查网络连接\n') +
                AppText.ui('2. 点击"Retry"按钮重新加载\n') +
                AppText.ui('3. 如果问题持续，尝试Switch to map视图');
          });
        }
      });

      if (mounted) {
        setState(() {
          // 确保状态更新，触发build方法重新渲染
          _hasError = false; // 重置错误状态，因为WebView已创建
        });
        debugPrint('✅ [FlightLog3DViewer] 状态已更新，WebView控制器已创建');
      }
    } catch (e, stackTrace) {
      debugPrint('❌ [FlightLog3DViewer] 初始化WebView失败: $e');
      debugPrint('堆栈跟踪: $stackTrace');
      if (mounted) {
        setState(() {
          _hasError = true;
          // Windows平台特殊提示
          if (Platform.isWindows) {
            _errorMessage = AppText.ui('Windows平台WebView初始化失败\n') +
                AppText.ui('可能原因：\n') +
                AppText.ui('1. 未安装Microsoft Edge WebView2运行时\n') +
                AppText.ui('   请访问: https://developer.microsoft.com/microsoft-edge/webview2/\n') +
                AppText.ui('2. webview_flutter_windows插件未正确安装\n') +
                AppText.ui('3. 系统不支持WebView2\n') +
                '${AppText.ui('错误详情: ')}${e}';
          } else {
            _errorMessage = e.toString();
          }
        });
      }
    }
  }

  /// Windows 下在首次发送轨迹后安排 2 次重试，避免页面 setTrajectory 尚未就绪导致空白
  void _scheduleTrajectoryRetries() {
    _trajectoryRetry1?.cancel();
    _trajectoryRetry2?.cancel();
    _trajectoryRetry1 = Timer(const Duration(seconds: 2), () {
      if (mounted && _controllerAvailable) {
        debugPrint('🔄 [FlightLog3DViewer] 重试发送轨迹 (1/2)');
        _sendFullTrajectory();
      }
    });
    _trajectoryRetry2 = Timer(const Duration(seconds: 4), () {
      if (mounted && _controllerAvailable) {
        debugPrint('🔄 [FlightLog3DViewer] 重试发送轨迹 (2/2)');
        _sendFullTrajectory();
      }
    });
  }

  void _startTerrainImageryLoadingTimeout() {
    _terrainImageryLoadingTimeout?.cancel();
    _terrainImageryLoadingTimeout =
        Timer(_terrainImageryLoadingTimeoutDuration, () {
      if (mounted && _terrainImageryLoading) {
        _terrainImageryLoadingTimeout = null;
        setState(() => _terrainImageryLoading = false);
        debugPrint('⏰ [FlightLog3DViewer] 贴图加载超时，已清除“正在加载贴图”状态');
      }
    });
  }

  @override
  void dispose() {
    _initGeneration++;
    _entrySubscription?.cancel();
    _terrainImageryLoadingTimeout?.cancel();
    _terrainImageryLoadingTimeout = null;
    _initTimeoutTimer?.cancel();
    _pageLoadTimeoutTimer?.cancel();
    _trajectoryRetry1?.cancel();
    _trajectoryRetry2?.cancel();
    _winMsgSub?.cancel();
    _winMsgSub = null;
    // 延后释放：本帧 `wvw.Webview` element 尚未 unmount，见工具函数注释。
    final win = _winController;
    _winController = null;
    disposeWinWebviewDeferred(win);
    super.dispose();
  }

  /// 重试加载WebView
  void _retryLoad() {
    _initGeneration++;
    debugPrint('🔄 [FlightLog3DViewer] 用户触发重试');
    _winMsgSub?.cancel();
    _winMsgSub = null;
    // 重建前必须等旧 `Webview` element 先 detach 再释放原生控制器，
    // 否则窗口消息会打到已释放的宿主（flutter_windows.dll +0x391c6）。
    final win = _winController;
    _winController = null;
    disposeWinWebviewDeferred(win);
    _webViewController = null;
    setState(() {
      _hasError = false;
      _errorMessage = null;
      _isWebViewReady = false;
      _errorRetryCount = 0;
      _initRetryCount = 0;
    });
    _initWebView();
  }

  void _handleMessageFromPage(String data) {
    try {
      debugPrint('📨 [FlightLog3DViewer] 收到WebView消息: $data');
      try {
        final jsonData = jsonDecode(data);
        if (jsonData is Map && jsonData['type'] == 'pageLoaded') {
          debugPrint('✅ [FlightLog3DViewer] 页面已加载，WebView 通信正常');
          if (mounted && _isWindows && !_isWebViewReady) {
            setState(() {
              _isWebViewReady = true;
              _hasError = false;
            });
            _initTimeoutTimer?.cancel();
            _initTimeoutTimer = null;
            // 延迟 3.5 秒再发轨迹，给 Three.js/CDN 和 initScene 更多时间
            final delayMs = 3500;
            Future.delayed(Duration(milliseconds: delayMs), () {
              if (mounted && _controllerAvailable) {
                _sendFullTrajectory();
                _setAircraftModelIfNeeded();
                if (widget.replayService.currentEntry != null)
                  _updateAircraft(widget.replayService.currentEntry!);
                _scheduleTrajectoryRetries();
              }
            });
          }
          return;
        }
        if (jsonData is Map && jsonData['type'] == 'setTrajectoryOk') {
          debugPrint('✅ [FlightLog3DViewer] 页面已成功Apply轨迹');
          return;
        }
        if (jsonData is Map && jsonData['type'] == 'setTrajectoryErr') {
          debugPrint(
              '❌ [FlightLog3DViewer] 页面 setTrajectory 报错: ${jsonData['message']}');
          return;
        }
        if (jsonData is Map && jsonData['type'] == 'setTrajectoryNotDefined') {
          debugPrint(
              '⚠️ [FlightLog3DViewer] 页面尚未定义 setTrajectory（Three.js 可能仍在加载），将依赖重试');
          return;
        }
        if (jsonData is Map && jsonData['type'] == 'trajectoryDeferred') {
          final count = jsonData['count'];
          debugPrint('📦 [FlightLog3DViewer] 页面已缓冲轨迹 ($count 点)，场景就绪后将自动显示');
          _trajectoryRetry1?.cancel();
          _trajectoryRetry2?.cancel();
          return;
        }
        if (jsonData is Map && jsonData['type'] == 'terrainLoading') {
          final status = jsonData['status'] as String?;
          final source = jsonData['source'] as String?;
          if (status == 'started')
            debugPrint('🗺️ [FlightLog3DViewer] 地形加载开始 (来源: $source)');
          else if (status == 'completed')
            debugPrint('✅ [FlightLog3DViewer] 地形加载完成 (来源: $source)');
          else if (status == 'fallback')
            debugPrint('⚠️ [FlightLog3DViewer] 地形加载回退到API');
          else if (status == 'failed')
            debugPrint('❌ [FlightLog3DViewer] 地形加载失败');
          return;
        }
        if (jsonData is Map && jsonData['type'] == 'imageryApplied') {
          _terrainImageryLoadingTimeout?.cancel();
          _terrainImageryLoadingTimeout = null;
          if (mounted && _terrainImageryLoading)
            setState(() => _terrainImageryLoading = false);
          return;
        }
        // 与主界面 3D 一致：贴图固定 zoom 18，只加载一次，不随 cameraRadius 更新
        if (jsonData is Map && jsonData['type'] == 'cameraRadius') {
          return;
        }
      } catch (_) {}
      try {
        final jsonData = jsonDecode(data);
        if (jsonData is Map && jsonData['type'] == 'sceneReady') {
          if (mounted) {
            setState(() {
              _isWebViewReady = true;
              _hasError = false;
            });
            _initTimeoutTimer?.cancel();
            _initTimeoutTimer = null;
            _trajectoryRetry1?.cancel();
            _trajectoryRetry2?.cancel();
            // Windows 上稍长延迟，确保页面 setTrajectory 已挂载再发轨迹，避免 3D 空白
            final delayMs = _isWindows ? 800 : 500;
            Future.delayed(Duration(milliseconds: delayMs), () {
              if (mounted) {
                _sendFullTrajectory();
                _setAircraftModelIfNeeded();
                if (widget.replayService.currentEntry != null)
                  _updateAircraft(widget.replayService.currentEntry!);
              }
            });
          }
          return;
        }
      } catch (_) {}
      if (data.contains('sceneReady') || data.contains('"type":"sceneReady"')) {
        if (mounted) {
          setState(() {
            _isWebViewReady = true;
            _hasError = false;
          });
          _initTimeoutTimer?.cancel();
          _initTimeoutTimer = null;
          _trajectoryRetry1?.cancel();
          _trajectoryRetry2?.cancel();
          final delayMs = _isWindows ? 800 : 500;
          Future.delayed(Duration(milliseconds: delayMs), () {
            if (mounted) {
              _sendFullTrajectory();
              _setAircraftModelIfNeeded();
              if (widget.replayService.currentEntry != null)
                _updateAircraft(widget.replayService.currentEntry!);
            }
          });
        }
      }
    } catch (e) {
      debugPrint('⚠️ [FlightLog3DViewer] 解析WebView消息失败: $e');
    }
  }

  void _runJs(String js) {
    if (_isWindows) {
      _winController?.executeScript(js);
    } else {
      _webViewController?.runJavaScript(js);
    }
  }

  /// 发送完整飞行轨迹到WebView
  void _sendFullTrajectory() async {
    if (!_isWebViewReady || !_controllerAvailable) return;

    try {
      final entries = widget.replayService.entries;
      if (entries.isEmpty) return;

      // 提取有效GPS点的轨迹数据
      final trajectoryData = <Map<String, dynamic>>[];
      double? firstLat;
      double? firstLon;
      double? minLat, maxLat, minLon, maxLon;
      double? minTrajectoryAltitude;
      double? maxTrajectoryAltitude;

      for (final entry in entries) {
        final hasValidGps = entry.latitude != 0.0 &&
            entry.longitude != 0.0 &&
            entry.latitude >= -90 &&
            entry.latitude <= 90 &&
            entry.longitude >= -180 &&
            entry.longitude <= 180 &&
            entry.gpsFixType >= 2 &&
            entry.satellitesVisible >= 3;

        if (hasValidGps) {
          if (firstLat == null) {
            firstLat = entry.latitude;
            firstLon = entry.longitude;
            minLat = maxLat = entry.latitude;
            minLon = maxLon = entry.longitude;
            minTrajectoryAltitude =
                maxTrajectoryAltitude = entry.relativeAltitude;
          } else {
            minLat = minLat! < entry.latitude ? minLat : entry.latitude;
            maxLat = maxLat! > entry.latitude ? maxLat : entry.latitude;
            minLon = minLon! < entry.longitude ? minLon : entry.longitude;
            maxLon = maxLon! > entry.longitude ? maxLon : entry.longitude;
            final alt = entry.relativeAltitude;
            minTrajectoryAltitude =
                minTrajectoryAltitude! < alt ? minTrajectoryAltitude : alt;
            maxTrajectoryAltitude =
                maxTrajectoryAltitude! > alt ? maxTrajectoryAltitude : alt;
          }

          trajectoryData.add({
            'position': [
              entry.longitude,
              entry.latitude,
              entry.relativeAltitude
            ],
            'timestamp': entry.timestamp,
          });
        }
      }

      if (trajectoryData.isNotEmpty && firstLat != null && firstLon != null) {
        // 地形/影像范围在轨迹边界基础上扩大约 5 倍，与 2D 相比可见更大区域；再限制最大跨度避免 zoom 18 瓦片过多
        double expMinLat = minLat ?? 0,
            expMaxLat = maxLat ?? 0,
            expMinLon = minLon ?? 0,
            expMaxLon = maxLon ?? 0;
        if (minLat != null &&
            maxLat != null &&
            minLon != null &&
            maxLon != null) {
          final expanded =
              _expandBounds(minLat!, maxLat!, minLon!, maxLon!, 5.0);
          expMinLat = expanded.$1;
          expMaxLat = expanded.$2;
          expMinLon = expanded.$3;
          expMaxLon = expanded.$4;
          final capped = _capBounds(expMinLat, expMaxLat, expMinLon, expMaxLon);
          expMinLat = capped.$1;
          expMaxLat = capped.$2;
          expMinLon = capped.$3;
          expMaxLon = capped.$4;
        }
        // 查找覆盖该区域（含扩展）的本地DEM数据
        List<String> demFilePaths = [];
        if (minLat != null &&
            maxLat != null &&
            minLon != null &&
            maxLon != null) {
          try {
            final cacheService = DemCacheService();
            await cacheService.init();
            final bounds = DemBounds(
              minLat: expMinLat,
              maxLat: expMaxLat,
              minLon: expMinLon,
              maxLon: expMaxLon,
            );
            demFilePaths = await cacheService.getCachedDemPaths(bounds);

            // 验证文件存在性并转换为WebView可访问的URL
            final validDemFilePaths = <String>[];
            for (final filePath in demFilePaths) {
              try {
                // 检查文件是否存在
                final file = File(filePath);
                if (await file.exists()) {
                  final fileSize = await file.length();
                  if (fileSize > 0) {
                    // 转换为WebView可访问的URL
                    String webViewUrl;
                    if (filePath.startsWith('file://') ||
                        filePath.startsWith('content://') ||
                        filePath.startsWith('http://') ||
                        filePath.startsWith('https://')) {
                      webViewUrl = filePath;
                    } else {
                      // 对于Android，使用file://格式
                      // 对于其他平台，使用file://格式
                      if (Platform.isAndroid) {
                        // Android上，路径必须是绝对路径
                        if (filePath.startsWith('/')) {
                          webViewUrl = 'file://$filePath';
                        } else {
                          debugPrint(
                              '⚠️ [FlightLog3DViewer] DEM文件路径不是绝对路径: $filePath');
                          continue; // 跳过无效路径
                        }
                      } else {
                        // Windows/iOS使用file://格式
                        if (filePath.startsWith('/')) {
                          webViewUrl = 'file://$filePath';
                        } else {
                          // Windows路径（如 C:\path\to\file.tif）
                          webViewUrl = 'file:///$filePath';
                        }
                      }
                    }
                    validDemFilePaths.add(webViewUrl);
                    debugPrint(
                        '✅ [FlightLog3DViewer] DEM文件验证通过: $filePath (${(fileSize / 1024 / 1024).toStringAsFixed(2)} MB)');
                  } else {
                    debugPrint('⚠️ [FlightLog3DViewer] DEM文件为空，跳过: $filePath');
                  }
                } else {
                  debugPrint('⚠️ [FlightLog3DViewer] DEM文件不存在，跳过: $filePath');
                }
              } catch (e) {
                debugPrint('⚠️ [FlightLog3DViewer] 验证DEM文件时出错 ($filePath): $e');
              }
            }

            demFilePaths = validDemFilePaths;

            if (demFilePaths.isNotEmpty) {
              debugPrint(
                  '✅ [FlightLog3DViewer] 找到 ${demFilePaths.length} 个有效的本地DEM文件');
            } else {
              debugPrint('ℹ️ [FlightLog3DViewer] 未找到有效的本地DEM文件，将使用API获取地形数据');
            }
          } catch (e) {
            debugPrint('⚠️ [FlightLog3DViewer] 查找本地DEM数据失败: $e');
          }
        }

        // 构建JavaScript代码
        final demPathsJson = jsonEncode(demFilePaths);
        final boundsJson = jsonEncode({
          'minLat': minLat,
          'maxLat': maxLat,
          'minLon': minLon,
          'maxLon': maxLon,
        });
        final jsCode = '''
          if (typeof window.setTrajectory === 'function') {
            window.demFilePaths = $demPathsJson;
            window.trajectoryBounds = $boundsJson;
            console.log('🗺️ [3D回放] DEM文件路径:', window.demFilePaths);
            console.log('🗺️ [3D回放] 轨迹边界:', window.trajectoryBounds);
            window.setTrajectory({
              initialPosition: [$firstLon, $firstLat],
              trajectory: ${jsonEncode(trajectoryData)},
              demFilePaths: $demPathsJson,
              bounds: $boundsJson
            });
          } else {
            console.error('❌ [3D回放] setTrajectory函数不可用');
            try {
              var m = JSON.stringify({type:'setTrajectoryNotDefined'});
              if (window.chrome&&window.chrome.webview&&window.chrome.webview.postMessage) window.chrome.webview.postMessage(m);
            } catch(e) {}
          }
        ''';

        _runJs(jsCode);
        debugPrint(
            '✅ [FlightLog3DViewer] 已发送完整轨迹: ${trajectoryData.length} 个点');
        if (minLat != null &&
            maxLat != null &&
            minLon != null &&
            maxLon != null) {
          _sendTerrainForBounds(
            firstLon: firstLon!,
            firstLat: firstLat!,
            minLat: expMinLat,
            maxLat: expMaxLat,
            minLon: expMinLon,
            maxLon: expMaxLon,
            trajectoryMinAltitude: minTrajectoryAltitude ?? 0,
          );
        }
        if (demFilePaths.isEmpty &&
            minLat != null &&
            maxLat != null &&
            minLon != null &&
            maxLon != null) {
          if (_terrainAutoDownloadEnabled) {
            debugPrint('ℹ️ [FlightLog3DViewer] 无缓存地形，弹出下载确认框');
            _showTerrainDownloadConfirm(
              firstLon: firstLon!,
              firstLat: firstLat!,
              minLat: expMinLat,
              maxLat: expMaxLat,
              minLon: expMinLon,
              maxLon: expMaxLon,
            );
          } else {
            debugPrint('ℹ️ [FlightLog3DViewer] 无缓存地形，地形自动下载已关闭，3D 使用平面+贴图');
          }
        }
        if (minLat == null ||
            maxLat == null ||
            minLon == null ||
            maxLon == null) {
          _runJs(
              'if(typeof window.clearTerrain==="function")window.clearTerrain();');
          debugPrint('ℹ️ [FlightLog3DViewer] 无轨迹边界，清除地形');
        }
      }
    } catch (e) {
      debugPrint('❌ [FlightLog3DViewer] 发送轨迹失败: $e');
    }
  }

  /// 无缓存时先弹出确认框，用户确认后再下载
  void _showTerrainDownloadConfirm({
    required double firstLon,
    required double firstLat,
    required double minLat,
    required double maxLat,
    required double minLon,
    required double maxLon,
  }) {
    if (!mounted) return;
    final bounds = (
      firstLon: firstLon,
      firstLat: firstLat,
      minLat: minLat,
      maxLat: maxLat,
      minLon: minLon,
      maxLon: maxLon,
    );
    final screenContext = context;
    // 延迟弹窗，确保 Navigator 与 overlay 已就绪（异步回调或首帧时可能未就绪）
    Future<void> show() async {
      await Future.delayed(const Duration(milliseconds: 150));
      if (!screenContext.mounted) return;
      final confirmed = await showDialog<bool>(
        context: screenContext,
        useRootNavigator: true,
        builder: (dialogContext) => AlertDialog(
          title: Text(_tf(AppText.tr('下载地形数据', 'Download terrain data'), 'Download terrain data')),
          content: Text(
            _tf(
              AppText.ui('当前未缓存本区域地形数据。是否从服务器下载地形数据以显示 3D 地形？\n\n下载完成后将仅对当前轨迹范围生成地形，不影响其他区域。'),
              'No terrain cache for this area. Download terrain data from server to render 3D terrain?\n\nOnly the current track area will be generated.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(_tf(AppText.tr('取消', 'Cancel'), 'Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(_tf(AppText.tr('下载', 'Download'), 'Download')),
            ),
          ],
        ),
      );
      if (confirmed == true && mounted) {
        _startTerrainDownloadAndApply(
          firstLon: bounds.firstLon,
          firstLat: bounds.firstLat,
          minLat: bounds.minLat,
          maxLat: bounds.maxLat,
          minLon: bounds.minLon,
          maxLon: bounds.maxLon,
        );
      }
    }

    show();
  }

  /// 从服务器获取地形列表 → 下载 → 写入缓存 → 生成并下发地形
  Future<void> _startTerrainDownloadAndApply({
    required double firstLon,
    required double firstLat,
    required double minLat,
    required double maxLat,
    required double minLon,
    required double maxLon,
  }) async {
    if (!mounted) return;
    setState(() {
      _terrainLoading = true;
      _terrainProgress = null;
      _terrainStatusMessage = AppText.ui('正在从服务器获取地形…');
    });
    final bounds = DemBounds(
      minLat: minLat,
      maxLat: maxLat,
      minLon: minLon,
      maxLon: maxLon,
    );
    final downloadService = DemDownloadService();
    try {
      final demFiles = await downloadService.listDemFiles();
      if (!mounted) return;
      if (demFiles.isEmpty) {
        setState(() {
          _terrainLoading = false;
          _terrainProgress = null;
          _terrainStatusMessage = null;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppText.ui('当前 DEM 服务器无法解析文件列表，请在地形管理中配置本地 DEM 或联系管理员'),
            ),
            duration: Duration(seconds: 4),
          ),
        );
        return;
      }
      setState(() {
        _terrainStatusMessage = _tf(AppText.ui('正在下载地形数据…'), 'Downloading terrain data...');
        _terrainProgress = 0;
      });
      // 节流进度回调，避免频繁 setState 影响回放流畅度（最多约每 200ms 或每 2% 更新一次）
      var lastProgressPercent = 0.0;
      var lastProgressTime = DateTime.now();
      final savePath = await downloadService.downloadDemRegion(
        bounds: bounds,
        onProgress: (p) {
          if (!mounted) return;
          final percent = (p * 100).clamp(0.0, 100.0);
          final now = DateTime.now();
          final shouldUpdate = percent >= 99.99 ||
              percent - lastProgressPercent >= 2.0 ||
              now.difference(lastProgressTime).inMilliseconds >= 200;
          if (shouldUpdate) {
            lastProgressPercent = percent;
            lastProgressTime = now;
            setState(() => _terrainProgress = percent);
          }
        },
      );
      if (!mounted) return;
      final cacheService = DemCacheService();
      await cacheService.init();
      await cacheService.saveDemFile(savePath, bounds);
      if (!mounted) return;
      setState(() {
        _terrainStatusMessage = AppText.ui('正在生成 3D 地形…');
        _terrainProgress = null;
      });
      // 地形生成在后台完成，不阻塞回放；生成完再下发
      await _sendTerrainForBounds(
        firstLon: firstLon,
        firstLat: firstLat,
        minLat: minLat,
        maxLat: maxLat,
        minLon: minLon,
        maxLon: maxLon,
      );
      if (!mounted) return;
      setState(() {
        _terrainLoading = false;
        _terrainProgress = null;
        _terrainStatusMessage = null;
      });
    } catch (e) {
      debugPrint('❌ [FlightLog3DViewer] 自动下载地形失败: $e');
      if (!mounted) return;
      setState(() {
        _terrainLoading = false;
        _terrainProgress = null;
        _terrainStatusMessage = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_tf(AppText.tr('地形下载失败: $e', 'Terrain download failed: $e'), 'Terrain download failed: $e')),
          duration: const Duration(seconds: 4),
        ),
      );
    }
  }

  /// 在轨迹边界基础上按倍数扩大（中心不变），用于地形/影像显示更大范围；经纬度限制在有效范围内
  static const double _terrainMinSpanMeters = 220;

  (double, double, double, double) _expandBounds(
    double minLat,
    double maxLat,
    double minLon,
    double maxLon,
    double factor,
  ) {
    if (factor <= 1.0) return (minLat, maxLat, minLon, maxLon);
    final centerLat = (minLat + maxLat) / 2;
    final centerLon = (minLon + maxLon) / 2;
    final halfLat = (maxLat - minLat) / 2;
    final halfLon = (maxLon - minLon) / 2;
    const minHalfLat = (_terrainMinSpanMeters / 2) / 111000;
    final cosLat = math.max(_cosDeg(centerLat).abs(), 0.01);
    final minHalfLon = (_terrainMinSpanMeters / 2) / (111000 * cosLat);
    final newHalfLat = math.max(halfLat * factor, minHalfLat);
    final newHalfLon = math.max(halfLon * factor, minHalfLon);
    final expMinLat = (centerLat - newHalfLat).clamp(-90.0, 90.0);
    final expMaxLat = (centerLat + newHalfLat).clamp(-90.0, 90.0);
    final expMinLon = (centerLon - newHalfLon).clamp(-180.0, 180.0);
    final expMaxLon = (centerLon + newHalfLon).clamp(-180.0, 180.0);
    return (expMinLat, expMaxLat, expMinLon, expMaxLon);
  }

  /// 限制地形/贴图区域最大跨度，避免 zoom 18 时瓦片过多加载慢；中心不变，超出部分裁掉
  static const double _terrainMaxSpanDeg = 0.08;
  (double, double, double, double) _capBounds(
    double minLat,
    double maxLat,
    double minLon,
    double maxLon,
  ) {
    final centerLat = (minLat + maxLat) / 2;
    final centerLon = (minLon + maxLon) / 2;
    final halfSpan = _terrainMaxSpanDeg / 2;
    final halfLat = (maxLat - minLat) / 2;
    final halfLon = (maxLon - minLon) / 2;
    final cHalfLat = halfLat > halfSpan ? halfSpan : halfLat;
    final cHalfLon = halfLon > halfSpan ? halfSpan : halfLon;
    final cMinLat = (centerLat - cHalfLat).clamp(-90.0, 90.0);
    final cMaxLat = (centerLat + cHalfLat).clamp(-90.0, 90.0);
    final cMinLon = (centerLon - cHalfLon).clamp(-180.0, 180.0);
    final cMaxLon = (centerLon + cHalfLon).clamp(-180.0, 180.0);
    return (cMinLat, cMaxLat, cMinLon, cMaxLon);
  }

  static double _cosDeg(double deg) => math.cos(deg * math.pi / 180);

  /// 按轨迹边界从缓存 DEM 生成地形并下发 setTerrain（仅加载日志用到的范围）
  /// [trajectoryMinAltitude] 轨迹最低相对高度，地形最低点与此对齐，和地平面一致
  Future<void> _sendTerrainForBounds({
    required double firstLon,
    required double firstLat,
    required double minLat,
    required double maxLat,
    required double minLon,
    required double maxLon,
    double trajectoryMinAltitude = 0,
  }) async {
    if (!_controllerAvailable) return;
    try {
      final region = await TerrainProcessor().loadTerrainFromDem(
        minLat: minLat,
        maxLat: maxLat,
        minLon: minLon,
        maxLon: maxLon,
        resolution: 64,
      );
      if (!mounted) return;
      // 3D 固定使用天地图影像图，不随地图设置切换
      const MapSourceType mapSource = MapSourceType.tianditu;
      _lastTerrainMinLat = minLat;
      _lastTerrainMaxLat = maxLat;
      _lastTerrainMinLon = minLon;
      _lastTerrainMaxLon = maxLon;
      _lastTerrainUseGcj02 = false;
      _lastTerrainGcj02MinLat = null;
      _lastTerrainGcj02MaxLat = null;
      _lastTerrainGcj02MinLon = null;
      _lastTerrainGcj02MaxLon = null;
      _lastTerrainMapSource = mapSource;
      _lastTerrainImageryZoom = widget.terrainImageryZoom.clamp(15, 18);
      final int zoomLevel = _lastTerrainImageryZoom;
      if (region == null) {
        if (mounted) {
          setState(() => _terrainImageryLoading = true);
          _startTerrainImageryLoadingTimeout();
        }
        _sendTerrainImagery(
          minLat: minLat,
          maxLat: maxLat,
          minLon: minLon,
          maxLon: maxLon,
          zoom: zoomLevel,
          useGcj02: false,
          mapSource: mapSource,
        );
        debugPrint('✅ [FlightLog3DViewer] 无地形数据，已下发仅贴图配置（天地图 zoom=$zoomLevel）');
        return;
      }
      final grid = region.elevationGrid;
      if (grid.isEmpty || grid.first.isEmpty) {
        if (mounted) {
          setState(() => _terrainImageryLoading = true);
          _startTerrainImageryLoadingTimeout();
        }
        _sendTerrainImagery(
          minLat: minLat,
          maxLat: maxLat,
          minLon: minLon,
          maxLon: maxLon,
          zoom: zoomLevel,
          useGcj02: false,
          mapSource: mapSource,
        );
        debugPrint(
            '✅ [FlightLog3DViewer] 地形网格为空，已下发仅贴图配置（天地图 zoom=$zoomLevel）');
        return;
      }
      final heights = <double>[];
      for (final row in grid) {
        heights.addAll(row);
      }
      final minTerrainElevation = heights.reduce((a, b) => a < b ? a : b);
      final maxTerrainElevation = heights.reduce((a, b) => a > b ? a : b);
      final terrainRange = maxTerrainElevation - minTerrainElevation;
      // 水平跨度近似（米）：1 度约 111km，经度按纬度修正
      final midLat = (minLat + maxLat) / 2;
      final latSpanM = (maxLat - minLat) * 111000; // m
      final lonSpanM = (maxLon - minLon) * 111000 * _cosDeg(midLat);
      final horizontalSpanM = latSpanM > lonSpanM ? latSpanM : lonSpanM;
      double verticalExaggeration = 2.5;
      if (horizontalSpanM > 0 && terrainRange < horizontalSpanM * 0.02) {
        // 相对高差过小（<2% 水平跨度）时自适应加大垂直夸张，使视觉起伏约达 2%～3%
        final targetRatio = 0.025;
        final adaptive = (horizontalSpanM * targetRatio) /
            (terrainRange > 0 ? terrainRange : 1);
        verticalExaggeration = adaptive.clamp(2.5, 12.0);
        debugPrint(
            '   📐 地形相对平坦(高差 ${terrainRange.toStringAsFixed(1)}m / 跨度 ${(horizontalSpanM / 1000).toStringAsFixed(2)}km)，自适应垂直夸张: ${verticalExaggeration.toStringAsFixed(1)}x');
      }
      debugPrint(
          '   📐 地形高程: min=${minTerrainElevation.toStringAsFixed(1)}m, max=${maxTerrainElevation.toStringAsFixed(1)}m, 高差=${terrainRange.toStringAsFixed(1)}m');
      final referenceElevation = region.getElevation(firstLat, firstLon);
      final payload = <String, dynamic>{
        'initialPosition': [firstLon, firstLat],
        'minLat': region.minLat,
        'maxLat': region.maxLat,
        'minLon': region.minLon,
        'maxLon': region.maxLon,
        'resolutionX': region.resolutionX,
        'resolutionY': region.resolutionY,
        'heights': heights,
        'minTerrainElevation': minTerrainElevation,
        'referenceElevation': referenceElevation,
        'trajectoryMinAltitude': trajectoryMinAltitude,
        'verticalExaggeration': verticalExaggeration,
      };
      // 3D 固定天地图，仅下发用户选择的贴图层级（15/17/18）
      if (mounted) {
        setState(() => _terrainImageryLoading = true);
        _startTerrainImageryLoadingTimeout();
      }
      _sendTerrainImagery(
        minLat: minLat,
        maxLat: maxLat,
        minLon: minLon,
        maxLon: maxLon,
        zoom: _lastTerrainImageryZoom,
        useGcj02: false,
        mapSource: mapSource,
      );
      final payloadJson = jsonEncode(payload);
      _runJs(
          'if (typeof window.setTerrain === "function") { window.setTerrain($payloadJson); }');
      debugPrint(
          '✅ [FlightLog3DViewer] 已下发地形网格: ${region.resolutionX}x${region.resolutionY}');
    } catch (e) {
      debugPrint('⚠️ [FlightLog3DViewer] 生成/下发地形失败: $e');
    }
  }

  /// 下发地形影像贴图配置，与主界面 3D 一致：固定天地图 zoom 18，只加载一次
  /// 高德时传 useGcj02 与 gcj02 边界，前端按 GCJ-02 取瓦片与 UV
  void _sendTerrainImagery({
    required double minLat,
    required double maxLat,
    required double minLon,
    required double maxLon,
    int zoom = 18,
    bool useGcj02 = false,
    double? gcj02MinLat,
    double? gcj02MaxLat,
    double? gcj02MinLon,
    double? gcj02MaxLon,
    MapSourceType mapSource = MapSourceType.tianditu,
  }) {
    if (!_controllerAvailable) return;
    final String urlTemplate;
    final List<String> subdomains;
    if (mapSource == MapSourceType.gaode) {
      urlTemplate =
          'https://webrd{s}.is.autonavi.com/appmaptile?lang=zh_cn&size=1&scale=1&style=6&x={x}&y={y}&z={z}';
      subdomains = ['01', '02', '03', '04'];
    } else {
      final base = _assetServerBase ?? Uri.parse('http://127.0.0.1/');
      urlTemplate = LocalAssetHttpServer.tiandituImageryProxyTemplate(base);
      subdomains = ['0'];
    }
    final payload = <String, dynamic>{
      'urlTemplate': urlTemplate,
      'minLat': useGcj02 && gcj02MinLat != null ? gcj02MinLat : minLat,
      'maxLat': useGcj02 && gcj02MaxLat != null ? gcj02MaxLat : maxLat,
      'minLon': useGcj02 && gcj02MinLon != null ? gcj02MinLon : minLon,
      'maxLon': useGcj02 && gcj02MaxLon != null ? gcj02MaxLon : maxLon,
      'zoom': zoom,
      'subdomains': subdomains,
      'useGcj02': useGcj02,
    };
    if (useGcj02 &&
        gcj02MinLat != null &&
        gcj02MaxLat != null &&
        gcj02MinLon != null &&
        gcj02MaxLon != null) {
      payload['gcj02MinLat'] = gcj02MinLat;
      payload['gcj02MaxLat'] = gcj02MaxLat;
      payload['gcj02MinLon'] = gcj02MinLon;
      payload['gcj02MaxLon'] = gcj02MaxLon;
    }
    final payloadJson = jsonEncode(payload);
    _runJs(
      'if (typeof window.setTerrainImagery === "function") { window.setTerrainImagery($payloadJson); }',
    );
    debugPrint(
      '✅ [FlightLog3DViewer] 已下发地形影像配置 (${mapSource == MapSourceType.gaode ? "高德" : "天地图"}, zoom=$zoom${useGcj02 ? ", GCJ-02" : ""})',
    );
  }

  /// 从URL加载飞机模型（支持在线资源）
  void loadAircraftModelFromUrl(String url) {
    if (!_isWebViewReady || !_controllerAvailable) {
      debugPrint('⚠️ [FlightLog3DViewer] WebView未就绪，无法加载模型');
      return;
    }
    try {
      final jsCode = '''
        if (typeof loadAircraftFromUrl === 'function') {
          loadAircraftFromUrl('$url');
        } else {
          console.error('❌ loadAircraftFromUrl函数不可用');
        }
      ''';
      _runJs(jsCode);
      debugPrint('📦 [FlightLog3DViewer] 已请求从URL加载飞机模型: $url');
    } catch (e) {
      debugPrint('❌ [FlightLog3DViewer] 加载模型失败: $e');
    }
  }

  void _setAircraftModelIfNeeded() {
    if (!_isWebViewReady ||
        !_controllerAvailable ||
        widget.modelName == null ||
        widget.modelName!.isEmpty) return;
    if (_lastSetAircraftModelName == widget.modelName) return;
    _lastSetAircraftModelName = widget.modelName;
    try {
      final name = jsonEncode(widget.modelName);
      _runJs(
          'if (typeof window.setAircraftModel === "function") { window.setAircraftModel($name); }');
      debugPrint('📦 [FlightLog3DViewer] 已请求设置飞机模型: ${widget.modelName}');
    } catch (e) {
      debugPrint('⚠️ [FlightLog3DViewer] setAircraftModel 失败: $e');
    }
  }

  /// 与 _sendFullTrajectory 中一致的 GPS 有效性判断，用于计算 trajectoryIndex
  static bool _hasValidGps(FlightLogEntry e) {
    return e.latitude != 0.0 &&
        e.longitude != 0.0 &&
        e.latitude >= -90 &&
        e.latitude <= 90 &&
        e.longitude >= -180 &&
        e.longitude <= 180 &&
        e.gpsFixType >= 2 &&
        e.satellitesVisible >= 3;
  }

  void _updateAircraft(FlightLogEntry entry) {
    if (!_isWebViewReady || !_controllerAvailable) return;

    final entries = widget.replayService.entries;
    int currentIdx = 0;
    for (int i = 0; i < entries.length; i++) {
      if (entries[i].timestamp == entry.timestamp &&
          entries[i].latitude == entry.latitude &&
          entries[i].longitude == entry.longitude) {
        currentIdx = i;
        break;
      }
    }
    int trajectoryIndex = -1;
    for (int i = 0; i <= currentIdx && i < entries.length; i++) {
      if (_hasValidGps(entries[i])) trajectoryIndex++;
    }

    try {
      final rad2deg = 180.0 / math.pi;
      final throttle = (entry.throttleOut.clamp(0.0, 100.0));
      final jsCode = '''
        if (typeof window.updateAircraft === 'function') {
          window.updateAircraft({
            position: [${entry.longitude}, ${entry.latitude}, ${entry.relativeAltitude}],
            roll: ${entry.roll * rad2deg},
            pitch: ${entry.pitch * rad2deg},
            yaw: ${entry.yaw * rad2deg},
            trajectoryIndex: $trajectoryIndex,
            throttle: $throttle
          });
        }
      ''';

      _runJs(jsCode);
    } catch (e) {
      debugPrint('❌ [FlightLog3DViewer] 更新飞机状态失败: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (_hasError) {
      return Container(
        color: scheme.surface.withValues(alpha: 0.95),
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.error_outline, color: Colors.red, size: 64),
                const SizedBox(height: 24),
                Text(
                  AppText.ui('3D视图加载失败'),
                  style: TextStyle(
                      color: scheme.onSurface,
                      fontSize: 20,
                      fontWeight: FontWeight.bold),
                ),
                if (_errorMessage != null) ...[
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.red.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(AgcRadius.sm),
                      border: Border.all(
                          color: Colors.red.withOpacity(0.3), width: 1),
                    ),
                    child: Text(
                      _errorMessage!,
                      style: TextStyle(color: scheme.onSurface, fontSize: 13),
                      textAlign: TextAlign.left,
                    ),
                  ),
                ],
                // 操作按钮
                const SizedBox(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // 重试按钮
                    ElevatedButton.icon(
                      onPressed: _retryLoad,
                      icon: const Icon(Icons.refresh, size: 20),
                      label: Text(_tf(AppText.tr('重试', 'Retry'), 'Retry')),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 24, vertical: 12),
                      ),
                    ),
                    const SizedBox(width: 12),
                    // Switch to map按钮
                    if (widget.onSwitchToMap != null)
                      OutlinedButton.icon(
                        onPressed: widget.onSwitchToMap,
                        icon: const Icon(Icons.map, size: 20),
                        label: Text(_tf(AppText.tr('切换到地图', 'Switch to map'), 'Switch to map')),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Colors.white),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 24, vertical: 12),
                        ),
                      ),
                  ],
                ),
                // DEM管理入口（所有平台）
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (context) =>
                            const DemTerrainManagementScreen(),
                      ),
                    );
                  },
                  icon: const Icon(Icons.terrain, size: 20),
                  label: Text(_tf(AppText.tr('管理地形数据', 'Manage terrain data'), 'Manage terrain data')),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.orange,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 24, vertical: 12),
                  ),
                ),
                if (Platform.isWindows) ...[
                  const SizedBox(height: 24),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.blue.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(AgcRadius.sm),
                      border: Border.all(
                          color: Colors.blue.withOpacity(0.3), width: 1),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AppText.ui('可能原因：'),
                          style: TextStyle(
                              color: scheme.onSurface,
                              fontSize: 14,
                              fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          AppText.ui('1. webview_flutter_windows插件未正确注册\n') +
                          AppText.ui('   → 运行: flutter pub get\n') +
                          AppText.ui('2. 需要重新构建Apply\n') +
                          AppText.ui('   → 运行: flutter build windows --release\n') +
                          AppText.ui('3. Apply需要完全重启（关闭所有窗口）\n') +
                          AppText.ui('4. 检查是否有其他Apply占用WebView2\n') +
                          AppText.ui('5. 检查Windows插件注册文件是否正确生成'),
                          style: TextStyle(
                              color: scheme.onSurfaceVariant, fontSize: AgcType.bodySmall),
                          textAlign: TextAlign.left,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          AppText.ui('解决方案：'),
                          style: TextStyle(
                              color: scheme.onSurface,
                              fontSize: 14,
                              fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          AppText.ui('方案1（推荐）：重新构建Apply\n') +
                          AppText.ui('  1. 关闭Apply所有窗口\n') +
                          AppText.ui('  2. 在项目目录运行: flutter pub get\n') +
                          AppText.ui('  3. 运行: flutter build windows --release\n') +
                          AppText.ui('  4. 重新启动Apply\n\n') +
                          AppText.ui('方案2：安装/更新WebView2\n') +
                          AppText.ui('  1. 点击下方按钮下载WebView2运行时\n') +
                          AppText.ui('  2. 安装后完全重启Apply\n\n') +
                          AppText.ui('方案3：使用Android设备查看3D视图'),
                          style: TextStyle(
                              color: scheme.onSurfaceVariant, fontSize: AgcType.bodySmall),
                          textAlign: TextAlign.left,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton.icon(
                    onPressed: () async {
                      final screenContext = context;
                      // 自动打开WebView2下载页面
                      final url = Uri.parse(
                          'https://go.microsoft.com/fwlink/p/?LinkId=2124703');
                      try {
                        if (await canLaunchUrl(url)) {
                          await launchUrl(
                            url,
                            mode: LaunchMode.externalApplication, // 在默认浏览器中打开
                          );
                          debugPrint('✅ [FlightLog3DViewer] 已打开WebView2下载页面');
                          if (screenContext.mounted) {
                            ScaffoldMessenger.of(screenContext).showSnackBar(
                              const SnackBar(
                                content: Text(
                                    'WebView2 download page opened. Please download, install, and restart the app'),
                                duration: Duration(seconds: 3),
                              ),
                            );
                          }
                        } else {
                          debugPrint('❌ [FlightLog3DViewer] 无法打开URL: $url');
                          if (screenContext.mounted) {
                            ScaffoldMessenger.of(screenContext).showSnackBar(
                              SnackBar(
                                content: Text(
                                    AppText.ui('无法打开下载页面，请手动访问：\nhttps://go.microsoft.com/fwlink/p/?LinkId=2124703')),
                                duration: Duration(seconds: 5),
                              ),
                            );
                          }
                        }
                      } catch (e) {
                        debugPrint(
                            '❌ [FlightLog3DViewer] Failed to open download page: $e');
                        if (screenContext.mounted) {
                          ScaffoldMessenger.of(screenContext).showSnackBar(
                            SnackBar(
                              content: Text(
                                  'Failed to open download page: $e\nPlease open the download link manually'),
                              duration: const Duration(seconds: 5),
                            ),
                          );
                        }
                      }
                    },
                    icon: const Icon(Icons.download, size: 20),
                    label: Text(
                        _tf(AppText.ui('自动打开下载页面'), 'Open download page automatically')),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.blue,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 24, vertical: 12),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    ElevatedButton.icon(
                      onPressed: () {
                        setState(() {
                          _hasError = false;
                          _errorMessage = null;
                          _isWebViewReady = false;
                          _initRetryCount = 0; // 重置重试计数
                        });
                        _initWebView();
                      },
                      icon: const Icon(Icons.refresh, size: 18),
                      label: Text(_tf(AppText.tr('重试', 'Retry'), 'Retry')),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 20, vertical: 10),
                      ),
                    ),
                    const SizedBox(width: 12),
                    OutlinedButton.icon(
                      onPressed: () {
                        // 切换到2D地图视图
                        // 这个功能需要在父组件中实现
                        debugPrint('💡 [FlightLog3DViewer] 建议切换到2D地图视图');
                      },
                      icon: const Icon(Icons.map, size: 18),
                      label: Text(_tf(AppText.tr('切换到地图', 'Switch to map'), 'Switch to map')),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white70),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 20, vertical: 10),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    }

    // 如果WebView控制器未创建，显示初始化提示
    if (!_controllerAvailable) {
      if (_hasError) {
        return const SizedBox.shrink();
      }
      Future.delayed(const Duration(seconds: 5), () {
        if (mounted && !_controllerAvailable && !_hasError) {
          debugPrint('⏰ [FlightLog3DViewer] WebView初始化超时（5秒）');
          setState(() {
            _hasError = true;
            _errorMessage = AppText.ui('WebView初始化超时\n\n') +
                AppText.ui('可能原因：\n') +
                AppText.ui('1. WebView平台实现未正确初始化\n') +
                AppText.ui('2. 系统资源不足\n') +
                AppText.ui('3. 网络连接问题\n\n') +
                AppText.ui('建议：\n') +
                AppText.ui('1. 点击"Retry"按钮\n') +
                AppText.ui('2. 如果问题持续，尝试Switch to map视图');
          });
        }
      });

      return Container(
        color: scheme.surface.withValues(alpha: 0.95),
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 16),
              Text(
                'Initializing 3D view...',
                style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 14),
              ),
            ],
          ),
        ),
      );
    }

    // 如果WebView已创建但未就绪，显示加载界面
    if (!_isWebViewReady) {
      // 双重保障：如果3秒后还没就绪，强制显示（避免无限等待）
      // 注意：只在第一次调用时设置延迟，避免重复设置
      if (_initTimeoutTimer == null || !_initTimeoutTimer!.isActive) {
        _initTimeoutTimer?.cancel();
        _initTimeoutTimer = Timer(const Duration(seconds: 3), () {
          if (mounted && !_isWebViewReady && !_hasError) {
            debugPrint('⏰ [FlightLog3DViewer] 3秒后强制显示WebView（双重保障）');
            setState(() {
              _isWebViewReady = true;
            });
            // 延迟发送初始数据
            Future.delayed(const Duration(milliseconds: 1000), () {
              if (mounted && _controllerAvailable) {
                _sendFullTrajectory();
                _setAircraftModelIfNeeded();
                if (widget.replayService.currentEntry != null)
                  _updateAircraft(widget.replayService.currentEntry!);
              }
            });
          }
        });
      }

      return Container(
        color: scheme.surface.withValues(alpha: 0.95),
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 16),
              Text(
                AppText.ui('正在加载3D场景...'),
                style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 14),
              ),
            ],
          ),
        ),
      );
    }

    Widget webViewChild;
    if (_isWindows && _winController != null) {
      webViewChild = wvw.Webview(_winController!);
    } else if (_webViewController != null) {
      webViewChild = WebViewWidget(controller: _webViewController!);
    } else {
      webViewChild = const SizedBox.shrink();
    }
    if (_isWindows && _winController != null || _webViewController != null) {
      return SizedBox.expand(
        child: Stack(
          fit: StackFit.expand,
          children: [
            webViewChild,
            // Positioned 必须是 Stack 的直接子节点，不能包在 RepaintBoundary 内，否则会触发 ParentDataWidget 错误
            Positioned(
              top:
                  MediaQuery.of(context).padding.top + _kReplayTopBarHeight + 8,
              left: 8,
              child: Material(
                color: Colors.black26,
                borderRadius: BorderRadius.circular(AgcRadius.sm),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _firstPersonView ? Icons.person : Icons.view_in_ar,
                        color: Colors.white,
                        size: 20,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _firstPersonView ? '第一人称' : AppText.ui('自由视角'),
                        style:
                            const TextStyle(color: Colors.white, fontSize: AgcType.bodySmall),
                      ),
                      const SizedBox(width: 8),
                      Switch(
                        value: _firstPersonView,
                        onChanged: (value) {
                          setState(() => _firstPersonView = value);
                          _runJs(
                              'if(typeof window.setFirstPersonView==="function")window.setFirstPersonView($value);');
                        },
                        activeColor: Colors.white,
                      ),
                      if (_terrainImageryLoading && !_terrainLoading) ...[
                        const SizedBox(width: 12),
                        SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor:
                                AlwaysStoppedAnimation<Color>(Colors.white70),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          AppText.ui('正在加载贴图…'),
                          style: TextStyle(color: Colors.white, fontSize: 11),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            if (_terrainLoading)
              Positioned(
                top: MediaQuery.of(context).padding.top + _kReplayTopBarHeight,
                left: 0,
                right: 0,
                child: Material(
                  elevation: 4,
                  color: Colors.black87,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 10),
                    child: Row(
                      children: [
                        if (_terrainProgress == null)
                          const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor:
                                  AlwaysStoppedAnimation<Color>(Colors.white70),
                            ),
                          )
                        else
                          SizedBox(
                            width: 20,
                            child: Text(
                              '${_terrainProgress!.toStringAsFixed(0)}%',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _terrainStatusMessage ?? AppText.ui('正在处理…'),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                AppText.ui('可继续操作回放'),
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.75),
                                  fontSize: 11,
                                ),
                              ),
                              if (_terrainProgress != null) ...[
                                const SizedBox(height: 4),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(2),
                                  child: LinearProgressIndicator(
                                    value: (_terrainProgress! / 100)
                                        .clamp(0.0, 1.0),
                                    minHeight: 4,
                                    backgroundColor: Colors.white24,
                                    valueColor:
                                        const AlwaysStoppedAnimation<Color>(
                                            Colors.greenAccent),
                                  ),
                                ),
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
    } else {
      // WebView 控制器为 null，显示错误
      return Container(
        color: scheme.surface.withValues(alpha: 0.95),
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, color: Colors.red, size: 64),
              const SizedBox(height: 24),
              Text(
                AppText.ui('3D视图初始化失败'),
                style: TextStyle(
                    color: scheme.onSurface,
                    fontSize: 20,
                    fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: _retryLoad,
                icon: const Icon(Icons.refresh, size: 20),
                label: Text(_tf(AppText.tr('重试', 'Retry'), 'Retry')),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.green,
                  foregroundColor: Colors.white,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                ),
              ),
            ],
          ),
        ),
      );
    }
  }
}
