import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_windows/webview_windows.dart' as wvw;
import '../models/telemetry_data.dart';
import '../services/local_asset_http_server.dart';
import '../services/storage_service.dart';
import '../utils/webview_macos_compat.dart';
import 'live_3d_hud_overlay.dart';
import 'three_d/webview_windows_lifecycle.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../utils/app_text.dart';
import '../theme/agc_tokens.dart';

enum _Live3DCameraMode { free, hud, chase }

/// 主界面实时 3D 视图
/// 使用与飞行日志 3D 相同的 WebView + Three.js 场景，数据源为 [TelemetryData]。
/// 贴图默认 zoom 18；相机拉近时后台升级 zoom 19/20，旧贴图保留至新高清贴图就绪。
/// [isCopter] true 时加载多旋翼模型（INAV 多轴），false 时加载固定翼模型，null 默认固定翼。
class Live3DViewer extends StatefulWidget {
  final TelemetryData? telemetry;
  final List<LatLng>? flightPath;
  final List<double>? flightPathAltitudeM;

  /// 与主界面 `_flightPathGeometryRevision` 同步，轨迹几何变化时触发 3D 重绘。
  final int flightPathRevision;
  final VoidCallback? onSwitchToMap;
  final bool? isCopter;

  /// 叠在 WebView 之上的 Flutter 控件（侧栏工具等）。
  /// 原生 WebView 会挡住外层 Stack 兄弟节点，HUD 须放在本层 Stack 内。
  final Widget? chromeOverlay;

  /// 为 true 时不绘制内置右下角「地图」按钮（由 [chromeOverlay] 提供）。
  final bool suppressBuiltInMapReturn;

  /// 为 true 时将「第一人称/自由视角」切到右上角，避免挡住左侧返回枢纽。
  final bool pinFirstPersonControlRight;

  /// 非 null 时通知 WebView 内 `#view-toolbar` 下移（像素，相对页面顶部）。
  final double? viewToolbarTopPx;

  /// 视角切换条距右边缘（与主界面右下角控件对齐，避开遥测侧栏）。
  final double? viewModeControlRightPx;

  /// 与 2D 地图图层一致：0=影像(img) 1=矢量(vec)，共用瓦片磁盘缓存。
  final int mapLayerType;

  /// 为 false 时隐藏 3D（Offstage），但不销毁 WebView，避免切回时轨迹/贴图丢失。
  final bool isVisible;

  const Live3DViewer({
    super.key,
    this.telemetry,
    this.flightPath,
    this.flightPathAltitudeM,
    this.flightPathRevision = 0,
    this.onSwitchToMap,
    this.isCopter,
    this.chromeOverlay,
    this.suppressBuiltInMapReturn = false,
    this.pinFirstPersonControlRight = false,
    this.viewToolbarTopPx,
    this.viewModeControlRightPx,
    this.mapLayerType = 0,
    this.isVisible = true,
  });

  /// Windows 3D 依赖 WebView2；缺失时不应挂载 [Live3DViewer]。
  static Future<bool> isPlatformSupported() async {
    if (kIsWeb) return false;
    if (!Platform.isWindows) return true;
    try {
      return await wvw.WebviewController.getWebViewVersion() != null;
    } catch (_) {
      return false;
    }
  }

  @override
  State<Live3DViewer> createState() => _Live3DViewerState();
}

class _Live3DViewerState extends State<Live3DViewer> {
  WebViewController? _webViewController;
  wvw.WebviewController? _winController;
  StreamSubscription<dynamic>? _winMsgSub;
  bool _isWebViewReady = false;
  bool _hasError = false;
  String? _errorMessage;
  bool _isWebView2RequiredError =
      false; // 用于在 build 中显示 inavWebView2Required 文案
  Timer? _initTimeoutTimer;
  Timer? _pageLoadTimeoutTimer;
  int _initRetryCount = 0;
  int _initGeneration = 0;
  DateTime? _lastUpdateAircraftTime;
  static const Duration _updateThrottle = Duration(milliseconds: 200); // 5 Hz
  int _lastTrajectorySentLength = 0;
  int _lastHandledFlightPathRevision = -1;
  double? _lockedOriginLon;
  double? _lockedOriginLat;
  DateTime? _lastTrajectorySendTime;
  static const int _trajectoryMinNewPoints = 4;
  static const Duration _trajectoryResendInterval = Duration(seconds: 3);
  DateTime? _lastTerrainImageryTime;
  _Live3DCameraMode _cameraMode = _Live3DCameraMode.free;
  Uri? _assetServerBase;
  final FocusNode _keyboardFocusNode = FocusNode(debugLabel: 'Live3DKeyboard');
  final StorageService _storage = StorageService();

  /// 贴图重载最小间隔（正常）
  static const Duration _terrainImageryMinInterval = Duration(seconds: 5);

  /// 近边界扩展时的最小间隔
  static const Duration _terrainImageryBoundaryInterval = Duration(seconds: 3);

  /// 已成功应用的贴图边界（收到 imageryApplied 后更新）
  double? _appliedTerrainMinLat;
  double? _appliedTerrainMaxLat;
  double? _appliedTerrainMinLon;
  double? _appliedTerrainMaxLon;

  /// 已成功应用的贴图 zoom（收到 imageryApplied 后更新）
  int _appliedImageryZoom = 0;

  /// 最近一次请求的贴图边界（加载完成前仍用 _applied* 做边界判定）
  double? _pendingTerrainMinLat;
  double? _pendingTerrainMaxLat;
  double? _pendingTerrainMinLon;
  double? _pendingTerrainMaxLon;

  /// 默认贴图半宽（约 900m），保证初始区域足够大
  static const double _minTerrainHalfSpanDeg = 0.008;

  /// 每次向边缘扩展的步长（约 550m）
  static const double _boundsExpandStep = 0.005;

  /// 距已加载边界小于此值时预加载（约 900m）
  static const double _boundaryProximityThreshold = 0.008;

  /// 额外边距
  static const double _terrainEdgePadding = 0.002;

  /// 航向前方至少预加载距离（米）
  static const double _minAheadMeters = 2000;

  static const double _metersPerDegLat = 111320.0;

  /// 侧后方保留（约 450m）
  static const double _directionalRearDeg = 0.004;

  /// 无定位时默认中心（与主界面地图一致：阳澄湖）
  static const double _defaultCenterLon = 120.7263;
  static const double _defaultCenterLat = 31.4139;

  Timer? _terrainImageryPollTimer;
  Timer? _cameraRadiusImageryDebounce;
  double? _lastCameraRadius;
  DateTime? _lastTerrainImageryUpgradeTime;

  static const Duration _imageryUpgradeMinInterval =
      Duration(milliseconds: 800);

  void _startTerrainImageryPoll() {
    if (!widget.isVisible) return;
    _terrainImageryPollTimer?.cancel();
    _terrainImageryPollTimer =
        Timer.periodic(const Duration(milliseconds: 1500), (_) {
      if (!mounted || !_isWebViewReady || !widget.isVisible) return;
      _syncTrajectoryIfNeeded();
      _sendTerrainImageryForCurrentView();
    });
  }

  void _stopTerrainImageryPoll() {
    _terrainImageryPollTimer?.cancel();
    _terrainImageryPollTimer = null;
  }

  bool get _shouldCaptureKeyboardForRc {
    if (kIsWeb) return false;
    try {
      if (!Platform.isWindows && !Platform.isLinux && !Platform.isMacOS) {
        return false;
      }
    } catch (_) {
      return false;
    }
    if (!_storage.isInitialized) return false;
    return _storage.getVirtualJoystickEnabled() &&
        _storage.getBool(
            StorageService.keyVirtualJoystickKeyboardEnabled, false);
  }

  void _requestKeyboardFocusIfNeeded() {
    if (!_shouldCaptureKeyboardForRc || !_isWebViewReady) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _keyboardFocusNode.canRequestFocus) {
        _keyboardFocusNode.requestFocus();
      }
    });
  }

  bool get _isWindows => !kIsWeb && Platform.isWindows;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _requestKeyboardFocusIfNeeded();
  }

  bool get _controllerAvailable =>
      _webViewController != null || _winController != null;

  static bool _hasValidGps(TelemetryData t) {
    return t.latitude != 0.0 &&
        t.longitude != 0.0 &&
        t.latitude >= -90 &&
        t.latitude <= 90 &&
        t.longitude >= -180 &&
        t.longitude <= 180 &&
        t.gpsFixType >= 2 &&
        t.satellitesVisible >= 3;
  }

  @override
  void initState() {
    super.initState();
    if (!widget.isVisible) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.isVisible) _initWebView();
    });
  }

  void _initWebView() async {
    final generation = ++_initGeneration;
    try {
      if (_isWindows) {
        final ver = await wvw.WebviewController.getWebViewVersion();
        if (!mounted || generation != _initGeneration) return;
        if (ver == null) {
          if (mounted) {
            setState(() {
              _hasError = true;
              _isWebView2RequiredError = true;
              _errorMessage = null;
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
          debugPrint('⚠️ [Live3DViewer] 注入 pageLoaded 脚本失败: $e');
        }
        c.onLoadError.listen((err) {
          debugPrint('❌ [Live3DViewer] 页面加载错误: $err');
        });
        final base = await LocalAssetHttpServer.ensureStarted();
        if (!mounted || generation != _initGeneration) {
          c.dispose();
          return;
        }
        _assetServerBase = base;
        final baseUrl =
            base.resolve('assets/flight_log_3d/index.html').toString();
        final vehicleParam = widget.isCopter == true ? 'copter' : 'plane';
        final url =
            '$baseUrl${baseUrl.contains('?') ? '&' : '?'}vehicleType=$vehicleParam';
        debugPrint('🔄 [Live3DViewer] 正在加载 3D 页面: $url');
        await c.loadUrl(url);
        if (!mounted || generation != _initGeneration) {
          c.dispose();
          return;
        }
        setState(() => _winController = c);
        _pageLoadTimeoutTimer?.cancel();
        _initTimeoutTimer?.cancel();
        _initTimeoutTimer = Timer(const Duration(seconds: 3), () {
          if (mounted && !_isWebViewReady) {
            setState(() {
              _isWebViewReady = true;
              _hasError = false;
            });
            _initTimeoutTimer?.cancel();
            Future.delayed(const Duration(milliseconds: 800), () {
              if (mounted) _applyInitialData();
            });
          }
        });
        return;
      }

      if (WebViewPlatform.instance == null) {
        if (_initRetryCount < 8) {
          _initRetryCount++;
          final delayMs =
              (1000 + (_initRetryCount - 1) * 500).clamp(1000, 3000);
          Future.delayed(Duration(milliseconds: delayMs), () {
            if (mounted) _initWebView();
          });
        } else {
          _initRetryCount = 0;
          if (mounted) {
            setState(() {
              _hasError = true;
              _errorMessage = AppText.ui('WebView初始化失败，请重启Apply');
            });
          }
        }
        return;
      }

      _initRetryCount = 0;
      _webViewController = null;

      final base = await LocalAssetHttpServer.ensureStarted();
      if (!mounted || generation != _initGeneration) return;
      _assetServerBase = base;
      final baseUrl =
          base.resolve('assets/flight_log_3d/index.html').toString();
      final vehicleParam = widget.isCopter == true ? 'copter' : 'plane';
      final url =
          '$baseUrl${baseUrl.contains('?') ? '&' : '?'}vehicleType=$vehicleParam';
      debugPrint('🔄 [Live3DViewer] 通过 HTTP 加载 3D 页面: $url');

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
              _pageLoadTimeoutTimer?.cancel();
              _pageLoadTimeoutTimer = null;
            },
            onWebResourceError: (WebResourceError error) {
              debugPrint(
                  '❌ [Live3DViewer] WebView资源加载错误: ${error.description}');
              if (mounted) {
                setState(() {
                  _hasError = true;
                  _errorMessage = error.description;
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

      _pageLoadTimeoutTimer?.cancel();
      _pageLoadTimeoutTimer = Timer(const Duration(seconds: 15), () {
        if (mounted && !_isWebViewReady && !_hasError) {
          setState(() {
            _hasError = true;
            _errorMessage = AppText.ui('页面加载超时');
          });
        }
      });

      if (mounted) setState(() => _hasError = false);
    } catch (e) {
      debugPrint('❌ [Live3DViewer] 初始化WebView失败: $e');
      if (mounted) {
        setState(() {
          _hasError = true;
          _errorMessage = e.toString();
        });
      }
    }
  }

  void _handleMessageFromPage(String data) {
    try {
      final jsonData = jsonDecode(data);
      if (jsonData is Map && jsonData['type'] == 'sceneReady') {
        if (mounted) {
          setState(() {
            _isWebViewReady = true;
            _hasError = false;
          });
          _initTimeoutTimer?.cancel();
          Future.delayed(Duration(milliseconds: _isWindows ? 800 : 500), () {
            if (mounted) {
              _applyInitialData();
              _requestKeyboardFocusIfNeeded();
            }
          });
        }
        return;
      }
      if (jsonData is Map && jsonData['type'] == 'imageryApplied') {
        if (_pendingTerrainMinLat != null &&
            _pendingTerrainMaxLat != null &&
            _pendingTerrainMinLon != null &&
            _pendingTerrainMaxLon != null) {
          _appliedTerrainMinLat = _pendingTerrainMinLat;
          _appliedTerrainMaxLat = _pendingTerrainMaxLat;
          _appliedTerrainMinLon = _pendingTerrainMinLon;
          _appliedTerrainMaxLon = _pendingTerrainMaxLon;
        }
        debugPrint(
          '🗺️ [Live3DViewer] 地形影像已应用 zoom=${jsonData['zoom']} '
          'bounds=[${_appliedTerrainMinLat},${_appliedTerrainMaxLat},'
          '${_appliedTerrainMinLon},${_appliedTerrainMaxLon}]',
        );
        _runJs(
          'if(typeof window.refreshImageryIfMissing==="function")window.refreshImageryIfMissing();',
        );
        final zoom = jsonData['zoom'];
        if (zoom is num) {
          _appliedImageryZoom = zoom.round().clamp(10, 20);
        }
        return;
      }
      if (jsonData is Map && jsonData['type'] == 'cameraRadius') {
        _refreshWebViewImageryDisplay();
        final mode = jsonData['mode'] as String?;
        if (mode == 'hud' || mode == 'chase') {
          final radius = (jsonData['radius'] as num?)?.toDouble();
          if (radius != null) _lastCameraRadius = radius;
          _scheduleAttachedImageryUpdate();
        } else {
          final radius = (jsonData['radius'] as num?)?.toDouble();
          if (radius != null) {
            _scheduleImageryUpgradeForCamera(radius);
          }
        }
        return;
      }
      if (jsonData is Map && jsonData['type'] == 'imageryFailed') {
        debugPrint(
          '⚠️ [Live3DViewer] 地形影像加载失败: ${jsonData['reason'] ?? 'unknown'}',
        );
        _pendingTerrainMinLat = null;
        _pendingTerrainMaxLat = null;
        _pendingTerrainMinLon = null;
        _pendingTerrainMaxLon = null;
        Future.delayed(const Duration(milliseconds: 500), () {
          if (!mounted) return;
          _runJs(
            'if(typeof window.clearImageryCache==="function")window.clearImageryCache();',
          );
          _sendTerrainImageryForCurrentView(force: true);
        });
        return;
      }
      if (data.contains('sceneReady') || data.contains('"type":"sceneReady"')) {
        if (mounted) {
          setState(() {
            _isWebViewReady = true;
            _hasError = false;
          });
          _initTimeoutTimer?.cancel();
          Future.delayed(Duration(milliseconds: _isWindows ? 800 : 500), () {
            if (mounted) _applyInitialData();
          });
        }
      }
    } catch (_) {}
  }

  void _runJs(String js) {
    if (_isWindows) {
      _winController?.executeScript(js);
    } else {
      _webViewController?.runJavaScript(js);
    }
  }

  void _applyChromeLayout() {
    if (!_isWebViewReady || !_controllerAvailable) return;
    final topPx = widget.viewToolbarTopPx;
    if (topPx == null) return;
    final js =
        'if(typeof window.setViewToolbarTop==="function")window.setViewToolbarTop($topPx);';
    _runJs(js);
    // 视角工具栏在模型加载后才显示，延迟重试以确保生效。
    for (final delayMs in [600, 1500, 3000]) {
      Future.delayed(Duration(milliseconds: delayMs), () {
        if (mounted && _isWebViewReady) _runJs(js);
      });
    }
  }

  /// sceneReady 或超时后：有轨迹则发轨迹+贴图，否则发初始点+贴图（无定位时用阳澄湖），再更新飞机
  void _applyInitialData() {
    if (!_controllerAvailable) return;
    _applyChromeLayout();
    final t = widget.telemetry;
    final path = widget.flightPath;
    final alts = widget.flightPathAltitudeM;
    final hasTrajectory = path != null &&
        alts != null &&
        path.length >= 2 &&
        path.length == alts.length;
    if (hasTrajectory) {
      _sendTrajectory();
    } else if (t != null && _hasValidGps(t)) {
      _sendInitialPosition(t);
    } else {
      _sendInitialPositionDefault();
    }
    _syncTrajectoryIfNeeded();
    _sendTerrainImageryForCurrentView(force: true);
    _startTerrainImageryPoll();
    if (t != null) {
      _updateAircraftIfThrottled(t);
    }
    _requestKeyboardFocusIfNeeded();
    _scheduleTrajectoryRetry();
    _scheduleImageryRetry();
    _syncCameraModeToWebView();
  }

  /// WebView 就绪后多次补发轨迹，避免 scene 与轨迹数据竞态导致偶发不显示
  void _scheduleTrajectoryRetry() {
    for (final delayMs in [600, 1500, 3500]) {
      Future.delayed(Duration(milliseconds: delayMs), () {
        if (!mounted || !_isWebViewReady || !widget.isVisible) return;
        _syncTrajectoryIfNeeded(force: true);
      });
    }
  }

  /// 切回 3D 后多次补发贴图，避免 scene 与轨迹数据竞态导致偶发不显示
  void _scheduleImageryRetry() {
    for (final delayMs in [600, 1500, 3500]) {
      Future.delayed(Duration(milliseconds: delayMs), () {
        if (!mounted || !_isWebViewReady || !widget.isVisible) return;
        if (_appliedTerrainMinLat == null) {
          _sendTerrainImageryForCurrentView(force: true);
        } else {
          _notifyWebViewBecameVisible();
        }
      });
    }
  }

  void _resetTerrainImageryState() {
    _appliedTerrainMinLat = null;
    _appliedTerrainMaxLat = null;
    _appliedTerrainMinLon = null;
    _appliedTerrainMaxLon = null;
    _pendingTerrainMinLat = null;
    _pendingTerrainMaxLat = null;
    _pendingTerrainMinLon = null;
    _pendingTerrainMaxLon = null;
    _lastTerrainImageryTime = null;
    _appliedImageryZoom = 0;
    _lastTerrainImageryUpgradeTime = null;
  }

  /// 相机越近 → 越小范围 + 越高 zoom（后台升级，保留旧贴图直到新贴图就绪）
  ({int zoom, double halfSpanDeg}) _imageryLevelForRadius(double radius) {
    if (radius <= 45) return (zoom: 20, halfSpanDeg: 0.00085);
    if (radius <= 95) return (zoom: 19, halfSpanDeg: 0.002);
    if (radius <= 220) return (zoom: 18, halfSpanDeg: 0.0045);
    return (zoom: 18, halfSpanDeg: _minTerrainHalfSpanDeg);
  }

  /// HUD/跟随：按高度估算前方可见地面距离（米），低空也保证足够预加载
  double _resolveAttachedAheadMeters(TelemetryData? t) {
    var aheadM = 600.0;
    if (t != null) {
      final altM = t.relativeAltitudeM.abs().clamp(3.0, 800.0);
      aheadM = math.max(aheadM, altM * 6.0 + 250.0);
      if (t.groundSpeed >= 0.5) {
        aheadM = math.max(aheadM, t.groundSpeed * 60.0);
      }
    }
    return aheadM.clamp(600.0, 6000.0);
  }

  /// HUD/跟随：侧向可见地面半宽（米）
  double _resolveAttachedLateralMeters(TelemetryData? t) {
    final altM = (t?.relativeAltitudeM ?? 20.0).abs().clamp(3.0, 800.0);
    return (altM * 1.6 + 180.0).clamp(200.0, 2500.0);
  }

  /// 沿航向扩展 bounds（HUD/跟随用更大前方预加载）
  ({double minLat, double maxLat, double minLon, double maxLon})
      _applyAttachedDirectionalPrefetch(
    double minLat,
    double maxLat,
    double minLon,
    double maxLon,
  ) {
    final t = widget.telemetry;
    if (t == null || !_hasValidGps(t)) {
      return (minLat: minLat, maxLat: maxLat, minLon: minLon, maxLon: maxLon);
    }

    final courseRad = _resolveFlightCourseDeg(t) * math.pi / 180.0;
    final latRad = t.latitude * math.pi / 180.0;
    final cosLat = math.cos(latRad).abs().clamp(0.01, 1.0);
    final north = math.cos(courseRad);
    final east = math.sin(courseRad);

    final aheadDeg = _resolveAttachedAheadMeters(t) / _metersPerDegLat;
    final rearDeg = 120.0 / _metersPerDegLat;
    final aheadLat = aheadDeg * north;
    final aheadLon = aheadDeg * east / cosLat;
    final rearLat = rearDeg * north;
    final rearLon = rearDeg * east / cosLat;

    var outMinLat = minLat;
    var outMaxLat = maxLat;
    var outMinLon = minLon;
    var outMaxLon = maxLon;

    if (north >= 0) {
      outMaxLat = math.max(outMaxLat, maxLat + aheadLat.abs());
      outMinLat = math.min(outMinLat, minLat - rearLat.abs());
    } else {
      outMinLat = math.min(outMinLat, minLat - aheadLat.abs());
      outMaxLat = math.max(outMaxLat, maxLat + rearLat.abs());
    }
    if (east >= 0) {
      outMaxLon = math.max(outMaxLon, maxLon + aheadLon.abs());
      outMinLon = math.min(outMinLon, minLon - rearLon.abs());
    } else {
      outMinLon = math.min(outMinLon, minLon - aheadLon.abs());
      outMaxLon = math.max(outMaxLon, maxLon + rearLon.abs());
    }

    return (
      minLat: outMinLat,
      maxLat: outMaxLat,
      minLon: outMinLon,
      maxLon: outMaxLon,
    );
  }

  ({double minLat, double maxLat, double minLon, double maxLon, int zoom})
      _computeAttachedImageryBounds() {
    final t = widget.telemetry;
    final center = _resolveTerrainCenter();
    final latRad = center.lat * math.pi / 180.0;
    final cosLat = math.cos(latRad).abs().clamp(0.01, 1.0);
    final lateralDeg = _resolveAttachedLateralMeters(t) / _metersPerDegLat;

    var minLat = center.lat - lateralDeg;
    var maxLat = center.lat + lateralDeg;
    var minLon = center.lon - lateralDeg / cosLat;
    var maxLon = center.lon + lateralDeg / cosLat;

    final expanded = _applyAttachedDirectionalPrefetch(
      minLat,
      maxLat,
      minLon,
      maxLon,
    );
    final snapped = _snapTerrainBounds(
      expanded.minLat,
      expanded.maxLat,
      expanded.minLon,
      expanded.maxLon,
    );

    final altM = (t?.relativeAltitudeM ?? 20.0).abs();
    final zoom = altM <= 30 ? 19 : 18;

    return (
      minLat: snapped.minLat,
      maxLat: snapped.maxLat,
      minLon: snapped.minLon,
      maxLon: snapped.maxLon,
      zoom: zoom,
    );
  }

  bool _appliedBoundsCoverTarget(
    double tMinLat,
    double tMaxLat,
    double tMinLon,
    double tMaxLon,
  ) {
    final aMinLat = _appliedTerrainMinLat;
    final aMaxLat = _appliedTerrainMaxLat;
    final aMinLon = _appliedTerrainMinLon;
    final aMaxLon = _appliedTerrainMaxLon;
    if (aMinLat == null ||
        aMaxLat == null ||
        aMinLon == null ||
        aMaxLon == null) {
      return false;
    }
    const eps = 0.00025;
    return aMinLat <= tMinLat + eps &&
        aMaxLat >= tMaxLat - eps &&
        aMinLon <= tMinLon + eps &&
        aMaxLon >= tMaxLon - eps;
  }

  bool _needsAttachedImageryUpdate() {
    if (_appliedTerrainMinLat == null) return true;
    final target = _computeAttachedImageryBounds();
    if (!_appliedBoundsCoverTarget(
      target.minLat,
      target.maxLat,
      target.minLon,
      target.maxLon,
    )) {
      return true;
    }
    return _needsForwardPrefetchForAttached();
  }

  /// 航向前方参考点是否超出已加载贴图（HUD/跟随用更大预加载距离）
  bool _needsForwardPrefetchForAttached() {
    final t = widget.telemetry;
    if (t == null || !_hasValidGps(t)) return false;
    final minLat = _appliedTerrainMinLat;
    final maxLat = _appliedTerrainMaxLat;
    final minLon = _appliedTerrainMinLon;
    final maxLon = _appliedTerrainMaxLon;
    if (minLat == null || maxLat == null || minLon == null || maxLon == null) {
      return true;
    }
    final courseRad = _resolveFlightCourseDeg(t) * math.pi / 180.0;
    final latRad = t.latitude * math.pi / 180.0;
    final cosLat = math.cos(latRad).abs().clamp(0.01, 1.0);
    final aheadDeg = _resolveAttachedAheadMeters(t) / _metersPerDegLat;
    final aheadLat = t.latitude + math.cos(courseRad) * aheadDeg;
    final aheadLon = t.longitude + math.sin(courseRad) * aheadDeg / cosLat;
    const margin = 0.0008;
    return aheadLat > maxLat - margin ||
        aheadLat < minLat + margin ||
        aheadLon > maxLon - margin ||
        aheadLon < minLon + margin;
  }

  void _refreshWebViewImageryDisplay() {
    _runJs(
      'if(typeof window.refreshImageryIfMissing==="function")window.refreshImageryIfMissing();',
    );
  }

  bool _needsImageryUpgradeForRadius(double radius) {
    final level = _imageryLevelForRadius(radius);
    if (_appliedTerrainMinLat == null) return true;
    if (_appliedImageryZoom < level.zoom) return true;

    final center = _resolveTerrainCenter();
    final appliedHalfLat =
        (_appliedTerrainMaxLat! - _appliedTerrainMinLat!) / 2;
    final appliedHalfLon =
        (_appliedTerrainMaxLon! - _appliedTerrainMinLon!) / 2;
    final cosLat = math.cos(center.lat * math.pi / 180).abs().clamp(0.01, 1.0);
    final requiredHalfLat = level.halfSpanDeg;
    final requiredHalfLon = requiredHalfLat / cosLat;

    if (appliedHalfLat < requiredHalfLat * 0.75 ||
        appliedHalfLon < requiredHalfLon * 0.75) {
      return true;
    }
    return false;
  }

  void _sendTerrainImageryForCurrentView({bool force = false}) {
    switch (_cameraMode) {
      case _Live3DCameraMode.hud:
      case _Live3DCameraMode.chase:
        _sendTerrainImageryForAttachedView(force: force);
      case _Live3DCameraMode.free:
        _sendTerrainImageryIfNeeded(force: force);
    }
  }

  Timer? _attachedImageryDebounce;

  void _scheduleAttachedImageryUpdate() {
    _attachedImageryDebounce?.cancel();
    _attachedImageryDebounce = Timer(const Duration(milliseconds: 400), () {
      if (!mounted || !_isWebViewReady || !widget.isVisible) return;
      _sendTerrainImageryForAttachedView();
    });
  }

  /// HUD/跟随：按高度+航向前方扩展贴图，只扩展不缩小，避免切换后图层骤缩消失
  void _sendTerrainImageryForAttachedView({bool force = false}) {
    if (!force && !_needsAttachedImageryUpdate()) {
      _refreshWebViewImageryDisplay();
      return;
    }
    final now = DateTime.now();
    if (!force &&
        _lastTerrainImageryUpgradeTime != null &&
        now.difference(_lastTerrainImageryUpgradeTime!) <
            _imageryUpgradeMinInterval) {
      _refreshWebViewImageryDisplay();
      return;
    }

    final target = _computeAttachedImageryBounds();
    var minLat = target.minLat;
    var maxLat = target.maxLat;
    var minLon = target.minLon;
    var maxLon = target.maxLon;
    var zoom = target.zoom;
    // 与已有贴图取并集，跟随/HUD 优先复用自由视角大贴图，仅在需要时向外扩展
    if (_appliedTerrainMinLat != null) {
      minLat = math.min(minLat, _appliedTerrainMinLat!);
      maxLat = math.max(maxLat, _appliedTerrainMaxLat!);
      minLon = math.min(minLon, _appliedTerrainMinLon!);
      maxLon = math.max(maxLon, _appliedTerrainMaxLon!);
      zoom = math.max(zoom, _appliedImageryZoom);
    }
    _sendTerrainImageryWithBounds(
      minLat,
      maxLat,
      minLon,
      maxLon,
      zoom: zoom,
      upgrade: _appliedTerrainMinLat != null,
      force: force,
    );
    _lastTerrainImageryUpgradeTime = now;
  }

  void _scheduleImageryUpgradeForCamera(double radius) {
    _lastCameraRadius = radius;
    _cameraRadiusImageryDebounce?.cancel();
    _cameraRadiusImageryDebounce = Timer(const Duration(milliseconds: 400), () {
      if (!mounted || !_isWebViewReady || !widget.isVisible) return;
      _sendTerrainImageryForCamera(_lastCameraRadius ?? radius);
    });
  }

  void _sendTerrainImageryForCamera(double radius, {bool force = false}) {
    final level = _imageryLevelForRadius(radius);
    if (!force && !_needsImageryUpgradeForRadius(radius)) {
      _refreshWebViewImageryDisplay();
      return;
    }
    final now = DateTime.now();
    if (!force &&
        _lastTerrainImageryUpgradeTime != null &&
        now.difference(_lastTerrainImageryUpgradeTime!) <
            _imageryUpgradeMinInterval) {
      _refreshWebViewImageryDisplay();
      return;
    }
    final center = _resolveTerrainCenter();
    final cosLat = math.cos(center.lat * math.pi / 180).abs().clamp(0.01, 1.0);
    final halfLat = level.halfSpanDeg;
    final halfLon = halfLat / cosLat;
    _sendTerrainImageryWithBounds(
      center.lat - halfLat,
      center.lat + halfLat,
      center.lon - halfLon,
      center.lon + halfLon,
      zoom: level.zoom,
      upgrade: _appliedTerrainMinLat != null,
      force: force,
    );
    _lastTerrainImageryUpgradeTime = now;
  }

  void _applyCameraMode(_Live3DCameraMode mode) {
    if (_cameraMode == mode) return;
    setState(() => _cameraMode = mode);
    _runJs(
      'if(typeof window.setCameraViewMode==="function")window.setCameraViewMode("${mode.name}");',
    );
    // 切换自由/HUD/跟随时 WebView 内 WebGL 贴图偶发不刷新，主动恢复显示
    _runJs(
      'if(typeof window.refreshImageryIfMissing==="function")window.refreshImageryIfMissing();',
    );
    _scheduleWebViewVisibilityRefresh();
    // 切换视角时优先复用已有大贴图，仅在需要向前/向外扩展时才 reload
    _sendTerrainImageryForCurrentView(force: false);
  }

  void _syncCameraModeToWebView() {
    _runJs(
      'if(typeof window.setCameraViewMode==="function")window.setCameraViewMode("${_cameraMode.name}");',
    );
  }

  void _notifyWebViewBecameVisible() {
    _runJs(
      'if(typeof window.onLive3dBecameVisible==="function")window.onLive3dBecameVisible();',
    );
  }

  void _scheduleWebViewVisibilityRefresh() {
    for (final delayMs in [50, 200, 600, 1500]) {
      Future.delayed(Duration(milliseconds: delayMs), () {
        if (!mounted || !_isWebViewReady || !widget.isVisible) return;
        _notifyWebViewBecameVisible();
      });
    }
  }

  void _onBecameVisible() {
    _syncTrajectoryIfNeeded(force: true);
    _notifyWebViewBecameVisible();
    _scheduleWebViewVisibilityRefresh();
    // Offstage 保活时 WebView 内贴图纹理仍在，勿 clearImageryCache，否则每次都重新拼瓦片
    if (_appliedTerrainMinLat == null) {
      _sendTerrainImageryForCurrentView(force: true);
    } else {
      _refreshWebViewImageryDisplay();
      _sendTerrainImageryForCurrentView(force: false);
    }
    _startTerrainImageryPoll();
    final t = widget.telemetry;
    if (t != null) {
      _updateAircraftIfThrottled(t);
    }
    _requestKeyboardFocusIfNeeded();
    _scheduleTrajectoryRetry();
    _scheduleImageryRetry();
  }

  void _onBecameHidden() {
    _stopTerrainImageryPoll();
    _pendingTerrainMinLat = null;
    _pendingTerrainMaxLat = null;
    _pendingTerrainMinLon = null;
    _pendingTerrainMaxLon = null;
  }

  void _sendInitialPosition(TelemetryData t) {
    if (!_isWebViewReady || !_controllerAvailable) return;
    _lockedOriginLon ??= t.longitude;
    _lockedOriginLat ??= t.latitude;
    final altM = t.relativeAltitudeM;
    try {
      _runJs('''
        if (typeof window.setInitialPosition === 'function') {
          window.setInitialPosition(${t.longitude}, ${t.latitude}, $altM);
        }
      ''');
    } catch (e) {
      debugPrint('❌ [Live3DViewer] setInitialPosition 失败: $e');
    }
  }

  /// 无定位时设置默认中心（阳澄湖），便于仍显示贴图
  void _sendInitialPositionDefault() {
    if (!_isWebViewReady || !_controllerAvailable) return;
    try {
      _runJs('''
        if (typeof window.setInitialPosition === 'function') {
          window.setInitialPosition($_defaultCenterLon, $_defaultCenterLat, 0);
        }
      ''');
    } catch (e) {
      debugPrint('❌ [Live3DViewer] setInitialPosition 默认 失败: $e');
    }
  }

  void _lockOriginIfNeeded() {
    final path = widget.flightPath;
    if (path == null || path.isEmpty) {
      _lockedOriginLon = null;
      _lockedOriginLat = null;
      return;
    }
    _lockedOriginLon ??= path.first.longitude;
    _lockedOriginLat ??= path.first.latitude;
  }

  /// 发送历史轨迹到 3D 场景（至少 2 点，WGS84 + 相对高度米）
  void _sendTrajectory() {
    if (!_isWebViewReady || !_controllerAvailable) return;
    final path = widget.flightPath;
    final alts = widget.flightPathAltitudeM;
    if (path == null ||
        alts == null ||
        path.length < 2 ||
        path.length != alts.length) return;
    _lockOriginIfNeeded();
    try {
      final originLon = _lockedOriginLon ?? path.first.longitude;
      final originLat = _lockedOriginLat ?? path.first.latitude;
      final initialPosition = [originLon, originLat];
      final trajectory = <Map<String, dynamic>>[];
      for (int i = 0; i < path.length; i++) {
        trajectory.add({
          'position': [
            path[i].longitude,
            path[i].latitude,
            i < alts.length ? alts[i] : 0.0
          ],
          'timestamp': 0,
        });
      }
      final payload = jsonEncode({
        'initialPosition': initialPosition,
        'trajectory': trajectory,
        'liveMode': true,
        'lockOrigin': true,
        'groundAtZero': true,
      });
      _runJs(
        'if (typeof window.setTrajectory === "function") { window.setTrajectory($payload); }',
      );
      _lastTrajectorySentLength = path.length;
      _lastHandledFlightPathRevision = widget.flightPathRevision;
    } catch (e) {
      debugPrint('❌ [Live3DViewer] setTrajectory 失败: $e');
    }
  }

  void _syncTrajectoryIfNeeded({bool force = false}) {
    final path = widget.flightPath;
    final alts = widget.flightPathAltitudeM;
    if (path == null ||
        alts == null ||
        path.length < 2 ||
        path.length != alts.length) {
      return;
    }
    if (!force &&
        widget.flightPathRevision == _lastHandledFlightPathRevision &&
        path.length == _lastTrajectorySentLength) {
      return;
    }
    if (!force) {
      final newPoints = path.length - _lastTrajectorySentLength;
      final revisionChanged =
          widget.flightPathRevision != _lastHandledFlightPathRevision;
      if (!revisionChanged &&
          newPoints > 0 &&
          newPoints < _trajectoryMinNewPoints) {
        final lastSend = _lastTrajectorySendTime;
        if (lastSend != null &&
            DateTime.now().difference(lastSend) < _trajectoryResendInterval) {
          return;
        }
      }
    }
    _sendTrajectory();
    _lastTrajectorySendTime = DateTime.now();
  }

  /// 贴图 bounds 对齐网格，避免微小漂移触发重载
  ({double minLat, double maxLat, double minLon, double maxLon})
      _snapTerrainBounds(
    double minLat,
    double maxLat,
    double minLon,
    double maxLon,
  ) {
    const step = 0.002;
    double snapDown(double v) => (v / step).floor() * step;
    double snapUp(double v) => (v / step).ceil() * step;
    return (
      minLat: snapDown(minLat),
      maxLat: snapUp(maxLat),
      minLon: snapDown(minLon),
      maxLon: snapUp(maxLon),
    );
  }

  /// 以飞机为中心的最小贴图范围（不含整条轨迹，避免 bounds 过大卡死 WebView）
  ({double minLat, double maxLat, double minLon, double maxLon})
      _computeTerrainBounds() {
    final center = _resolveTerrainCenter();
    var minLat = center.lat - _minTerrainHalfSpanDeg;
    var maxLat = center.lat + _minTerrainHalfSpanDeg;
    var minLon = center.lon - _minTerrainHalfSpanDeg;
    var maxLon = center.lon + _minTerrainHalfSpanDeg;

    final t = widget.telemetry;
    if (t != null && _hasValidGps(t)) {
      minLat = math.min(minLat, t.latitude - _minTerrainHalfSpanDeg);
      maxLat = math.max(maxLat, t.latitude + _minTerrainHalfSpanDeg);
      minLon = math.min(minLon, t.longitude - _minTerrainHalfSpanDeg);
      maxLon = math.max(maxLon, t.longitude + _minTerrainHalfSpanDeg);
    }

    return _snapTerrainBounds(
      minLat - _terrainEdgePadding,
      maxLat + _terrainEdgePadding,
      minLon - _terrainEdgePadding,
      maxLon + _terrainEdgePadding,
    );
  }

  /// 航迹角（度，北为 0、顺时针）；静止时用机体 yaw。
  double _resolveFlightCourseDeg(TelemetryData t) {
    if (t.groundSpeed >= 0.5) {
      final cog = t.uomTrackCourseDeg;
      if (cog.isFinite && cog >= 0) return cog % 360;
    }
    return (t.yaw * 180.0 / math.pi) % 360;
  }

  /// 根据地速动态计算航向前方预加载角度（至少 2km）
  double _resolveAheadDeg(TelemetryData? t) {
    var aheadM = _minAheadMeters;
    if (t != null && t.groundSpeed >= 1.0) {
      aheadM = math.max(aheadM, t.groundSpeed * 75.0);
    }
    return aheadM / _metersPerDegLat;
  }

  /// 航向前方 2km 参考点是否已超出已加载贴图
  bool _needsForwardPrefetch() {
    final t = widget.telemetry;
    if (t == null || !_hasValidGps(t)) return false;
    final minLat = _appliedTerrainMinLat;
    final maxLat = _appliedTerrainMaxLat;
    final minLon = _appliedTerrainMinLon;
    final maxLon = _appliedTerrainMaxLon;
    if (minLat == null || maxLat == null || minLon == null || maxLon == null) {
      return true;
    }
    final courseRad = _resolveFlightCourseDeg(t) * math.pi / 180.0;
    final latRad = t.latitude * math.pi / 180.0;
    final cosLat = math.cos(latRad).abs().clamp(0.01, 1.0);
    final aheadDeg = _resolveAheadDeg(t);
    final aheadLat = t.latitude + math.cos(courseRad) * aheadDeg;
    final aheadLon = t.longitude + math.sin(courseRad) * aheadDeg / cosLat;
    const margin = 0.0015;
    return aheadLat > maxLat - margin ||
        aheadLat < minLat + margin ||
        aheadLon > maxLon - margin ||
        aheadLon < minLon + margin;
  }

  /// 沿飞行方向非对称扩展 bounds，前方多加载瓦片以覆盖视野。
  ({double minLat, double maxLat, double minLon, double maxLon})
      _applyDirectionalPrefetch(
    double minLat,
    double maxLat,
    double minLon,
    double maxLon,
  ) {
    final t = widget.telemetry;
    if (t == null || !_hasValidGps(t)) {
      return (minLat: minLat, maxLat: maxLat, minLon: minLon, maxLon: maxLon);
    }

    final courseDeg = _resolveFlightCourseDeg(t);
    final courseRad = courseDeg * math.pi / 180.0;
    final latRad = t.latitude * math.pi / 180.0;
    final cosLat = math.cos(latRad).abs().clamp(0.01, 1.0);

    final north = math.cos(courseRad);
    final east = math.sin(courseRad);

    final aheadDeg = _resolveAheadDeg(t);
    final aheadLat = aheadDeg * north;
    final aheadLon = aheadDeg * east / cosLat;
    final rearLat = _directionalRearDeg * north;
    final rearLon = _directionalRearDeg * east / cosLat;

    var outMinLat = minLat;
    var outMaxLat = maxLat;
    var outMinLon = minLon;
    var outMaxLon = maxLon;

    if (north >= 0) {
      outMaxLat = math.max(outMaxLat, maxLat + aheadLat.abs());
      outMinLat = math.min(outMinLat, minLat - rearLat.abs());
    } else {
      outMinLat = math.min(outMinLat, minLat - aheadLat.abs());
      outMaxLat = math.max(outMaxLat, maxLat + rearLat.abs());
    }
    if (east >= 0) {
      outMaxLon = math.max(outMaxLon, maxLon + aheadLon.abs());
      outMinLon = math.min(outMinLon, minLon - rearLon.abs());
    } else {
      outMinLon = math.min(outMinLon, minLon - aheadLon.abs());
      outMaxLon = math.max(outMaxLon, maxLon + rearLon.abs());
    }

    return (
      minLat: outMinLat,
      maxLat: outMaxLat,
      minLon: outMinLon,
      maxLon: outMaxLon,
    );
  }

  ({double lat, double lon}) _resolveTerrainCenter() {
    final t = widget.telemetry;
    final path = widget.flightPath;
    if (t != null && _hasValidGps(t)) {
      return (lat: t.latitude, lon: t.longitude);
    }
    if (path != null && path.isNotEmpty) {
      final last = path.last;
      return (lat: last.latitude, lon: last.longitude);
    }
    return (lat: _defaultCenterLat, lon: _defaultCenterLon);
  }

  double? get _refTerrainMinLat => _appliedTerrainMinLat;
  double? get _refTerrainMaxLat => _appliedTerrainMaxLat;
  double? get _refTerrainMinLon => _appliedTerrainMinLon;
  double? get _refTerrainMaxLon => _appliedTerrainMaxLon;

  /// 新 bounds 相对已加载区域是否有足够扩展
  bool _boundsExpandSignificantly(
      double minLat, double maxLat, double minLon, double maxLon) {
    final lastMin = _refTerrainMinLat;
    final lastMax = _refTerrainMaxLat;
    final lastMinLon = _refTerrainMinLon;
    final lastMaxLon = _refTerrainMaxLon;
    if (lastMin == null ||
        lastMax == null ||
        lastMinLon == null ||
        lastMaxLon == null) {
      return true;
    }
    const threshold = _boundsExpandStep * 0.85;
    return minLat < lastMin - threshold ||
        maxLat > lastMax + threshold ||
        minLon < lastMinLon - threshold ||
        maxLon > lastMaxLon + threshold;
  }

  /// 飞机是否接近已加载贴图边缘
  bool _isAircraftNearBoundary() {
    final t = widget.telemetry;
    if (t == null || !_hasValidGps(t)) return false;
    final lastMin = _refTerrainMinLat;
    final lastMax = _refTerrainMaxLat;
    final lastMinLon = _refTerrainMinLon;
    final lastMaxLon = _refTerrainMaxLon;
    if (lastMin == null ||
        lastMax == null ||
        lastMinLon == null ||
        lastMaxLon == null) {
      return true;
    }
    final lat = t.latitude;
    final lon = t.longitude;
    return lat < lastMin + _boundaryProximityThreshold ||
        lat > lastMax - _boundaryProximityThreshold ||
        lon < lastMinLon + _boundaryProximityThreshold ||
        lon > lastMaxLon - _boundaryProximityThreshold;
  }

  /// 接近边缘时沿飞行方向扩展已加载区域
  ({double minLat, double maxLat, double minLon, double maxLon})
      _expandBoundsIfNearBoundary(
    double minLat,
    double maxLat,
    double minLon,
    double maxLon,
  ) {
    final t = widget.telemetry;
    final refMin = _refTerrainMinLat;
    final refMax = _refTerrainMaxLat;
    final refMinLon = _refTerrainMinLon;
    final refMaxLon = _refTerrainMaxLon;
    if (t == null ||
        !_hasValidGps(t) ||
        refMin == null ||
        refMax == null ||
        refMinLon == null ||
        refMaxLon == null) {
      return (minLat: minLat, maxLat: maxLat, minLon: minLon, maxLon: maxLon);
    }

    var outMinLat = refMin;
    var outMaxLat = refMax;
    var outMinLon = refMinLon;
    var outMaxLon = refMaxLon;
    if (t.latitude < refMin + _boundaryProximityThreshold) {
      outMinLat = refMin - _boundsExpandStep;
    }
    if (t.latitude > refMax - _boundaryProximityThreshold) {
      outMaxLat = refMax + _boundsExpandStep;
    }
    if (t.longitude < refMinLon + _boundaryProximityThreshold) {
      outMinLon = refMinLon - _boundsExpandStep;
    }
    if (t.longitude > refMaxLon - _boundaryProximityThreshold) {
      outMaxLon = refMaxLon + _boundsExpandStep;
    }

    final courseDeg = _resolveFlightCourseDeg(t);
    final courseRad = courseDeg * math.pi / 180.0;
    final latRad = t.latitude * math.pi / 180.0;
    final cosLat = math.cos(latRad).abs().clamp(0.01, 1.0);
    final north = math.cos(courseRad);
    final east = math.sin(courseRad);
    final aheadLat = _boundsExpandStep * 1.6 * north;
    final aheadLon = _boundsExpandStep * 1.6 * east / cosLat;
    if (north >= 0) {
      outMaxLat = math.max(outMaxLat, refMax + aheadLat.abs());
    } else {
      outMinLat = math.min(outMinLat, refMin - aheadLat.abs());
    }
    if (east >= 0) {
      outMaxLon = math.max(outMaxLon, refMaxLon + aheadLon.abs());
    } else {
      outMinLon = math.min(outMinLon, refMinLon - aheadLon.abs());
    }

    return (
      minLat: math.min(minLat, outMinLat),
      maxLat: math.max(maxLat, outMaxLat),
      minLon: math.min(minLon, outMinLon),
      maxLon: math.max(maxLon, outMaxLon),
    );
  }

  bool _terrainBoundsEqual(
    double aMinLat,
    double aMaxLat,
    double aMinLon,
    double aMaxLon,
    double bMinLat,
    double bMaxLat,
    double bMinLon,
    double bMaxLon,
  ) {
    const eps = 1e-6;
    return (aMinLat - bMinLat).abs() < eps &&
        (aMaxLat - bMaxLat).abs() < eps &&
        (aMinLon - bMinLon).abs() < eps &&
        (aMaxLon - bMaxLon).abs() < eps;
  }

  /// 下发天地图影像贴图；[upgrade] 为 true 时 WebView 保留旧贴图直至新高清贴图拼完
  void _sendTerrainImageryWithBounds(
    double minLat,
    double maxLat,
    double minLon,
    double maxLon, {
    bool force = false,
    int zoom = 18,
    bool upgrade = false,
  }) {
    if (!_controllerAvailable) return;

    final base = _assetServerBase;
    if (base == null) {
      debugPrint('⚠️ [Live3DViewer] 本地资源服务未就绪，跳过地形贴图');
      return;
    }
    final urlTemplate = LocalAssetHttpServer.tiandituImageryProxyTemplate(
      base,
      layer: widget.mapLayerType == 0 ? 'img' : 'vec',
    );
    const subdomains = ['0'];
    final center = _resolveTerrainCenter();
    final payload = <String, dynamic>{
      'urlTemplate': urlTemplate,
      'minLat': minLat,
      'maxLat': maxLat,
      'minLon': minLon,
      'maxLon': maxLon,
      'centerLat': center.lat,
      'centerLon': center.lon,
      'zoom': zoom,
      'subdomains': subdomains,
      if (force) 'force': true,
      if (upgrade) 'upgrade': true,
    };
    try {
      debugPrint(
        '🗺️ [Live3DViewer] 下发地形贴图 proxy=$urlTemplate '
        'bounds=[$minLat,$maxLat,$minLon,$maxLon] zoom=$zoom',
      );
      _runJs(
        'if (typeof window.setTerrainImagery === "function") { window.setTerrainImagery(${jsonEncode(payload)}); }',
      );
    } catch (e) {
      debugPrint('❌ [Live3DViewer] setTerrainImagery 失败: $e');
    }
    _lastTerrainImageryTime = DateTime.now();
    _pendingTerrainMinLat = minLat;
    _pendingTerrainMaxLat = maxLat;
    _pendingTerrainMinLon = minLon;
    _pendingTerrainMaxLon = maxLon;
  }

  /// 仅在 bounds 显著变化或接近边界时下发贴图
  void _sendTerrainImageryIfNeeded({bool force = false}) {
    // 上一批瓦片仍在加载中，避免连续下发导致 WebView 卡死
    if (!force &&
        _pendingTerrainMinLat != null &&
        _appliedTerrainMinLat == null &&
        _lastTerrainImageryTime != null &&
        DateTime.now().difference(_lastTerrainImageryTime!) <
            const Duration(seconds: 45)) {
      return;
    }

    final nearBoundary = _isAircraftNearBoundary();
    final needsForward = _needsForwardPrefetch();
    final hasApplied = _appliedTerrainMinLat != null;

    if (!force && hasApplied && !nearBoundary && !needsForward) {
      return;
    }

    if (!force && _lastTerrainImageryTime != null) {
      final minInterval = (nearBoundary || needsForward)
          ? _terrainImageryBoundaryInterval
          : _terrainImageryMinInterval;
      if (DateTime.now().difference(_lastTerrainImageryTime!) < minInterval) {
        return;
      }
    }

    var bounds = _computeTerrainBounds();
    bounds = _applyDirectionalPrefetch(
      bounds.minLat,
      bounds.maxLat,
      bounds.minLon,
      bounds.maxLon,
    );

    if (hasApplied && (nearBoundary || needsForward)) {
      bounds = _expandBoundsIfNearBoundary(
        bounds.minLat,
        bounds.maxLat,
        bounds.minLon,
        bounds.maxLon,
      );
      bounds = _snapTerrainBounds(
        bounds.minLat,
        bounds.maxLat,
        bounds.minLon,
        bounds.maxLon,
      );
    }

    if (hasApplied &&
        !_boundsExpandSignificantly(
          bounds.minLat,
          bounds.maxLat,
          bounds.minLon,
          bounds.maxLon,
        ) &&
        !force) {
      return;
    }

    if (!force &&
        _pendingTerrainMinLat != null &&
        _terrainBoundsEqual(
          bounds.minLat,
          bounds.maxLat,
          bounds.minLon,
          bounds.maxLon,
          _pendingTerrainMinLat!,
          _pendingTerrainMaxLat!,
          _pendingTerrainMinLon!,
          _pendingTerrainMaxLon!,
        )) {
      return;
    }

    _sendTerrainImageryWithBounds(
      bounds.minLat,
      bounds.maxLat,
      bounds.minLon,
      bounds.maxLon,
      force: force,
    );
  }

  /// 有遥测即节流更新；定位达标时更新位置+姿态，未达标时仅更新 roll/pitch/yaw。
  void _updateAircraftIfThrottled(TelemetryData t) {
    final now = DateTime.now();
    if (_lastUpdateAircraftTime != null &&
        now.difference(_lastUpdateAircraftTime!) < _updateThrottle) {
      return;
    }
    _lastUpdateAircraftTime = now;
    _updateAircraft(t);
  }

  /// 定位达标时下发 position + 姿态；未达标时只下发 roll/pitch/yaw（3D 页不传 position 则保留原位置）。
  void _updateAircraft(TelemetryData t) {
    if (!_isWebViewReady || !_controllerAvailable) return;
    final rad2deg = 180.0 / math.pi;
    final rollDeg = t.roll * rad2deg;
    final pitchDeg = t.pitch * rad2deg;
    final yawDeg = t.yaw * rad2deg;
    final path = widget.flightPath;
    final trajectoryIndex =
        (path != null && path.isNotEmpty) ? path.length - 1 : 0;
    const throttle = 0.0;
    final hasValidGps = _hasValidGps(t);
    final String positionJson = hasValidGps
        ? 'position: [${t.longitude}, ${t.latitude}, ${t.relativeAltitudeM}],'
        : '';
    try {
      _runJs('''
        if (typeof window.updateAircraft === 'function') {
          window.updateAircraft({
            $positionJson
            roll: $rollDeg,
            pitch: $pitchDeg,
            yaw: $yawDeg,
            trajectoryIndex: $trajectoryIndex,
            throttle: $throttle
          });
        }
      ''');
    } catch (e) {
      debugPrint('❌ [Live3DViewer] updateAircraft 失败: $e');
    }
  }

  @override
  void dispose() {
    _initGeneration++;
    _stopTerrainImageryPoll();
    _cameraRadiusImageryDebounce?.cancel();
    _attachedImageryDebounce?.cancel();
    _initTimeoutTimer?.cancel();
    _pageLoadTimeoutTimer?.cancel();
    _winMsgSub?.cancel();
    _winMsgSub = null;
    // 延后释放：本帧 `wvw.Webview` element 尚未 unmount，见工具函数注释。
    final win = _winController;
    _winController = null;
    disposeWinWebviewDeferred(win);
    _keyboardFocusNode.dispose();
    super.dispose();
  }

  void _retryLoad() {
    _initGeneration++;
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
      _isWebView2RequiredError = false;
      _isWebViewReady = false;
      _initRetryCount = 0;
    });
    _initWebView();
  }

  @override
  void didUpdateWidget(Live3DViewer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isVisible && !oldWidget.isVisible) {
      if (!_controllerAvailable && !_hasError) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && widget.isVisible && !_controllerAvailable) {
            _initWebView();
          }
        });
      }
      _onBecameVisible();
    } else if (!widget.isVisible && oldWidget.isVisible) {
      _onBecameHidden();
    }
    if (!_isWebViewReady) return;
    if (widget.isVisible) {
      _syncTrajectoryIfNeeded();
      if (widget.telemetry != null) {
        _updateAircraftIfThrottled(widget.telemetry!);
      }
    }
    if (widget.viewToolbarTopPx != oldWidget.viewToolbarTopPx) {
      _applyChromeLayout();
    }
    if (widget.mapLayerType != oldWidget.mapLayerType && widget.isVisible) {
      _resetTerrainImageryState();
      _runJs(
        'if(typeof window.clearImageryCache==="function")window.clearImageryCache();',
      );
      _sendTerrainImageryIfNeeded(force: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context);
    final isEn =
        Localizations.localeOf(context).languageCode.toLowerCase() == 'en';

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
                  l10n?.inav3dLoadFailed ??
                      (isEn ? 'Failed to load 3D view' : AppText.ui('3D 加载失败')),
                  style: TextStyle(
                      color: scheme.onSurface,
                      fontSize: 20,
                      fontWeight: FontWeight.bold),
                ),
                if (_isWebView2RequiredError) ...[
                  const SizedBox(height: 16),
                  Text(
                    l10n?.inavWebView2Required ??
                        (isEn
                            ? '3D view requires WebView2 Runtime (Windows)'
                            : AppText.ui('3D 需要 WebView2 Runtime（Windows）')),
                    style: TextStyle(color: scheme.onSurface, fontSize: 13),
                    textAlign: TextAlign.center,
                  ),
                ] else if (_errorMessage != null) ...[
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.red.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(AgcRadius.sm),
                      border: Border.all(
                          color: Colors.red.withValues(alpha: 0.3), width: 1),
                    ),
                    child: Text(
                      _errorMessage!,
                      style: TextStyle(color: scheme.onSurface, fontSize: 13),
                      textAlign: TextAlign.left,
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    ElevatedButton.icon(
                      onPressed: _retryLoad,
                      icon: const Icon(Icons.refresh, size: 20),
                      label: Text(l10n?.retry ?? (isEn ? 'Retry' : AppText.tr('重试', 'Retry'))),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 24, vertical: 12),
                      ),
                    ),
                    if (widget.onSwitchToMap != null) ...[
                      const SizedBox(width: 12),
                      OutlinedButton.icon(
                        onPressed: widget.onSwitchToMap,
                        icon: const Icon(Icons.map, size: 20),
                        label: Text(isEn ? 'Switch to map' : AppText.tr('切换到地图', 'Switch to map')),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: scheme.onSurface,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 24, vertical: 12),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (!_controllerAvailable) {
      return Container(
        color: scheme.surface.withValues(alpha: 0.95),
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 16),
              Text(
                isEn ? 'Initializing 3D view...' : AppText.ui('正在初始化 3D 视图...'),
                style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 14),
              ),
            ],
          ),
        ),
      );
    }

    if (!_isWebViewReady) {
      _initTimeoutTimer?.cancel();
      _initTimeoutTimer = Timer(const Duration(seconds: 3), () {
        if (mounted && !_isWebViewReady && !_hasError) {
          setState(() => _isWebViewReady = true);
          Future.delayed(const Duration(milliseconds: 500), () {
            if (mounted) _applyInitialData();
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
                isEn ? 'Loading 3D scene...' : AppText.ui('正在加载3D场景...'),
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

    final viewPadding = MediaQuery.paddingOf(context);
    final topInset = viewPadding.top;
    final bottomInset = viewPadding.bottom;
    final viewModeTop = widget.viewToolbarTopPx ?? (topInset + 56);
    final viewModeRight = widget.viewModeControlRightPx ?? 12.0;
    final t = widget.telemetry;
    final rad2deg = 180.0 / math.pi;

    final viewModeSelector = Material(
      color: Colors.black.withValues(alpha: 0.55),
      borderRadius: BorderRadius.circular(AgcRadius.sm),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _ViewModeChip(
              label: isEn ? 'Free' : AppText.ui('自由'),
              icon: Icons.view_in_ar,
              selected: _cameraMode == _Live3DCameraMode.free,
              onTap: () => _applyCameraMode(_Live3DCameraMode.free),
            ),
            _ViewModeChip(
              label: 'HUD',
              icon: Icons.flight,
              selected: _cameraMode == _Live3DCameraMode.hud,
              onTap: () => _applyCameraMode(_Live3DCameraMode.hud),
            ),
            _ViewModeChip(
              label: isEn ? 'Chase' : AppText.ui('跟随'),
              icon: Icons.person,
              selected: _cameraMode == _Live3DCameraMode.chase,
              onTap: () => _applyCameraMode(_Live3DCameraMode.chase),
            ),
          ],
        ),
      ),
    );

    return SizedBox.expand(
      child: Stack(
        fit: StackFit.expand,
        children: [
          webViewChild,
          if (_shouldCaptureKeyboardForRc)
            Positioned.fill(
              child: IgnorePointer(
                child: Focus(
                  focusNode: _keyboardFocusNode,
                  autofocus: true,
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          if (widget.chromeOverlay != null)
            Positioned.fill(child: widget.chromeOverlay!),
          if (_cameraMode == _Live3DCameraMode.hud && t != null)
            Positioned.fill(
              child: Live3dHudOverlay(
                rollDeg: t.roll * rad2deg,
                pitchDeg: t.pitch * rad2deg,
                speedMs: t.groundSpeed,
                altitudeM: t.relativeAltitudeM,
                headingDeg: t.yaw * rad2deg,
                isEn: isEn,
              ),
            ),
          Positioned(
            top: viewModeTop,
            right: viewModeRight,
            child: viewModeSelector,
          ),
          if (widget.onSwitchToMap != null && !widget.suppressBuiltInMapReturn)
            Positioned(
              right: 12,
              bottom: 12 + bottomInset,
              child: _MapReturnButton(
                label: isEn ? 'Map' : AppText.ui('地图'),
                onPressed: widget.onSwitchToMap!,
              ),
            ),
        ],
      ),
    );
  }
}

class _ViewModeChip extends StatelessWidget {
  const _ViewModeChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color:
          selected ? Colors.white.withValues(alpha: 0.22) : Colors.transparent,
      borderRadius: BorderRadius.circular(6),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: Colors.white, size: 16),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MapReturnButton extends StatelessWidget {
  const _MapReturnButton({
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withValues(alpha: 0.55),
      borderRadius: BorderRadius.circular(10),
      elevation: 4,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.map_outlined, color: Colors.white, size: 20),
              const SizedBox(width: 6),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
