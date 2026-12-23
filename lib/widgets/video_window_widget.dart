import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';
import 'dart:async';
import 'dart:io' show Platform, File, Directory;
import 'package:flutter/services.dart';
import 'vlc_player_stub.dart';
import '../l10n/app_localizations.dart';
import '../config/app_theme.dart';
import '../config/app_performance_hints.dart';
import '../utils/map_tile_interaction_policy.dart';
import '../services/storage_service.dart';
import '../services/network_diagnostics.dart';
import '../utils/video_uri_validator.dart';
import '../utils/uvc_video_uri.dart';
import '../services/video_recording_service.dart';
import '../services/video/video_manager_provider.dart';
import '../services/video/video_telemetry_link_service.dart';
import '../services/video/video_backend_type.dart';
import '../services/video/dual_stream_thermal_manager.dart';
import '../services/video/gstreamer_runtime_diagnostic.dart';
import '../services/video/video_observability_service.dart';
import '../services/video/rtsp_options.dart';
import '../services/video/ios_native_rtsp_backend.dart';
import '../services/video/video_rtsp_auto_reconnect.dart';
import '../services/video/rtsp_video_backend.dart';
import '../services/video/video_frame_info.dart';
import '../services/video/video_snapshot_service.dart';
import 'thermal_gstreamer_rtsp_view.dart';
import 'frosted_glass.dart';
import 'gstreamer_rtsp_view.dart';
import 'ios_native_rtsp_view.dart';
import 'media_kit_rtsp_view.dart';
import '../utils/app_text.dart';
import '../theme/agc_tokens.dart';

/// 将 VLC/RTSP 原始错误转为用户可读的提示
String _formatRtspError(String? raw, AppLocalizations _) {
  if (raw == null || raw.isEmpty) return 'Video stream connection failed';
  final lower = raw.toLowerCase();
  if (lower.contains('timeout') ||
      lower.contains('超时') ||
      lower.contains('timed out')) {
    return 'Connection timed out. Please check RTSP address and network';
  }
  if (lower.contains('nothing to play') || lower.contains('no stream')) {
    return 'Cannot play stream. Please verify RTSP address';
  }
  if (lower.contains('cannot peek') || lower.contains('connection refused')) {
    return 'Network connection failed. Check address/port or try RTSP over TCP';
  }
  if (lower.contains('unreachable') ||
      lower.contains('network') && lower.contains('error')) {
    return 'Network unreachable. Please check device network connection';
  }
  if (lower.contains('malformed') ||
      lower.contains('invalid') ||
      lower.contains('parse')) {
    return 'Invalid RTSP address format. Please verify input';
  }
  // Connection reset by peer：服务器主动断开，常见于 H.265/传输协商不兼容
  if (lower.contains('connection reset') ||
      lower.contains('reset by peer') ||
      lower.contains('recvfrom') && lower.contains('error')) {
    return 'RTSP connection was reset by the server. Try H.264, enable RTSP over TCP, and ensure both devices are on the same network';
  }
  if (lower.contains('unknown error') ||
      lower.contains('an unknown error occurred')) {
    return 'RTSP connection failed. If QGC works but AGC fails, try H.264 or enable RTSP over TCP';
  }
  return 'Video playback error: $raw';
}

/// 视频窗口状态
enum VideoWindowState {
  normal, // 正常显示
  minimized, // Minimize
  fullscreen, // 全屏
}

/// 视频窗口组件
class VideoWindowWidget extends StatefulWidget {
  final ValueChanged<bool>? onFullscreenChanged; // 全屏状态变化回调
  final ValueChanged<bool>? onMinimizedChanged; // Minimize状态变化回调
  final bool? forceNormal; // 强制显示为正常窗口（小窗口模式），用于地图全屏时
  final bool? preventMinimize; // 阻止Minimize（当地图已Minimize时）
  final VoidCallback? onDoubleTap; // 双击回调（用于全屏时切换UI覆盖层显示）
  /// 地图全屏时视频为小窗：点击可切换与地图的全屏布局
  final VoidCallback? onSwapWithMapLayout;

  const VideoWindowWidget({
    super.key,
    this.onFullscreenChanged,
    this.onMinimizedChanged,
    this.forceNormal,
    this.preventMinimize,
    this.onDoubleTap,
    this.onSwapWithMapLayout,
  });

  @override
  State<VideoWindowWidget> createState() => VideoWindowWidgetState();
}

class VideoWindowWidgetState extends State<VideoWindowWidget> {
  /// 父级（如系统返回键）请求退出视频全屏时调用。
  void exitFullscreenFromParent() {
    if (_windowState != VideoWindowState.fullscreen) return;
    setState(() {
      _windowState = VideoWindowState.normal;
      _snapWindowSizeToVideoAspect();
    });
    widget.onFullscreenChanged?.call(false);
    _syncVideoWindowStateToAndroid();
    _scheduleDirectSurfaceLayoutSync();
  }
  VideoWindowState _windowState = VideoWindowState.normal;
  final StorageService _storageService = StorageService();

  // 窗口位置和大小
  Offset _position = const Offset(0, 0); // 左下角位置，屏幕最左下角（x=0, bottom=0）
  Size _size = const Size(240, 135); // 默认 16:9，收到真实分辨率后会再对齐
  late final ValueNotifier<Offset> _positionNotifier;
  late final ValueNotifier<Size> _sizeNotifier;
  late final Listenable _videoGeometryListenable;
  Timer? _videoGeometryPersistTimer;
  static const Size _defaultMinSize = Size(160, 120); // 最小大小
  static const Size _defaultMaxSize = Size(800, 600); // 最大大小

  void _publishVideoPosition(Offset value) {
    _position = value;
    if (_positionNotifier.value != value) {
      _positionNotifier.value = value;
    }
  }

  void _publishVideoSize(Size value) {
    _size = value;
    if (_sizeNotifier.value != value) {
      _sizeNotifier.value = value;
    }
  }

  // 缓存视频内容 widget，避免频繁重建
  Widget? _cachedVideoContent;
  String? _cachedVideoContentKey; // 用于判断是否需要重新构建

  // 直接 SurfaceView 是否已创建（Android 11 专用）
  bool _directSurfaceViewCreated = false;

  // 视频宽高比（用于自动调整窗口大小）
  double? _videoAspectRatio; // width / height
  double? _thermalVideoAspectRatio;

  double? get _knownVideoAspectRatio {
    final ar = _videoAspectRatio;
    if (ar != null && ar > 0 && ar.isFinite) return ar;
    return null;
  }

  double? get _knownThermalVideoAspectRatio {
    final ar = _thermalVideoAspectRatio;
    if (ar != null && ar > 0 && ar.isFinite) return ar;
    return _knownVideoAspectRatio;
  }

  void _onNativeVideoSizeChanged(int width, int height) {
    _onVideoRatioChanged(width, height);
  }

  void _onThermalVideoSizeChanged(int width, int height) {
    if (width <= 0 || height <= 0) return;
    final aspectRatio = width / height;
    if (_thermalVideoAspectRatio != aspectRatio && mounted) {
      setState(() {
        _thermalVideoAspectRatio = aspectRatio;
        debugPrint(
            '📐 [热成像] 视频比例更新: ${width}x$height (比例: ${aspectRatio.toStringAsFixed(2)})');
      });
    }
  }

  // 拖动相关
  bool _isDragging = false;
  Offset _dragStartPosition = Offset.zero;
  Offset _dragStartOffset = Offset.zero;

  // 缩放相关（只支持等比例缩放）
  bool _isProportionalResizing = false;
  Offset _resizeStartPosition = Offset.zero;
  Size _resizeStartSize = Size.zero;

  // 视频源类型
  Size _resolveMinSize(Size screenSize) {
    final isPortrait = screenSize.height > screenSize.width;
    if (isPortrait) {
      return const Size(128, 96);
    }
    return _defaultMinSize;
  }

  Size _resolveMaxSize(Size screenSize) {
    final isPortrait = screenSize.height > screenSize.width;
    if (isPortrait) {
      return Size(screenSize.width * 0.92, screenSize.height * 0.45);
    }
    return Size(screenSize.width * 0.9, screenSize.height * 0.9);
  }

  Future<void> _restoreVideoWindowGeometry() async {
    await _storageService.init();
    final geo = _storageService.getVideoWindowGeometry();
    if (geo == null || !mounted) return;
    _publishVideoSize(Size(geo.width, geo.height));
    _publishVideoPosition(Offset(geo.left, geo.bottom));
    if (mounted) setState(() {});
    _scheduleDirectSurfaceLayoutSync();
  }

  void _schedulePersistVideoWindowGeometry() {
    _videoGeometryPersistTimer?.cancel();
    _videoGeometryPersistTimer = Timer(const Duration(milliseconds: 400), () {
      unawaited(_persistVideoWindowGeometry());
    });
  }

  Future<void> _persistVideoWindowGeometry() async {
    _videoGeometryPersistTimer?.cancel();
    _videoGeometryPersistTimer = null;
    await Future<void>.delayed(Duration.zero);
    await _storageService.setVideoWindowGeometry(
      width: _size.width,
      height: _size.height,
      left: _position.dx,
      bottom: _position.dy,
    );
  }

  double get _effectiveVideoAspectRatioForResize {
    return _knownVideoAspectRatio ??
        (_resizeStartSize.height > 0
            ? _resizeStartSize.width / _resizeStartSize.height
            : 16 / 9);
  }

  /// 在 min/max 范围内按宽高比 clamp，避免宽、高分别 clamp 导致拉伸。
  Size _clampSizeToAspectRatio(
    Size desired,
    Size minSize,
    Size maxSize,
    double aspectRatio,
  ) {
    if (aspectRatio <= 0 || !aspectRatio.isFinite) {
      return Size(
        desired.width.clamp(minSize.width, maxSize.width),
        desired.height.clamp(minSize.height, maxSize.height),
      );
    }
    var w = desired.width;
    var h = w / aspectRatio;
    if (w < minSize.width) {
      w = minSize.width;
      h = w / aspectRatio;
    }
    if (h < minSize.height) {
      h = minSize.height;
      w = h * aspectRatio;
    }
    if (w > maxSize.width) {
      w = maxSize.width;
      h = w / aspectRatio;
    }
    if (h > maxSize.height) {
      h = maxSize.height;
      w = h * aspectRatio;
    }
    return Size(w, h);
  }

  /// 热成像 PIP：由宽度 + 视频宽高比推导高度（含标题栏）。
  Size _thermalPipSizeForWidth(
    double width, {
    required double headerH,
    required double minW,
    required double maxW,
    required double minVideoH,
    required double maxVideoH,
  }) {
    final aspect =
        _knownThermalVideoAspectRatio ?? _knownVideoAspectRatio ?? 16 / 9;
    var pipW = width.clamp(minW, maxW);
    var videoH = pipW / aspect;
    if (videoH > maxVideoH) {
      videoH = maxVideoH;
      pipW = (videoH * aspect).clamp(minW, maxW);
      videoH = pipW / aspect;
    }
    if (videoH < minVideoH) {
      videoH = minVideoH;
      pipW = (videoH * aspect).clamp(minW, maxW);
      videoH = pipW / aspect;
    }
    return Size(pipW, headerH + videoH);
  }

  String? _videoSourceType;
  String? _rtspUrl;
  Map<String, dynamic>? _openIpcSettings;
  String? _openIpcRtspUrl; // OpenIpc 转发的 RTSP URL
  String? _thermalRtspUrl;
  bool _thermalPipEnabled = false;
  VlcPlayerController? _thermalVlcController;

  /// Android 热成像 PIP：仅 GStreamer（ExoPlayer 已停用）
  bool _thermalUseExoAndroid = false;

  /// 热成像 PIP 第二路 GStreamer（Windows / Android）
  bool _thermalUseGStreamerNative = false;
  Timer? _thermalGstFrameWatchdog;
  String? _thermalActiveUrl;
  bool _thermalInitialized = false;
  String? _thermalError;

  /// 主画面与热成像画中画是否已交换 RTSP 源
  bool _primaryThermalSourcesSwapped = false;

  /// 热成像画中画在视频窗口内的位置（right / bottom 边距，单位 px）
  Offset _thermalPipInset = const Offset(8, 8);
  Size _thermalPipSize = const Size(176, 114);
  static const double _videoControlBarHeight = 40;
  static const double _overlayButtonSize = 34;
  static const double _overlayIconSize = 18;
  Offset _thermalPipDragStartGlobal = Offset.zero;
  Offset _thermalPipDragStartInset = Offset.zero;
  Offset _thermalPipResizeStartGlobal = Offset.zero;
  Size _thermalPipResizeStartSize = Size.zero;
  Offset _thermalPipResizeStartInset = Offset.zero;

  // 视频播放器控制器
  VlcPlayerController? _vlcController;
  bool _isVideoInitialized = false;
  String? _videoError;
  Timer? _vlcInitTimeoutTimer; // RTSP(VLC) 初始化超时保护

  // Android 直接解码模式
  int? _androidTextureId; // Android 11 OpenIPC：Flutter Texture
  int? _androidViewId; // Platform View ID
  bool _useDirectDecode = false;
  bool _useTextureWidget =
      false; // Android 11 上使用 Texture Widget，而不是 WindowManager SurfaceView
  int? _androidSdkInt; // Android SDK 版本号
  bool _useAndroidView = true; // 是否使用 AndroidView（Android 11 上为 false，在启动时确定）

  // 计算属性：简化 Android 11 判断
  // 计算属性：简化 Android 11 判断
  // 注意：不依赖 _useDirectDecode，因为 Android 11 的判断应该只基于 SDK 版本
  bool get _isAndroid11 => _androidSdkInt != null && _androidSdkInt! <= 30;

  // 防止重复启动视频流的标志
  bool _isVideoStreamStarting = false; // 视频流是否正在启动
  bool _isVideoStreamStarted = false; // 视频流是否已启动
  bool _vlcChannelUnavailable = false; // VLC 平台通道不可用（避免重复重试刷屏）

  /// 是否显示 Flutter 视频控制条（与当前**展示**为小窗/全屏一致，而非仅看 _windowState）。
  bool _showFlutterVideoOverlayForMode(bool displayedAsFullscreen) {
    if (!displayedAsFullscreen) {
      return true;
    }
    // Android 11 Texture 路径：全屏也显示与高版本相同的顶部栏
    if (!_useAndroidView && Platform.isAndroid) {
      return true;
    }
    if (_vlcController != null) {
      return true;
    }
    if (_useAndroidView) {
      return true;
    }
    if (!(_isVideoStreamStarted || _isVideoInitialized)) {
      return false;
    }
    if (Platform.isWindows) {
      return VideoManagerProvider().getEffectiveBackendType() ==
          VideoBackendType.gstreamer;
    }
    if (Platform.isAndroid &&
        _videoSourceType == 'rtsp' &&
        VideoManagerProvider().shouldUseNativeBackend()) {
      return true;
    }
    if ((Platform.isIOS || Platform.isMacOS) &&
        _videoSourceType == 'rtsp' &&
        VideoManagerProvider().getEffectiveBackendType() ==
            VideoBackendType.iosNative) {
      return true;
    }
    return false;
  }

  /// Android ExoPlayer/GStreamer RTSP：由 Flutter 处理拖动/缩放（非 OpenIpc 原生 Surface）
  /// Android 11 WindowManager 路径也走 Flutter 拖动/缩放，与高版本同一套手柄。
  bool _useFlutterDragGestures({required bool fullscreen}) {
    if (fullscreen) return false;
    if (!_useAndroidView) return true;
    return Platform.isAndroid &&
        _videoSourceType == 'rtsp' &&
        VideoManagerProvider().shouldUseNativeBackend();
  }

  /// WindowManager 覆盖层：仅 Texture 创建失败时的回退。Texture 出画时 HUD 可叠在画面上。
  bool get _usesDirectSurfaceView =>
      Platform.isAndroid && !_useAndroidView && !_useTextureWidget;

  bool get _isDirectSurfaceMinimized =>
      _windowState == VideoWindowState.minimized && widget.forceNormal != true;

  void _scheduleDirectSurfaceLayoutSync() {
    if (!_usesDirectSurfaceView || _directSurfaceSyncScheduled) return;
    _directSurfaceSyncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _directSurfaceSyncScheduled = false;
      if (!mounted) return;
      final ctx = _directSurfaceLayoutKey.currentContext;
      if (ctx != null) {
        unawaited(_syncDirectSurfaceViewFromLayout(ctx));
      }
    });
  }

  Future<void> _syncDirectSurfaceViewFromLayout(BuildContext layoutContext) async {
    if (!mounted || !_usesDirectSurfaceView) return;
    if (!layoutContext.mounted) return;

    if (_isDirectSurfaceMinimized) {
      try {
        await _openIpcChannel.invokeMethod('updateVideoWindowState', {
          'state': 'minimized',
        });
      } catch (e) {
        debugPrint('❌ [视频窗口] 最小化同步失败: $e');
      }
      return;
    }

    final box = layoutContext.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || box.size.width < 1 || box.size.height < 1) {
      if (_directSurfaceLayoutRetry < 30) {
        _directSurfaceLayoutRetry++;
        debugPrint(
            '⚠️ [视频窗口] 画面区 RenderBox 无效，下一帧重试 ($_directSurfaceLayoutRetry)');
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _usesDirectSurfaceView) {
            _scheduleDirectSurfaceLayoutSync();
          }
        });
      }
      return;
    }
    _directSurfaceLayoutRetry = 0;

    final origin = box.localToGlobal(Offset.zero);
    final dpr = MediaQuery.of(layoutContext).devicePixelRatio;
    final physicalX = (origin.dx * dpr).round();
    final physicalY = (origin.dy * dpr).round();
    final physicalWidth = (box.size.width * dpr).round().clamp(1, 100000);
    final physicalHeight = (box.size.height * dpr).round().clamp(1, 100000);

    try {
      if (!_directSurfaceViewCreated) {
        await _openIpcChannel.invokeMethod('createDirectSurfaceView', {
          'x': physicalX,
          'y': physicalY,
          'width': physicalWidth,
          'height': physicalHeight,
          'density': dpr,
        });
        _directSurfaceViewCreated = true;
        _androidViewId = -1;
        debugPrint(
            '✅ [视频窗口] 直接 SurfaceView 已创建: ($physicalX,$physicalY) ${physicalWidth}x$physicalHeight');
      } else {
        await _openIpcChannel.invokeMethod('updateDirectSurfaceView', {
          'x': physicalX,
          'y': physicalY,
          'width': physicalWidth,
          'height': physicalHeight,
          'density': dpr,
        });
      }
    } catch (e) {
      debugPrint('❌ [视频窗口] 同步直接 SurfaceView 失败: $e');
      _directSurfaceViewCreated = false;
    }
  }

  // 用于获取整个视频窗口（Container）位置的 GlobalKey（方案2：直接 SurfaceView）
  // 设置在 Container 上，用于获取整个视频窗口在屏幕上的绝对位置和大小
  final GlobalKey _videoWindowKey = GlobalKey();
  /// 画面区 LayoutBuilder（控制条下方），原生 SurfaceView 跟这块矩形对齐。
  final GlobalKey _directSurfaceLayoutKey = GlobalKey();
  bool _directSurfaceSyncScheduled = false;
  int _directSurfaceLayoutRetry = 0;

  // 用于强制重建 AndroidView 的计数器（当 Surface 未创建时）
  // 通过改变 ValueKey 的值来强制重建 Widget

  // 帧率统计
  int _frameCount = 0; // 帧计数器
  DateTime? _videoStreamStartTime; // 视频流启动时间（用于超时检测）
  int _retryCount = 0; // 重试次数（防止无限循环）
  static const int _maxRetryCount = 3; // 最大重试次数
  double _currentFps = 0.0; // 当前帧率
  DateTime _lastFpsUpdateTime = DateTime.now(); // 上次帧率更新时间
  Timer? _fpsTimer; // 帧率统计定时器
  /// OpenIPC 硬解路径由 native 推送 currentFPS；GStreamer/VLC 用帧计数估算
  bool _useNativeDecoderFps = false;
  Timer? _rtspFramePollTimer; // GStreamer RTSP：从原生拉取帧计数
  Timer? _gstreamerStartWatchdog; // GStreamer 启动卡住时重置 _isVideoStreamStarting
  Timer? _uvcZeroFrameWatchdog; // UVC：已启动但长时间 0 帧时切换 ahcsrc 候选
  int _uvcPlaybackCandidateIndex = 0;
  Timer? _deferredVideoStartTimer;
  VideoRtspAutoReconnect? _rtspAutoReconnect; // QGC 风格 RTSP 无帧/断流自动重连
  bool _hasReceivedFpsData = false; // 是否曾经收到过FPS数据（用于判断视频是否真的在运行）
  int _rtspReconnectAttempt = 0;

  /// RTSP 连续重连上限（收到画面即清零）。约 2.5 分钟后停止，
  /// 避免相机不在线时每 8 秒重建一条 GStreamer 管线。
  static const int _kMaxRtspReconnectAttempts = 20;
  int _videoStartGeneration = 0;
  final Map<String, DateTime> _lastVideoLogAt = {};

  static const MethodChannel _rtspGstreamerChannel =
      MethodChannel('com.agc.groundcontrol/rtsp_gstreamer');

  // UVC（USB 摄像头/采集卡）在 Windows/Android 上同样走原生 GStreamer 管线，
  // 帧计数只能通过 pullFrameCount 拿到；若此处仅限 rtsp，UVC 会永远 FPS=0，
  // 导致状态卡在「连接中」并触发「未收到画面」误报。
  bool get _usesNativeRtspStats =>
      (_videoSourceType == 'rtsp' || _videoSourceType == 'uvc') &&
      VideoManagerProvider().shouldUseNativeBackend() &&
      (Platform.isWindows || Platform.isAndroid);

  // WfbNgLink 状态缓存（避免频繁调用 getWfbNgLinkStatus）
  bool? _cachedWfbNgLinkIsRunning; // 缓存的 WfbNgLink 运行状态
  bool _openIpcStartupTimeoutInProgress = false; // 避免 FPS 看门狗并发触发停流重试
  DateTime? _lastWfbNgLinkStatusCheck; // 上次检查 WfbNgLink 状态的时间
  static const Duration _wfbNgLinkStatusCacheDuration =
      Duration(seconds: 5); // 状态缓存有效期（5秒）

  // 延迟统计
  double _totalLatency = 0.0; // 总延迟（毫秒），包括解析、等待输入缓冲区、硬件解码

  // 视频连接状态
  String _connectionStatus = ''; // 连接状态文本
  Color _connectionStatusColor = Colors.red; // 连接状态颜色
  int _lastOverlayFpsTenths = -1;

  bool _isRecording = false;
  final VideoRecordingService _recordingService = VideoRecordingService();

  // MethodChannel for USB network detection
  static const MethodChannel _usbNetworkChannel =
      MethodChannel('com.agc.groundcontrol/usb_network');

  // MethodChannel for OpenIpc video
  static const MethodChannel _openIpcChannel =
      MethodChannel('com.agc.groundcontrol/openipc');

  // 原生 RTSP 后端（ExoPlayer/GStreamer）
  RtspVideoBackend? _rtspBackend;
  StreamSubscription<VideoFrameInfo>? _rtspBackendFrameSubscription;
  StreamSubscription<String>? _rtspBackendErrorSubscription;

  /// GStreamer 不可用（Windows 未编译或运行时缺失）时，本会话内自动回退到 VLC（仅 Windows）
  bool _gstreamerUnavailableFallbackToVlc = false;

  bool _androidBackendMismatchHintShown = false;

  /// Android RTSP / USB 视频走 GStreamer 原生（与 QGC GstVideoReceiver 一致）
  bool _androidRtspUseGstreamerNative() {
    if (!Platform.isAndroid) return false;
    if (_videoSourceType == 'uvc') return true;
    if (_videoSourceType != 'rtsp') return false;
    final type = VideoManagerProvider().getEffectiveBackendType();
    if (type == VideoBackendType.vlc || type == VideoBackendType.exoplayer) {
      return false;
    }
    if (type != VideoBackendType.gstreamer && type != VideoBackendType.auto) {
      return false;
    }
    return VideoManagerProvider.androidGstreamerRuntimeAvailable;
  }

  // MethodChannel for video surface (用于检查 Surface 状态)
  static const MethodChannel _videoSurfaceChannel =
      MethodChannel('com.agc.groundcontrol/video_surface');

  String _statusDisconnectedText = '';
  String _statusConnectedText = '';
  String _statusConnectingText = '';
  String _statusStartingText = '';
  String _statusErrorText = '';

  String _tvText(BuildContext context,
      {required String zh, required String en}) {
    final isZh = Localizations.localeOf(context)
        .languageCode
        .toLowerCase()
        .startsWith('zh');
    return isZh ? zh : en;
  }

  // Surface 检查定时器（方案3：定期检查并自动恢复）
  Timer? _surfaceCheckTimer;
  int _viewKeyCounter = 0; // 用于强制重建 AndroidView
  DateTime? _lastRecreateTime; // 上次重建 AndroidView 的时间（避免频繁重建）

  // UDP 接收器（使用 Flutter 库）
  // 注意：当前使用 Android 原生 UDP Socket，此接收器保留用于未来扩展
  // final OpenIpcUdpReceiver _udpReceiver = OpenIpcUdpReceiver();

  /// 设置视频比例监听器
  void _setupVideoRatioListener() {
    // 监听来自 Android 端的视频比例变化事件和解码统计信息
    // Android 端会通过 MethodChannel 的 invokeMethod 发送事件
    _openIpcChannel.setMethodCallHandler((call) async {
      if (call.method == 'onVideoRatioChanged') {
        final args = call.arguments as Map<dynamic, dynamic>?;
        if (args != null) {
          final width = args['width'] as int?;
          final height = args['height'] as int?;
          if (width != null && height != null && width > 0 && height > 0) {
            debugPrint('📐 [视频窗口] 收到视频比例: ${width}x$height');
            _onVideoRatioChanged(width, height);
          }
        }
      } else if (call.method == 'onDecodingInfoChanged') {
        final args = call.arguments as Map<dynamic, dynamic>?;
        if (args != null) {
          final fps = args['currentFPS'] as double?;
          final avgParsingTime = args['avgParsingTime_ms'] as double?;
          final avgWaitForInputBTime =
              args['avgWaitForInputBTime_ms'] as double?;
          final avgHWDecodingTime = args['avgHWDecodingTime_ms'] as double?;
          // 优化：减少日志输出频率，只在调试模式下或FPS变化时打印
          if (kDebugMode && (fps == null || fps != _currentFps)) {
            debugPrint(
                '📊 [视频窗口] 收到解码统计信息: FPS=$fps, 延迟=${avgParsingTime ?? 0}ms+${avgWaitForInputBTime ?? 0}ms+${avgHWDecodingTime ?? 0}ms');
          }
          if (mounted) {
            setState(() {
              if (fps != null) {
                _useNativeDecoderFps = true;
                // 更新帧率（从 Android 端获取的真实帧率，即使为 0 也更新）
                _currentFps = fps;
                // 如果FPS > 0，标记已收到FPS数据
                if (fps > 0) {
                  _hasReceivedFpsData = true;
                }
              }
              // 计算总延迟（毫秒）
              if (avgParsingTime != null &&
                  avgWaitForInputBTime != null &&
                  avgHWDecodingTime != null) {
                _totalLatency =
                    avgParsingTime + avgWaitForInputBTime + avgHWDecodingTime;
              }
              // 更新连接状态
              _updateConnectionStatus();

              // 修复：Android 11 上也需要同步状态（包括FPS和延迟信息）
              // 这样SurfaceView的覆盖层才能正确刷新
              // 注意：全屏或Minimize时，只同步FPS和延迟信息，不更新位置、大小和状态
              if (!_useAndroidView &&
                  _directSurfaceViewCreated &&
                  _androidViewId == -1) {
                _syncVideoWindowStateToAndroid();
              } else if (_useAndroidView) {
                _syncVideoWindowStateToAndroid();
              }
            });
          }
        }
      } else if (call.method == 'onDirectSurfaceViewPositionChanged') {
        // 方案3：Android 端拖动/缩放完成后，通知 Flutter 端更新位置和大小
        final args = call.arguments as Map<dynamic, dynamic>?;
        if (args != null && !_useAndroidView) {
          // 关键修复：Android 端传递的是逻辑像素坐标（已经除以 devicePixelRatio）
          final logicalX = (args['x'] as num?)?.toDouble() ?? 0.0;
          final logicalY = (args['y'] as num?)?.toDouble() ?? 0.0;
          final logicalWidth =
              (args['width'] as num?)?.toDouble() ?? _size.width;
          final logicalHeight =
              (args['height'] as num?)?.toDouble() ?? _size.height;

          // 获取屏幕尺寸，计算 Flutter 坐标
          final mediaQuery = MediaQuery.of(context);
          final screenSize = mediaQuery.size;

          // 关键修复：Android 端的坐标系统是左上角为原点，Y 轴向下
          // Flutter 的 Positioned 使用 left 和 bottom，bottom 是从底部向上的距离
          // 所以需要转换：bottom = screenHeight - (y + height)
          _publishVideoPosition(
              Offset(logicalX, screenSize.height - logicalY - logicalHeight));
          _publishVideoSize(Size(logicalWidth, logicalHeight));
          if (mounted) setState(() {});

          debugPrint(
              '✅ [视频窗口] Android 端位置已更新（逻辑像素）: ($logicalX, $logicalY), 大小: ${logicalWidth}x$logicalHeight');
          debugPrint(
              '✅ [视频窗口] Flutter 端位置已更新: left=${_position.dx}, bottom=${_position.dy}, 大小: $_size');
          debugPrint('✅ [视频窗口] 屏幕尺寸: ${screenSize.width}x${screenSize.height}');
        }
      } else if (call.method == 'onDirectSurfaceViewDoubleTap') {
        // 双击事件（全屏时切换UI覆盖层显示/隐藏）
        debugPrint('👆👆 [视频窗口] 收到双击事件（SurfaceView全屏时）');
        if (_windowState == VideoWindowState.fullscreen) {
          // 触发双击回调，让主屏幕切换UI覆盖层显示/隐藏
          widget.onDoubleTap?.call();
        }
      } else if (call.method == 'onDirectSurfaceViewStateChanged') {
        // 方案2：Android 端按钮点击后，通知 Flutter 端更新状态
        final args = call.arguments as Map<dynamic, dynamic>?;
        if (args != null && !_useAndroidView) {
          final state = args['state'] as String?;
          if (state != null) {
            setState(() {
              if (state == 'minimized') {
                _windowState = VideoWindowState.minimized;
                widget.onMinimizedChanged?.call(true);
              } else if (state == 'fullscreen') {
                _windowState = VideoWindowState.fullscreen;
                widget.onFullscreenChanged?.call(true);
              } else if (state == 'normal') {
                _windowState = VideoWindowState.normal;
                widget.onFullscreenChanged?.call(false);
              }
            });
            debugPrint('✅ [视频窗口] Android 端状态已更新: $state');
          }
        }
      } else if (call.method == 'onVideoRestarted') {
        // 处理视频流重新启动事件（重置网卡后触发）
        final args = call.arguments as Map<dynamic, dynamic>?;
        final success = args?['success'] as bool? ?? false;
        final message = args?['message'] as String? ?? '';

        debugPrint('🔄 [视频窗口] 收到视频流重新启动事件: success=$success, message=$message');

        if (success) {
          // 重置视频流状态，允许重新启动
          _isVideoStreamStarted = false;
          _isVideoStreamStarting = false;
          _videoStreamStartTime = null;
          _retryCount = 0; // 重置重试次数
          _hasReceivedFpsData = false; // 重置FPS数据接收标志
          _currentFps = 0.0; // 重置帧率

          debugPrint('✅ [视频窗口] 视频流状态已重置，准备重新启动');

          // 如果视频开关已开启且是OpenIpc源，触发重新启动
          if (mounted &&
              _storageService.isVideoEnabled() &&
              _videoSourceType == 'openipc') {
            // 延迟一小段时间后重新启动，确保Android端完全准备好
            Future.delayed(const Duration(milliseconds: 300), () {
              if (mounted &&
                  _storageService.isVideoEnabled() &&
                  !_isVideoStreamStarted &&
                  !_isVideoStreamStarting) {
                debugPrint('🔄 [视频窗口] 触发视频流重新启动（重置网卡后）');
                _startVideoStream();
              }
            });
          } else {
            debugPrint('💡 [视频窗口] 视频开关未开启或不是OpenIpc源，跳过重新启动');
          }
        } else {
          debugPrint('⚠️ [视频窗口] 视频流重新启动失败: $message');
        }
        // 注意：已移除 onUsbPermissionAlreadyGranted 处理，不再显示"USB权限已授予"弹窗
        // 只有在权限真正需要申请时，系统才会弹出权限对话框
      } else if (call.method == 'onWfbNgLinkInitFailed') {
        // 处理 WfbNgLink 初始化失败事件
        final args = call.arguments as Map<dynamic, dynamic>?;
        final reason = args?['reason'] as String? ??
            _tvText(context, zh: AppText.tr('未知原因', 'Unknown reason'), en: 'Unknown reason');
        final message = args?['message'] as String? ??
            _tvText(context,
                zh: AppText.ui('WfbNgLink 初始化失败'), en: 'WfbNgLink initialization failed');

        debugPrint(
            '❌ [视频窗口] 收到 WfbNgLink 初始化失败事件: reason=$reason, message=$message');

        // 停止重试，显示错误信息
        _isVideoStreamStarted = false;
        _isVideoStreamStarting = false;
        _videoStreamStartTime = null;
        _retryCount = 0; // 重置重试次数，避免无限重试
        _hasReceivedFpsData = false;
        _currentFps = 0.0;

        // 停止帧率统计
        _stopFpsCounter();

        if (mounted) {
          setState(() {
            _isVideoInitialized = false;
            _videoError = message;
          });
          _updateConnectionStatus();
        }

        debugPrint('🛑 [视频窗口] 已停止重试，等待用户手动重试或重置网卡');
      }
    });
  }

  /// 小窗模式下让窗口外框宽高比与视频一致（全屏用 screenSize，无需调整）。
  void _snapWindowSizeToVideoAspect() {
    if (!mounted) return;
    if (_windowState != VideoWindowState.normal) return;
    final ar = _knownVideoAspectRatio;
    if (ar == null) return;

    final screenSize = MediaQuery.sizeOf(context);
    final minSize = _resolveMinSize(screenSize);
    final maxSize = _resolveMaxSize(screenSize);
    final snapped = _clampSizeToAspectRatio(
      Size(_size.width, _size.width / ar),
      minSize,
      maxSize,
      ar,
    );
    if ((snapped.width - _size.width).abs() > 0.5 ||
        (snapped.height - _size.height).abs() > 0.5) {
      _publishVideoSize(snapped);
      debugPrint(
        '📐 [视频窗口] 小窗尺寸对齐视频比例: '
        '${snapped.width.toStringAsFixed(0)}x${snapped.height.toStringAsFixed(0)}',
      );
    }
  }

  /// 处理视频比例变化，并同步小窗外框比例（全屏不受影响）。
  void _onVideoRatioChanged(int width, int height) {
    if (width <= 0 || height <= 0) return;

    // 计算视频宽高比
    final aspectRatio = width / height;

    // 帧率统计：每次收到视频比例变化事件时，说明有新帧
    // 注意：这个方法可能不会频繁调用（只在分辨率变化时调用），
    // 但可以用于检测视频是否在播放。实际的帧率可能需要从 Android 端获取。
    if (_isVideoInitialized && _isVideoStreamStarted) {
      _frameCount++;
      if (_videoSourceType == 'rtsp') {
        _recordRtspFrameActivity();
      }
      // 立即更新连接状态（因为收到视频数据说明连接正常）
      final oldStatus = _connectionStatus;
      final oldColor = _connectionStatusColor;
      _updateConnectionStatus();
      // 优化：只在连接状态真正变化时才调用 setState
      if (mounted &&
          (oldStatus != _connectionStatus ||
              oldColor != _connectionStatusColor)) {
        setState(() {});
      }
    }

    // 只在比例发生变化时更新，避免不必要的 setState
    if (_videoAspectRatio != aspectRatio && mounted) {
      setState(() {
        _videoAspectRatio = aspectRatio;
        _snapWindowSizeToVideoAspect();
        debugPrint(
            '📐 [视频窗口] 视频比例更新: ${width}x$height (比例: ${aspectRatio.toStringAsFixed(2)})');
      });
    } else if (mounted && _windowState == VideoWindowState.normal) {
      // 比例未变但小窗可能仍是旧默认尺寸，补一次对齐
      setState(_snapWindowSizeToVideoAspect);
    }
  }

  /// 启动 Surface 定期检查（方案3：定期检查并自动恢复）
  void _startSurfaceCheck() {
    _surfaceCheckTimer?.cancel();

    debugPrint('🔄 [视频窗口] 启动 Surface 定期检查（每3秒检查一次）');

    _surfaceCheckTimer =
        Timer.periodic(const Duration(seconds: 3), (timer) async {
      if (!mounted) {
        timer.cancel();
        return;
      }

      // 关键修复：在 Android 11 上，如果使用直接 SurfaceView（viewId = -1），不应该检查 Surface
      // 因为直接 SurfaceView 是通过 Platform Channel 管理的，不需要通过 Flutter 的 PlatformView 系统
      if (!_useAndroidView) {
        // Android 11 上使用直接 SurfaceView，不需要检查
        return;
      }

      // 只在视频Enabled且使用直接解码模式时检查
      // 注意：在 Android 11 上，_androidViewId 应该是 -1，不是 null
      if (!_useDirectDecode || _androidViewId == null) {
        return;
      }

      // 如果视频流未启动，不检查 Surface（避免在初始化期间频繁检查）
      if (!_isVideoStreamStarted && !_isVideoStreamStarting) {
        return;
      }

      // 检查 Surface 是否已创建
      try {
        final hasSurface = await _videoSurfaceChannel.invokeMethod<bool>(
          'getSurface',
          {'viewId': _androidViewId},
        );

        if (hasSurface != true) {
          debugPrint('⚠️ [视频窗口] Surface 未创建（viewId=$_androidViewId），尝试恢复...');

          // 先尝试强制创建 Surface（Android 端会查找已注册的 Surface 并启动 VideoPlayer）
          try {
            final forceResult = await _videoSurfaceChannel
                .invokeMethod<bool>('forceCreateSurface');

            if (forceResult == true) {
              debugPrint('✅ [视频窗口] 强制创建 Surface 成功');
              return;
            } else {
              debugPrint('⚠️ [视频窗口] 强制创建 Surface 失败，尝试重新创建 AndroidView');
            }
          } catch (e) {
            debugPrint('⚠️ [视频窗口] 强制创建 Surface 异常: $e');
          }

          // 如果强制创建失败，重新创建 AndroidView
          // Android 11 上 Presentation 被销毁后，需要更长的延迟才能重建
          final now = DateTime.now();
          if (_lastRecreateTime == null ||
              now.difference(_lastRecreateTime!) >
                  const Duration(seconds: 10)) {
            debugPrint(
                '🔄 [视频窗口] 重新创建 AndroidView 以恢复 Surface（Android 11 兼容性）...');
            debugPrint(
                '💡 [视频窗口] 注意：Android 11 上 Presentation 被销毁后，需要等待更长时间才能重建');
            _lastRecreateTime = now;
            _recreateAndroidView();
          } else {
            final remainingSeconds =
                10 - now.difference(_lastRecreateTime!).inSeconds;
            if (remainingSeconds > 0 && timer.tick % 2 == 0) {
              // 每6秒（2次检查）输出一次日志，避免频繁打印
              debugPrint(
                  '💡 [视频窗口] 距离上次重建时间过短（还需等待 $remainingSeconds秒），跳过本次重建');
            }
          }
        } else {
          // Surface 已创建，清除重建时间记录
          _lastRecreateTime = null;
        }
      } catch (e) {
        // 忽略错误，避免频繁打印日志
        if (kDebugMode && timer.tick % 3 == 0) {
          debugPrint('💡 [视频窗口] 检查 Surface 失败（可能正常）: $e');
        }
      }
    });
  }

  /// 停止 Surface 检查
  void _stopSurfaceCheck() {
    _surfaceCheckTimer?.cancel();
    _surfaceCheckTimer = null;
    debugPrint('🛑 [视频窗口] 停止 Surface 定期检查');
  }

  /// 重新创建 AndroidView（通过改变 Key 强制重建）
  void _recreateAndroidView() {
    if (!mounted) return;

    // 关键修复：在 Android 11 上，不应该重新创建 AndroidView，应该使用直接 SurfaceView
    if (!_useAndroidView) {
      debugPrint('⚠️ [视频窗口] Android 11: 不应该重新创建 AndroidView，使用直接 SurfaceView');
      return;
    }

    debugPrint('🔄 [视频窗口] 重新创建 AndroidView（改变 Key 强制重建）');
    debugPrint(
        '💡 [视频窗口] 这可以解决 Android 11 上 Presentation 被销毁导致 Surface 无法创建的问题');
    debugPrint('💡 [视频窗口] Android 11 上需要更长的延迟以确保窗口完全稳定');

    setState(() {
      _viewKeyCounter++; // 改变 Key 会强制重建 Widget
      _androidViewId = null; // 重置 viewId，等待重新创建

      // 清除缓存，强制重新构建
      _cachedVideoContent = null;
      _cachedVideoContentKey = null;
    });

    // Android 11 兼容性：增加延迟，确保 Presentation 完全销毁后再重建
    // 延迟时间从 300ms 增加到 1000ms，给系统更多时间稳定
    Future.delayed(const Duration(milliseconds: 1000), () {
      if (mounted && _androidViewId != null) {
        setState(() {
          // 这会触发 _buildAndroidDirectDecodeView 重新创建 AndroidView
          // ValueKey 的改变会强制 Flutter 重建 AndroidView Widget
        });
        debugPrint(
            '✅ [视频窗口] AndroidView 重建已触发（Key 已更新为: video_surface_$_viewKeyCounter）');
        debugPrint('💡 [视频窗口] 等待新的 AndroidView 创建和 Surface 就绪...');
      }
    });
  }

  /// 启动帧率统计
  void _startFpsCounter() {
    _fpsTimer?.cancel();
    _frameCount = 0;
    _currentFps = 0.0;
    _hasReceivedFpsData = false; // 重置FPS数据接收标志
    _useNativeDecoderFps = false;
    _lastFpsUpdateTime = DateTime.now();

    debugPrint('📊 [视频窗口] 启动帧率统计定时器');

    _fpsTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }

      final now = DateTime.now();
      final elapsed = now.difference(_lastFpsUpdateTime).inMilliseconds;

      if (elapsed > 0) {
        if (_frameCount > 0 && !_useNativeDecoderFps) {
          final calculatedFps = (_frameCount * 1000.0) / elapsed;
          _currentFps = _smoothFps(calculatedFps);
          _hasReceivedFpsData = true;
          if (_videoSourceType == 'rtsp') {
            _recordRtspFrameActivity();
          }
        } else if (!_useNativeDecoderFps) {
          _currentFps = 0;
          _hasReceivedFpsData = false;
        } else if (_videoSourceType == 'rtsp' &&
            (_hasReceivedFpsData || _currentFps > 0)) {
          _recordRtspFrameActivity();
        }
        _frameCount = 0;
        _lastFpsUpdateTime = now;

        _updateConnectionStatus();
        _maybeRefreshVideoOverlay();

        // OpenIPC 首帧超时：Texture 路径首帧晚于 WindowManager，勿用 15s FPS=0 误报停流。
        if (_isVideoStreamStarted &&
            _videoStreamStartTime != null &&
            !_isVideoStreamStarting &&
            _currentFps == 0.0 &&
            !_hasReceivedFpsData &&
            _videoSourceType == 'openipc') {
          final elapsedSinceStart = now.difference(_videoStreamStartTime!);
          final isTextureWaitPath =
              _useTextureWidget && Platform.isAndroid;

          bool? wfbNgLinkIsRunning;
          if (_cachedWfbNgLinkIsRunning != null &&
              _lastWfbNgLinkStatusCheck != null &&
              now.difference(_lastWfbNgLinkStatusCheck!) <
                  _wfbNgLinkStatusCacheDuration) {
            wfbNgLinkIsRunning = _cachedWfbNgLinkIsRunning;
          } else {
            _checkWfbNgLinkStatusAsync();
            wfbNgLinkIsRunning = _cachedWfbNgLinkIsRunning;
          }

          // Texture / Wfb 未知或已运行：只显示「连接中」，最长等 60s，禁止 15s 误报重试
          final treatAsWaiting = isTextureWaitPath ||
              wfbNgLinkIsRunning == true ||
              wfbNgLinkIsRunning == null;
          final timeoutSeconds = treatAsWaiting ? 60 : 15;

          if (treatAsWaiting && elapsedSinceStart.inSeconds < timeoutSeconds) {
            if (elapsedSinceStart.inSeconds % 10 == 0) {
              debugPrint(
                  '💡 [视频窗口] 等待 OpenIPC 首帧（${isTextureWaitPath ? "Texture" : "Wfb"}）已 ${elapsedSinceStart.inSeconds}s');
            }
            return;
          }

          if (elapsedSinceStart.inSeconds >= timeoutSeconds &&
              !_openIpcStartupTimeoutInProgress) {
            unawaited(_handleOpenIpcStartupTimeout(timeoutSeconds));
          }
        }

        // 优化：只在状态真正变化时才调用 setState，减少不必要的重建
        // 注意：这里不调用 setState，因为帧率更新和连接状态更新不需要立即重建 UI
        // 只有在状态真正变化时（通过 _updateConnectionStatus 中的逻辑）才需要重建
      }
    });
  }

  /// 停止帧率统计
  bool _shouldAutoReconnectRtsp() {
    if (!_storageService.getVideoAutoReconnect()) return false;
    if (!_storageService.isVideoEnabled()) return false;
    if (_videoSourceType != 'rtsp') return false;
    final url = _effectiveMainRtspUrl();
    if (url == null || url.isEmpty) return false;
    if (VideoUriValidator.validate(url) != null) return false;
    return true;
  }

  VideoRtspAutoReconnect _ensureRtspAutoReconnect() {
    return _rtspAutoReconnect ??= VideoRtspAutoReconnect(
      streamTimeoutSeconds: _storageService.getVideoRtspTimeout(),
    )..onReconnect = _performRtspAutoReconnect;
  }

  void _startVideoReconnectWatchdog() {
    if (!_shouldAutoReconnectRtsp()) return;
    if (Platform.isIOS &&
        VideoManagerProvider().getEffectiveBackendType() ==
            VideoBackendType.iosNative) {
      return;
    }
    if (Platform.isMacOS &&
        VideoManagerProvider().getEffectiveBackendType() ==
            VideoBackendType.iosNative) {
      return;
    }
    final policy = _ensureRtspAutoReconnect();
    policy.streamTimeoutSeconds = _effectiveRtspReconnectTimeoutSeconds();
    policy.enabled = true;
    policy.onReconnect ??= _performRtspAutoReconnect;
    policy.start();
  }

  int _effectiveRtspReconnectTimeoutSeconds() {
    final configured = _storageService.getVideoRtspTimeout();
    if (Platform.isAndroid && _androidRtspUseGstreamerNative()) {
      return configured.clamp(15, 60);
    }
    return configured;
  }

  void _stopVideoReconnectWatchdog() {
    _rtspAutoReconnect?.stop();
  }

  void _logVideoSampled(
    String key,
    String message, {
    Duration? interval,
  }) {
    if (!kDebugMode) return;
    final minInterval = interval ?? AppPerformanceHints.verboseVideoLogInterval;
    final now = DateTime.now();
    final last = _lastVideoLogAt[key];
    if (last != null && now.difference(last) < minInterval) return;
    _lastVideoLogAt[key] = now;
    debugPrint(message);
  }

  void _scheduleVideoStreamStart({
    Duration delay = Duration.zero,
    String reason = 'start',
  }) {
    _deferredVideoStartTimer?.cancel();
    final generation = ++_videoStartGeneration;
    if (delay <= Duration.zero) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || generation != _videoStartGeneration) return;
        if (!_storageService.isVideoEnabled()) return;
        if (_isVideoStreamStarted || _isVideoStreamStarting) return;
        _startVideoStream();
      });
      return;
    }
    _logVideoSampled(
      'deferred_start_$reason',
      '📹 [视频窗口] 延迟启动视频流 ${delay.inMilliseconds}ms ($reason)',
    );
    _deferredVideoStartTimer = Timer(delay, () {
      _deferredVideoStartTimer = null;
      if (!mounted || generation != _videoStartGeneration) return;
      if (!_storageService.isVideoEnabled()) return;
      if (_isVideoStreamStarted || _isVideoStreamStarting) return;
      _startVideoStream();
    });
  }

  void _recordRtspFrameActivity() {
    // 真正收到画面 = 本次会话已恢复，重置重连预算，
    // 否则偶发断流累计几次就会被误判成"连续失败"而停止重连。
    _rtspReconnectAttempt = 0;
    _rtspAutoReconnect?.recordFrame();
  }

  void _requestRtspAutoReconnect(String reason) {
    if (!_shouldAutoReconnectRtsp()) return;
    if (_isPermanentRtspPipelineError(reason)) {
      _handleNativeRtspPipelineError(reason);
      return;
    }
    if (_rtspAutoReconnect?.isReconnecting == true) return;
    _rtspReconnectAttempt++;
    // 重连上限：退避封顶 8s 但没有次数上限时，相机关机/地址写错会变成
    // 「每 8 秒重建一条 GStreamer 管线」的永久循环（每次 10~30 条线程 +
    // socket + texture 注册），弱机上表现为句柄/线程阶梯式上涨且持续吃 CPU。
    // 连续失败超过上限就停下来报错，等用户手动重试或重新打开视频开关。
    if (_rtspReconnectAttempt > _kMaxRtspReconnectAttempts) {
      _logVideoSampled(
        'rtsp_reconnect_give_up',
        '🛑 [视频重连] 连续失败 $_kMaxRtspReconnectAttempts 次，停止重连',
      );
      if (mounted) {
        setState(() {
          _isVideoStreamStarted = false;
          _isVideoStreamStarting = false;
          _videoError = _tvText(
            context,
            zh: AppText.ui('视频重连失败，请检查相机电源或地址'),
            en: 'Video reconnect failed, check camera power or URL',
          );
        });
      }
      return;
    }
    final delay =
        AppPerformanceHints.videoRestartBackoff(_rtspReconnectAttempt);
    _logVideoSampled(
      'rtsp_reconnect_schedule',
      '🔄 [视频重连] 调度重连: $reason, restartDelay=${delay.inMilliseconds}ms',
    );
    if (mounted) {
      setState(() {
        // 启动失败/超时后必须复位，否则 _startVideoStream 会一直「跳过重复启动」
        _isVideoStreamStarting = false;
        _videoError = _tvText(
          context,
          zh: AppText.ui('视频断开，正在重连…'),
          en: 'Video disconnected, reconnecting…',
        );
      });
    }
    _ensureRtspAutoReconnect().notifyError(reason);
  }

  Future<void> _performRtspAutoReconnect(String reason) async {
    if (!_shouldAutoReconnectRtsp()) return;
    _logVideoSampled(
      'rtsp_reconnect_execute',
      '🔄 [视频重连] 执行重连 ($reason)',
    );
    _stopVideoReconnectWatchdog();
    _stopRtspFramePoll();
    try {
      if (Platform.isWindows || Platform.isAndroid) {
        try {
          await _rtspGstreamerChannel.invokeMethod<void>('stop');
        } catch (_) {}
      }
      if (Platform.isAndroid) {
        try {
          await const MethodChannel('com.agc.groundcontrol/rtsp_exoplayer')
              .invokeMethod<void>('stop');
        } catch (_) {}
      }
    } catch (_) {}
    _isVideoStreamStarted = false;
    _isVideoStreamStarting = false;
    _isVideoInitialized = false;
    _videoStreamStartTime = null;
    await _disposeVideoController(resetStartingFlags: true);
    if (!mounted || !_storageService.isVideoEnabled()) return;
    if (_isVideoStreamStarted || _isVideoStreamStarting) return;
    if (mounted) {
      setState(() {
        _viewKeyCounter++;
        _videoError = null;
      });
    }
    _scheduleVideoStreamStart(
      delay: AppPerformanceHints.videoRestartBackoff(_rtspReconnectAttempt),
      reason: 'rtsp_reconnect',
    );
  }

  void _stopFpsCounter() {
    _fpsTimer?.cancel();
    _fpsTimer = null;
    _stopRtspFramePoll();
    _stopVideoReconnectWatchdog();
    _frameCount = 0;
    _currentFps = 0.0;
    _hasReceivedFpsData = false; // 重置FPS数据接收标志
    _useNativeDecoderFps = false;
    _totalLatency = 0.0;
    _connectionStatus = _statusDisconnectedText;
    _connectionStatusColor = Colors.red;
  }

  /// 更新连接状态
  void _updateConnectionStatus() {
    final oldStatus = _connectionStatus;
    final oldColor = _connectionStatusColor;

    if (_videoError != null) {
      _connectionStatus = _statusErrorText;
      _connectionStatusColor = Colors.red;
    } else if (_isVideoInitialized && _isVideoStreamStarted) {
      // 如果视频已初始化且流已启动，认为已连接
      // FPS > 0 表示有视频数据，FPS = 0 可能是刚启动或暂时没有数据
      if (_currentFps > 0) {
        _connectionStatus = _statusConnectedText;
        _connectionStatusColor = Colors.green;
        if (_videoSourceType == 'uvc') {
          _cancelUvcZeroFrameWatchdog();
        }
      } else {
        // 即使 FPS 为 0，如果视频流已启动，也显示为"连接中"（可能是等待数据）
        _connectionStatus = _statusConnectingText;
        _connectionStatusColor = Colors.orange;
      }
    } else if (_isVideoStreamStarting) {
      _connectionStatus = _statusStartingText;
      _connectionStatusColor = Colors.orange;
    } else {
      _connectionStatus = _statusDisconnectedText;
      _connectionStatusColor = Colors.red;
    }

    if (oldStatus != _connectionStatus || oldColor != _connectionStatusColor) {
      if (kDebugMode) {
        debugPrint(
            '📊 [视频窗口] 连接状态更新: $_connectionStatus (FPS: ${_currentFps.toStringAsFixed(1)})');
      }
      if (mounted) {
        setState(() {});
      }
    }
    _syncVideoPlaybackPerformanceHint();
  }

  void _maybeRefreshVideoOverlay() {
    if (MapTileInteractionPolicy.userGestureActive) return;
    final fpsTenths = (_currentFps * 10).round();
    if (fpsTenths == _lastOverlayFpsTenths) return;
    _lastOverlayFpsTenths = fpsTenths;
    if (mounted) setState(() {});
  }

  bool _mapIdleStartScheduled = false;

  void _onMapGestureForVideo(bool active) {
    if (!Platform.isWindows && !Platform.isAndroid) return;
    unawaited(_rtspGstreamerChannel.invokeMethod<void>(
      'setPauseTextureUpdates',
      active,
    ).catchError((_) {}));
  }

  Future<void> _startVideoStreamWhenMapIdle() async {
    if (_mapIdleStartScheduled ||
        _isVideoStreamStarted ||
        _isVideoStreamStarting) {
      return;
    }
    _mapIdleStartScheduled = true;
    try {
      if (Platform.isWindows) {
        await Future<void>.delayed(const Duration(milliseconds: 350));
        var waits = 0;
        while (mounted &&
            MapTileInteractionPolicy.userGestureActive &&
            waits < 40) {
          await Future<void>.delayed(const Duration(milliseconds: 80));
          waits++;
        }
      }
      if (!mounted) return;
      if (!_storageService.isVideoEnabled()) return;
      if (_isVideoStreamStarted || _isVideoStreamStarting) return;
      _startVideoStream();
    } finally {
      _mapIdleStartScheduled = false;
    }
  }

  /// 滑动平均，避免 FPS 数字跳动过大
  double _smoothFps(double sample) {
    if (!_hasReceivedFpsData || _currentFps <= 0) return sample;
    return 0.4 * sample + 0.6 * _currentFps;
  }

  void _syncVideoPlaybackPerformanceHint() {
    final active = _storageService.isVideoEnabled() &&
        (_isVideoStreamStarted || _isVideoStreamStarting);
    AppPerformanceHints.setVideoPlaybackActive(active);
  }

  void _startRtspFramePoll() {
    _rtspFramePollTimer?.cancel();
    if (!_usesNativeRtspStats) return;
    _rtspFramePollTimer =
        Timer.periodic(const Duration(milliseconds: 500), (_) async {
      if (!mounted || (!_isVideoStreamStarted && !_isVideoStreamStarting)) {
        return;
      }
      if (MapTileInteractionPolicy.userGestureActive) {
        return;
      }
      try {
        final n =
            await _rtspGstreamerChannel.invokeMethod<int>('pullFrameCount');
        final count = n ?? 0;
        if (count > 0) {
          _frameCount += count;
          _hasReceivedFpsData = true;
          _recordRtspFrameActivity();
          if (mounted) {
            _updateConnectionStatus();
            _maybeRefreshVideoOverlay();
          }
        }
      } catch (_) {}
    });
  }

  void _stopRtspFramePoll() {
    _rtspFramePollTimer?.cancel();
    _rtspFramePollTimer = null;
  }

  void _armGstreamerStartWatchdog() {
    _gstreamerStartWatchdog?.cancel();
    if (!Platform.isAndroid && !Platform.isWindows) return;
    if (_videoSourceType != 'rtsp' && _videoSourceType != 'uvc') return;
    if (VideoManagerProvider().getEffectiveBackendType() !=
        VideoBackendType.gstreamer) {
      return;
    }
    final timeoutSeconds = _videoSourceType == 'uvc'
        ? 22
        : (_storageService.getVideoRtspTimeout() * 3 + 22).clamp(25, 120);
    _gstreamerStartWatchdog = Timer(Duration(seconds: timeoutSeconds), () async {
      if (!mounted) return;
      if (!_isVideoStreamStarting || _isVideoStreamStarted) return;
      _retryCount++;
      final delay = AppPerformanceHints.videoRestartBackoff(_retryCount);
      _logVideoSampled(
        'gstreamer_start_timeout',
        '📹 [视频窗口] GStreamer 启动超时，${delay.inMilliseconds}ms 后重建视图并重试',
      );
      try {
        await _rtspGstreamerChannel.invokeMethod<void>('stop');
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _isVideoStreamStarting = false;
        _videoError = _videoSourceType == 'uvc'
            ? _formatUvcPipelineStartTimeout()
            : null;
        _viewKeyCounter++;
      });
      _scheduleVideoStreamStart(delay: delay, reason: 'gstreamer_watchdog');
    });
  }

  void _cancelUvcZeroFrameWatchdog() {
    _uvcZeroFrameWatchdog?.cancel();
    _uvcZeroFrameWatchdog = null;
  }

  void _armUvcZeroFrameWatchdog() {
    _cancelUvcZeroFrameWatchdog();
    if (_videoSourceType != 'uvc') return;
    final playbackId = _storageService.getUvcPlaybackDeviceId()?.trim();
    final isDirectCapture = UvcVideoUri.isDirectCaptureDeviceId(playbackId);
    _uvcZeroFrameWatchdog = Timer(const Duration(seconds: 12), () async {
      if (!mounted) return;
      if (_videoSourceType != 'uvc') return;
      if (_currentFps > 0) return;
      if (!_isVideoStreamStarted) return;
      if (isDirectCapture) {
        setState(() {
          _isVideoStreamStarted = false;
          _isVideoStreamStarting = false;
          _isVideoInitialized = false;
          _videoError = _formatUvcDirectZeroFrameError();
        });
        _updateConnectionStatus();
        return;
      }
      final switched = await _tryNextUvcPlaybackCandidate();
      if (!mounted) return;
      if (!switched) {
        setState(() {
          _isVideoStreamStarted = false;
          _isVideoStreamStarting = false;
          _isVideoInitialized = false;
          _videoError = _formatUvcNoFrameError();
        });
        _updateConnectionStatus();
      }
    });
  }

  String _formatUvcPipelineStartTimeout() {
    return _tvText(
      context,
      zh: AppText.ui('USB 视频管线启动超时。\n') +
          AppText.ui('请确认采集卡已插入、AV/HDMI 有视频源，并已允许相机与 USB 权限。'),
      en: 'USB video pipeline start timed out.\n'
          'Check the capture card, video input, and Camera/USB permissions.',
    );
  }

  String _formatUvcNoFrameError() {
    return _tvText(
      context,
      zh: AppText.ui('USB 视频已连接但未收到画面（帧率 0）。\n') +
          AppText.ui('请确认：① 图传/相机已接到采集卡 AV 或 HDMI 口 ② 制式为 PAL/NTSC ③ 已允许 USB 与相机权限。\n') +
          AppText.ui('若仍无画面，可在视频设置中重新点击「连接 USB 视频」。'),
      en: 'USB video connected but no frames received.\n'
          'Verify the video source is connected to the capture card and Camera/USB permissions are granted.\n'
          'Retry Connect USB Video in video settings if needed.',
    );
  }

  String _formatUvcDirectZeroFrameError() {
    return _tvText(
      context,
      zh: AppText.ui('USB 直采已启动但未收到画面（帧率 0）。\n') +
          AppText.ui('请先强制停止其他 USB 摄像头 App，拔掉采集卡再插入后重试。\n') +
          AppText.ui('并确认 HDMI/AV 有视频源，且已允许 USB 与相机权限。'),
      en: 'USB direct capture started but no frames received.\n'
          'Force-stop other USB camera apps, replug the capture card, and retry.\n'
          'Verify HDMI/AV input and Camera/USB permissions.',
    );
  }

  String _formatUvcPipelineError(String err) {
    final trimmed = err.trim();
    if (trimmed.isEmpty) return _formatUvcNoFrameError();
    final retry = _tvText(
      context,
      zh: AppText.ui('可在视频设置中重新点击「连接 USB 视频」。'),
      en: 'Retry Connect USB Video in video settings.',
    );
    return '$trimmed\n\n$retry';
  }

  Future<bool> _tryNextUvcPlaybackCandidate() async {
    final candidates = _storageService.getUvcPlaybackCandidates();
    if (candidates.length <= 1) return false;
    final nextIndex = _uvcPlaybackCandidateIndex + 1;
    if (nextIndex >= candidates.length) return false;
    _uvcPlaybackCandidateIndex = nextIndex;
    final nextId = candidates[nextIndex];
    debugPrint(
      '🔄 [视频窗口] UVC 零帧，切换 ahcsrc 候选 [$nextIndex/${candidates.length - 1}]: $nextId',
    );
    await _storageService.setUvcPlaybackDeviceId(nextId);
    try {
      await _rtspGstreamerChannel.invokeMethod<void>('stop');
    } catch (_) {}
    if (!mounted) return true;
    setState(() {
      _isVideoStreamStarted = false;
      _isVideoStreamStarting = false;
      _isVideoInitialized = false;
      _videoError = null;
      _viewKeyCounter++;
    });
    _scheduleVideoStreamStart(
      delay: const Duration(milliseconds: 500),
      reason: 'uvc_candidate_switch',
    );
    return true;
  }

  void _cancelGstreamerStartWatchdog() {
    _gstreamerStartWatchdog?.cancel();
    _gstreamerStartWatchdog = null;
  }

  String _latencyOverlayText(BuildContext context) {
    if (_vlcController != null) {
      return _tvText(context, zh: '无', en: 'N/A');
    }
    if (_usesNativeRtspStats) {
      return '—';
    }
    if (_totalLatency <= 0) {
      return '—';
    }
    return '${_totalLatency.toStringAsFixed(1)} ms';
  }

  @override
  void dispose() {
    _videoGeometryPersistTimer?.cancel();
    _videoGeometryPersistTimer = null;
    unawaited(_persistVideoWindowGeometry());
    _positionNotifier.dispose();
    _sizeNotifier.dispose();
    debugPrint('📹 [视频窗口] dispose 被调用 - Apply关闭或视频窗口被销毁，停止视频流');
    AppPerformanceHints.setVideoPlaybackActive(false);
    MapTileInteractionPolicy.removeGestureChangedListener(_onMapGestureForVideo);
    unawaited(_rtspGstreamerChannel
        .invokeMethod<void>('setPauseTextureUpdates', false)
        .catchError((_) {}));
    // 取消 VLC 初始化超时计时器（避免 dispose 后仍触发回调）
    _vlcInitTimeoutTimer?.cancel();
    _vlcInitTimeoutTimer = null;
    _cancelGstreamerStartWatchdog();
    _cancelUvcZeroFrameWatchdog();
    _deferredVideoStartTimer?.cancel();
    _deferredVideoStartTimer = null;
    // 移除直接 SurfaceView（如果存在）
    _removeDirectSurfaceView();
    // 停止帧率统计
    _stopFpsCounter();
    // 取消视频开关状态监听定时器
    _videoEnabledCheckTimer?.cancel();
    _videoEnabledCheckTimer = null;
    _recordingService.isRecordingNotifier
        .removeListener(_onRecordingStateChanged);
    // 停止 Surface 检查定时器
    _stopSurfaceCheck();
    // 热成像流看门狗：只在 _stopThermalStream() 里取消，而 dispose 不等它，
    // 漏掉会在窗口销毁 8 秒后回调进来碰已释放的控制器。
    _thermalGstFrameWatchdog?.cancel();
    _thermalGstFrameWatchdog = null;
    // 移除直接 SurfaceView（如果存在，方案2）
    _removeDirectSurfaceView();
    // Apply关闭或视频窗口被销毁时，停止视频流并释放资源
    _stopVideoStream();
    if (_videoSourceType == 'openipc') {
      _stopOpenIpcStream();
    }
    // 注意：使用 Android 原生 UDP Socket，不需要停止 Flutter UDP 接收器
    // _udpReceiver.stopReceiving();
    super.dispose();
  }

  /// 启动视频启用状态监听
  /// 定期检查视频启用状态，当状态变化时自动启动或停止视频流
  Timer? _videoEnabledCheckTimer;

  @override
  void didUpdateWidget(VideoWindowWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 当 widget 更新时，检查视频开关状态
    _checkAndStartVideoStream();
  }

  @override
  void initState() {
    super.initState();
    _positionNotifier = ValueNotifier<Offset>(_position);
    _sizeNotifier = ValueNotifier<Size>(_size);
    _videoGeometryListenable = Listenable.merge([
      _positionNotifier,
      _sizeNotifier,
    ]);
    if (Platform.isWindows || Platform.isAndroid) {
      MapTileInteractionPolicy.addGestureChangedListener(_onMapGestureForVideo);
    }

    _loadVideoSettings();
    unawaited(_restoreVideoWindowGeometry());
    _setupVideoRatioListener();
    _isRecording = _recordingService.isRecording;
    _recordingService.isRecordingNotifier.addListener(_onRecordingStateChanged);
    // 启动视频开关状态监听定时器
    _startVideoEnabledListener();
    // 初始化连接状态
    _updateConnectionStatus();

    if (Platform.isAndroid) {
      // SDK 版本与后端选择在 _loadVideoSettings 内通过 _getAndroidSdkInt 完成
    } else {
      // 非 Android 平台不应出现 AndroidView 相关日志。
      _useAndroidView = false;
    }

    // 启动 Surface 定期检查（方案3：定期检查并自动恢复）
    // 注意：只在 Android 12+ 上启动（Android 11 使用直接 SurfaceView，不需要检查）
    // 关键修复：不在 initState 中启动，而是在 _getAndroidSdkInt 完成后根据 _useAndroidView 决定
    // 这样可以确保在 Android 11 上不会启动检查
  }

  /// 获取 Android SDK 版本号
  /// 关键优化：在启动时确定是否使用 AndroidView，移除所有 AndroidView 分支
  Future<void> _getAndroidSdkInt() async {
    if (!Platform.isAndroid) return;

    try {
      final sdkInt =
          await _openIpcChannel.invokeMethod<int>('getAndroidSdkInt');
      if (sdkInt != null) {
        _androidSdkInt = sdkInt;
        VideoManagerProvider.androidSdkInt = sdkInt;
        _useTextureWidget = sdkInt <= 30;

        // 关键优化：在获取 SDK 版本后立即设置 _useAndroidView 标志
        // 如果是 Android 11 (API 30 及以下)，完全禁用 AndroidView，改用 Flutter Texture
        // 注意：不依赖 _useDirectDecode，因为它在 initState 时可能还是 false
        if (sdkInt <= 30) {
          _useAndroidView = false;
          _androidViewId = -1;
          _directSurfaceViewCreated = false;
          debugPrint(
              '📱 [视频窗口] Android 11 (API $sdkInt)：禁用 AndroidView，使用 Flutter Texture 以便 HUD 叠层');
        } else {
          _useAndroidView = true;
          debugPrint('📱 [视频窗口] Android 12+ (API $sdkInt)：启动时启用 AndroidView');
        }

        // 清除缓存，确保使用正确的渲染方式
        _cachedVideoContent = null;
        _cachedVideoContentKey = null;

        // 关键修复：在 SDK 版本获取完成后，根据 _useAndroidView 决定是否启动 Surface 检查
        // Android 11 上使用直接 SurfaceView，不需要检查
        if (_useAndroidView) {
          _startSurfaceCheck();
        } else {
          _stopSurfaceCheck(); // 确保停止检查
        }

        if (mounted) {
          setState(() {}); // 触发重建，使用正确的渲染方式
        }
      }
    } catch (e) {
      debugPrint('⚠️ [视频窗口] 获取 Android SDK 版本失败: $e，默认使用 SurfaceView');
      _useTextureWidget = false;
      _useAndroidView = false; // 失败时默认不使用 AndroidView（安全起见）
      _androidSdkInt = null;
      _stopSurfaceCheck(); // 确保停止检查
    }
  }

  /// 启动视频开关状态监听定时器
  void _startVideoEnabledListener() {
    _videoEnabledCheckTimer?.cancel();
    _videoEnabledCheckTimer =
        Timer.periodic(AppPerformanceHints.videoEnabledPollInterval, (timer) {
      // 改为 500ms 检查一次，设置页开启视频后尽快响应
      if (!mounted) {
        timer.cancel();
        return;
      }

      final isEnabled = _storageService.isVideoEnabled();
      final restartRequired =
          _storageService.getBool('video_session_restart_required', false);

      if (restartRequired && isEnabled) {
        _logVideoSampled(
          'video_session_restart_required',
          '📹 [视频窗口] 检测到自动流更新，重启视频会话应用新路由',
        );
        unawaited(
          _storageService.setBool('video_session_restart_required', false),
        );
        _loadVideoSettings();
        _stopVideoStream();
        _scheduleVideoStreamStart(
          delay: AppPerformanceHints.videoRestartBackoff(1),
          reason: 'session_restart',
        );
        return;
      }

      // 判断视频流是否正在运行：检查启动标志、初始化状态或资源是否存在
      final isStreamRunning = _isVideoStreamStarted ||
          _isVideoStreamStarting || // 正在启动也算运行中
          _isVideoInitialized ||
          (_vlcController != null) ||
          (_androidViewId != null);

      // 如果开关关闭但视频流正在运行，停止视频流
      if (!isEnabled && isStreamRunning) {
        _logVideoSampled(
          'video_switch_off',
          '📹 [视频窗口] 检测到视频开关已关闭，停止视频流',
        );
        // 关键：先停止 OpenIpc 流（如果使用），因为它会停止 WfbNgLink
        if (_videoSourceType == 'openipc') {
          _stopOpenIpcStream();
        }
        // 然后停止普通视频流
        _stopVideoStream();
      }
      // 如果开关开启但视频流未运行，启动视频流（但不在停止过程中启动）
      else if (isEnabled && !isStreamRunning) {
        _logVideoSampled(
          'video_switch_on',
          '📹 [视频窗口] 检测到视频开关已开启，启动视频流',
        );
        _scheduleVideoStreamStart(reason: 'video_switch_on');
      }
      // 如果开关开启且视频流已运行，不需要做任何操作（避免重复启动）
      // else {
      //   // 视频流已正常运行，不需要操作
      // }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final l10n = AppLocalizations.of(context)!;
    _statusDisconnectedText = l10n.notConnected;
    _statusConnectedText = l10n.connected;
    _statusConnectingText = l10n.connecting;
    _statusStartingText = _tvText(context, zh: AppText.tr('启动中...', 'Starting...'), en: 'Starting...');
    _statusErrorText = l10n.error;
    if (_connectionStatus.isEmpty) {
      _connectionStatus = _statusDisconnectedText;
    }
  }

  /// 检查 USB 网卡状态
  /// 返回：{ 'isConnected': bool, 'hasPermission': bool, 'interfaceName': String? }
  /// 注意：此函数已不再使用，权限和资源创建现在由 initOpenIpcResources 统一处理
  // ignore: unused_element
  Future<Map<String, dynamic>> _checkUsbNetworkAdapter() async {
    try {
      debugPrint('📡 [视频窗口] 检查 USB 网卡状态...');

      // 调用 Android 端检查 USB 网卡
      final result = await _usbNetworkChannel
          .invokeMethod<Map<dynamic, dynamic>>('checkUsbNetworkAdapter');

      if (result != null) {
        final isConnected = result['isConnected'] as bool? ?? false;
        final hasUsbDevice = result['hasUsbDevice'] as bool? ?? false;
        final isUsableForWfbNg = result['isUsableForWfbNg'] as bool? ?? false;
        final hasPermission = result['hasPermission'] as bool? ?? false;
        final interfaceName = result['interfaceName'] as String?;
        final interfaceIp = result['interfaceIp'] as String?;
        final allInterfaces = result['allInterfaces'] as List<dynamic>?;
        final usbDevices = result['usbDevices'] as List<dynamic>?;
        final error = result['error'] as String?;

        debugPrint(
            '📡 [视频窗口] USB 网卡状态: 已连接=$isConnected, 有USB设备=$hasUsbDevice, 可用于WFB-NG=$isUsableForWfbNg, 有权限=$hasPermission, 接口=$interfaceName, IP=$interfaceIp');

        if (error != null) {
          debugPrint('❌ [视频窗口] USB 网卡检查错误: $error');
        }

        if (allInterfaces != null && allInterfaces.isNotEmpty) {
          debugPrint('📡 [视频窗口] 所有网络接口:');
          for (final iface in allInterfaces) {
            debugPrint('   - $iface');
          }
        }

        if (usbDevices != null && usbDevices.isNotEmpty) {
          debugPrint('📡 [视频窗口] USB 设备列表:');
          for (final device in usbDevices) {
            debugPrint('   - $device');
          }
        }

        if (!isConnected && !isUsableForWfbNg) {
          debugPrint('❌ [视频窗口] USB 网卡未找到');
          if (usbDevices != null && usbDevices.isNotEmpty) {
            debugPrint('⚠️ [视频窗口] 找到 USB 设备但未找到对应的网络接口');
            debugPrint('💡 [视频窗口] 可能的原因：');
            debugPrint('   1. USB 网卡正在初始化，请稍后重试');
            debugPrint('   2. USB 网卡未配置 IP 地址');
            debugPrint('   3. USB 网卡的接口名称不在识别列表中');
          } else {
            debugPrint('❌ [视频窗口] 未找到 USB 设备');
            debugPrint('💡 [视频窗口] 请检查：');
            debugPrint('   1. USB 网卡是否已插入');
            debugPrint('   2. USB 网卡是否已获得权限');
            debugPrint('   3. USB 网卡是否被系统识别');
          }
        } else if (!isConnected && isUsableForWfbNg) {
          debugPrint('⚠️ [视频窗口] USB 网卡已识别（WFB-NG模式），但未找到网络接口');
          debugPrint('💡 [视频窗口] 对于 WFB-NG 接收，不需要网络接口，数据包直接通过 USB 设备接收');
        }

        return {
          'isConnected': isConnected,
          'hasUsbDevice': hasUsbDevice,
          'isUsableForWfbNg': isUsableForWfbNg,
          'hasPermission': hasPermission,
          'interfaceName': interfaceName,
          'interfaceIp': interfaceIp,
        };
      }

      return {
        'isConnected': false,
        'hasUsbDevice': false,
        'isUsableForWfbNg': false,
        'hasPermission': false,
        'interfaceName': null,
        'interfaceIp': null,
      };
    } catch (e) {
      debugPrint('❌ [视频窗口] 检查 USB 网卡状态失败: $e');
      return {
        'isConnected': false,
        'hasUsbDevice': false,
        'isUsableForWfbNg': false,
        'hasPermission': false,
        'interfaceName': null,
        'interfaceIp': null,
      };
    }
  }

  /// 请求 USB 网卡权限
  /// [forceRequest] 是否强制请求（即使已有权限也重新请求，用于测试）
  /// 返回：是否授予权限
  /// 注意：此函数已不再使用，权限请求现在由 initOpenIpcResources 统一处理
  // ignore: unused_element
  Future<bool> _requestUsbNetworkPermission({bool forceRequest = false}) async {
    try {
      if (forceRequest) {
        debugPrint('🔄 [视频窗口] 强制请求 USB 网卡权限（即使已有权限也重新请求）...');
      } else {
        debugPrint('📡 [视频窗口] 请求 USB 网卡权限...');
      }

      // 调用 Android 端请求权限（这会触发系统权限对话框）
      final result = await _usbNetworkChannel.invokeMethod<bool>(
        'requestUsbNetworkPermission',
        {'forceRequest': forceRequest},
      );

      return result ?? false;
    } catch (e) {
      debugPrint('❌ [视频窗口] 请求 USB 网卡权限失败: $e');
      return false;
    }
  }

  /// 设置USB网卡监听
  void _setupUsbNetworkListener() {
    _usbNetworkChannel.setMethodCallHandler((call) async {
      if (call.method == 'onUsbNetworkAttached') {
        final args = call.arguments as Map<dynamic, dynamic>;
        final deviceName = args['deviceName'] as String?;
        final interfaceName = args['interfaceName'] as String?;
        final ipAddress = args['ipAddress'] as String?;

        debugPrint(
            '📱 [视频窗口] USB网卡已插入: $deviceName, 接口=$interfaceName, IP=$ipAddress');

        // USB网卡插入后，不再自动启动视频流，需要用户手动启动
        // 这样可以避免自动启动导致的资源占用
      } else if (call.method == 'onUsbNetworkDetached') {
        final args = call.arguments as Map<dynamic, dynamic>;
        final deviceName = args['deviceName'] as String?;

        debugPrint('📱 [视频窗口] USB网卡已拔出: $deviceName');
      }
    });
  }

  /// 设置原生 RTSP 后端（ExoPlayer/GStreamer）用于接收 frameInfo 和 onError 事件
  void _setupRtspBackendIfNeeded() {
    if (!VideoManagerProvider().shouldUseNativeBackend()) return;
    _rtspBackend ??= VideoManagerProvider().createRtspBackend();
    if (_rtspBackend != null) {
      _rtspBackendFrameSubscription?.cancel();
      _rtspBackendFrameSubscription = _rtspBackend!.frameInfo.listen((info) {
        if (mounted &&
            (_videoAspectRatio == null ||
                (info.aspectRatio - _videoAspectRatio!).abs() > 0.01)) {
          setState(() => _videoAspectRatio = info.aspectRatio);
        }
      });
      _rtspBackendErrorSubscription?.cancel();
      if (_rtspBackend is IosNativeRtspBackend) {
        _rtspBackendErrorSubscription =
            (_rtspBackend as IosNativeRtspBackend).errors.listen((err) {
          if (mounted) {
            _handleNativeRtspPipelineError(err);
          }
        });
      }
    }
  }

  Future<void> _handleExoPlayerRtspError(String err) async {
    if (!mounted) return;
    debugPrint('📹 [视频窗口] ExoPlayer 错误: $err');
    if (mounted) {
      setState(() {
        _isVideoStreamStarted = false;
        _isVideoStreamStarting = false;
        _isVideoInitialized = false;
        _videoError = _formatRtspPipelineError(err);
      });
      _updateConnectionStatus();
    }
    _requestRtspAutoReconnect(err);
  }

  bool _isGstreamerUnavailableError(String message) {
    final lower = message.toLowerCase();
    return lower.contains('no_gstreamer') ||
        lower.contains('has no gstreamer') ||
        lower.contains('未启用 gstreamer') ||
        lower.contains('未包含可用的 gstreamer 运行时') ||
        lower.contains('gstreamer_1_0_root_msvc_x86_64');
  }

  /// GStreamer/RTSP 不可通过重连自愈的错误（配置/地址/管线失败），重连只会卡死 UI。
  bool _isPermanentRtspPipelineError(String message) {
    final lower = message.toLowerCase();
    return lower.contains('pipeline failed to go playing') ||
        lower.contains('set_state(playing) failed') ||
        lower.contains('gst_parse_launch failed') ||
        lower.contains('unsupported uri') ||
        lower.contains('appsink') ||
        lower.contains('texture registrar not set') ||
        lower.contains('registerexternaltexture failed') ||
        lower.contains('bad_args') ||
        lower.contains('invalid url') ||
        lower.contains('start_failed') ||
        lower.contains('start timed out') ||
        lower.contains('gstreamer start timed out') ||
        lower.contains('no video frame within timeout') ||
        lower.contains('coremediaerrordomain error -12865') ||
        lower.contains('error -12865');
  }

  String _formatRtspPipelineError(String err) {
    final lower = err.toLowerCase();
    if (lower.contains('pipeline failed to go playing')) {
      if (_rtspUrl != null &&
          VideoTelemetryLinkService.shouldAutoTelemetryForRtsp(_rtspUrl!)) {
        return _tvText(
          context,
          zh: AppText.ui('聚合 V4 视频管线启动失败（Pipeline failed to go PLAYING）。\n') +
              AppText.ui('请保持「强制 RTSP over TCP」关闭，并检查 RTSP 地址、V4 网络和视频输出状态。'),
          en: 'Aggregate V4 video pipeline failed to start (Pipeline failed to go PLAYING).\n'
              'Keep Force RTSP over TCP disabled, then check the RTSP URL, V4 network, and video output status.',
        );
      }
      return _tvText(
        context,
        zh: AppText.ui('视频管线启动失败（Pipeline failed to go PLAYING）。\n') +
            AppText.ui('请检查 RTSP 地址、网络、编码（建议 H.264），或尝试开启「强制 RTSP over TCP」。'),
        en: 'Video pipeline failed to start (Pipeline failed to go PLAYING).\n'
            'Check RTSP URL, network, codec (H.264 recommended), or enable Force RTSP over TCP.',
      );
    }
    if (lower.contains('no video frame within timeout')) {
      return _tvText(
        context,
        zh: AppText.ui('GStreamer 已连接 RTSP，但未收到视频帧。\n') +
            AppText.ui('请确认编码为 H.264/H.265，并检查聚合设备视频输出是否正常。'),
        en: 'GStreamer connected to RTSP but received no video frames.\n'
            'Verify H.264/H.265 encoding and that the video source is active.',
      );
    }
    return err;
  }

  bool _isAndroidGstreamerDisplayFailure(String message) {
    final lower = message.toLowerCase();
    return lower.contains('start timed out') ||
        lower.contains('gstreamer start timed out') ||
        lower.contains('start_timeout') ||
        lower.contains('start_busy') ||
        lower.contains('start_failed') ||
        lower.contains('start_cancelled') ||
        lower.contains('no video frame') ||
        lower.contains('vsink not found') ||
        lower.contains('not a video overlay');
  }

  Future<void> _handleUvcPipelineError(String err) async {
    debugPrint('📹 [视频窗口] UVC 管线错误: $err');
    final switched = await _tryNextUvcPlaybackCandidate();
    if (switched || !mounted) return;
    setState(() {
      _isVideoStreamStarted = false;
      _isVideoStreamStarting = false;
      _isVideoInitialized = false;
      _videoError = _formatUvcPipelineError(err);
    });
    _updateConnectionStatus();
  }

  void _handleNativeRtspPipelineError(String err) {
    _stopVideoReconnectWatchdog();
    if (_isPermanentRtspPipelineError(err)) {
      debugPrint('📹 [视频窗口] 永久 RTSP 错误，停止重连: $err');
      if (mounted) {
        setState(() {
          _isVideoStreamStarted = false;
          _isVideoStreamStarting = false;
          _isVideoInitialized = false;
          _videoError = _formatRtspPipelineError(err);
        });
        _updateConnectionStatus();
      }
      return;
    }
    _requestRtspAutoReconnect(err);
  }

  Future<void> _fallbackToVlcDueToMissingGstreamer(String err) async {
    if (!mounted || _gstreamerUnavailableFallbackToVlc) {
      return;
    }
    debugPrint('📹 [视频窗口] 检测到 GStreamer 不可用: $err');

    _rtspBackendErrorSubscription?.cancel();
    _rtspBackendErrorSubscription = null;
    _rtspBackendFrameSubscription?.cancel();
    _rtspBackendFrameSubscription = null;
    final backend = _rtspBackend;
    _rtspBackend = null;
    await backend?.dispose();

    // Windows 无 VLC 平台通道；先尝试将系统 GStreamer 同步到安装目录
    if (Platform.isWindows) {
      final repaired = await GStreamerRuntimeDiagnostic.attemptAutoRepair();
      if (repaired && mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _startVideoStream();
        });
        return;
      }
      final diag = VideoManagerProvider.windowsGstreamerDiagnostics ??
          await GStreamerRuntimeDiagnostic.fetch(force: true);
      if (!mounted) return;
      setState(() {
        _isVideoStreamStarted = false;
        _isVideoStreamStarting = false;
        _isVideoInitialized = false;
        _videoError = GStreamerRuntimeDiagnostic.formatWindowsUserMessage(diag);
        _updateConnectionStatus();
      });
      return;
    }

    if (Platform.isAndroid) {
      if (!mounted) return;
      setState(() {
        _isVideoStreamStarted = false;
        _isVideoStreamStarting = false;
        _isVideoInitialized = false;
        _videoError = _tvText(
          context,
          zh: AppText.ui('当前 APK 未编入 GStreamer 运行时，无法与 QGC 一样播放 RTSP。\n') +
              AppText.ui('请使用已启用 GStreamer 的构建（见 scripts/setup_gstreamer_android.ps1）。'),
          en: 'GStreamer runtime is not available in this APK. '
              'Rebuild with Android GStreamer (see scripts/setup_gstreamer_android.ps1) to match QGC.',
        );
      });
      _updateConnectionStatus();
      return;
    }

    if (!mounted) return;
    setState(() {
      _isVideoStreamStarted = false;
      _isVideoStreamStarting = false;
      _isVideoInitialized = false;
      _videoError = _tvText(
        context,
        zh: AppText.ui('GStreamer 不可用，请检查安装或改用其他视频后端。'),
        en: 'GStreamer is unavailable. Check installation or switch video backend.',
      );
    });
    _updateConnectionStatus();
  }

  /// 加载视频设置
  Future<void> _loadVideoSettings() async {
    await _storageService.init();
    if (Platform.isAndroid) {
      await _getAndroidSdkInt();
      await VideoManagerProvider.ensureAndroidGstreamerCapability();
    }
    if (Platform.isWindows) {
      await VideoManagerProvider.ensureWindowsGstreamerCapability();
    }
    final storedBackend = _storageService.getVideoBackend();
    var backend = VideoBackendTypeExtension.fromStorage(storedBackend);
    if (storedBackend == null ||
        storedBackend.isEmpty ||
        backend == VideoBackendType.auto) {
      if (backend == VideoBackendType.auto) {
        backend = VideoBackendTypeExtension.defaultForPlatform();
      }
      await _storageService.setVideoBackend(backend.storageValue);
    }
    if (!mounted) return;
    setState(() {
      _videoSourceType = _storageService.getVideoSourceType() ?? 'rtsp';
      _rtspUrl = _storageService.getVideoRtspUrl()?.trim();
      _openIpcSettings = _storageService.getOpenIpcSettings();
      _thermalRtspUrl =
          _storageService.getString('video_thermal_rtsp_url')?.trim();
      _thermalPipEnabled =
          _storageService.getBool('video_thermal_pip_enabled', false);
    });
    _syncDualStreamSessionState();

    // 设置USB网卡监听器
    _setupUsbNetworkListener();

    // 延迟启动，确保UI已构建完成
    // 只有在视频开关开启时才启动视频流
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkAndStartVideoStream();
    });
  }

  /// 检查视频开关状态并启动或停止视频流
  void _checkAndStartVideoStream() {
    final isEnabled = _storageService.isVideoEnabled();
    if (isEnabled) {
      if (Platform.isWindows &&
          !_isVideoStreamStarted &&
          !_isVideoStreamStarting) {
        unawaited(_startVideoStreamWhenMapIdle());
        return;
      }
      _startVideoStream();
    } else {
      debugPrint('📹 [视频窗口] 视频开关已关闭，不启动视频流');
      // 如果视频开关关闭，确保停止已运行的视频流
      _stopVideoStream();
      if (_videoSourceType == 'openipc') {
        _stopOpenIpcStream();
      }
    }
  }

  /// 启动视频流
  void _startVideoStream() {
    // 每次启动前刷新最新配置，避免设置页修改后本地状态未及时同步导致误判“地址为空”。
    _videoSourceType = _storageService.getVideoSourceType() ?? 'rtsp';
    _rtspUrl = _storageService.getVideoRtspUrl()?.trim();
    _openIpcSettings = _storageService.getOpenIpcSettings();
    _thermalRtspUrl =
        _storageService.getString('video_thermal_rtsp_url')?.trim();
    _thermalPipEnabled =
        _storageService.getBool('video_thermal_pip_enabled', false);
    final configuredBackend = VideoBackendTypeExtension.fromStorage(
      _storageService.getString('video_backend'),
    );
    final effectiveBackend = VideoManagerProvider().getEffectiveBackendType();
    if (Platform.isAndroid &&
        configuredBackend == VideoBackendType.gstreamer &&
        !VideoManagerProvider.androidGstreamerRuntimeAvailable &&
        !_androidBackendMismatchHintShown) {
      _androidBackendMismatchHintShown = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _tvText(
                context,
                zh: AppText.ui('当前 APK 未编入 GStreamer 运行时，RTSP 无法按 QGC 方式播放。请使用启用 GStreamer 的 APK。'),
                en: 'This APK does not include the GStreamer runtime. RTSP cannot play the QGC way. Use a GStreamer-enabled build.',
              ),
            ),
            duration: const Duration(seconds: 5),
          ),
        );
      });
    }
    if (_vlcChannelUnavailable && effectiveBackend == VideoBackendType.vlc) {
      debugPrint('⚠️ [视频窗口] VLC 平台通道不可用，跳过重复启动');
      _isVideoStreamStarting = false;
      if (mounted) {
        setState(() {
          _isVideoInitialized = false;
          _isVideoStreamStarted = false;
          _videoError =
              'VLC backend is unavailable on this runtime (platform channel missing). '
              'Please switch backend to GStreamer or rebuild with VLC support.';
          _updateConnectionStatus();
        });
      }
      return;
    }

    VideoObservabilityService().emit(
      'video_stream_start_requested',
      payload: {
        'source': _videoSourceType ?? 'unknown',
        'backend': effectiveBackend.storageValue,
      },
    );
    // 检查视频开关状态
    if (!_storageService.isVideoEnabled()) {
      debugPrint('📹 [视频窗口] 视频开关已关闭，不启动视频流');
      return;
    }

    // 防止重复启动
    if (_isVideoStreamStarting || _isVideoStreamStarted) {
      if (_isVideoStreamStarting &&
          !_isVideoStreamStarted &&
          Platform.isAndroid &&
          _videoStreamStartTime != null &&
          DateTime.now().difference(_videoStreamStartTime!) >
              Duration(
                seconds: (_storageService.getVideoRtspTimeout() * 3 + 22)
                    .clamp(25, 120),
              )) {
        _retryCount++;
        final delay = AppPerformanceHints.videoRestartBackoff(_retryCount);
        _logVideoSampled(
          'video_start_stuck',
          '📹 [视频窗口] 启动卡住，${delay.inMilliseconds}ms 后重建 GStreamer 视图',
        );
        unawaited(_rtspGstreamerChannel
            .invokeMethod<void>('stop')
            .catchError((_) {}));
        setState(() {
          _isVideoStreamStarting = false;
          _isVideoStreamStarted = false;
          _viewKeyCounter++;
        });
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _scheduleVideoStreamStart(delay: delay, reason: 'start_stuck');
          }
        });
        return;
      }
      _logVideoSampled(
        'video_duplicate_start',
        '📹 [视频窗口] 视频流正在启动或已启动，跳过重复启动',
      );
      return;
    }

    _isVideoStreamStarting = true;
    _videoStreamStartTime = DateTime.now();
    _rtspReconnectAttempt = 0;
    _syncVideoPlaybackPerformanceHint();
    _syncDualStreamSessionState();

    // Windows / Android / iOS：RTSP / USB 视频使用原生后端（手机端不含 VLC）
    final androidGstreamerRtsp =
        Platform.isAndroid && _androidRtspUseGstreamerNative();
    final windowsGstreamerNative = Platform.isWindows &&
        (_videoSourceType == 'rtsp' || _videoSourceType == 'uvc');
    final iosNativeRtsp = (Platform.isIOS || Platform.isMacOS) &&
        _videoSourceType == 'rtsp' &&
        VideoManagerProvider().getEffectiveBackendType() ==
            VideoBackendType.iosNative;

    if (_videoSourceType == 'uvc') {
      var deviceId = _storageService.getUvcPlaybackDeviceId()?.trim() ??
          _storageService.getUvcDeviceId()?.trim();
      if (deviceId == null || deviceId.isEmpty) {
        setState(() {
          _videoError = _tvText(
            context,
            zh: AppText.ui('未选择 USB 视频设备，请在视频设置中连接'),
            en: 'No USB video device selected. Connect one in video settings.',
          );
          _isVideoStreamStarting = false;
        });
        return;
      }
      if (Platform.isAndroid &&
          !VideoManagerProvider.androidGstreamerRuntimeAvailable &&
          !UvcVideoUri.isDirectCaptureDeviceId(deviceId)) {
        final usbId = _storageService.getUvcDeviceId()?.trim();
        if (usbId != null && usbId.startsWith('/dev/bus/usb')) {
          deviceId = 'usb-direct:$usbId';
          debugPrint(
            '📹 [视频窗口] GStreamer 不可用，USB 采集卡改走直采: $deviceId',
          );
        } else {
          setState(() {
            _videoError = _tvText(
              context,
              zh: AppText.ui('USB 视频需 GStreamer 后端，请使用编入 GStreamer 的 APK'),
              en: 'USB video requires the GStreamer backend in this build.',
            );
            _isVideoStreamStarting = false;
          });
          return;
        }
      }
      if (!Platform.isWindows && !Platform.isAndroid) {
        setState(() {
          _videoError = _tvText(
            context,
            zh: AppText.ui('USB 视频仅支持 Windows / Android'),
            en: 'USB video is only supported on Windows and Android.',
          );
          _isVideoStreamStarting = false;
        });
        return;
      }
      _rtspUrl = UvcVideoUri.build(deviceId!);
      _uvcPlaybackCandidateIndex = 0;
      _setupRtspBackendIfNeeded();
      setState(() {
        _videoError = null;
      });
      _armGstreamerStartWatchdog();
      return;
    }

    if (_videoSourceType == 'rtsp' &&
        (windowsGstreamerNative ||
            androidGstreamerRtsp ||
            iosNativeRtsp)) {
      if (_rtspUrl == null || _rtspUrl!.isEmpty) {
        setState(() {
          _videoError =
              _tvText(context, zh: AppText.tr('RTSP 地址为空', 'RTSP address is empty'), en: 'RTSP URL is empty');
          _isVideoStreamStarting = false;
        });
        return;
      }
      final validationError = VideoUriValidator.validate(_rtspUrl);
      if (validationError != null) {
        setState(() {
          _videoError = validationError;
          _isVideoStreamStarting = false;
        });
        return;
      }
      if (Platform.isAndroid &&
          androidGstreamerRtsp &&
          !VideoManagerProvider.androidGstreamerRuntimeAvailable) {
        setState(() {
          _videoError = _tvText(
            context,
            zh: AppText.ui('当前 APK 未编入 GStreamer 运行时，无法按 QGC 方式播放 RTSP。'),
            en: 'GStreamer runtime is missing in this APK. Cannot play RTSP like QGC.',
          );
          _isVideoStreamStarting = false;
        });
        return;
      }
      if (VideoUriValidator.requiresGstreamerBackend(_rtspUrl) &&
          Platform.isAndroid &&
          !VideoManagerProvider.androidGstreamerRuntimeAvailable) {
        setState(() {
          _videoError = _tvText(
            context,
            zh: AppText.ui('UDP/MPEG-TS 视频需 GStreamer 后端，请在视频设置中启用 GStreamer 构建。'),
            en: 'UDP/MPEG-TS video requires the GStreamer backend.',
          );
          _isVideoStreamStarting = false;
        });
        return;
      }
      if (androidGstreamerRtsp) {
        debugPrint(
            '📹 [视频窗口] Android RTSP 使用 GStreamer（与 QGC GstVideoReceiver 对齐，不回退）');
      }
      _setupRtspBackendIfNeeded();
      setState(() {
        _videoError = null;
        // 保持 _isVideoStreamStarting=true，待 GStreamer/ExoPlayer onInitialized 再标记已启动
      });
      if ((Platform.isWindows || Platform.isAndroid) &&
          (androidGstreamerRtsp ||
              VideoManagerProvider().getEffectiveBackendType() ==
                  VideoBackendType.gstreamer)) {
        _armGstreamerStartWatchdog();
      }
      return;
    }

    if (_videoSourceType == 'rtsp') {
      if (Platform.isWindows) {
        _isVideoStreamStarting = false;
        if (mounted) {
          setState(() {
            _videoError = _tvText(
              context,
              zh: AppText.ui('Windows 请使用 GStreamer 后端（视频设置），勿选 ExoPlayer。'),
              en: 'On Windows use the GStreamer backend in video settings.',
            );
          });
        }
      } else if (Platform.isAndroid || Platform.isIOS || Platform.isMacOS) {
        _isVideoStreamStarting = false;
        if (mounted) {
          setState(() {
            _videoError = _tvText(
              context,
              zh: AppText.ui('请使用 Apple Native 或 GStreamer 后端（视频设置）。'),
              en: 'Use Apple Native or GStreamer in video settings.',
            );
          });
        }
      } else {
        unawaited(_startRtspStream());
      }
    } else if (_videoSourceType == 'openipc') {
      _startOpenIpcStream();
    } else if (_videoSourceType == 'uvc') {
      _isVideoStreamStarting = false;
      if (mounted) {
        setState(() {
          _videoError = _tvText(
            context,
            zh: AppText.ui('USB 视频需 GStreamer 后端'),
            en: 'USB video requires the GStreamer backend.',
          );
        });
      }
    } else {
      debugPrint('⚠️ [视频窗口] 不支持的视频源类型: $_videoSourceType');
      _isVideoStreamStarting = false;
    }
  }

  /// 启动OpenIpc流（通过RTSP转发）
  Future<void> _startOpenIpcStream() async {
    // 防止重复启动
    if (_isVideoStreamStarted) {
      debugPrint('📹 [视频窗口] OpenIpc流已启动，跳过重复启动');
      return;
    }

    if (_openIpcSettings == null) {
      debugPrint('⚠️ [视频窗口] OpenIpc设置为空，无法启动OpenIpc流');
      _isVideoStreamStarting = false;
      setState(() {
        _videoError = _tvText(context,
            zh: AppText.ui('OpenIPC 设置为空'), en: 'OpenIPC settings are empty');
      });
      return;
    }

    final channel = _openIpcSettings!['channel'] ?? 36;
    final bandwidth = _openIpcSettings!['bandwidth'] ?? '20Mhz';
    final codec = _openIpcSettings!['codec'] ?? 'h265';
    debugPrint('📹 [视频窗口] 启动OpenIpc流: 信道=$channel, 频宽=$bandwidth, 编解码器=$codec');

    try {
      // Android 11 Texture：先挂 Flutter Texture 再等首帧，避免 FPS 看门狗 15s 误报
      if (Platform.isAndroid) {
        if (_androidSdkInt == null) {
          await _getAndroidSdkInt();
        }
        if (_androidSdkInt != null && _androidSdkInt! <= 30) {
          _useTextureWidget = true;
          _useAndroidView = false;
          await _ensureOpenIpcFlutterTexture();
          if (mounted) {
            setState(() {});
            await WidgetsBinding.instance.endOfFrame;
          }
        }
      }

      // 步骤0: 先初始化 OpenIPC 资源（创建对象、请求权限、刷新适配器、启动设备）
      // 关键修复：必须在启动视频流之前调用 initOpenIpcResources
      debugPrint('🚀 [视频窗口] 初始化 OpenIPC 资源（创建对象、请求权限、刷新适配器）...');
      try {
        final initResult =
            await _openIpcChannel.invokeMethod<bool>('initOpenIpcResources');
        debugPrint(
            '📹 [视频窗口] initOpenIpcResources 返回结果: $initResult (类型: ${initResult.runtimeType})');
        if (initResult != true) {
          debugPrint('❌ [视频窗口] OpenIPC 资源初始化失败: initResult=$initResult');
          if (mounted) {
            setState(() {
              _videoError = _tvText(context,
                  zh: AppText.ui('OpenIPC 资源初始化失败。\n请检查 USB 适配器连接与权限。'),
                  en: 'OpenIPC resource initialization failed.\nPlease check USB adapter connection and permission.');
            });
          }
          _isVideoStreamStarting = false;
          return;
        }
        debugPrint('✅ [视频窗口] OpenIPC 资源初始化成功');
      } catch (e, stackTrace) {
        debugPrint('❌ [视频窗口] 初始化 OpenIPC 资源时出错: $e');
        debugPrint('❌ [视频窗口] 堆栈跟踪: $stackTrace');
        if (mounted) {
          setState(() {
            _videoError = _tvText(context,
                zh: '${AppText.ui('初始化 OpenIPC 资源失败：')}${e}',
                en: 'Failed to initialize OpenIPC resources: $e');
          });
        }
        _isVideoStreamStarting = false;
        return;
      }

      // 步骤1: 网络诊断 - 检查网络接口（用于调试信息）
      debugPrint('📡 [视频窗口] 开始网络诊断...');
      await NetworkDiagnostics.printNetworkInterfaces();

      // 关键修复：参考 aet-groundstation 工程，使用 Android 原生 DatagramSocket
      // Flutter 的 RawDatagramSocket 在某些 Android 设备上无法正确接收 USB 网卡数据包
      // 参考工程使用 C++ 原生 Socket API 或 Java DatagramSocket，都能正常工作
      debugPrint('📡 [视频窗口] 使用 Android 原生 UDP Socket（参考 aet-groundstation 实现）');
      debugPrint('📡 [视频窗口] 跳过 Flutter UDP 接收器，使用 Android 原生 DatagramSocket');

      // 平台检测：Android 使用直接解码；Windows 使用 WFB-NG + GStreamer UDP
      final isAndroid = Platform.isAndroid;
      _useDirectDecode = isAndroid;

      if (Platform.isWindows) {
        debugPrint('📹 [视频窗口] Windows：WFB-NG 收包 + GStreamer UDP 解码');
        final result = await _openIpcChannel
            .invokeMethod<Map<dynamic, dynamic>>('startVideo', {
          'channel': channel,
          'bandwidth': bandwidth,
          'codec': codec,
          'useDirectDecode': false,
        });
        if (result != null && result['success'] == true) {
          final relayUrl = result['rtspUrl'] as String? ??
              (codec == 'h265'
                  ? 'udp265://127.0.0.1:5600'
                  : 'udp://127.0.0.1:5600');
          _openIpcRtspUrl = relayUrl;
          if (mounted) {
            setState(() {
              _rtspUrl = relayUrl;
              _isVideoInitialized = false;
              _videoError = null;
            });
          }
          _syncDualStreamSessionState();
          _startVideoStream();
        } else {
          _isVideoStreamStarting = false;
          _isVideoStreamStarted = false;
          if (mounted) {
            setState(() {
              _videoError = _tvText(context,
                  zh: AppText.ui('OpenIPC 视频流启动失败，请检查 RTL8812AU 网卡与 gs.key。'),
                  en: 'Failed to start OpenIPC stream. Check RTL8812AU adapter and gs.key.');
            });
          }
        }
        return;
      }

      if (_useDirectDecode) {
        // Android 平台：直接解码模式（低延迟）
        debugPrint('📹 [视频窗口] Android 平台：使用直接解码模式（低延迟）');

        // 确保已获取 Android SDK 版本
        if (_androidSdkInt == null) {
          debugPrint('📱 [视频窗口] 获取 Android SDK 版本...');
          await _getAndroidSdkInt();
          debugPrint(
              '📱 [视频窗口] Android SDK 版本获取完成: $_androidSdkInt, useTextureWidget=$_useTextureWidget');
        }

        // 统一：Android 12+ AndroidView；Android 11 Flutter Texture（HUD 可叠在画面上）
        if (_androidSdkInt != null && _androidSdkInt! <= 30) {
          _useTextureWidget = true;
          _useAndroidView = false;
        } else {
          _useTextureWidget = false;
        }

        // Android 11：创建 Flutter Texture，不再用 WindowManager 盖住顶栏/HUD/地图
        if (!_useAndroidView) {
          debugPrint('📱 [视频窗口] Android 11: 使用 Flutter Texture（绕过 PlatformView）');
          _cachedVideoContent = null;
          _cachedVideoContentKey = null;
          _androidViewId = -1;
          await _ensureOpenIpcFlutterTexture();
          if (mounted) {
            setState(() {});
          }
        } else {
          // Android 12+ 上，创建 AndroidView（触发 Surface 创建）
          debugPrint('📱 [视频窗口] Android 12+: 创建 AndroidView + SurfaceView');
          // 注意：viewId 应该由 onPlatformViewCreated 回调设置
          // 初始值设为 null，等待 onPlatformViewCreated 更新
          _androidViewId = null;

          // 先创建 AndroidView（触发 Surface 创建）
          // 通过 setState 触发 build，让 AndroidView 被创建
          if (mounted) {
            setState(() {
              // 确保 _useDirectDecode 已设置
              // 触发 rebuild，让 _buildAndroidDirectDecodeView 被调用
            });
          }

          // 等待 AndroidView 创建和 Surface 初始化（需要更多时间）
          // 增加等待时间，确保 AndroidView 完全创建
          await Future.delayed(const Duration(milliseconds: 500));

          // 等待 onPlatformViewCreated 回调更新 _androidViewId
          // 如果 AndroidView 创建成功，onPlatformViewCreated 会更新 _androidViewId
          // 这里我们等待最多 5 秒，每 100ms 检查一次
          int waitCount = 0;
          while (waitCount < 50 && _androidViewId == null) {
            await Future.delayed(const Duration(milliseconds: 100));
            waitCount++;
            // 只在关键时间点输出日志（减少日志频率）
            if (waitCount == 10 ||
                waitCount == 20 ||
                waitCount == 30 ||
                waitCount == 40 ||
                waitCount == 50) {
              debugPrint(
                  '⏳ [视频窗口] 等待 AndroidView 创建... (${waitCount * 100}ms)');
            }
          }
        }

        if (_androidViewId == null) {
          debugPrint('⚠️ [视频窗口] AndroidView 创建超时（5秒），但继续尝试启动 VideoPlayer');
          // 清除缓存，强制下次重建
          _cachedVideoContent = null;
          _cachedVideoContentKey = null;
          debugPrint('💡 [视频窗口] 如果 Surface 等待超时，请检查 AndroidView 是否正确创建');
        } else {
          // 关键修复：在 Android 11 上，_androidViewId = -1 表示使用直接 SurfaceView，不是 AndroidView
          if (!_useAndroidView && _androidViewId == -1) {
            debugPrint(
                '✅ [视频窗口] Android 11: Texture/直接 Surface 路径就绪（viewId=-1, textureId=$_androidTextureId）');
          } else {
            debugPrint('✅ [视频窗口] AndroidView 已创建: viewId=$_androidViewId');
          }
        }

        // 启动视频服务器（Android 端会等待 Surface 就绪）
        // 注意：传递 viewId（Flutter 分配的 Platform View ID），用于查找 Surface
        // Surface 就绪时使用的是 viewId 作为 key

        // 调试：确保 viewId 正确传递
        debugPrint(
            '📹 [视频窗口] 准备调用 startVideo: viewId=$_androidViewId, useTextureWidget=$_useTextureWidget');

        debugPrint(
            '📹 [视频窗口] 调用 startVideo，参数: channel=$channel, bandwidth=$bandwidth, codec=$codec, useTextureWidget=$_useTextureWidget, viewId=$_androidViewId');
        try {
          final result = await _openIpcChannel
              .invokeMethod<Map<dynamic, dynamic>>('startVideo', {
            'channel': channel,
            'bandwidth': bandwidth,
            'codec': codec,
            'useFlutterUdp': false, // 使用 Android 原生 DatagramSocket
            'useDirectDecode': _useDirectDecode, // Android 平台使用直接解码
            'useTextureWidget': _useTextureWidget,
            'textureId': _androidTextureId,
            'viewId':
                _androidViewId, // Flutter 分配的 Platform View ID（用于查找 Surface）
          });

          debugPrint(
              '📹 [视频窗口] startVideo 返回结果: $result (类型: ${result.runtimeType})');

          if (result != null && result['success'] == true) {
            final mode = result['mode'] as String?;
            final waitingForSurface =
                result['waitingForSurface'] as bool? ?? false;

            debugPrint(
                '📹 [视频窗口] startVideo 成功: mode=$mode, waitingForSurface=$waitingForSurface, _useDirectDecode=$_useDirectDecode');
            final returnedTextureId = result['textureId'];
            if (returnedTextureId is int) {
              _androidTextureId = returnedTextureId;
            } else if (returnedTextureId is num) {
              _androidTextureId = returnedTextureId.toInt();
            }

            // 同步视频源类型到录制服务
            final recordingService = VideoRecordingService();
            recordingService.setVideoSourceType('openipc');

            if (mode == 'directDecode' && _useDirectDecode) {
              if (waitingForSurface) {
                debugPrint('⏳ [视频窗口] VideoPlayer 已创建，等待 Surface 就绪...');
                // Surface 就绪后会自动启动，这里只标记为初始化中
                if (mounted) {
                  setState(() {
                    _isVideoInitialized = true;
                    _videoError = null;
                  });
                }
                // 标记视频流已启动（即使还在等待 Surface）
                _isVideoStreamStarted = true;
                _isVideoStreamStarting = false;
                _videoStreamStartTime = DateTime.now(); // 记录启动时间
                _retryCount = 0; // 重置重试次数（启动成功）
                // 清除 WfbNgLink 状态缓存，下次检查时重新获取
                _cachedWfbNgLinkIsRunning = null;
                _lastWfbNgLinkStatusCheck = null;
                // 启动帧率统计
                _startFpsCounter();
                // 更新连接状态
                final oldStatus = _connectionStatus;
                final oldColor = _connectionStatusColor;
                _updateConnectionStatus();
                // 优化：只在连接状态真正变化时才调用 setState
                if (mounted &&
                    (oldStatus != _connectionStatus ||
                        oldColor != _connectionStatusColor)) {
                  setState(() {});
                }
              } else {
                debugPrint('✅ [视频窗口] Android 直接解码模式已启动');
                // 标记视频流已启动
                _isVideoStreamStarted = true;
                _isVideoStreamStarting = false;
                _videoStreamStartTime = DateTime.now(); // 记录启动时间
                _retryCount = 0; // 重置重试次数（启动成功）
                // 清除 WfbNgLink 状态缓存，下次检查时重新获取
                _cachedWfbNgLinkIsRunning = null;
                _lastWfbNgLinkStatusCheck = null;
                // 启动帧率统计
                _startFpsCounter();
                // 更新连接状态
                _updateConnectionStatus();
                if (mounted) {
                  setState(() {
                    _isVideoInitialized = true;
                    _videoError = null;
                  });
                }
              }
            } else {
              // 如果 mode 不是 'directDecode' 或 _useDirectDecode 不是 true，仍然标记为已启动
              // 因为 Android 端已经启动了 VideoPlayer（从日志看 VideoPlayer 已启动）
              debugPrint(
                  '⚠️ [视频窗口] mode=$mode, _useDirectDecode=$_useDirectDecode，但 Android 端已启动，标记为已启动');
              _isVideoStreamStarted = true;
              _isVideoStreamStarting = false;
              _videoStreamStartTime = DateTime.now(); // 记录启动时间
              _retryCount = 0; // 重置重试次数（启动成功）
              // 启动帧率统计
              _startFpsCounter();
              // 更新连接状态
              _updateConnectionStatus();
              if (mounted) {
                setState(() {
                  _isVideoInitialized = true;
                  _videoError = null;
                });
              }
            }
          } else {
            // result 为 null 或 success 不为 true，说明启动失败
            // 关键修复：不要标记为已启动，应该重置状态，允许重试
            debugPrint('❌ [视频窗口] startVideo 返回失败，重置状态以允许重试: result=$result');
            _isVideoStreamStarted = false;
            _isVideoStreamStarting = false;
            if (mounted) {
              setState(() {
                _isVideoInitialized = false;
                _videoError = _tvText(context,
                    zh: AppText.ui('视频流启动失败，请检查 USB 适配器状态。'),
                    en: 'Failed to start video stream. Please check USB adapter status.');
              });
            }
            // 停止帧率统计（如果已启动）
            _stopFpsCounter();
          }
        } catch (e, stackTrace) {
          debugPrint('❌ [视频窗口] 调用 startVideo 时出错: $e');
          debugPrint('❌ [视频窗口] 堆栈跟踪: $stackTrace');
          if (mounted) {
            setState(() {
              _videoError = _tvText(context,
                  zh: '${AppText.ui('启动视频失败：')}${e}', en: 'Failed to start video: $e');
            });
          }
          _isVideoStreamStarting = false;
          return;
        }
      } else {
        // RTSP 转发模式：启动视频服务器
        final result = await _openIpcChannel
            .invokeMethod<Map<dynamic, dynamic>>('startVideo', {
          'channel': channel,
          'bandwidth': bandwidth,
          'codec': codec,
          'useFlutterUdp': false, // 使用 Android 原生 DatagramSocket
          'useDirectDecode': _useDirectDecode, // Android 平台使用直接解码
        });

        if (result != null && result['success'] == true) {
          final mode = result['mode'] as String?;

          if (mode == 'directDecode' && _useDirectDecode) {
            // 直接解码模式（不应该到这里，但保留以防万一）
            debugPrint('✅ [视频窗口] Android 直接解码模式已启动');
            if (mounted) {
              setState(() {
                _isVideoInitialized = true;
                _videoError = null;
              });
            }
          } else {
            // RTSP 转发模式
            final rtspUrl = result['rtspUrl'] as String?;
            if (rtspUrl != null) {
              _openIpcRtspUrl = rtspUrl;
              debugPrint('✅ [视频窗口] OpenIpc RTSP服务器已启动: $rtspUrl');

              // 使用转发的 RTSP URL 启动视频流
              setState(() {
                _rtspUrl = rtspUrl;
              });
              _syncDualStreamSessionState();

              // 启动 RTSP 播放（Windows 走 GStreamer 原生视图）
              _startVideoStream();
            } else {
              debugPrint('❌ [视频窗口] OpenIpc RTSP URL为空');
              setState(() {
                _videoError = _tvText(context,
                    zh: AppText.ui('无法获取 RTSP 地址'), en: 'Unable to get RTSP URL');
              });
            }
          }
        } else {
          debugPrint('❌ [视频窗口] OpenIpc流启动失败');
          _isVideoStreamStarting = false;
          _isVideoStreamStarted = false;
          _videoStreamStartTime = null; // 重置启动时间
          setState(() {
            _videoError = _tvText(context,
                zh: AppText.ui('OpenIPC 视频流启动失败'), en: 'Failed to start OpenIPC stream');
          });
        }
      }
    } catch (e) {
      debugPrint('❌ [视频窗口] OpenIpc流启动异常: $e');
      _isVideoStreamStarting = false;
      _isVideoStreamStarted = false;
      _videoStreamStartTime = null; // 重置启动时间
      setState(() {
        _videoError = _tvText(context,
            zh: '${AppText.ui('OpenIPC 视频流启动异常：')}${e}', en: 'OpenIPC stream start exception: $e');
      });
      // 注意：使用 Android 原生 UDP Socket，不需要停止 Flutter UDP 接收器
    }
  }

  /// OpenIPC 启动超时：先同步查 Wfb，仅在确认失败时才停流重试。
  Future<void> _handleOpenIpcStartupTimeout(int timeoutSeconds) async {
    if (_openIpcStartupTimeoutInProgress ||
        !_isVideoStreamStarted ||
        _videoStreamStartTime == null ||
        _hasReceivedFpsData) {
      return;
    }
    _openIpcStartupTimeoutInProgress = true;
    try {
      debugPrint(
          '⚠️ [视频窗口] OpenIPC ${timeoutSeconds}s 内未收到首帧，同步检查 WfbNgLink 后再决定是否重试');
      final shouldRetry = await _checkWfbNgLinkStatusBeforeRetry();
      if (!mounted) return;

      if (!shouldRetry) {
        final wfbRunning = _cachedWfbNgLinkIsRunning == true;
        if (wfbRunning) {
          debugPrint('💡 [视频窗口] WfbNgLink 已在运行，继续等待首帧（不重试）');
          setState(() => _videoError = null);
        } else {
          debugPrint('🛑 [视频窗口] WfbNgLink 初始化失败，停止重试');
          _isVideoStreamStarted = false;
          _isVideoStreamStarting = false;
          _videoStreamStartTime = null;
          _stopFpsCounter();
          setState(() {
            _isVideoInitialized = false;
            _videoError = _tvText(
              context,
              zh: AppText.ui('WfbNgLink 硬件初始化失败，请检查或重置 USB 网卡。'),
              en:
                  'WfbNgLink hardware initialization failed. Please check or reset the USB adapter.',
            );
          });
        }
        return;
      }

      if (_retryCount >= _maxRetryCount) {
        debugPrint('❌ [视频窗口] 已达到最大重试次数（$_maxRetryCount），停止重试');
        _isVideoStreamStarted = false;
        _isVideoStreamStarting = false;
        _videoStreamStartTime = null;
        _retryCount = 0;
        _stopFpsCounter();
        setState(() {
          _isVideoInitialized = false;
          _videoError = _tvText(
            context,
            zh: '${AppText.ui('视频流重试 ')}${_maxRetryCount}${AppText.ui(' 次后仍启动失败，请检查 USB 适配器状态。')}',
            en:
                'Failed to start video stream after $_maxRetryCount retries. Please check USB adapter status.',
          );
        });
        return;
      }

      _retryCount++;
      debugPrint('🔄 [视频窗口] WfbNgLink 确认未就绪，停流重试（第 $_retryCount/$_maxRetryCount 次）');
      _isVideoStreamStarted = false;
      _isVideoStreamStarting = false;
      _videoStreamStartTime = null;
      _stopFpsCounter();
      setState(() {
        _isVideoInitialized = false;
        _videoError = _tvText(
          context,
          zh: '${AppText.ui('视频流启动失败，正在重试（')}${_retryCount}${'/'}${_maxRetryCount}${'）...'}',
          en: 'Video stream start failed, retrying ($_retryCount/$_maxRetryCount)...',
        );
      });

      if (_storageService.isVideoEnabled() && _videoSourceType == 'openipc') {
        await Future.delayed(const Duration(milliseconds: 500));
        if (mounted &&
            _storageService.isVideoEnabled() &&
            !_isVideoStreamStarted &&
            !_isVideoStreamStarting) {
          _startVideoStream();
        }
      }
    } catch (e) {
      debugPrint('⚠️ [视频窗口] OpenIPC 启动超时处理失败: $e');
    } finally {
      _openIpcStartupTimeoutInProgress = false;
    }
  }

  /// 异步检查 WfbNgLink 状态并更新缓存（不阻塞）
  void _checkWfbNgLinkStatusAsync() {
    if (_videoSourceType != 'openipc') return;

    // 避免频繁调用，如果最近检查过（5秒内），跳过
    if (_lastWfbNgLinkStatusCheck != null &&
        DateTime.now().difference(_lastWfbNgLinkStatusCheck!) <
            _wfbNgLinkStatusCacheDuration) {
      return;
    }

    _openIpcChannel
        .invokeMethod<Map<dynamic, dynamic>>('getWfbNgLinkStatus')
        .then((status) {
      if (status != null && mounted) {
        final isRunning = status['isRunning'] as bool? ?? false;
        final isStarted = status['isStarted'] as bool? ?? false;
        final hasActiveDevice = status['hasActiveDevice'] as bool? ?? false;

        _cachedWfbNgLinkIsRunning = isRunning && isStarted && hasActiveDevice;
        _lastWfbNgLinkStatusCheck = DateTime.now();
      }
    }).catchError((e) {
      debugPrint('⚠️ [视频窗口] 异步检查 WfbNgLink 状态失败: $e');
    });
  }

  /// 检查 WfbNgLink 状态（在重试前调用）
  /// 返回：是否应该继续重试（true=可以重试，false=不应重试，继续等待）
  Future<bool> _checkWfbNgLinkStatusBeforeRetry() async {
    try {
      debugPrint('🔍 [视频窗口] 检查 WfbNgLink 状态（重试前）...');
      final status = await _openIpcChannel
          .invokeMethod<Map<dynamic, dynamic>>('getWfbNgLinkStatus');

      if (status != null) {
        final isCreated = status['isCreated'] as bool? ?? false;
        final isRunning = status['isRunning'] as bool? ?? false;
        final isStarted = status['isStarted'] as bool? ?? false;
        final hasActiveDevice = status['hasActiveDevice'] as bool? ?? false;

        // 更新缓存
        _cachedWfbNgLinkIsRunning = isRunning && isStarted && hasActiveDevice;
        _lastWfbNgLinkStatusCheck = DateTime.now();

        debugPrint(
            '📊 [视频窗口] WfbNgLink 状态: isCreated=$isCreated, isRunning=$isRunning, isStarted=$isStarted, hasActiveDevice=$hasActiveDevice');

        // 关键修复：如果 WfbNgLink 已经在运行，说明初始化成功，不应该重试
        // 可能只是数据还没到，继续等待即可
        if (isRunning && isStarted && hasActiveDevice) {
          debugPrint('✅ [视频窗口] WfbNgLink 已在运行，初始化成功，继续等待数据（不重试）');
          // 重置超时计时器，继续等待数据
          _videoStreamStartTime = DateTime.now();
          return false; // 不重试，继续等待
        }

        // 如果 WfbNgLink 已创建但未运行，说明初始化失败，不应继续重试
        if (isCreated && !isRunning && !isStarted && !hasActiveDevice) {
          debugPrint('❌ [视频窗口] WfbNgLink 已创建但未运行，初始化失败，停止重试');
          return false;
        }

        // 其他情况（部分初始化）允许重试
        debugPrint('⚠️ [视频窗口] WfbNgLink 状态异常，允许重试');
        return true;
      } else {
        debugPrint('⚠️ [视频窗口] 无法获取 WfbNgLink 状态，允许重试');
        return true; // 如果无法获取状态，允许重试一次
      }
    } catch (e) {
      debugPrint('⚠️ [视频窗口] 检查 WfbNgLink 状态失败: $e');
      return true; // 如果检查失败，允许重试一次
    }
  }

  /// 停止OpenIpc流
  Future<void> _stopOpenIpcStream() async {
    debugPrint('📹 [视频窗口] 停止OpenIpc流');

    // 关键：立即重置启动标志，防止定时器在停止过程中触发重新启动
    _isVideoStreamStarted = false;
    _isVideoStreamStarting = false;
    _videoStreamStartTime = null; // 重置启动时间
    _retryCount = 0; // 重置重试次数

    // 停止帧率统计
    _stopFpsCounter();

    try {
      // 先停止 Android 服务器（停止 WfbNgLink 和 VideoPlayer）
      try {
        await _openIpcChannel.invokeMethod<bool>('stopVideo');
        debugPrint('✅ [视频窗口] Android 端视频流已停止');
      } catch (e) {
        debugPrint('⚠️ [视频窗口] 停止视频流时出错: $e');
      }

      // 统一使用 AndroidView，不需要释放 Texture

      // 关键：重置 AndroidView ID，确保重新启动时能正确创建新的 AndroidView
      _androidViewId = null;
      _androidTextureId = null;

      // 清除缓存，强制重新创建 AndroidView
      // 注意：通过改变 _viewKeyCounter 可以强制重新创建 AndroidView
      _cachedVideoContent = null;
      _cachedVideoContentKey = null;

      _openIpcRtspUrl = null;
      _useDirectDecode = false;

      // 关键：重置初始化状态，确保可以重新启动
      if (mounted) {
        setState(() {
          _isVideoInitialized = false;
        });
      }

      debugPrint('✅ [视频窗口] OpenIpc流已停止，所有状态已重置');
    } catch (e) {
      debugPrint('❌ [视频窗口] OpenIpc流停止异常: $e');
      // 确保清理状态，即使出错
      _openIpcRtspUrl = null;
      _useDirectDecode = false;
      _androidTextureId = null;
      // 确保重置初始化状态
      if (mounted) {
        setState(() {
          _isVideoInitialized = false;
        });
      }
    }
  }

  /// 启动RTSP流
  Future<void> _startRtspStream() async {
    // 确定使用的 RTSP URL（OpenIpc 使用转发的 URL；支持主/热成像交换后的有效地址）
    final rtspUrl = _videoSourceType == 'openipc'
        ? (_openIpcRtspUrl ?? _effectiveMainRtspUrl())?.trim()
        : _effectiveMainRtspUrl()?.trim();

    if (rtspUrl == null || rtspUrl.isEmpty) {
      debugPrint('⚠️ [视频窗口] RTSP地址为空，无法启动RTSP流');
      setState(() {
        _videoError =
            _tvText(context, zh: AppText.tr('RTSP 地址为空', 'RTSP address is empty'), en: 'RTSP URL is empty');
        _isVideoStreamStarting = false;
        _isVideoStreamStarted = false;
        _isVideoInitialized = false;
        _updateConnectionStatus();
      });
      return;
    }

    final validationError = VideoUriValidator.validate(rtspUrl);
    if (validationError != null) {
      debugPrint('⚠️ [视频窗口] RTSP 地址格式无效: $validationError');
      setState(() {
        _videoError = validationError;
        _isVideoStreamStarting = false;
        _isVideoStreamStarted = false;
        _isVideoInitialized = false;
        _updateConnectionStatus();
      });
      return;
    }

    if (VideoUriValidator.requiresGstreamerBackend(rtspUrl)) {
      if (Platform.isAndroid &&
          !VideoManagerProvider.androidGstreamerRuntimeAvailable) {
        setState(() {
          _videoError = _tvText(
            context,
            zh: AppText.ui('UDP/MPEG-TS 视频需 GStreamer 后端，请在视频设置中启用 GStreamer 构建。'),
            en: 'UDP/MPEG-TS video requires the GStreamer backend.',
          );
          _isVideoStreamStarting = false;
          _isVideoStreamStarted = false;
          _isVideoInitialized = false;
          _updateConnectionStatus();
        });
        return;
      }
      if (Platform.isWindows ||
          (Platform.isAndroid &&
              VideoManagerProvider.androidGstreamerRuntimeAvailable)) {
        _isVideoStreamStarting = false;
        _startVideoStream();
        return;
      }
    }

    debugPrint('📹 [视频窗口] 启动RTSP流: $rtspUrl (平台: ${Platform.operatingSystem})');

    if (Platform.isWindows) {
      debugPrint('⚠️ [视频窗口] Windows 仅 GStreamer，转交 _startVideoStream');
      _isVideoStreamStarting = false;
      _startVideoStream();
      return;
    }

    if (Platform.isAndroid || Platform.isIOS || Platform.isMacOS) {
      debugPrint('⚠️ [视频窗口] 手机/Apple 端不使用 VLC，转交 _startVideoStream');
      _isVideoStreamStarting = false;
      _startVideoStream();
      return;
    }

    // 以下仅非手机平台遗留路径（当前无 VLC 原生库）
    _isVideoStreamStarting = true;
    // 如果已有控制器，先释放（不重置 starting 标志，保持上面设置）
    await _disposeVideoController(resetStartingFlags: false);

    try {
      // 创建 VlcPlayerController，配置低延迟选项
      // 默认不强制 --rtsp-tcp，让 VLC 按默认协商（与 QGC rtspsrc 类似，可提高兼容性）
      // 若 Connection reset by peer，用户可在视频设置中开启「强制 RTSP over TCP」
      // 备选方案：若 libVLC 持续不可用，可评估 fijkplayer/ijkplayer、media_kit、或 Android Method Channel 调用 GStreamer/ExoPlayer
      // 同设备下 QGC 几乎无延迟因其使用 GStreamer 低延迟管线；本端 Windows 使用 VLC，VLC 自身延迟高于 GStreamer，此处仅能尽量压 VLC 侧缓冲
      final useLowLatency = _storageService.getVideoRtspLowLatency();
      final advancedOpts = <String>[
        // 低延迟用 25ms 网络缓存：过小(如 0)会导致 VLC 无法完成初始化而一直卡在「正在初始化视频流」
        VlcAdvancedOptions.networkCaching(25),
        '--clock-jitter=0',
        '--clock-synchro=0',
      ];
      if (useLowLatency) {
        advancedOpts.add('--low-delay'); // 低延迟模式，减少解复用/解码链延迟
        advancedOpts.add('--file-caching=0'); // 输入缓存尽量为 0，与 network-caching 配合
        advancedOpts.add('--avcodec-threads=1'); // 减少解码器内部帧缓冲，降低延迟（可能略增 CPU）
      }
      if (_storageService.getVideoRtspForceTcp()) {
        advancedOpts.add('--rtsp-tcp'); // 用户可选：强制 RTSP over TCP
      }
      final controller = VlcPlayerController.network(
        rtspUrl, // 直接使用字符串 URL
        hwAcc: HwAcc.auto, // 启用硬件加速
        options: VlcPlayerOptions(
          advanced: VlcAdvancedOptions(advancedOpts),
          subtitle: VlcSubtitleOptions([]),
          http: VlcHttpOptions([]),
          rtp: VlcRtpOptions([]),
          video: VlcVideoOptions([
            VlcVideoOptions.dropLateFrames(true), // 丢弃延迟帧
            VlcVideoOptions.skipFrames(false), // 跳帧可能引入缓冲，关闭以降低延迟
          ]),
        ),
        autoPlay: true,
        autoInitialize: true,
      );

      // 同步VlcController到录制服务
      final recordingService = VideoRecordingService();
      recordingService.setVlcController(controller);
      recordingService.setVideoSourceType('rtsp');

      // 绑定 controller（先让 VlcPlayer widget 构建出来，platform view 创建后会自动触发 initialize）
      if (mounted) {
        setState(() {
          _vlcController = controller;
          _isVideoInitialized = false;
          _videoError = null;
          // 标记正在启动（由 _startVideoStream 设置为 true，这里保持）
          _updateConnectionStatus();
        });
      }

      // 初始化完成回调：只在“当前 controller”仍然有效时更新状态
      controller.addOnInitListener(() {
        if (!mounted) return;
        if (_vlcController != controller) return;

        _vlcInitTimeoutTimer?.cancel();
        debugPrint(
            '✅ [视频窗口] VLC 初始化成功, URL=$rtspUrl, 平台=${Platform.operatingSystem}');

        final aspectRatio = controller.value.aspectRatio;
        setState(() {
          _isVideoInitialized = true;
          _isVideoStreamStarted = true;
          _isVideoStreamStarting = false;
          _videoError = null;
          if (aspectRatio.isFinite && aspectRatio > 0) {
            _videoAspectRatio = aspectRatio;
          }
          _updateConnectionStatus();
        });

        _startFpsCounter();
        _startVideoReconnectWatchdog();
        debugPrint('✅ [视频窗口] RTSP流初始化完成 (VLC)，保持当前窗口大小');
        _syncDualStreamSessionState();
        unawaited(_startThermalStreamIfNeeded());
      });

      // 监听错误/比例变化
      controller.addListener(() {
        if (!mounted) return;
        if (_vlcController != controller) return;

        final value = controller.value;

        // 同步视频比例（初始化后 size 可能变化）
        if (value.isInitialized) {
          final aspectRatio = value.aspectRatio;
          if (aspectRatio.isFinite &&
              aspectRatio > 0 &&
              (_videoAspectRatio == null ||
                  (aspectRatio - _videoAspectRatio!).abs() > 0.01)) {
            setState(() {
              _videoAspectRatio = aspectRatio;
            });
          }
          // RTSP FPS 估算：listener 触发频率近似反映帧更新，用于左上角显示
          if (value.isPlaying) {
            _frameCount++;
            if (_frameCount > 0) {
              _hasReceivedFpsData = true;
              _recordRtspFrameActivity();
            }
          }
        }

        // 错误处理
        if (value.hasError) {
          final errDesc = value.errorDescription;
          debugPrint('❌ [视频窗口] VLC 播放错误: $errDesc');
          _requestRtspAutoReconnect(errDesc.isNotEmpty ? errDesc : 'vlc_error');
        }
      });

      // 初始化超时保护：避免“启动中”卡死
      final timeoutSeconds = _storageService.getVideoRtspTimeout();
      _vlcInitTimeoutTimer?.cancel();
      _vlcInitTimeoutTimer = Timer(Duration(seconds: timeoutSeconds), () {
        if (!mounted) return;
        if (_vlcController != controller) return;
        if (controller.value.isInitialized || controller.value.hasError) return;

        debugPrint('⏱️ [视频窗口] VLC 初始化超时，尝试自动重连');
        _requestRtspAutoReconnect('vlc_init_timeout');
      });
    } catch (e, stackTrace) {
      debugPrint('❌ [视频窗口] RTSP流启动失败: $e\n$stackTrace');
      final errText = e.toString();
      if (errText.contains('channel-error') &&
          errText.contains('Unable to establish connection on channel')) {
        _vlcChannelUnavailable = true;
      }
      if (mounted) {
        setState(() {
          _isVideoInitialized = false;
          _videoError = _vlcChannelUnavailable
              ? _tvText(
                  context,
                  zh: AppText.ui('VLC 后端不可用（平台通道未建立）。请切换到 GStreamer，或重新打包启用 VLC 插件。'),
                  en: 'VLC backend is unavailable (platform channel missing). '
                      'Switch to GStreamer or rebuild with VLC plugin support.',
                )
              : _formatRtspError(errText, AppLocalizations.of(context)!);
          _isVideoStreamStarting = false;
          _isVideoStreamStarted = false;
          _updateConnectionStatus();
        });
      }
      _syncDualStreamSessionState();
      await _disposeVideoController();
    }
  }

  /// 停止视频流
  Future<void> _stopVideoStream() async {
    _logVideoSampled('video_stop', '📹 [视频窗口] 停止视频流');
    _deferredVideoStartTimer?.cancel();
    _deferredVideoStartTimer = null;
    _videoStartGeneration++;
    _rtspReconnectAttempt = 0;
    _lastOverlayFpsTenths = -1;
    AppPerformanceHints.setVideoPlaybackActive(false);
    VideoObservabilityService().emit(
      'video_stream_stop_requested',
      payload: {'source': _videoSourceType ?? 'unknown'},
    );
    await _stopThermalStream();
    await _disposeVideoController();
    _rtspBackendFrameSubscription?.cancel();
    _rtspBackendFrameSubscription = null;
    _rtspBackendErrorSubscription?.cancel();
    _rtspBackendErrorSubscription = null;
    if (_rtspBackend != null) {
      await _rtspBackend!.dispose();
      _rtspBackend = null;
    }
    // 确保完全重置所有状态，包括初始化状态
    if (mounted) {
      setState(() {
        _isVideoInitialized = false;
      });
    }
    _syncDualStreamSessionState();
  }

  String? _currentPrimarySessionUrl() {
    if (_videoSourceType == 'openipc') {
      return _openIpcRtspUrl ?? _rtspUrl;
    }
    if (_videoSourceType == 'uvc') {
      final deviceId = _storageService.getUvcPlaybackDeviceId()?.trim() ??
          _storageService.getUvcDeviceId()?.trim();
      if (deviceId == null || deviceId.isEmpty) return null;
      return UvcVideoUri.build(deviceId);
    }
    return _rtspUrl;
  }

  String? _configuredThermalRtspUrl() {
    final u = _thermalRtspUrl?.trim();
    return (u == null || u.isEmpty) ? null : u;
  }

  String? _effectiveMainRtspUrl() {
    final primary = _currentPrimarySessionUrl()?.trim();
    final thermal = _configuredThermalRtspUrl();
    if (!_primaryThermalSourcesSwapped || thermal == null || thermal.isEmpty) {
      return primary;
    }
    return thermal;
  }

  String? _effectiveThermalRtspUrl() {
    final primary = _currentPrimarySessionUrl()?.trim();
    final thermal = _configuredThermalRtspUrl();
    if (thermal == null || thermal.isEmpty) return null;
    if (!_primaryThermalSourcesSwapped) return thermal;
    return primary;
  }

  RtspOptions _playbackRtspOptions() {
    var lowLatency = _storageService.getVideoRtspLowLatency();
    if (Platform.isAndroid &&
        !VideoManagerProvider.androidGstreamerRuntimeAvailable) {
      lowLatency = true;
    }
    var forceTcp = _storageService.getVideoRtspForceTcp();
    // Android GStreamer 在手机 Wi-Fi/USB 网卡场景下 UDP 抖动更容易触发无帧重连；
    // 私网 RTSP 默认走 TCP，减少短时丢包导致的画面中断。
    if (!forceTcp &&
        _rtspUrl != null &&
        !VideoTelemetryLinkService.shouldAutoTelemetryForRtsp(_rtspUrl!)) {
      try {
        final uri = Uri.parse(_rtspUrl!);
        if (Platform.isAndroid &&
            _androidRtspUseGstreamerNative() &&
            _isPrivateHost(uri.host)) {
          forceTcp = true;
        } else if ((uri.port == 8554 || uri.port == 8555) &&
            _isPrivateHost(uri.host)) {
          forceTcp = true;
        }
      } catch (_) {}
    }
    return RtspOptions(
      lowLatency: lowLatency,
      forceTcp: forceTcp,
      timeoutSeconds: _storageService.getVideoRtspTimeout(),
    );
  }

  bool _isPrivateHost(String host) {
    if (host == 'localhost' || host == '127.0.0.1') return true;
    final parts = host.split('.');
    if (parts.length != 4) return false;
    final nums = parts.map(int.tryParse).toList();
    if (nums.any((n) => n == null)) return false;
    final a = nums[0]!;
    final b = nums[1]!;
    if (a == 10) return true;
    if (a == 172 && b >= 16 && b <= 31) return true;
    if (a == 192 && b == 168) return true;
    return false;
  }

  Future<void> _swapPrimaryAndThermalVideo() async {
    if (!_thermalPipEnabled) return;
    if (_configuredThermalRtspUrl() == null) return;
    setState(
        () => _primaryThermalSourcesSwapped = !_primaryThermalSourcesSwapped);
    if (!_isVideoStreamStarted && !_isVideoStreamStarting) {
      return;
    }
    _isVideoStreamStarting = true;
    final useNativeRtsp = _videoSourceType == 'rtsp' &&
        ((Platform.isWindows &&
                VideoManagerProvider().shouldUseNativeBackend() &&
                !_gstreamerUnavailableFallbackToVlc) ||
            _androidRtspUseGstreamerNative());

    await _disposeVideoController(resetStartingFlags: false);
    await _stopThermalStream();

    if (useNativeRtsp) {
      // 原生后端（ExoPlayer/GStreamer）通过 URL 变化重建视图，不走 VLC start 逻辑。
      if (mounted) {
        setState(() {
          _isVideoInitialized = false;
          _isVideoStreamStarted = true;
          _isVideoStreamStarting = false;
          _videoError = null;
        });
      }
      await _startThermalStreamIfNeeded();
    } else {
      await _startRtspStream();
      await _startThermalStreamIfNeeded();
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_tvText(
            context,
            zh: _primaryThermalSourcesSwapped
                ? AppText.ui('已切换：主画面=热成像，画中画=主路')
                : AppText.ui('已切换：主画面=主路，画中画=热成像'),
            en: _primaryThermalSourcesSwapped
                ? 'Swapped: main=thermal, PiP=primary'
                : 'Swapped: main=primary, PiP=thermal',
          )),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  bool get _thermalStreamActive =>
      (_thermalVlcController != null && _thermalInitialized) ||
      ((_thermalUseExoAndroid || _thermalUseGStreamerNative) &&
          _thermalActiveUrl != null &&
          _thermalActiveUrl!.isNotEmpty &&
          _thermalInitialized);

  bool get _thermalPipVisible =>
      _thermalPipEnabled && (_effectiveThermalRtspUrl()?.isNotEmpty ?? false);

  void _syncDualStreamSessionState() {
    final manager = DualStreamThermalManager();
    manager.applySession(
      primaryUrl: _currentPrimarySessionUrl(),
      thermalUrl: _thermalRtspUrl,
      pipEnabled: _thermalPipEnabled,
    );
    manager.markThermalActive(_thermalStreamActive);
    if (_thermalError == null || _thermalError!.isEmpty) {
      manager.clearError();
    } else {
      manager.setError(_thermalError);
    }
  }

  Future<void> _startThermalStreamIfNeeded() async {
    final thermalUrl = _effectiveThermalRtspUrl();
    final primaryUrl = _effectiveMainRtspUrl();
    final primaryActive = _isVideoStreamStarted || _isVideoInitialized;
    if (!_thermalPipEnabled || thermalUrl == null || thermalUrl.isEmpty) {
      if (_thermalPipEnabled &&
          (thermalUrl == null || thermalUrl.isEmpty) &&
          mounted) {
        final msg = _tvText(
          context,
          zh: AppText.ui('请先在视频设置中填写热成像 RTSP 地址'),
          en: 'Set thermal RTSP URL in video settings first',
        );
        setState(() => _thermalError = msg);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg)),
        );
      }
      await _stopThermalStream();
      return;
    }
    // 主路未就绪时稍后重试（GStreamer 纹理就绪后 onInitialized 会再次调用）
    if (!primaryActive || primaryUrl == null || primaryUrl.isEmpty) {
      return;
    }
    if (thermalUrl == primaryUrl) {
      debugPrint('⚠️ [视频窗口] 热成像与主路 RTSP 相同，部分设备/服务器可能无法双路同时拉流');
    }
    final validationError = VideoUriValidator.validate(thermalUrl);
    if (validationError != null) {
      if (mounted) {
        setState(() {
          _thermalError = validationError;
          _thermalInitialized = false;
        });
      }
      VideoObservabilityService().emit(
        'thermal_stream_validation_failed',
        payload: {'thermalUrl': thermalUrl, 'error': validationError},
      );
      _syncDualStreamSessionState();
      return;
    }
    if ((_thermalUseExoAndroid || _thermalUseGStreamerNative) &&
        _thermalActiveUrl == thermalUrl &&
        _thermalInitialized) {
      return;
    }
    if (_thermalVlcController != null && _thermalActiveUrl == thermalUrl) {
      return;
    }
    if ((_thermalVlcController != null ||
            _thermalUseExoAndroid ||
            _thermalUseGStreamerNative) &&
        _thermalActiveUrl != thermalUrl) {
      await _stopThermalStream();
    }
    // Android：热成像仅 GStreamer 第二路 Texture
    if (Platform.isAndroid) {
      if (!VideoManagerProvider.androidGstreamerRuntimeAvailable) {
        if (mounted) {
          setState(() {
            _thermalError = _tvText(
              context,
              zh: AppText.ui('GStreamer 不可用，无法播放热成像'),
              en: 'GStreamer unavailable; thermal stream cannot start',
            );
            _thermalInitialized = false;
          });
        }
        _syncDualStreamSessionState();
        return;
      }
      const backend = 'gstreamer_thermal';
      // 等主路 GStreamer 纹理/pipeline 就绪后再启第二路，避免并发 init 闪退
      await Future.delayed(const Duration(milliseconds: 2500));
      if (!mounted || !_thermalPipEnabled) return;
      if (mounted) {
        setState(() {
          _thermalUseGStreamerNative = true;
          _thermalUseExoAndroid = false;
          _thermalVlcController = null;
          _thermalActiveUrl = thermalUrl;
          _thermalInitialized = false;
          _thermalError = null;
        });
      }
      final manager = DualStreamThermalManager();
      manager.setPipEnabled(true);
      manager.markThermalActive(false);
      manager.clearError();
      manager.state.value =
          manager.state.value.copyWith(isThermalVisible: true, isPipMode: true);
      VideoObservabilityService().emit(
        'thermal_stream_start_requested',
        payload: {
          'thermalUrl': thermalUrl,
          'primaryUrl': primaryUrl,
          'backend': backend,
        },
      );
      _syncDualStreamSessionState();
      return;
    }

    // Windows：主路 GStreamer；热成像走独立第二 pipeline
    if (Platform.isWindows) {
      await Future.delayed(const Duration(milliseconds: 2500));
      if (!mounted || !_thermalPipEnabled) return;
      if (mounted) {
        setState(() {
          _thermalUseGStreamerNative = true;
          _thermalUseExoAndroid = false;
          _thermalVlcController = null;
          _thermalActiveUrl = thermalUrl;
          _thermalInitialized = false;
          _thermalError = null;
        });
      }
      final manager = DualStreamThermalManager();
      manager.setPipEnabled(true);
      manager.markThermalActive(false);
      manager.clearError();
      manager.state.value =
          manager.state.value.copyWith(isThermalVisible: true, isPipMode: true);
      VideoObservabilityService().emit(
        'thermal_stream_start_requested',
        payload: {
          'thermalUrl': thermalUrl,
          'primaryUrl': primaryUrl,
          'backend': 'gstreamer_thermal',
        },
      );
      _syncDualStreamSessionState();
      return;
    }

    final advancedOpts = <String>[
      VlcAdvancedOptions.networkCaching(25),
      '--clock-jitter=0',
      '--clock-synchro=0',
      '--low-delay',
      '--file-caching=0',
      '--avcodec-threads=1',
    ];
    final controller = VlcPlayerController.network(
      thermalUrl,
      hwAcc: HwAcc.auto,
      options: VlcPlayerOptions(
        advanced: VlcAdvancedOptions(advancedOpts),
        subtitle: VlcSubtitleOptions([]),
        http: VlcHttpOptions([]),
        rtp: VlcRtpOptions([]),
      ),
      autoPlay: true,
      autoInitialize: true,
    );
    controller.addOnInitListener(() {
      if (!mounted || _thermalVlcController != controller) return;
      setState(() {
        _thermalInitialized = true;
        _thermalError = null;
      });
      VideoObservabilityService().emit(
        'thermal_stream_started',
        payload: {'thermalUrl': _thermalActiveUrl},
      );
      _syncDualStreamSessionState();
    });
    controller.addListener(() {
      if (!mounted || _thermalVlcController != controller) return;
      final value = controller.value;
      if (value.hasError) {
        setState(() {
          _thermalError = value.errorDescription;
          _thermalInitialized = false;
        });
        VideoObservabilityService().emit(
          'thermal_stream_error',
          payload: {
            'thermalUrl': _thermalActiveUrl,
            'error': value.errorDescription,
          },
        );
        _syncDualStreamSessionState();
      }
    });
    if (mounted) {
      setState(() {
        _thermalVlcController = controller;
        _thermalActiveUrl = thermalUrl;
        _thermalInitialized = false;
        _thermalError = null;
      });
    }
    final manager = DualStreamThermalManager();
    manager.setPipEnabled(true);
    manager.markThermalActive(false);
    manager.clearError();
    manager.state.value =
        manager.state.value.copyWith(isThermalVisible: true, isPipMode: true);
    VideoObservabilityService().emit(
      'thermal_stream_start_requested',
      payload: {'thermalUrl': thermalUrl, 'primaryUrl': primaryUrl},
    );
    _syncDualStreamSessionState();
  }

  void _startThermalGstFrameWatchdog() {
    _thermalGstFrameWatchdog?.cancel();
    if (!Platform.isAndroid || !_thermalUseGStreamerNative) return;
    _thermalGstFrameWatchdog = Timer(const Duration(seconds: 8), () async {
      if (!mounted || !_thermalPipEnabled || !_thermalUseGStreamerNative) return;
      try {
        final n = await const MethodChannel(
                'com.agc.groundcontrol/rtsp_gstreamer_thermal')
            .invokeMethod<int>('pullFrameCount');
        if ((n ?? 0) > 0) return;
      } catch (_) {}
      unawaited(_onThermalGstreamerFailed('thermal_gstreamer_no_frames_after_8s'));
    });
  }

  Future<void> _onThermalGstreamerFailed(String err) async {
    if (!mounted || !Platform.isAndroid) return;
    debugPrint('⚠️ [视频窗口] 热成像 GStreamer 失败: $err');
    VideoObservabilityService().emit(
      'thermal_stream_error',
      payload: {'error': err, 'backend': 'gstreamer_thermal'},
    );
    await _stopThermalStream();
    if (!mounted || !_thermalPipEnabled) return;
    setState(() {
      _thermalUseGStreamerNative = false;
      _thermalUseExoAndroid = false;
      _thermalActiveUrl = _effectiveThermalRtspUrl();
      _thermalInitialized = false;
      _thermalError = err;
    });
    _syncDualStreamSessionState();
  }

  Future<void> _stopThermalStream() async {
    _thermalGstFrameWatchdog?.cancel();
    _thermalGstFrameWatchdog = null;
    final controller = _thermalVlcController;
    final hadExo = _thermalUseExoAndroid;
    final hadGstThermal = _thermalUseGStreamerNative;
    if (hadExo && Platform.isAndroid) {
      try {
        await const MethodChannel(
                'com.agc.groundcontrol/rtsp_exoplayer_thermal')
            .invokeMethod<void>('stop');
      } catch (_) {}
    }
    if (hadGstThermal && (Platform.isWindows || Platform.isAndroid)) {
      try {
        await const MethodChannel(
                'com.agc.groundcontrol/rtsp_gstreamer_thermal')
            .invokeMethod<void>('stop');
      } catch (_) {}
    }
    _thermalVlcController = null;
    _thermalUseExoAndroid = false;
    _thermalUseGStreamerNative = false;
    _thermalActiveUrl = null;
    _thermalInitialized = false;
    _thermalVideoAspectRatio = null;
    if (mounted && (controller != null || hadExo || hadGstThermal)) {
      setState(() {});
    }
    _syncDualStreamSessionState();
    if (controller == null) return;
    try {
      await controller.dispose();
    } catch (_) {}
    final manager = DualStreamThermalManager();
    manager.markThermalActive(false);
    manager.state.value =
        manager.state.value.copyWith(isThermalVisible: false, isPipMode: false);
    VideoObservabilityService().emit('thermal_stream_stopped');
    _syncDualStreamSessionState();
  }

  void _onRecordingStateChanged() {
    if (!mounted) return;
    final recording = _recordingService.isRecordingNotifier.value;
    if (recording != _isRecording) {
      setState(() => _isRecording = recording);
    }
  }

  Future<void> _toggleVideoRecording() async {
    if (_isRecording) {
      final savedPath = await _recordingService.stopRecording();
      if (savedPath != null && mounted) {
        final l10n = AppLocalizations.of(context)!;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.recordingStoppedFileSaved(savedPath)),
            backgroundColor: Colors.green,
            duration: const Duration(seconds: 4),
          ),
        );
      }
      return;
    }

    // 有些入口（如地图上的视频窗重建）可能还没走到 _startVideoStream，
    // 此时 _videoSourceType 仍是 null，会在录制服务里落到 "Unknown video source type"。
    final sourceType =
        _videoSourceType ?? _storageService.getVideoSourceType() ?? 'rtsp';
    _recordingService.setVideoSourceType(sourceType);
    final success = await _recordingService.startRecording();
    if (success) return;

    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    final backendReason = _recordingService.lastFailureReason;
    if (backendReason != null && backendReason.isNotEmpty) {
      // 技术细节只进日志，不糊到用户脸上（之前英文原文会直接顶在标题下面）。
      debugPrint('❌ [视频录制] 失败原因: $backendReason');
    }
    var errorMessage = l10n.recordingStartFailedGeneral;
    if (!_storageService.isVideoEnabled()) {
      errorMessage = l10n.recordingStartFailedVideoNotEnabled;
    } else if (sourceType == 'uvc' && Platform.isAndroid) {
      errorMessage = _tvText(
        context,
        zh: AppText.ui('安卓暂不支持 USB 视频录制，请改用 RTSP 源录制'),
        en: 'USB video recording is not supported on Android yet; use an RTSP source.',
      );
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(errorMessage),
        backgroundColor: Colors.red,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Future<void> _captureSnapshot() async {
    try {
      final bytes = await VideoSnapshotService().captureCurrentFrame();
      if (bytes == null || bytes.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(_tvText(
                context,
                zh: AppText.ui('截图失败：请确认视频已连接并有画面后再试'),
                en: 'Snapshot failed: ensure video is connected and showing frames, then retry.',
              )),
            ),
          );
        }
        return;
      }
      final dir = Directory('${Directory.systemTemp.path}/AGC_Snapshots');
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      final file = File(
        '${dir.path}/snapshot_${DateTime.now().millisecondsSinceEpoch}.png',
      );
      await file.writeAsBytes(bytes, flush: true);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_tvText(
              context,
              zh: '${AppText.ui('截图已保存: ')}${file.path}',
              en: 'Snapshot saved: ${file.path}',
            )),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_tvText(
              context,
              zh: '${AppText.ui('截图失败: ')}${e}',
              en: 'Snapshot failed: $e',
            )),
          ),
        );
      }
    }
  }

  /// 释放视频控制器
  /// [resetStartingFlags] 为 true 时重置 _isVideoStreamStarted/_isVideoStreamStarting；
  /// 在 _startRtspStream 中为重启而调用时应传 false，避免 didUpdateWidget 重复触发启动。
  Future<void> _disposeVideoController({bool resetStartingFlags = true}) async {
    // 停止帧率统计
    _stopFpsCounter();

    // 取消 VLC 初始化超时计时器
    _vlcInitTimeoutTimer?.cancel();
    _vlcInitTimeoutTimer = null;
    await _stopThermalStream();

    if (resetStartingFlags) {
      _isVideoStreamStarted = false;
      _isVideoStreamStarting = false;
    }

    final controller = _vlcController;
    if (controller != null) {
      // 先清空引用并通知录制服务，使 build 不再使用该 controller
      _vlcController = null;
      VideoRecordingService().setVlcController(null);
      if (mounted) setState(() {});

      // 延后 dispose，避免 build 中 VlcPlayer 仍持有已 dispose 的 controller
      WidgetsBinding.instance.addPostFrameCallback((_) {
        try {
          // 规避 flutter_vlc_player 在未成功初始化 viewId 时 dispose 抛 LateInitializationError。
          if (!controller.value.isInitialized) {
            debugPrint(
                'ℹ️ [视频窗口] 跳过未初始化的 VlcController dispose（避免 _viewId 异常）');
            return;
          }
          controller.dispose();
        } on Object catch (e) {
          debugPrint('⚠️ [视频窗口] dispose VlcController 时异常: $e');
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // 新逻辑：如果视频开关未开启，不显示视频窗口（返回空 Widget）
    final isEnabled = _storageService.isVideoEnabled();
    if (!isEnabled) {
      // 如果视频开关关闭，确保停止视频流
      if (_isVideoStreamStarted ||
          _isVideoStreamStarting ||
          _isVideoInitialized) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _stopVideoStream();
            if (_videoSourceType == 'openipc') {
              _stopOpenIpcStream();
            }
          }
        });
      }
      // 返回空的 SizedBox，不显示视频窗口
      return const SizedBox.shrink();
    }

    // Android 11 及以下且使用直接解码：界面设计与其他版本一致，只是内部实现使用直接 SurfaceView
    // 注意：保持 widget 树存在，以便 LayoutBuilder 可以工作，同时显示正常的 Flutter UI
    // 关键修复：不在 build 时自动同步状态，避免覆盖 Android 端拖动/缩放后的新位置
    // 状态同步只在以下情况触发：
    // 1. 窗口状态变化（Minimize/全屏）时手动调用
    // 2. 初始创建与拖动缩放时通过 _scheduleDirectSurfaceLayoutSync 调用

    final screenSize = MediaQuery.of(context).size;

    // 如果强制显示为正常窗口（地图全屏时），忽略内部全屏状态
    // 如果当前是全屏状态，强制为正常窗口；如果是Minimize状态，保持Minimize；否则保持当前状态
    VideoWindowState effectiveState;
    if (widget.forceNormal == true) {
      if (_windowState == VideoWindowState.fullscreen) {
        effectiveState = VideoWindowState.normal;
      } else {
        // 保持当前状态（normal 或 minimized）
        effectiveState = _windowState;
      }
    } else {
      effectiveState = _windowState;
    }

    // Minimize时，使用 Opacity 将视频窗口设为完全透明（而不是移除，保持树结构稳定）
    // Opacity 保持 SurfaceView 在技术上"可见"，Surface 不会被系统销毁
    if (effectiveState == VideoWindowState.minimized) {
      return _buildVideoWindowStack(
        screenSize,
        children: [
          _buildGeometryPinnedWindow(
            invisible: true,
            child: _buildNormalWindowContent(screenSize, fullscreen: false),
          ),
          // Minimize按钮
          Positioned(
            left: 20,
            bottom: 20,
            child: GestureDetector(
              onTap: () {
                setState(() {
                  _windowState = VideoWindowState.normal;
                  debugPrint('📹 [视频窗口] 从Minimize恢复，Surface保持存在，无需重新设置');
                });
                _syncVideoWindowStateToAndroid();
                _scheduleDirectSurfaceLayoutSync();
              },
              child: Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: Colors.blue.withValues(alpha: 0.8),
                  borderRadius: BorderRadius.circular(AgcRadius.sm),
                  border: Border.all(
                      color: FrostedGlassTheme.of(context).panelBorder,
                      width: 2),
                ),
                child: Icon(
                  Icons.videocam,
                  color: FrostedGlassTheme.of(context).iconColor,
                  size: 32,
                ),
              ),
            ),
          ),
        ],
      );
    }

    // 小窗：内部 Stack 定位，根节点不用 Positioned（外层可能是 RepaintBoundary）
    if (effectiveState == VideoWindowState.normal) {
      return _buildVideoWindowStack(
        screenSize,
        children: [
          _buildGeometryPinnedWindow(
            child: _buildNormalWindowContent(screenSize, fullscreen: false),
          ),
        ],
      );
    }

    // 全屏
    return _buildVideoWindowStack(
      screenSize,
      children: [
        Positioned.fill(
          child: _buildNormalWindowContent(screenSize, fullscreen: true),
        ),
      ],
    );
  }

  /// 拖动/缩放只更新几何 notifier，避免整窗（含 Texture）跟着 setState。
  Widget _buildGeometryPinnedWindow({
    required Widget child,
    bool invisible = false,
  }) {
    return ListenableBuilder(
      listenable: _videoGeometryListenable,
      child: child,
      builder: (context, child) {
        final pos = _positionNotifier.value;
        final size = _sizeNotifier.value;
        Widget body = SizedBox(
          width: size.width,
          height: size.height,
          child: FittedBox(
            fit: BoxFit.fill,
            child: child,
          ),
        );
        if (invisible) {
          body = Opacity(
            opacity: 0,
            child: IgnorePointer(ignoring: true, child: body),
          );
        }
        return Positioned(
          left: pos.dx,
          bottom: pos.dy,
          child: body,
        );
      },
    );
  }

  /// 视频窗口根布局：Stack 包裹 Positioned，兼容外层 RepaintBoundary（非 Stack 子节点）。
  Widget _buildVideoWindowStack(Size screenSize,
      {required List<Widget> children}) {
    return Stack(
      clipBehavior: Clip.none,
      children: children,
    );
  }

  /// 构建窗口内容（不包含 Positioned）
  /// 通过 [fullscreen] 控制大小与交互，确保视频控件不会在全屏切换时被“移动/重建”。
  /// 主界面会清零 MediaQuery.padding，须从 View 读取真实系统区。
  double _resolveTopSafeInset(BuildContext context) {
    final fromView = MediaQueryData.fromView(View.of(context));
    return math.max(fromView.padding.top, fromView.viewPadding.top);
  }

  double _videoTopOverlayInset(BuildContext context,
      {required bool fullscreen}) {
    final safeTop = fullscreen ? _resolveTopSafeInset(context) : 0.0;
    return _videoControlBarHeight + safeTop;
  }

  Widget _buildNormalWindowContent(Size screenSize,
      {required bool fullscreen}) {
    // Android 11 WindowManager：Flutter 负责高版本同一套拖动/缩放/顶部栏，原生只负责出画。
    final Size windowSize = fullscreen ? screenSize : _size;
    final useFlutterDrag = _useFlutterDragGestures(fullscreen: fullscreen);
    final nativeRtspOverlay = Platform.isAndroid &&
        _videoSourceType == 'rtsp' &&
        VideoManagerProvider().shouldUseNativeBackend();
    final showOverlay = _showFlutterVideoOverlayForMode(fullscreen);
    final topOverlayInset =
        _videoTopOverlayInset(context, fullscreen: fullscreen);

    return GestureDetector(
      onDoubleTap: fullscreen ? () => widget.onDoubleTap?.call() : null,
      // Android 11 上：使用 translucent 让事件穿透到 Android 端的 SurfaceView
      // Android 12+ OpenIpc：opaque；RTSP ExoPlayer 用 translucent 便于拖动条与 PlatformView 共存
      behavior: (_usesDirectSurfaceView || nativeRtspOverlay)
          ? HitTestBehavior.translucent
          : HitTestBehavior.opaque,
      // 窗口拖动/缩放仅由专用手柄处理，避免与顶部工具栏按钮抢手势
      child: Container(
        key: _videoWindowKey, // 将 GlobalKey 设置在 Container 上，用于获取整个视频窗口的实际位置和大小
        width: windowSize.width,
        height: windowSize.height,
        // Android 11：边框/圆角/阴影与高版本一致，底板透明以免出现第二块黑框。
        decoration: BoxDecoration(
          color: _usesDirectSurfaceView ? Colors.transparent : Colors.black,
          borderRadius:
              fullscreen ? BorderRadius.zero : BorderRadius.circular(AgcRadius.sm),
          border: fullscreen
              ? null
              : Border.all(
                  color: FrostedGlassTheme.of(context).panelBorder,
                  width: 2),
          boxShadow: fullscreen
              ? null
              : [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.5),
                    blurRadius: 10,
                    spreadRadius: 2,
                  ),
                ],
        ),
        child: ClipRRect(
          borderRadius:
              fullscreen ? BorderRadius.zero : BorderRadius.circular(6),
          child: Stack(
            children: [
              // 控制条区域留空，避免 media_kit / PlatformView 纹理盖住顶部按钮
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                top: showOverlay ? topOverlayInset : 0,
                child: ColoredBox(
                  color: _usesDirectSurfaceView
                      ? Colors.transparent
                      : Colors.black,
                  child: _buildVideoCoverFit(
                    _buildVideoContent(),
                    cover: fullscreen,
                  ),
                ),
              ),
              // ExoPlayer 错误提示（Center view，含 VLC 回退建议）
              if (_videoError != null &&
                  VideoManagerProvider().shouldUseNativeBackend())
                Positioned.fill(
                  child: Container(
                    color: Colors.black54,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.all(24),
                    child: SingleChildScrollView(
                      child: Text(
                        _videoError!,
                        style:
                            const TextStyle(color: Colors.white, fontSize: 13),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                ),
              // Android 11 OpenIpc 用原生 overlay；VLC / GStreamer(Windows) 用 Flutter 覆盖层
              if (showOverlay) ...[
                _buildVideoTopControlBar(
                  fullscreen: fullscreen,
                  useFlutterDrag: useFlutterDrag,
                  screenSize: screenSize,
                ),
                if (!_usesDirectSurfaceView)
                  Positioned(
                    top: topOverlayInset + 4,
                    left: 8,
                    child: PointerInterceptor(
                      child: _buildVideoInfoOverlay(),
                    ),
                  ),
                if (_thermalPipVisible)
                  _buildDraggableThermalPip(
                    windowSize: windowSize,
                    fullscreen: fullscreen,
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// 顶部紧凑控制条（Android PlatformView 上比底部大条更不挡画面）。
  Widget _buildVideoTopControlBar({
    required bool fullscreen,
    required bool useFlutterDrag,
    required Size screenSize,
  }) {
    final actions = <Widget>[
      _buildSolidOverlayButton(
        icon: fullscreen ? Icons.fullscreen_exit : Icons.fullscreen,
        highlighted: fullscreen,
        onTap: () {
          setState(() {
            _windowState = fullscreen
                ? VideoWindowState.normal
                : VideoWindowState.fullscreen;
            if (fullscreen) {
              _snapWindowSizeToVideoAspect();
            }
          });
          widget.onFullscreenChanged?.call(!fullscreen);
          _syncVideoWindowStateToAndroid();
          _scheduleDirectSurfaceLayoutSync();
        },
        tooltip: _tvText(context, zh: AppText.tr('全屏', 'Fullscreen'), en: 'Fullscreen'),
      ),
      if (!fullscreen)
        _buildSolidOverlayButton(
          icon: Icons.minimize,
          onTap: () {
            if (widget.preventMinimize == true) return;
            setState(() {
              _windowState = VideoWindowState.minimized;
            });
            widget.onMinimizedChanged?.call(true);
            _syncVideoWindowStateToAndroid();
            _scheduleDirectSurfaceLayoutSync();
          },
          tooltip: _tvText(context, zh: AppText.tr('最小化', 'Minimize'), en: 'Minimize'),
        ),
      if (!fullscreen && useFlutterDrag)
        _buildVideoResizeOverlayButton(screenSize),
      _buildSolidOverlayButton(
        icon: _thermalPipEnabled ? Icons.thermostat : Icons.thermostat_outlined,
        highlighted: _thermalPipEnabled,
        onTap: () async {
          setState(() {
            _thermalPipEnabled = !_thermalPipEnabled;
            if (!_thermalPipEnabled) {
              _primaryThermalSourcesSwapped = false;
            }
          });
          await _storageService.setBool(
            'video_thermal_pip_enabled',
            _thermalPipEnabled,
          );
          _syncDualStreamSessionState();
          if (_thermalPipEnabled) {
            await _startThermalStreamIfNeeded();
          } else {
            await _stopThermalStream();
          }
        },
        tooltip: AppLocalizations.of(context)!.videoThermalPip,
      ),
      if (_thermalPipVisible && _configuredThermalRtspUrl() != null)
        _buildSolidOverlayButton(
          icon: Icons.swap_horiz,
          onTap: () => unawaited(_swapPrimaryAndThermalVideo()),
          tooltip: AppLocalizations.of(context)!.videoSwapMainThermal,
        ),
      if (widget.onSwapWithMapLayout != null)
        _buildSolidOverlayButton(
          icon: Icons.map,
          onTap: widget.onSwapWithMapLayout,
          tooltip: _tvText(
            context,
            zh: AppText.ui('与地图全屏切换'),
            en: 'Swap with map fullscreen',
          ),
        ),
      _buildSolidOverlayButton(
        icon: Icons.camera_alt_outlined,
        onTap: _captureSnapshot,
        tooltip: _tvText(context, zh: AppText.tr('截图', 'Screenshot'), en: 'Snapshot'),
      ),
      _buildSolidOverlayButton(
        icon: _isRecording
            ? Icons.stop_circle_outlined
            : Icons.fiber_manual_record,
        highlighted: _isRecording,
        onTap: () => unawaited(_toggleVideoRecording()),
        tooltip: _tvText(
          context,
          zh: _isRecording ? '停止录制' : AppText.ui('录制'),
          en: _isRecording ? 'Stop recording' : 'Record',
        ),
      ),
    ];

    final topInset = fullscreen ? _resolveTopSafeInset(context) : 0.0;
    return Positioned(
      left: 0,
      right: 0,
      top: 0,
      child: PointerInterceptor(
        child: Padding(
          padding: EdgeInsets.only(top: topInset),
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black.withValues(alpha: 0.62),
                  Colors.black.withValues(alpha: 0.28),
                  Colors.transparent,
                ],
              ),
            ),
            child: SizedBox(
              height: _videoControlBarHeight,
              child: Row(
                children: [
                  if (!fullscreen && useFlutterDrag) ...[
                    _buildVideoDragOverlayButton(screenSize),
                    const SizedBox(width: 2),
                  ],
                  Expanded(
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      itemCount: actions.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 4),
                      itemBuilder: (_, i) => actions[i],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  static const List<Shadow> _videoOverlayTextShadow = [
    Shadow(offset: Offset(0, 1), blurRadius: 4, color: Colors.black87),
    Shadow(offset: Offset(1, 0), blurRadius: 2, color: Colors.black54),
  ];

  Widget _buildSolidOverlayButton({
    required IconData icon,
    required VoidCallback? onTap,
    String? tooltip,
    bool highlighted = false,
  }) {
    final body = Material(
      color: highlighted
          ? Colors.orange.shade800.withValues(alpha: 0.92)
          : const Color(0xCC1E2836),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        side: BorderSide(
          color: highlighted
              ? Colors.orange.shade200.withValues(alpha: 0.45)
              : Colors.white.withValues(alpha: 0.28),
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        child: SizedBox(
          width: _overlayButtonSize,
          height: _overlayButtonSize,
          child: Icon(
            icon,
            color: Colors.white.withValues(alpha: 0.96),
            size: _overlayIconSize,
          ),
        ),
      ),
    );
    if (tooltip == null || tooltip.isEmpty) return body;
    return Tooltip(message: tooltip, child: body);
  }

  Widget _buildVideoDragOverlayButton(Size screenSize) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanStart: (details) {
        _isDragging = true;
        _dragStartPosition = details.globalPosition;
        _dragStartOffset = _position;
      },
      onPanUpdate: (details) {
        if (!_isDragging) return;
        final delta = details.globalPosition - _dragStartPosition;
        final size = _sizeNotifier.value;
        final newX = (_dragStartOffset.dx + delta.dx)
            .clamp(0.0, screenSize.width - size.width);
        final newY = (_dragStartOffset.dy - delta.dy)
            .clamp(0.0, screenSize.height - size.height);
        _publishVideoPosition(Offset(newX, newY));
        _scheduleDirectSurfaceLayoutSync();
      },
      onPanEnd: (_) {
        _isDragging = false;
        _schedulePersistVideoWindowGeometry();
      },
      onPanCancel: () => _isDragging = false,
      child: Tooltip(
        message: _tvText(context, zh: AppText.tr('拖动窗口', 'Drag window'), en: 'Drag window'),
        child: _buildSolidOverlayButton(
          icon: Icons.drag_indicator,
          onTap: null,
        ),
      ),
    );
  }

  Widget _buildVideoResizeOverlayButton(Size screenSize) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanStart: (details) {
        _isProportionalResizing = true;
        _resizeStartPosition = details.globalPosition;
        _resizeStartSize = _sizeNotifier.value;
      },
      onPanUpdate: (details) {
        if (!_isProportionalResizing) return;
        final delta = details.globalPosition - _resizeStartPosition;
        // 窗口锚在左下角、手柄在顶部：向上拖放大，向下拖缩小（Y 轴向下为正）
        final scale = (1.0 - delta.dy / 100.0).clamp(0.25, 4.0);
        final minSize = _resolveMinSize(screenSize);
        final maxSize = _resolveMaxSize(screenSize);
        final aspect = _effectiveVideoAspectRatioForResize;
        final newWidth = _resizeStartSize.width * scale;
        _publishVideoSize(_clampSizeToAspectRatio(
          Size(newWidth, newWidth / aspect),
          minSize,
          maxSize,
          aspect,
        ));
        _scheduleDirectSurfaceLayoutSync();
      },
      onPanEnd: (_) {
        _isProportionalResizing = false;
        _schedulePersistVideoWindowGeometry();
      },
      onPanCancel: () {
        _isProportionalResizing = false;
      },
      child: Tooltip(
        message: _tvText(context, zh: AppText.tr('拖动缩放', 'Drag to resize'), en: 'Drag to resize'),
        child: _buildSolidOverlayButton(
          icon: Icons.aspect_ratio,
          onTap: null,
        ),
      ),
    );
  }

  Widget _buildDraggableThermalPip({
    required Size windowSize,
    required bool fullscreen,
  }) {
    const headerH = 24.0;
    final minW = fullscreen ? 140.0 : 110.0;
    final minVideoH = fullscreen ? 80.0 : 56.0;
    final maxW = fullscreen ? windowSize.width * 0.55 : windowSize.width * 0.65;
    final topInset = _videoTopOverlayInset(context, fullscreen: fullscreen);
    // Y 方向仅受窗口可用高度限制，不再按屏幕比例封顶
    final maxVideoH = (windowSize.height - headerH - topInset)
        .clamp(minVideoH, double.infinity);
    final pipSize = _thermalPipSizeForWidth(
      _thermalPipSize.width,
      headerH: headerH,
      minW: minW,
      maxW: maxW,
      minVideoH: minVideoH,
      maxVideoH: maxVideoH,
    );
    final pipW = pipSize.width;
    final pipH = pipSize.height;
    final videoH = pipH - headerH;
    final maxRight = (windowSize.width - pipW).clamp(0.0, double.infinity);
    final maxBottomMargin =
        (windowSize.height - pipH - topInset).clamp(0.0, double.infinity);
    final right = _thermalPipInset.dx.clamp(0.0, maxRight);
    final bottom = _thermalPipInset.dy.clamp(0.0, maxBottomMargin);

    return Positioned(
      right: right,
      bottom: bottom,
      width: pipW,
      height: pipH,
      child: PointerInterceptor(
        child: Material(
          color: Colors.transparent,
          elevation: 4,
          borderRadius: BorderRadius.circular(AgcRadius.sm),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AgcRadius.sm),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      height: headerH,
                      color: Colors.black.withValues(alpha: 0.72),
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: Row(
                        children: [
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onPanStart: (d) {
                              _thermalPipDragStartGlobal = d.globalPosition;
                              _thermalPipDragStartInset = Offset(right, bottom);
                            },
                            onPanUpdate: (d) {
                              final delta =
                                  d.globalPosition - _thermalPipDragStartGlobal;
                              setState(() {
                                final nr =
                                    (_thermalPipDragStartInset.dx - delta.dx)
                                        .clamp(0.0, maxRight);
                                final nb =
                                    (_thermalPipDragStartInset.dy - delta.dy)
                                        .clamp(0.0, maxBottomMargin);
                                _thermalPipInset = Offset(nr, nb);
                              });
                            },
                            child: const SizedBox(
                              width: 28,
                              height: headerH,
                              child: Icon(
                                Icons.drag_indicator,
                                color: Colors.white54,
                                size: 16,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Material(
                              color: Colors.transparent,
                              child: InkWell(
                                onTap: () =>
                                    unawaited(_swapPrimaryAndThermalVideo()),
                                child: Center(
                                  child: Text(
                                    _tvText(
                                      context,
                                      zh: AppText.ui('热成像 · 点击切换'),
                                      en: 'Thermal · tap to swap',
                                    ),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: AgcType.micro,
                                      fontWeight: FontWeight.w500,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          SizedBox(
                            width: 28,
                            height: headerH,
                            child: IconButton(
                              padding: EdgeInsets.zero,
                              iconSize: 16,
                              onPressed: () async {
                                setState(() {
                                  _thermalPipEnabled = false;
                                  _primaryThermalSourcesSwapped = false;
                                });
                                await _storageService.setBool(
                                    'video_thermal_pip_enabled', false);
                                _syncDualStreamSessionState();
                                await _stopThermalStream();
                              },
                              icon: const Icon(Icons.close,
                                  color: Colors.white70, size: 16),
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(
                      width: pipW,
                      height: videoH,
                      child: _buildVideoCoverFit(
                        _buildThermalPipView(includeChrome: false),
                        aspectRatio: _knownThermalVideoAspectRatio,
                        cover: false,
                      ),
                    ),
                  ],
                ),
                _buildThermalPipResizeHandle(
                  windowSize: windowSize,
                  topInset: topInset,
                  headerH: headerH,
                  minW: minW,
                  minVideoH: minVideoH,
                  maxW: maxW,
                  maxVideoH: maxVideoH,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildThermalPipResizeHandle({
    required Size windowSize,
    required double topInset,
    required double headerH,
    required double minW,
    required double minVideoH,
    required double maxW,
    required double maxVideoH,
  }) {
    return Positioned(
      right: 0,
      bottom: 0,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanStart: (d) {
          _thermalPipResizeStartGlobal = d.globalPosition;
          _thermalPipResizeStartSize = _thermalPipSize;
          _thermalPipResizeStartInset = _thermalPipInset;
        },
        onPanUpdate: (d) {
          final delta = d.globalPosition - _thermalPipResizeStartGlobal;
          setState(() {
            final avgDelta = (delta.dx + delta.dy) / 2;
            final scale = 1.0 + avgDelta / 100.0;
            final targetW = _thermalPipResizeStartSize.width * scale;
            final newSize = _thermalPipSizeForWidth(
              targetW,
              headerH: headerH,
              minW: minW,
              maxW: maxW,
              minVideoH: minVideoH,
              maxVideoH: maxVideoH,
            );
            final newW = newSize.width;
            final newVideoH = newSize.height - headerH;
            final effectiveDx = newW - _thermalPipResizeStartSize.width;
            final effectiveDy =
                newVideoH - (_thermalPipResizeStartSize.height - headerH);
            _thermalPipSize = newSize;
            final maxRight =
                (windowSize.width - newW).clamp(0.0, double.infinity);
            final maxBottom =
                (windowSize.height - headerH - newVideoH - topInset)
                    .clamp(0.0, double.infinity);
            // 右下锚定：缩放时同步 right/bottom，使拖动手柄与窗口角同向移动
            _thermalPipInset = Offset(
              (_thermalPipResizeStartInset.dx - effectiveDx)
                  .clamp(0.0, maxRight),
              (_thermalPipResizeStartInset.dy - effectiveDy)
                  .clamp(0.0, maxBottom),
            );
          });
        },
        child: const SizedBox(
          width: 28,
          height: 28,
          child: Icon(Icons.zoom_out_map, color: Colors.white70, size: 18),
        ),
      ),
    );
  }

  /// 按视频宽高比布局：全屏 [cover] 裁剪铺满；小窗 [cover=false] 完整显示（letterbox）。
  Widget _buildVideoCoverFit(
    Widget child, {
    double? aspectRatio,
    bool cover = true,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.maxWidth;
        final maxH = constraints.maxHeight;
        if (maxW <= 0 || maxH <= 0 || !maxW.isFinite || !maxH.isFinite) {
          return const SizedBox.shrink();
        }
        final ar = aspectRatio ?? _knownVideoAspectRatio ?? 16 / 9;
        if (ar <= 0 || !ar.isFinite) {
          return SizedBox.expand(child: child);
        }
        final containerAr = maxW / maxH;
        final double contentW;
        final double contentH;
        if (cover) {
          // BoxFit.cover：铺满容器，超出部分裁剪，保持原视频比例
          if (containerAr > ar) {
            contentW = maxW;
            contentH = maxW / ar;
          } else {
            contentH = maxH;
            contentW = maxH * ar;
          }
        } else {
          // BoxFit.contain：完整显示，必要时留黑边
          if (containerAr > ar) {
            contentH = maxH;
            contentW = maxH * ar;
          } else {
            contentW = maxW;
            contentH = maxW / ar;
          }
        }
        return ClipRect(
          child: Center(
            child: SizedBox(
              width: contentW,
              height: contentH,
              child: child,
            ),
          ),
        );
      },
    );
  }

  Widget _buildThermalPipView({bool includeChrome = true}) {
    final thermalUrl = _thermalActiveUrl ?? _effectiveThermalRtspUrl();
    final controller = _thermalVlcController;
    if (thermalUrl == null || thermalUrl.isEmpty) {
      return const SizedBox.shrink();
    }
    final rtspOptions = _playbackRtspOptions();
    return Container(
      decoration: BoxDecoration(
        color: Colors.black,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(color: Colors.orangeAccent, width: 1.2),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(
            child: ClipRect(
              child: _thermalUseGStreamerNative
                  ? ThermalGStreamerRtspView(
                          key: ValueKey(
                              'thermal_gst_${thermalUrl}_$_viewKeyCounter'),
                          url: thermalUrl,
                          options: rtspOptions,
                          aspectRatio: _knownThermalVideoAspectRatio ??
                              _knownVideoAspectRatio ??
                              16 / 9,
                          onVideoSizeChanged: (size) =>
                              _onThermalVideoSizeChanged(
                            size.width.round(),
                            size.height.round(),
                          ),
                          onInitialized: () {
                            if (!mounted) return;
                            setState(() {
                              _thermalInitialized = true;
                              _thermalError = null;
                            });
                            _startThermalGstFrameWatchdog();
                            VideoObservabilityService().emit(
                              'thermal_stream_started',
                              payload: {
                                'thermalUrl': thermalUrl,
                                'backend': 'gstreamer_thermal',
                              },
                            );
                            _syncDualStreamSessionState();
                          },
                          onError: (err) {
                            if (!mounted) return;
                            VideoObservabilityService().emit(
                              'thermal_stream_error',
                              payload: {
                                'thermalUrl': thermalUrl,
                                'error': err,
                                'backend': 'gstreamer_thermal',
                              },
                            );
                            if (Platform.isAndroid) {
                              unawaited(_onThermalGstreamerFailed(err));
                              return;
                            }
                            setState(() {
                              _thermalError = err;
                              _thermalInitialized = false;
                            });
                            _syncDualStreamSessionState();
                          },
                        )
                      : controller == null
                          ? Center(
                              child: Text(
                                _tvText(
                                  context,
                                  zh: AppText.ui('热成像加载中...'),
                                  en: 'Thermal loading...',
                                ),
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 11,
                                ),
                              ),
                            )
                          : SizedBox.expand(
                              child: VlcPlayer(
                                controller: controller,
                                aspectRatio: 16 / 9,
                                placeholder: Center(
                                  child: Text(
                                    _tvText(
                                      context,
                                      zh: AppText.ui('热成像加载中...'),
                                      en: 'Thermal loading...',
                                    ),
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 11,
                                    ),
                                  ),
                                ),
                              ),
                            ),
            ),
          ),
          if (includeChrome) ...[
            Positioned(
              left: 6,
              top: 6,
              child: GestureDetector(
                onTap: () => unawaited(_swapPrimaryAndThermalVideo()),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(AgcRadius.xs),
                  ),
                  child: Text(
                    _tvText(context, zh: AppText.tr('热成像', 'Thermal'), en: 'Thermal'),
                    style: const TextStyle(color: Colors.white, fontSize: AgcType.micro),
                  ),
                ),
              ),
            ),
            Positioned(
              right: 2,
              top: 2,
              child: IconButton(
                icon: const Icon(Icons.close, color: Colors.white, size: 14),
                onPressed: () async {
                  setState(() {
                    _thermalPipEnabled = false;
                    _primaryThermalSourcesSwapped = false;
                  });
                  await _storageService.setBool(
                      'video_thermal_pip_enabled', false);
                  _syncDualStreamSessionState();
                  await _stopThermalStream();
                },
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
              ),
            ),
          ],
          if (_thermalError != null && !_thermalInitialized)
            Positioned.fill(
              child: Container(
                color: Colors.black.withValues(alpha: 0.45),
                alignment: Alignment.center,
                child: Text(
                  _thermalError!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.redAccent, fontSize: AgcType.micro),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// 构建视频内容区域
  Widget _buildVideoContent() {
    // 关键修复：在 Android 11 上，强制确保不会创建或返回 AndroidView
    // 这是最严格的检查，在任何其他逻辑之前执行

    // 在 Android 11 上，无论什么情况，都强制设置 _androidViewId = -1
    if (!_useAndroidView) {
      if (_androidViewId != null && _androidViewId! != -1) {
        debugPrint(
            '❌ [视频窗口] Android 11: _buildVideoContent 检测到 _androidViewId 不是 -1 ($_androidViewId)，强制重置');
        _androidViewId = -1;
        // 强制清除所有缓存，确保不会返回 AndroidView
        _cachedVideoContent = null;
        _cachedVideoContentKey = null;
      }
    }

    // 生成缓存键，用于判断是否需要重新构建
    // 注意：包含 _androidViewId，确保 AndroidView 重新创建时能正确更新
    // 注意：不包含 _windowState，因为窗口状态变化不应该导致重新创建（全屏切换时保持Surface）
    // 关键修复：在 Android 11 上，如果 _androidViewId 不是 -1，强制重新构建，确保使用直接 SurfaceView
    if (!_useAndroidView && _androidViewId != null && _androidViewId! != -1) {
      debugPrint(
          '🔄 [视频窗口] Android 11: 检测到 AndroidView (viewId=$_androidViewId)，强制切换到直接 SurfaceView');
      _androidViewId = -1; // 强制设置为 -1，表示使用直接 SurfaceView
      // 清除缓存，强制重新构建
      _cachedVideoContent = null;
      _cachedVideoContentKey = null;
    }

    // Android 11 上，确保 _androidViewId 始终为 -1
    if (!_useAndroidView) {
      // 关键修复：在 Android 11 上，无论 _androidViewId 的当前值是什么，都强制设置为 -1
      // 这样可以确保缓存键总是包含 -1，避免缓存 AndroidView
      if (_androidViewId != -1) {
        debugPrint(
            '❌ [视频窗口] Android 11: 强制重置 _androidViewId 为 -1（当前值: $_androidViewId）');
        _androidViewId = -1;
        // 清除缓存，强制重新构建
        _cachedVideoContent = null;
        _cachedVideoContentKey = null;
      }
    }

    final cacheKey =
        '${_videoSourceType}_${_useDirectDecode}_${_androidViewId}_${_useTextureWidget}_${_androidTextureId}_$_isVideoInitialized';
    // 关键修复：仅在“直接解码/PlatformView”路径缓存 widget。
    // RTSP(VLC) 路径不缓存，避免复用旧 widget 实例导致 element 生命周期异常。
    final bool shouldCacheVideoWidget = _useDirectDecode;

    // 如果缓存键未变化且缓存存在，直接返回缓存的 widget
    // 关键修复：如果 _androidViewId 为 null（AndroidView 还未创建），强制重新构建
    // 避免缓存导致 AndroidView 无法创建
    // Android 11 上：如果 _androidViewId 不是 -1，也强制重新构建
    // 关键修复：Android 11 上，如果缓存的是 AndroidView，强制清除缓存
    if (shouldCacheVideoWidget &&
        _cachedVideoContentKey == cacheKey &&
        _cachedVideoContent != null) {
      if (!_useAndroidView) {
        // Android 11 上，如果缓存键包含非 -1 的 viewId，说明缓存的是 AndroidView，需要清除
        if (_cachedVideoContentKey != null &&
            !_cachedVideoContentKey!.contains('_-1_')) {
          debugPrint(
              '❌ [视频窗口] Android 11: 检测到缓存的是 AndroidView（缓存键: $_cachedVideoContentKey），强制清除缓存');
          _cachedVideoContent = null;
          _cachedVideoContentKey = null;
          // 强制重置 _androidViewId
          _androidViewId = -1;
        } else if (_androidViewId == -1) {
          // 缓存的是直接 SurfaceView，可以使用
          debugPrint('✅ [视频窗口] Android 11: 使用缓存的直接 SurfaceView');
          return _cachedVideoContent!;
        } else {
          // _androidViewId 不是 -1，说明有问题，清除缓存
          debugPrint(
              '❌ [视频窗口] Android 11: _androidViewId 不是 -1 ($_androidViewId)，清除缓存');
          _cachedVideoContent = null;
          _cachedVideoContentKey = null;
          _androidViewId = -1;
        }
      } else if (_androidViewId != null &&
          (_useAndroidView || _androidViewId == -1)) {
        return _cachedVideoContent!;
      }
    }

    // 需要重新构建
    Widget? videoContent;

    // OpenIpc 直接解码模式：直接显示 AndroidView（不需要 RTSP URL）
    if (_videoSourceType == 'openipc' && _useDirectDecode) {
      // 关键修复：在 Android 11 上，强制使用直接 SurfaceView，绝不创建 AndroidView
      if (!_useAndroidView) {
        // 强制重置 _androidViewId，确保不会创建 AndroidView
        if (_androidViewId != null && _androidViewId! != -1) {
          debugPrint(
              '❌ [视频窗口] Android 11: _buildVideoContent 检测到 _androidViewId 不是 -1 ($_androidViewId)，强制重置为 -1');
          _androidViewId = -1;
          // 清除缓存，确保不会返回 AndroidView
          _cachedVideoContent = null;
          _cachedVideoContentKey = null;
        }
        // 只在第一次或状态变化时打印日志
        if (_cachedVideoContentKey != cacheKey) {
          debugPrint('✅ [视频窗口] Android 11: 使用直接 SurfaceView（绕过 PlatformView）');
        }
        // 强制调用 _buildAndroidDirectDecodeView，它会返回 _buildSurfaceView
        videoContent = _buildAndroidDirectDecodeView();
        // 验证返回的 widget 不是 AndroidView（通过检查 _androidViewId）
        if (_androidViewId != null && _androidViewId! != -1) {
          debugPrint(
              '❌ [视频窗口] Android 11: _buildAndroidDirectDecodeView 返回了 AndroidView，强制重置');
          _androidViewId = -1;
          _cachedVideoContent = null;
          _cachedVideoContentKey = null;
          // 强制返回 _buildSurfaceView
          videoContent = _buildSurfaceView();
        }
      } else {
        // 只在第一次或状态变化时打印日志
        if (_cachedVideoContentKey != cacheKey) {
          debugPrint('✅ [视频窗口] 使用 Android 直接解码视图 (AndroidView + SurfaceView)');
        }
        videoContent = _buildAndroidDirectDecodeView();
      }
    }
    // RTSP视频流（包括 OpenIpc 转发的 RTSP）
    else if (_videoSourceType == 'rtsp' ||
        _videoSourceType == 'openipc' ||
        _videoSourceType == 'uvc') {
      // 普通 RTSP / USB 视频支持主路/热成像交换后的有效 URL；OpenIpc 仍使用转发 URL。
      final rtspUrl = _videoSourceType == 'openipc'
          ? (_openIpcRtspUrl ?? _effectiveMainRtspUrl())
          : _effectiveMainRtspUrl();

      if (rtspUrl != null && rtspUrl.isNotEmpty) {
        videoContent = _buildRtspVideoView();
      }
    }

    // 如果无法构建视频内容，返回占位符
    videoContent ??= Container(
      color: Colors.grey[900],
      child: const Center(
        child: CircularProgressIndicator(),
      ),
    );

    // 使用 RepaintBoundary 包裹，避免不必要的重绘
    videoContent = RepaintBoundary(
      child: videoContent,
    );

    if (shouldCacheVideoWidget) {
      // 关键修复：在 Android 11 上，如果 videoContent 是 AndroidView，不应该缓存
      // 检查 videoContent 是否是 AndroidView（通过检查缓存键是否包含非 -1 的 viewId）
      if (!_useAndroidView) {
        // 在 Android 11 上，只缓存直接 SurfaceView（_androidViewId 必须是 -1）
        if (_androidViewId == -1) {
          // 更新缓存
          _cachedVideoContent = videoContent;
          _cachedVideoContentKey = cacheKey;
          debugPrint('✅ [视频窗口] Android 11: 缓存直接 SurfaceView（缓存键: $cacheKey）');
        } else {
          // 不应该缓存 AndroidView
          debugPrint(
              '❌ [视频窗口] Android 11: 检测到 AndroidView，不缓存（_androidViewId=$_androidViewId）');
          _cachedVideoContent = null;
          _cachedVideoContentKey = null;
          _androidViewId = -1; // 强制重置
        }
      } else {
        // 更新缓存
        _cachedVideoContent = videoContent;
        _cachedVideoContentKey = cacheKey;
      }
    } else {
      // RTSP(VLC) 等非 direct decode 模式下不缓存 widget，避免 element 生命周期异常
      _cachedVideoContent = null;
      _cachedVideoContentKey = null;
    }

    return videoContent;
  }

  /// 构建RTSP视频视图
  Widget _buildRtspVideoView() {
    // Android 直接解码模式：使用 Texture Widget（仅 OpenIpc）
    if (_useDirectDecode) {
      return _buildAndroidDirectDecodeView();
    }

    // 原生后端：GStreamer（Android+Windows）/ Apple Native
    final useNativeView = (Platform.isWindows &&
            VideoManagerProvider().shouldUseNativeBackend() &&
            !_gstreamerUnavailableFallbackToVlc) ||
        _androidRtspUseGstreamerNative() ||
        ((Platform.isIOS || Platform.isMacOS) &&
            VideoManagerProvider().getEffectiveBackendType() ==
                VideoBackendType.iosNative);
    if (useNativeView) {
      final rtspUrl = _videoSourceType == 'openipc'
          ? (_openIpcRtspUrl ?? _effectiveMainRtspUrl())
          : _effectiveMainRtspUrl();
      if (rtspUrl != null && rtspUrl.isNotEmpty) {
        final options = _playbackRtspOptions();
        if (Platform.isAndroid &&
            VideoManagerProvider().getEffectiveBackendType() ==
                VideoBackendType.exoplayer) {
          return Center(
            child: Text(
              _tvText(
                context,
                zh: AppText.ui('ExoPlayer 已停用，请在视频设置中选择 GStreamer'),
                en: 'ExoPlayer is disabled; select GStreamer in video settings',
              ),
              style: const TextStyle(color: Colors.white70, fontSize: AgcType.bodySmall),
            ),
          );
        }
        if ((Platform.isIOS || Platform.isMacOS) &&
            VideoManagerProvider().getEffectiveBackendType() ==
                VideoBackendType.iosNative) {
          return MediaKitRtspView(
            key: ValueKey(
              'mpv_${rtspUrl}_${options.forceTcp}_${options.lowLatency}',
            ),
            url: rtspUrl,
            options: options,
            aspectRatio: _videoAspectRatio ?? 16 / 9,
            onVideoSizeChanged: (w, h) => _onNativeVideoSizeChanged(w, h),
            onInitialized: () {
              if (!mounted) return;
              setState(() {
                _isVideoStreamStarting = false;
                _isVideoInitialized = true;
                _isVideoStreamStarted = true;
                _videoError = null;
              });
              _videoStreamStartTime ??= DateTime.now();
              _startFpsCounter();
              _startVideoReconnectWatchdog();
              _updateConnectionStatus();
              _syncDualStreamSessionState();
            },
            onError: (err) {
              if (mounted) {
                setState(() {
                  _isVideoStreamStarting = false;
                });
              }
              _handleNativeRtspPipelineError(err);
            },
          );
        }
        if (Platform.isWindows || _androidRtspUseGstreamerNative()) {
          return GStreamerRtspView(
            key: ValueKey(
              'gst_${rtspUrl}_${options.forceTcp}_${options.lowLatency}_${options.timeoutSeconds}_$_viewKeyCounter',
            ),
            url: rtspUrl,
            options: options,
            aspectRatio: _videoAspectRatio ?? 16 / 9,
            onVideoSizeChanged: (size) => _onNativeVideoSizeChanged(
              size.width.round(),
              size.height.round(),
            ),
            onInitialized: () {
              if (!mounted) return;
              _cancelGstreamerStartWatchdog();
              setState(() {
                _isVideoStreamStarting = false;
                _isVideoInitialized = true;
                _isVideoStreamStarted = true;
                _videoError = null;
              });
              _videoStreamStartTime ??= DateTime.now();
              _startFpsCounter();
              if (Platform.isWindows || Platform.isAndroid) {
                _startRtspFramePoll();
              }
              if (_videoSourceType == 'uvc') {
                _armUvcZeroFrameWatchdog();
              }
              _startVideoReconnectWatchdog();
              _updateConnectionStatus();
              _syncDualStreamSessionState();
              unawaited(_startThermalStreamIfNeeded());
            },
            onFrame: () {
              _frameCount++;
              _recordRtspFrameActivity();
            },
            onError: (err) {
              _cancelGstreamerStartWatchdog();
              _cancelUvcZeroFrameWatchdog();
              if (mounted) {
                setState(() {
                  _isVideoStreamStarting = false;
                });
              }
              if (_videoSourceType == 'uvc') {
                unawaited(_handleUvcPipelineError(err));
                return;
              }
              if (_isGstreamerUnavailableError(err)) {
                unawaited(_fallbackToVlcDueToMissingGstreamer(err));
                return;
              }
              _handleNativeRtspPipelineError(err);
            },
          );
        }
      }
    }

    // RTSP 模式：使用 VLC Player
    // 关键修复：即使 controller 还没初始化，也要先创建 VlcPlayer widget
    // 这样 platform view 才能创建并触发 controller.onPlatformViewCreated()（随后自动 initialize）
    if (_vlcController == null) {
      return Container(
        color: Colors.grey[900],
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const CircularProgressIndicator(),
                const SizedBox(height: 16),
                if (_videoError != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16.0, vertical: 8.0),
                    child: Text(
                      _videoError!,
                      style: const TextStyle(color: Colors.red, fontSize: AgcType.bodySmall),
                      textAlign: TextAlign.center,
                      maxLines: 3, // 最多显示3行
                      overflow: TextOverflow.ellipsis, // 超出部分用省略号
                    ),
                  )
                else
                  Text(
                    _tvText(context,
                        zh: AppText.ui('正在连接视频流...'), en: 'Connecting video stream...'),
                    style: TextStyle(
                        color: FrostedGlassTheme.of(context).textSecondary),
                  ),
                if (_rtspUrl != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    '${_tvText(context, zh: AppText.tr('视频流地址', 'Video stream URL'), en: 'RTSP')}: $_rtspUrl',
                    style: TextStyle(
                        color: FrostedGlassTheme.of(context).textSecondary,
                        fontSize: AgcType.micro),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    // 关键修复：即使还没初始化完成，也要创建 VlcPlayer widget
    // 这样 platform view 才能创建并触发 controller.onPlatformViewCreated()，避免 viewId 未写入导致的异常
    return VlcPlayer(
      key: const ValueKey('vlc_player'), // 固定 key，避免不必要的重建
      controller: _vlcController!,
      aspectRatio: _videoAspectRatio ?? 16 / 9, // 使用实际视频比例，如果未获取到则使用 16:9
      placeholder: Center(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 16),
              if (_videoError != null)
                Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16.0, vertical: 8.0),
                  child: Text(
                    _videoError!,
                    style: const TextStyle(color: Colors.red, fontSize: AgcType.bodySmall),
                    textAlign: TextAlign.center,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                )
              else
                Text(
                  _tvText(context,
                      zh: AppText.ui('正在初始化视频流...'), en: 'Initializing video stream...'),
                  style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// 构建 Android 直接解码视图
  /// Android 11 使用直接 SurfaceView，Android 12+ 使用标准 AndroidView
  /// 关键优化：在启动时已确定是否使用 AndroidView，这里直接根据标志判断
  Widget _buildAndroidDirectDecodeView() {
    // 关键修复：优先检查 _androidSdkInt，如果已知且 <= 30，直接返回 SurfaceView
    // 这样可以避免在 _getAndroidSdkInt() 完成之前，_useAndroidView 还是 true 时创建 AndroidView
    // 即使 _useAndroidView 在初始化时还是 true，只要 _androidSdkInt 已知且 <= 30，就不会创建 AndroidView
    if (_androidSdkInt != null && _androidSdkInt! <= 30) {
      debugPrint(
          '📱 [视频窗口] Android 11 (API $_androidSdkInt)：使用直接 SurfaceView（绕过 PlatformView）');
      _useAndroidView = false; // 确保标志正确
      _androidViewId = -1;
      return _buildSurfaceView();
    }

    // 关键优化：在启动时已确定是否使用 AndroidView，这里直接判断标志
    // 如果是 Android 11，_useAndroidView 在 initState 中已设置为 false
    if (!_useAndroidView) {
      // Android 11：直接返回 SurfaceView，完全跳过 AndroidView 相关逻辑
      debugPrint('📱 [视频窗口] Android 11：使用直接 SurfaceView（绕过 PlatformView）');
      _androidViewId = -1; // 确保 viewId 为 -1
      return _buildSurfaceView();
    }

    // Android 12+：使用标准 AndroidView
    // 如果 SDK 版本未获取，默认使用直接 SurfaceView（安全起见）
    if (_androidSdkInt == null) {
      debugPrint('⚠️ [视频窗口] Android SDK 版本未知，默认使用直接 SurfaceView');
      _androidViewId = -1;
      return _buildSurfaceView();
    }

    // Android 12+ (API 31+) 使用标准 AndroidView
    debugPrint('📱 [视频窗口] Android 12+ (API $_androidSdkInt)：使用标准 AndroidView');
    return _buildStandardAndroidView();
  }

  /// 构建标准 AndroidView（Android 12+ 使用）
  /// 注意：此方法仅在 Android 12+ 上被调用，Android 11 不会调用此方法
  Widget _buildStandardAndroidView() {
    // 防御性检查：如果 _useAndroidView 为 false，说明是 Android 11，不应该调用此方法
    if (!_useAndroidView) {
      debugPrint('❌ [视频窗口] 错误：_buildStandardAndroidView 在 Android 11 上被调用！');
      debugPrint('❌ [视频窗口] 这不应该发生，强制返回 _buildSurfaceView()');
      _androidViewId = -1;
      _cachedVideoContent = null;
      _cachedVideoContentKey = null;
      return _buildSurfaceView();
    }

    debugPrint('📱 [视频窗口] 使用标准 AndroidView（嵌入到 Flutter 窗口）');

    // 关键修复：在 Android 11 上，即使这个方法被调用，也不应该创建 AndroidView
    // 添加额外的防御性检查
    if (!_useAndroidView) {
      debugPrint(
          '❌ [视频窗口] 严重错误：_buildStandardAndroidView 在 Android 11 上被调用，且 _useAndroidView 为 false！');
      debugPrint('❌ [视频窗口] 强制返回 _buildSurfaceView()，避免创建 AndroidView');
      _androidViewId = -1;
      _cachedVideoContent = null;
      _cachedVideoContentKey = null;
      return _buildSurfaceView();
    }

    debugPrint('📱 [视频窗口] 使用标准 AndroidView（嵌入到 Flutter 窗口）');

    return AndroidView(
      viewType: 'VideoSurfaceView',
      key: ValueKey('video_surface_$_viewKeyCounter'),
      onPlatformViewCreated: (int viewId) {
        // 关键修复：在 Android 11 上，即使 onPlatformViewCreated 被调用，也不应该设置 _androidViewId
        if (!_useAndroidView) {
          debugPrint(
              '❌ [视频窗口] 严重错误：onPlatformViewCreated 在 Android 11 上被调用，viewId=$viewId');
          debugPrint('❌ [视频窗口] 这不应该发生，强制忽略此回调并设置 _androidViewId = -1');
          _androidViewId = -1;
          _cachedVideoContent = null;
          _cachedVideoContentKey = null;
          return;
        }

        debugPrint('✅ [视频窗口] AndroidView 已创建: viewId=$viewId');
        _androidViewId = viewId;

        // Surface 就绪后会自动通过回调通知 Android 端
        // Android 端的 VideoSurfaceViewFactory 会处理 Surface 的创建和回调
        // 不需要手动创建 SurfaceView，也不需要计算坐标
      },
      creationParams: const <String, dynamic>{},
      creationParamsCodec: const StandardMessageCodec(),
    );
  }

  /// 构建 SurfaceView / Texture（方案2：绕过 PlatformView）
  /// Android 11 上标准 AndroidView 存在 Presentation 问题；优先 Flutter Texture，失败再回退 WindowManager。
  Widget _buildSurfaceView() {
    if (!_useAndroidView) {
      if (_androidViewId != null && _androidViewId! != -1) {
        debugPrint(
            '❌ [视频窗口] Android 11: _buildSurfaceView 检测到 _androidViewId 不是 -1 ($_androidViewId)，强制重置');
        _androidViewId = -1;
        _cachedVideoContent = null;
        _cachedVideoContentKey = null;
      }
    }

    if (_useTextureWidget) {
      final textureId = _androidTextureId;
      if (textureId == null) {
        return const ColoredBox(color: Colors.black);
      }
      return ColoredBox(
        color: Colors.black,
        child: Texture(
          textureId: textureId,
          filterQuality: FilterQuality.none,
        ),
      );
    }

    debugPrint(
        '📱 [视频窗口] 使用直接 SurfaceView（方案2：绕过 PlatformView，解决 Android 11 兼容性）');

    return LayoutBuilder(
      key: _directSurfaceLayoutKey,
      builder: (context, constraints) {
        if (!_useAndroidView &&
            _androidViewId != null &&
            _androidViewId! != -1) {
          _androidViewId = -1;
        }
        _scheduleDirectSurfaceLayoutSync();
        return const IgnorePointer(
          ignoring: true,
          child: ColoredBox(color: Colors.transparent),
        );
      },
    );
  }

  Future<void> _ensureOpenIpcFlutterTexture() async {
    if (!Platform.isAndroid || _useAndroidView) return;
    if (_androidTextureId != null) {
      _useTextureWidget = true;
      return;
    }
    try {
      final id =
          await _openIpcChannel.invokeMethod<int>('createOpenIpcFlutterTexture', {
        'width': 1920,
        'height': 1080,
      });
      if (id != null) {
        _androidTextureId = id;
        _useTextureWidget = true;
        _directSurfaceViewCreated = false;
        _cachedVideoContent = null;
        _cachedVideoContentKey = null;
        debugPrint('✅ [视频窗口] Android 11: Flutter Texture 已创建 textureId=$id');
      } else {
        _useTextureWidget = false;
        debugPrint('⚠️ [视频窗口] Android 11: Flutter Texture 返回空，回退 WindowManager');
      }
    } catch (e) {
      _useTextureWidget = false;
      _androidTextureId = null;
      debugPrint('⚠️ [视频窗口] Android 11: Flutter Texture 创建失败，回退 WindowManager: $e');
    }
  }

  /// 移除直接 SurfaceView / Flutter Texture（仅 Android 11 及以下需要）
  Future<void> _removeDirectSurfaceView() async {
    if (!Platform.isAndroid) return;

    if (_useAndroidView) {
      debugPrint('💡 [视频窗口] Android 12+，使用标准 AndroidView，无需手动移除');
      return;
    }

    try {
      await _openIpcChannel.invokeMethod('removeDirectSurfaceView');
      debugPrint('✅ [视频窗口] 直接 SurfaceView 移除请求已发送');
      _directSurfaceViewCreated = false;
    } catch (e) {
      debugPrint('❌ [视频窗口] 移除直接 SurfaceView 失败: $e');
      _directSurfaceViewCreated = false;
    }
  }

  /// 同步视频窗口状态到 Android 端（仅 Android 11 WindowManager 回退路径）
  Future<void> _syncVideoWindowStateToAndroid() async {
    if (!Platform.isAndroid) return;
    if (!mounted) return;

    if (_androidSdkInt == null || _androidSdkInt! > 30 || !_useDirectDecode) {
      return;
    }
    if (_useTextureWidget) {
      return;
    }

    try {
      final mediaQuery = MediaQuery.of(context);
      final screenSize = mediaQuery.size;
      final devicePixelRatio = mediaQuery.devicePixelRatio;

      // 修复：全屏或Minimize时，只同步FPS和延迟信息，不更新位置、大小和状态
      // 这样可以避免状态同步覆盖用户操作
      final isFullscreen = _windowState == VideoWindowState.fullscreen;
      final isMinimized = _windowState == VideoWindowState.minimized;

      if (isFullscreen || isMinimized) {
        await _openIpcChannel.invokeMethod('updateVideoWindowState', {
          'state': isMinimized ? 'minimized' : 'fullscreen',
          'fps': _currentFps,
          'latency': _totalLatency,
          'connectionStatus': _connectionStatus,
          'connectionStatusColor': _connectionStatusColor.value,
          'isLoading': _currentFps == 0.0 &&
              (_isVideoStreamStarting || _isVideoStreamStarted),
          'videoError': _videoError,
          'screenSize': {
            'width': (screenSize.width * devicePixelRatio).round(),
            'height': (screenSize.height * devicePixelRatio).round(),
          },
          'density': devicePixelRatio,
        });
        return;
      }

      // 正常状态：使用当前位置和大小
      // 关键修复：_position 是 Positioned 的 left 和 bottom
      // left 是距离左边的距离，bottom 是距离底部的距离
      // Android 端需要的是 top（距离顶部的距离）
      // top = screenHeight - bottom - height
      final windowLeft = (_position.dx * devicePixelRatio).round();
      final windowTop =
          ((screenSize.height - _position.dy - _size.height) * devicePixelRatio)
              .round();
      final windowWidth = (_size.width * devicePixelRatio).round();
      final windowHeight = (_size.height * devicePixelRatio).round();

      debugPrint('🔄 [视频窗口] 同步状态到 Android 端（正常状态）:');
      debugPrint(
          '🔄 [视频窗口] Flutter 位置: left=${_position.dx}, bottom=${_position.dy}');
      debugPrint('🔄 [视频窗口] Flutter 大小: ${_size.width}x${_size.height}');
      debugPrint('🔄 [视频窗口] 屏幕尺寸: ${screenSize.width}x${screenSize.height}');
      debugPrint(
          '🔄 [视频窗口] Android 物理坐标: x=$windowLeft, y=$windowTop, width=$windowWidth, height=$windowHeight');

      await _openIpcChannel.invokeMethod('updateVideoWindowState', {
        'position': {
          'x': windowLeft,
          'y': windowTop,
        },
        'size': {
          'width': windowWidth,
          'height': windowHeight,
        },
        'state': _windowState
            .toString()
            .split('.')
            .last, // 'normal', 'minimized', 'fullscreen'
        'fps': _currentFps,
        'latency': _totalLatency,
        'connectionStatus': _connectionStatus,
        'connectionStatusColor': _connectionStatusColor.value, // Color 的 int 值
        'isLoading': _currentFps == 0.0 &&
            (_isVideoStreamStarting || _isVideoStreamStarted),
        'videoError': _videoError,
        'screenSize': {
          'width': (screenSize.width * devicePixelRatio).round(),
          'height': (screenSize.height * devicePixelRatio).round(),
        },
        'density': devicePixelRatio,
      });
    } catch (e) {
      debugPrint('❌ [视频窗口] 同步视频窗口状态到 Android 端失败: $e');
    }
  }

  /// 构建视频信息覆盖层（帧率和连接状态）
  Widget _buildVideoInfoOverlay() {
    const labelStyle = TextStyle(
      color: Colors.white,
      fontSize: 11,
      fontWeight: FontWeight.w600,
      height: 1.2,
      shadows: _videoOverlayTextShadow,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${_tvText(context, zh: AppText.tr('帧率', 'Frame rate'), en: 'FPS')} ${_currentFps.toStringAsFixed(1)}',
            style: labelStyle,
          ),
          Text(
            '${_tvText(context, zh: AppText.tr('延迟', 'Latency'), en: 'Latency')} ${_latencyOverlayText(context)}',
            style: labelStyle,
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: _connectionStatusColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                _connectionStatus,
                style: labelStyle.copyWith(color: _connectionStatusColor),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
