import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/storage_service.dart';
import '../services/video/video_telemetry_link_service.dart';
import '../services/video_recording_service.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../config/app_theme.dart';
import '../utils/video_uri_validator.dart';
import '../theme/agc_tokens.dart';
import '../widgets/agc/agc.dart';
import '../widgets/frosted_glass.dart';
import '../widgets/telemetry_hud/telemetry_hud_theme.dart';
import '../widgets/wfb_link_stats_card.dart';
import '../services/video/video_backend_type.dart';
import '../services/video/video_manager_provider.dart';
import '../services/video/uvc_connect_service.dart';
import '../services/video/uvc_diagnostic.dart';
import '../services/video/uvc_input_manager.dart';
import '../services/video/video_capability_matrix.dart';
import '../utils/app_text.dart';

/// 视频设置界面
class VideoSettingsScreen extends StatefulWidget {
  final VoidCallback? onBack;
  final bool fullscreenMode;

  /// 嵌入 HUD / 毛玻璃侧栏时去掉自身实色面板，避免叠在玻璃上变成实心黑块。
  final bool embedded;
  final String? initialUvcDeviceId;

  const VideoSettingsScreen({
    super.key,
    this.onBack,
    this.fullscreenMode = false,
    this.embedded = false,
    this.initialUvcDeviceId,
  });

  @override
  State<VideoSettingsScreen> createState() => _VideoSettingsScreenState();
}

/// 视频源类型
enum VideoSourceType {
  rtsp,
  openipc,
  uvc,
}

enum QgcVideoMode {
  disabled,
  rtsp,
  aggregateV4Ethernet,
  aggregateV4Wifi,
  udpH264,
  udpH265,
  tcpMpeg2,
  mpegTs,
  solo3dr,
  parrotDiscovery,
  yuneecMantisG,
  herelinkHotspot,
}

class _VideoSettingsScreenState extends State<VideoSettingsScreen> {
  final StorageService _storageService = StorageService();
  final VideoRecordingService _recordingService = VideoRecordingService();
  final TextEditingController _rtspController = TextEditingController();
  final TextEditingController _thermalRtspController = TextEditingController();

  // 视频源类型（RTSP或OpenIpc）
  VideoSourceType _videoSourceType = VideoSourceType.rtsp;

  // OpenIpc设置
  int _selectedChannel = 36; // 默认信道36
  String _selectedBandwidth = '20Mhz'; // 默认20Mhz
  String _selectedCodec = 'h265'; // 默认h265
  bool _openIpcMavlinkEnabled = false; // MAVLink数据开关（默认关闭）

  // 视频启用开关
  bool _videoEnabled = false;

  // RTSP 测试连接状态
  bool _isTestingRtspConnection = false;

  // QGC 对齐模式（含禁用/RTSP/UDP/TCP/MPEG-TS/厂商预设）
  QgcVideoMode _qgcVideoMode = QgcVideoMode.rtsp;

  // RTSP 连接超时（秒）
  int _rtspTimeout = 8;

  // RTSP 超时可选值
  static const List<int> _rtspTimeoutOptions = [5, 8, 10, 15, 20];

  // 强制 RTSP over TCP（默认关闭，使用默认协商；若 Connection reset 可开启）
  bool _rtspForceTcp = false;

  // RTSP 私网 8554/8555 场景下是否自动连接 UDP 数传
  bool _rtspAutoTelemetryEnabled = true;

  // 视频后端（默认 GStreamer，低延迟；见 VideoBackendTypeExtension.defaultForPlatform）
  VideoBackendType _videoBackend = VideoBackendType.gstreamer;

  bool _thermalPipEnabled = false;

  final UvcInputManager _uvcManager = UvcInputManager();
  String? _selectedUvcDeviceId;
  bool _uvcDevicesLoading = false;
  UvcDiagnosticReport? _uvcDiagnostic;

  // 录制状态
  bool _isRecording = false;
  Duration _recordingDuration = Duration.zero;
  int _recordingFileSize = 0;
  String? _recordingPath;
  String? _saveDirectoryPath;

  // 信道选项（36-165）
  final List<int> _channels =
      List.generate(130, (index) => index + 36); // 36到165

  String get _platformCapabilityKey {
    if (Platform.isAndroid) return 'android';
    if (Platform.isWindows) return 'windows';
    if (Platform.isIOS) return 'ios';
    if (Platform.isMacOS) return 'macos';
    return Platform.operatingSystem;
  }

  bool get _supportsOpenIpc =>
      VideoCapabilityMatrix.supports(_platformCapabilityKey, 'openipc');

  @override
  void initState() {
    super.initState();
    final presetUvcId = widget.initialUvcDeviceId?.trim();
    if (presetUvcId != null && presetUvcId.isNotEmpty) {
      _selectedUvcDeviceId = presetUvcId;
      _videoSourceType = VideoSourceType.uvc;
    }
    _loadSettings();
    _initRecordingListeners();
    _loadSaveDirectory();
    if (UvcInputManager.isSupported) {
      unawaited(_refreshUvcDevices().then((_) {
        if (!mounted) return;
        // 插入采集卡后不在此页自动连接，避免与「选择打开 USB 设备的应用」弹窗竞态。
      }));
    }
  }

  @override
  void dispose() {
    _rtspController.dispose();
    _thermalRtspController.dispose();
    super.dispose();
  }

  /// 初始化录制状态监听
  void _initRecordingListeners() {
    _recordingService.isRecordingNotifier.addListener(_onRecordingStateChanged);
    _recordingService.durationNotifier.addListener(_onDurationChanged);
    _recordingService.fileSizeNotifier.addListener(_onFileSizeChanged);
    _recordingService.recordingPathNotifier
        .addListener(_onRecordingPathChanged);

    // 初始化当前状态
    _isRecording = _recordingService.isRecording;
    _recordingDuration = _recordingService.recordingDuration;
    _recordingFileSize = _recordingService.fileSize;
    _recordingPath = _recordingService.currentRecordingPath;
  }

  /// 录制状态变化回调
  void _onRecordingStateChanged() {
    if (mounted) {
      setState(() {
        _isRecording = _recordingService.isRecordingNotifier.value;
      });
    }
  }

  /// 录制时长变化回调
  void _onDurationChanged() {
    if (mounted) {
      setState(() {
        _recordingDuration = _recordingService.durationNotifier.value;
      });
    }
  }

  /// 文件大小变化回调
  void _onFileSizeChanged() {
    if (mounted) {
      setState(() {
        _recordingFileSize = _recordingService.fileSizeNotifier.value;
      });
    }
  }

  /// 录制路径变化回调
  void _onRecordingPathChanged() {
    if (mounted) {
      setState(() {
        _recordingPath = _recordingService.recordingPathNotifier.value;
      });
    }
  }

  /// 加载保存目录路径
  Future<void> _loadSaveDirectory() async {
    try {
      final directory = await _recordingService.getVideoSaveDirectory();
      if (mounted) {
        setState(() {
          _saveDirectoryPath = directory.path;
        });
      }
    } catch (e) {
      debugPrint('❌ [视频设置] 加载保存目录失败: $e');
    }
  }

  bool get _isZhLocale =>
      AppLocalizations.of(context)!.localeName.toLowerCase().startsWith('zh');

  Future<void> _pickSaveDirectory() async {
    if (_isRecording) return;
    try {
      final picked = await FilePicker.platform.getDirectoryPath(
        dialogTitle: _isZhLocale ? '选择视频保存文件夹' : 'Choose video save folder',
        initialDirectory: _saveDirectoryPath,
      );
      if (picked == null || picked.trim().isEmpty) return;

      final dir = await _recordingService.setVideoSaveDirectory(picked.trim());
      if (!mounted) return;
      setState(() => _saveDirectoryPath = dir.path);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_isZhLocale ? AppText.tr('保存路径已更新', 'Save path updated') : 'Save path updated'),
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content:
              Text(_isZhLocale ? AppText.tr('选择路径失败: $e', 'Failed to select path: $e') : 'Failed to choose path: $e'),
          backgroundColor: AgcStatus.danger,
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }

  Future<void> _openSaveDirectory() async {
    final path = _saveDirectoryPath;
    if (path == null || path.isEmpty) return;
    try {
      if (Platform.isAndroid) {
        final uri = Uri.parse(
            'content://com.android.externalstorage.documents/document/primary%3A${path.replaceAll('/', '%2F')}');
        if (await canLaunchUrl(uri)) {
          await launchUrl(uri);
          return;
        }
      }
      final fileUri = Uri.file(path);
      if (await canLaunchUrl(fileUri)) {
        await launchUrl(fileUri);
        return;
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context)!.cannotOpenFileManager),
            backgroundColor: AgcStatus.warning,
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.cannotOpenFileManager),
          backgroundColor: AgcStatus.warning,
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  /// 加载设置
  Future<void> _loadSettings() async {
    await _storageService.init();

    // 加载视频源类型（默认RTSP）
    final sourceTypeStr =
        _storageService.getString('video_source_type') ?? 'rtsp';
    _videoSourceType = switch (sourceTypeStr) {
      'openipc' => VideoSourceType.openipc,
      'uvc' => VideoSourceType.uvc,
      _ => VideoSourceType.rtsp,
    };
    if (_videoSourceType == VideoSourceType.openipc && !_supportsOpenIpc) {
      _videoSourceType = VideoSourceType.rtsp;
      await _storageService.setString('video_source_type', 'rtsp');
    }
    _selectedUvcDeviceId = _storageService.getUvcDeviceId();

    // 加载RTSP地址
    final rtspUrl = _storageService.getString('video_rtsp_url') ?? '';
    _rtspController.text = rtspUrl;
    _thermalRtspController.text =
        _storageService.getString('video_thermal_rtsp_url') ?? '';

    // 加载 RTSP 超时
    _rtspTimeout = _storageService.getVideoRtspTimeout();

    // 加载 RTSP 强制 TCP
    _rtspForceTcp = _storageService.getVideoRtspForceTcp();

    // 加载 RTSP 自动 UDP 数传联动
    _rtspAutoTelemetryEnabled =
        _storageService.getVideoRtspAutoTelemetryEnabled();

    // 加载视频后端（默认 GStreamer；未设置 / 旧 auto 迁移并持久化）
    final storedBackend = _storageService.getVideoBackend();
    _videoBackend = VideoBackendTypeExtension.fromStorage(storedBackend);
    if (storedBackend == null ||
        storedBackend.isEmpty ||
        _videoBackend == VideoBackendType.auto) {
      if (_videoBackend == VideoBackendType.auto) {
        _videoBackend = VideoBackendTypeExtension.defaultForPlatform();
      }
      unawaited(_saveVideoBackend(_videoBackend));
    }
    if (Platform.isWindows &&
        (_videoBackend == VideoBackendType.vlc ||
            _videoBackend == VideoBackendType.exoplayer)) {
      _videoBackend = VideoBackendType.gstreamer;
      unawaited(_saveVideoBackend(VideoBackendType.gstreamer));
    }
    if (Platform.isAndroid) {
      await VideoManagerProvider.ensureAndroidGstreamerCapability(force: true);
      if (_videoBackend == VideoBackendType.exoplayer) {
        _videoBackend = VideoBackendType.gstreamer;
        unawaited(_saveVideoBackend(VideoBackendType.gstreamer));
      }
      if (!VideoManagerProvider.androidGstreamerRuntimeAvailable &&
          !_storageService.getVideoRtspLowLatency()) {
        unawaited(_storageService.setVideoRtspLowLatency(true));
      }
    }
    if (Platform.isIOS || Platform.isMacOS) {
      final normalized =
          VideoBackendTypeExtension.normalizeForPlatform(_videoBackend);
      if (normalized != _videoBackend) {
        _videoBackend = normalized;
        unawaited(_saveVideoBackend(normalized));
      }
    }

    // 加载OpenIpc信道（默认36）
    _selectedChannel = _storageService.getInt('video_openipc_channel', 36);

    // 加载OpenIpc频宽（默认20Mhz）
    _selectedBandwidth =
        _storageService.getString('video_openipc_bandwidth') ?? '20Mhz';

    // 加载OpenIpc编解码器（默认h265）
    _selectedCodec = _storageService.getOpenIpcCodec();

    // 加载OpenIpc MAVLink数据开关（默认关闭）
    _openIpcMavlinkEnabled = _storageService.getOpenIpcMavlinkEnabled();

    // 从存储服务读取当前视频开关状态（保持状态同步）
    // 注意：虽然Apply启动时会重置为 false，但在同一会话中应保持状态同步
    _videoEnabled = _storageService.isVideoEnabled();
    _qgcVideoMode = _inferQgcVideoMode(_rtspController.text, _videoEnabled);

    _thermalPipEnabled =
        _storageService.getBool('video_thermal_pip_enabled', false);

    if (mounted) {
      setState(() {});
    }
  }

  QgcVideoMode _inferQgcVideoMode(String rawUrl, bool enabled) {
    if (!enabled) return QgcVideoMode.disabled;
    final url = rawUrl.trim();
    final lower = url.toLowerCase();

    if (lower == _qgcModeUrls[QgcVideoMode.parrotDiscovery]) {
      return QgcVideoMode.parrotDiscovery;
    }
    if (lower == _qgcModeUrls[QgcVideoMode.solo3dr])
      return QgcVideoMode.solo3dr;
    if (lower == _qgcModeUrls[QgcVideoMode.yuneecMantisG]) {
      return QgcVideoMode.yuneecMantisG;
    }
    if (lower == _qgcModeUrls[QgcVideoMode.herelinkHotspot]) {
      return QgcVideoMode.herelinkHotspot;
    }
    if (lower == _qgcModeUrls[QgcVideoMode.aggregateV4Ethernet]) {
      return QgcVideoMode.aggregateV4Ethernet;
    }
    if (lower == _qgcModeUrls[QgcVideoMode.aggregateV4Wifi]) {
      return QgcVideoMode.aggregateV4Wifi;
    }
    if (lower.startsWith('udp265://')) return QgcVideoMode.udpH265;
    if (lower.startsWith('udp://')) return QgcVideoMode.udpH264;
    if (lower.startsWith('tcp://')) return QgcVideoMode.tcpMpeg2;
    if (lower.startsWith('mpegts://')) return QgcVideoMode.mpegTs;
    return QgcVideoMode.rtsp;
  }

  String _qgcModeLabel(QgcVideoMode mode) {
    final names = _qgcModeNames[mode]!;
    final isZh =
        AppLocalizations.of(context)!.localeName.toLowerCase().startsWith('zh');
    return isZh ? names.$1 : names.$2;
  }

  Future<void> _applyQgcVideoMode(QgcVideoMode mode) async {
    setState(() {
      _qgcVideoMode = mode;
      if (mode == QgcVideoMode.disabled) {
        _videoEnabled = false;
      } else {
        _videoEnabled = true;
        _videoSourceType = VideoSourceType.rtsp;
      }
    });

    if (mode != QgcVideoMode.disabled) {
      await _saveVideoSourceType(VideoSourceType.rtsp);
    }
    await _saveVideoEnabled(mode != QgcVideoMode.disabled);

    if (mode == QgcVideoMode.disabled) return;

    final preset = _qgcModeUrls[mode];
    if (preset != null) {
      _applyQgcPresetUrl(preset);
      _maybeWarnGstreamerRequiredForUrl(preset);

      final thermal = _qgcModeThermalUrls[mode];
      if (thermal != null) {
        _thermalRtspController.text = thermal;
        await _saveThermalRtspUrl(thermal);
        if (mounted) setState(() {});
      }

      final telemetry = _qgcModeTelemetry[mode];
      if (telemetry != null) {
        final success = await VideoTelemetryLinkService.connectTelemetryClient(
          telemetry.$1,
          telemetry.$2,
        );
        if (mounted) {
          final l10n = AppLocalizations.of(context)!;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                success ? l10n.udpConnectionSuccess : l10n.udpConnectionFailed,
              ),
              backgroundColor: success ? AgcStatus.success : AgcStatus.danger,
              duration: const Duration(seconds: 2),
            ),
          );
        }
      }
      return;
    }

    final current = _rtspController.text.trim().toLowerCase();
    if (!(current.startsWith('rtsp://') || current.startsWith('rtsps://'))) {
      _applyQgcPresetUrl('rtsp://127.0.0.1:8554/stream');
    }
  }

  /// 保存视频源类型
  Future<void> _saveVideoSourceType(VideoSourceType type) async {
    final value = switch (type) {
      VideoSourceType.rtsp => 'rtsp',
      VideoSourceType.openipc => 'openipc',
      VideoSourceType.uvc => 'uvc',
    };
    await _storageService.setVideoSourceType(value);
  }

  Future<void> _refreshUvcDevices() async {
    if (!UvcInputManager.isSupported) return;
    if (mounted) {
      setState(() => _uvcDevicesLoading = true);
    }
    if (Platform.isAndroid) {
      await VideoManagerProvider.ensureAndroidGstreamerCapability();
    }
    await _uvcManager.refreshDevices();
    UvcDiagnosticReport? diagnostic;
    if (UvcInputManager.isSupported) {
      diagnostic = await UvcDiagnostic.analyze(
        manager: _uvcManager,
        isZh: _isZhLocale,
      );
    }
    if (!mounted) return;
    setState(() {
      _uvcDevicesLoading = false;
      _uvcDiagnostic = diagnostic;
      _selectedUvcDeviceId ??= _storageService.getUvcDeviceId();
      if (_selectedUvcDeviceId == null || _selectedUvcDeviceId!.isEmpty) {
        final preferred =
            UvcDeviceInfo.pickPreferred(_uvcManager.devices.value);
        if (preferred != null) {
          _selectedUvcDeviceId = preferred.id;
        }
      }
    });
  }

  Future<void> _connectUvcVideo({bool autoFromAttach = false}) async {
    if (!UvcInputManager.isSupported) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_isZhLocale
              ? AppText.ui('当前平台不支持 USB 视频采集')
              : 'USB video capture is not supported on this platform'),
          backgroundColor: AgcStatus.danger,
        ),
      );
      return;
    }
    final deviceId = _selectedUvcDeviceId?.trim();
    if (deviceId == null || deviceId.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_isZhLocale
              ? AppText.ui('请先选择 USB 视频设备')
              : 'Select a USB video device first'),
          backgroundColor: AgcStatus.warning,
        ),
      );
      return;
    }

    // 安卓上列表里可能只有内置相机（ahcsrc）。把它交给 UVC 直采会在 native 层闪退，
    // 这里直接拦住并给出可操作的提示。
    final picked = _uvcManager.devices.value
        .where((d) => d.id == deviceId)
        .toList();
    if (Platform.isAndroid && picked.isNotEmpty && picked.first.isBuiltinCamera) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_isZhLocale
              ? AppText.ui('这是设备内置摄像头，不是 USB 采集卡。请插入 HDMI 采集卡后点刷新再连接。')
              : 'That is the built-in camera, not a USB capture card. Plug in the card, refresh, then connect.'),
          backgroundColor: AgcStatus.warning,
          duration: const Duration(seconds: 5),
        ),
      );
      return;
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_isZhLocale
              ? AppText.ui('即将请求 USB 授权：请看屏幕中央是否弹出「允许 AGC 访问 USB 设备」（不在应用权限列表里）。同时请允许相机权限。')
              : 'Watch for a system dialog: allow AGC to access the USB device (not in App permissions). Allow Camera if asked.'),
          duration: Duration(seconds: autoFromAttach ? 6 : 8),
        ),
      );
    }

    final result = await UvcConnectService.instance.connect(
      storage: _storageService,
      deviceId: deviceId,
      isZh: _isZhLocale,
      permissionAttempts: 3,
    );
    if (!result.success) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.errorMessage ??
              (_isZhLocale ? 'USB 视频连接失败' : 'USB video connection failed')),
          backgroundColor: AgcStatus.danger,
          duration: const Duration(seconds: 6),
        ),
      );
      return;
    }

    if (!mounted) return;
    setState(() {
      _videoSourceType = VideoSourceType.uvc;
      _videoBackend = VideoBackendType.gstreamer;
      _videoEnabled = true;
    });

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(_isZhLocale
            ? AppText.ui('USB 视频配置已保存，请返回主界面等待预览；若无画面请先退出其他 USB 摄像头 App 后重连')
            : 'USB video settings saved. Return to the main screen for preview; '
                'close other USB camera apps first if there is no picture.'),
        backgroundColor: AgcStatus.success,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  /// 保存RTSP地址（保存前会校验格式，但不会阻止保存，仅用于提示）
  Future<void> _saveRtspUrl(String url) async {
    await _storageService.setString('video_rtsp_url', url);
    await _disableRtspForceTcpForAggregateV4IfNeeded(url);
    if (_videoEnabled && _videoSourceType == VideoSourceType.rtsp) {
      unawaited(VideoTelemetryLinkService.connectTelemetryForRtsp(url));
    }
  }

  Future<void> _saveThermalRtspUrl(String url) async {
    await _storageService.setString('video_thermal_rtsp_url', url);
  }

  Future<void> _saveRtspTimeout(int seconds) async {
    await _storageService.setVideoRtspTimeout(seconds);
  }

  Future<void> _saveRtspForceTcp(bool force) async {
    if (force &&
        VideoTelemetryLinkService.shouldAutoTelemetryForRtsp(
          _rtspController.text,
        )) {
      await _disableRtspForceTcpForAggregateV4IfNeeded(_rtspController.text);
      return;
    }
    await _storageService.setVideoRtspForceTcp(force);
  }

  Future<void> _disableRtspForceTcpForAggregateV4IfNeeded(String url) async {
    if (!VideoTelemetryLinkService.shouldAutoTelemetryForRtsp(url)) return;
    await _storageService.setVideoRtspForceTcp(false);
    if (mounted && _rtspForceTcp) {
      setState(() => _rtspForceTcp = false);
    }
  }

  Future<void> _saveRtspAutoTelemetryEnabled(bool enabled) async {
    await _storageService.setVideoRtspAutoTelemetryEnabled(enabled);
    if (enabled && _videoEnabled && _videoSourceType == VideoSourceType.rtsp) {
      unawaited(
        VideoTelemetryLinkService.connectTelemetryForRtsp(_rtspController.text),
      );
    }
  }

  Future<void> _saveVideoBackend(VideoBackendType backend) async {
    await _storageService.setVideoBackend(backend.storageValue);
  }

  /// 获取视频流 URL 校验错误（空表示有效）
  String? get _rtspValidationError {
    final url = _rtspController.text.trim();
    if (url.isEmpty) return null;
    return VideoUriValidator.validate(url);
  }

  bool _effectiveBackendSupportsUrl(String url) {
    if (!VideoUriValidator.requiresGstreamerBackend(url)) return true;
    if (Platform.isWindows) {
      return VideoManagerProvider.windowsGstreamerRuntimeAvailable ||
          !VideoManagerProvider.windowsGstreamerRuntimeChecked;
    }
    if (Platform.isAndroid) {
      return VideoManagerProvider.androidGstreamerRuntimeAvailable;
    }
    return true;
  }

  void _maybeWarnGstreamerRequiredForUrl(String url) {
    if (!_effectiveBackendSupportsUrl(url) && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content:
              Text(AppLocalizations.of(context)!.videoUdpRequiresGstreamer),
        ),
      );
    }
  }

  Future<void> _saveThermalPipEnabled(bool v) async {
    await _storageService.setBool('video_thermal_pip_enabled', v);
  }

  void _applyQgcPresetUrl(String url) {
    _rtspController.text = url;
    setState(() {
      _qgcVideoMode = _inferQgcVideoMode(url, _videoEnabled);
    });
    _saveRtspUrl(url);
  }

  static final Map<QgcVideoMode, (String, String)> _qgcModeNames = {
    QgcVideoMode.disabled: (AppText.ui('关闭视频流'), 'Video Stream Disabled'),
    QgcVideoMode.rtsp: (AppText.ui('RTSP 视频流'), 'RTSP Video Stream'),
    QgcVideoMode.aggregateV4Ethernet: (AppText.ui('聚合V4-网口'), 'Aggregate V4 - Ethernet'),
    QgcVideoMode.aggregateV4Wifi: (AppText.ui('聚合V4-WIFI'), 'Aggregate V4 - WiFi'),
    QgcVideoMode.udpH264: (AppText.ui('UDP h.264 视频流'), 'UDP h.264 Video Stream'),
    QgcVideoMode.udpH265: (AppText.ui('UDP h.265 视频流'), 'UDP h.265 Video Stream'),
    QgcVideoMode.tcpMpeg2: (AppText.ui('TCP-MPEG2 视频流'), 'TCP-MPEG2 Video Stream'),
    QgcVideoMode.mpegTs: (AppText.ui('MPEG-TS 视频流'), 'MPEG-TS Video Stream'),
    QgcVideoMode.solo3dr: (AppText.ui('3DR Solo（需重启）'), '3DR Solo (requires restart)'),
    QgcVideoMode.parrotDiscovery: ('Parrot Discovery', 'Parrot Discovery'),
    QgcVideoMode.yuneecMantisG: ('Yuneec Mantis G', 'Yuneec Mantis G'),
    QgcVideoMode.herelinkHotspot: (AppText.ui('Herelink 热点'), 'Herelink Hotspot'),
  };

  static const Map<QgcVideoMode, String> _qgcModeUrls = {
    QgcVideoMode.aggregateV4Ethernet: 'rtsp://192.168.x.x:8554/1',
    QgcVideoMode.aggregateV4Wifi: 'rtsp://192.168.x.x:8554/1',
    QgcVideoMode.udpH264: 'udp://0.0.0.0:5600',
    QgcVideoMode.udpH265: 'udp265://0.0.0.0:5600',
    QgcVideoMode.tcpMpeg2: 'tcp://0.0.0.0:3001',
    QgcVideoMode.mpegTs: 'mpegts://0.0.0.0:5600',
    QgcVideoMode.solo3dr: 'udp://0.0.0.0:5600',
    QgcVideoMode.parrotDiscovery: 'udp://0.0.0.0:8888',
    QgcVideoMode.yuneecMantisG: 'rtsp://192.168.42.1:554/live',
    QgcVideoMode.herelinkHotspot: 'rtsp://192.168.43.1:8554/fpv_stream',
  };

  static const Map<QgcVideoMode, String> _qgcModeThermalUrls = {
    QgcVideoMode.aggregateV4Ethernet: 'rtsp://192.168.x.x:8555/1',
    QgcVideoMode.aggregateV4Wifi: 'rtsp://192.168.x.x:8555/1',
  };

  static const Map<QgcVideoMode, (String, int)> _qgcModeTelemetry = {
    QgcVideoMode.aggregateV4Ethernet: ('192.168.x.x', 8888),
    QgcVideoMode.aggregateV4Wifi: ('192.168.x.x', 8888),
  };

  /// 测试 RTSP 连接（尝试 TCP 连接到 RTSP 服务器）
  Future<void> _testRtspConnection() async {
    final l10n = AppLocalizations.of(context)!;
    final url = _rtspController.text.trim();
    if (url.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.rtspUrlEmptyHint)),
        );
      }
      return;
    }
    final err = VideoUriValidator.validate(url);
    if (err != null) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(err)));
      }
      return;
    }
    if (VideoUriValidator.requiresGstreamerBackend(url)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.videoUdpListenNoTcpTest),
          ),
        );
      }
      return;
    }
    setState(() => _isTestingRtspConnection = true);
    try {
      final uri = Uri.parse(url);
      final host = uri.host;
      final port = uri.port;
      debugPrint('🔍 [RTSP测试] 尝试连接 $host:$port ...');
      final socket =
          await Socket.connect(host, port, timeout: const Duration(seconds: 5));
      await socket.close();
      debugPrint('✅ [RTSP测试] Connection successful $host:$port');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.videoRtspConnectSuccess('$host:$port'))),
        );
      }
    } on SocketException catch (e) {
      debugPrint('❌ [RTSP测试] 连接失败: $e');
      if (mounted) {
        final msg = e.message.contains('timed out')
            ? l10n.videoRtspTimeoutCheckAddress
            : l10n.videoRtspUnableToConnect(e.message);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(msg)));
      }
    } catch (e) {
      debugPrint('❌ [RTSP测试] 异常: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.videoRtspTestFailed('$e'))),
        );
      }
    } finally {
      if (mounted) setState(() => _isTestingRtspConnection = false);
    }
  }

  /// 保存OpenIpc信道
  Future<void> _saveOpenIpcChannel(int channel) async {
    await _storageService.setInt('video_openipc_channel', channel);
  }

  /// 保存OpenIpc频宽
  Future<void> _saveOpenIpcBandwidth(String bandwidth) async {
    await _storageService.setString('video_openipc_bandwidth', bandwidth);
  }

  /// 保存OpenIpc编解码器
  Future<void> _saveOpenIpcCodec(String codec) async {
    await _storageService.setOpenIpcCodec(codec);
  }

  /// 保存OpenIpc MAVLink数据开关状态
  Future<void> _saveOpenIpcMavlinkEnabled(bool enabled) async {
    await _storageService.setOpenIpcMavlinkEnabled(enabled);
  }

  /// 保存视频启用状态
  Future<void> _saveVideoEnabled(bool enabled) async {
    await _storageService.setVideoEnabled(enabled);
  }

  /// Dropdown 仅展示当前平台可用项；避免 value 不在 items 内导致红屏断言。
  VideoBackendType _dropdownSafeVideoBackend() {
    if (Platform.isIOS || Platform.isMacOS) {
      if (_videoBackend == VideoBackendType.auto ||
          _videoBackend == VideoBackendType.iosNative) {
        return _videoBackend;
      }
      return VideoBackendType.iosNative;
    }
    if (Platform.isWindows) {
      if (_videoBackend == VideoBackendType.auto ||
          _videoBackend == VideoBackendType.gstreamer) {
        return _videoBackend;
      }
      return VideoBackendType.gstreamer;
    }
    if (Platform.isAndroid) {
      switch (_videoBackend) {
        case VideoBackendType.auto:
        case VideoBackendType.gstreamer:
          return _videoBackend;
        default:
          return VideoBackendType.gstreamer;
      }
    }
    return _videoBackend;
  }

  /// 嵌入侧栏时字色与顶栏一致（浅色主题即黑色），避免灰/青色看不清。
  ColorScheme get _panelColors {
    final raw = Theme.of(context).colorScheme;
    if (!widget.embedded) return raw;
    TelemetryHudTheme.applyBrightness(Theme.of(context).brightness);
    final ink = TelemetryHudTheme.textPrimary;
    return raw.copyWith(onSurface: ink, onSurfaceVariant: ink);
  }

  Color _choiceFg(ColorScheme glass, bool selected) {
    if (widget.embedded) return glass.onSurface;
    return selected ? AgcStatus.info : glass.onSurfaceVariant;
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme glass = _panelColors;
    final isWide = MediaQuery.of(context).size.width >= 1200;
    final scrollController = ScrollController();
    final content = SingleChildScrollView(
      controller: scrollController,
      padding: const EdgeInsets.all(10),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints:
              BoxConstraints(maxWidth: isWide ? 1320 : double.infinity),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 标题栏
              Row(
                children: [
                  if (widget.onBack != null)
                    IconButton(
                      icon: Icon(Icons.arrow_back, color: glass.onSurface),
                      onPressed: widget.onBack,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                    ),
                  if (widget.onBack != null) const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      AppLocalizations.of(context)!.videoSettings,
                      style: TextStyle(
                        color: glass.onSurface,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  if (!widget.fullscreenMode)
                    IconButton(
                      tooltip: AppText.tr('全屏设置', 'Fullscreen settings'),
                      icon: Icon(Icons.open_in_full,
                          color: glass.onSurface, size: 20),
                      onPressed: _enterFullscreenSettings,
                    ),
                ],
              ),
              const SizedBox(height: 8),

              // 视频启用开关
              _buildFoldSection(
                title: AppLocalizations.of(context)!.enableVideoDisplay,
                trailing: Switch(
                  value: _videoEnabled,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  onChanged: (value) async {
                    final inferred = _inferQgcVideoMode(
                      _rtspController.text,
                      value,
                    );
                    setState(() {
                      _videoEnabled = value;
                      _qgcVideoMode = inferred;
                    });
                    await _saveVideoEnabled(value);

                    if (value && _videoSourceType == VideoSourceType.rtsp) {
                      unawaited(
                          VideoTelemetryLinkService.connectTelemetryForRtsp(
                              _rtspController.text));
                    } else if (value &&
                        _videoSourceType == VideoSourceType.openipc) {
                      debugPrint('💡 [视频设置] 视频开关已开启，视频窗口将自动初始化 OpenIPC 资源');
                    } else if (value &&
                        _videoSourceType == VideoSourceType.uvc) {
                      debugPrint('💡 [视频设置] 视频开关已开启，将使用 USB 视频采集设备');
                    } else if (!value) {
                      try {
                        const openIpcChannel =
                            MethodChannel('com.agc.groundcontrol/openipc');
                        await openIpcChannel
                            .invokeMethod('stopVideo')
                            .timeout(const Duration(seconds: 5));
                        debugPrint('✅ [视频设置] 视频流已停止');
                      } catch (e) {
                        debugPrint('❌ [视频设置] 停止视频流失败: $e');
                      }
                    }
                  },
                  activeColor: AgcStatus.info,
                ),
              ),

              const SizedBox(height: 8),

              // 视频源类型选择（RTSP / OpenIpc / USB 视频）
              _buildFoldSection(
                title: AppLocalizations.of(context)!.videoSourceType,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: () {
                              setState(() {
                                _videoSourceType = VideoSourceType.rtsp;
                              });
                              _saveVideoSourceType(VideoSourceType.rtsp);
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  vertical: 8, horizontal: 8),
                              decoration: BoxDecoration(
                                color: _videoSourceType == VideoSourceType.rtsp
                                    ? AgcStatus.info.withValues(alpha: 0.3)
                                    : _chipIdleFill(glass),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color:
                                      _videoSourceType == VideoSourceType.rtsp
                                          ? AgcStatus.info
                                          : glass.outlineVariant
                                              .withValues(alpha: 0.3),
                                  width:
                                      _videoSourceType == VideoSourceType.rtsp
                                          ? 2
                                          : 1,
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.videocam,
                                    color: _choiceFg(
                                      glass,
                                      _videoSourceType == VideoSourceType.rtsp,
                                    ),
                                    size: 18,
                                  ),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        AppLocalizations.of(context)!
                                            .rtspStream,
                                        style: TextStyle(
                                          color: _choiceFg(
                                            glass,
                                            _videoSourceType ==
                                                VideoSourceType.rtsp,
                                          ),
                                          fontSize: 13,
                                          fontWeight: _videoSourceType ==
                                                  VideoSourceType.rtsp
                                              ? FontWeight.bold
                                              : FontWeight.normal,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        if (_supportsOpenIpc) ...[
                          const SizedBox(width: 8),
                          Expanded(
                            child: GestureDetector(
                              onTap: () {
                                setState(() {
                                  _videoSourceType = VideoSourceType.openipc;
                                });
                                _saveVideoSourceType(VideoSourceType.openipc);
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    vertical: 8, horizontal: 8),
                                decoration: BoxDecoration(
                                  color: _videoSourceType ==
                                          VideoSourceType.openipc
                                      ? AgcStatus.info.withValues(alpha: 0.3)
                                      : _chipIdleFill(glass),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: _videoSourceType ==
                                            VideoSourceType.openipc
                                        ? AgcStatus.info
                                        : glass.outlineVariant
                                            .withValues(alpha: 0.3),
                                    width: _videoSourceType ==
                                            VideoSourceType.openipc
                                        ? 2
                                        : 1,
                                  ),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.settings_input_antenna,
                                      color: _choiceFg(
                                        glass,
                                        _videoSourceType ==
                                            VideoSourceType.openipc,
                                      ),
                                      size: 18,
                                    ),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          AppLocalizations.of(context)!
                                              .openIpcVideoSource,
                                          style: TextStyle(
                                            color: _choiceFg(
                                              glass,
                                              _videoSourceType ==
                                                  VideoSourceType.openipc,
                                            ),
                                            fontSize: 13,
                                            fontWeight: _videoSourceType ==
                                                    VideoSourceType.openipc
                                                ? FontWeight.bold
                                                : FontWeight.normal,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                        if (UvcInputManager.isSupported) ...[
                          const SizedBox(width: 8),
                          Expanded(
                            child: GestureDetector(
                              onTap: () {
                                setState(() {
                                  _videoSourceType = VideoSourceType.uvc;
                                });
                                _saveVideoSourceType(VideoSourceType.uvc);
                                unawaited(_refreshUvcDevices());
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    vertical: 8, horizontal: 6),
                                decoration: BoxDecoration(
                                  color: _videoSourceType == VideoSourceType.uvc
                                      ? AgcStatus.info.withValues(alpha: 0.3)
                                      : _chipIdleFill(glass),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color:
                                        _videoSourceType == VideoSourceType.uvc
                                            ? AgcStatus.info
                                            : glass.outlineVariant
                                                .withValues(alpha: 0.3),
                                    width:
                                        _videoSourceType == VideoSourceType.uvc
                                            ? 2
                                            : 1,
                                  ),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.usb,
                                      color: _choiceFg(
                                        glass,
                                        _videoSourceType == VideoSourceType.uvc,
                                      ),
                                      size: 18,
                                    ),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          _isZhLocale ? 'USB视频' : 'USB Video',
                                          style: TextStyle(
                                            color: _choiceFg(
                                              glass,
                                              _videoSourceType ==
                                                  VideoSourceType.uvc,
                                            ),
                                            fontSize: AgcType.bodySmall,
                                            fontWeight: _videoSourceType ==
                                                    VideoSourceType.uvc
                                                ? FontWeight.bold
                                                : FontWeight.normal,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 8),

              // RTSP推流设置（仅在选择RTSP时显示）
              if (_videoSourceType == VideoSourceType.rtsp)
                _buildFoldSection(
                  title: AppLocalizations.of(context)!.rtspStream,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        AppLocalizations.of(context)!.rtspUsageHint,
                        style: TextStyle(
                          color: glass.onSurfaceVariant,
                          fontSize: 11,
                        ),
                      ),
                      const SizedBox(height: 6),
                      DropdownButtonFormField<QgcVideoMode>(
                        value: _qgcVideoMode,
                        decoration: InputDecoration(
                          labelText: AppLocalizations.of(context)!.mode,
                          isDense: true,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        items: QgcVideoMode.values
                            .map(
                              (mode) => DropdownMenuItem<QgcVideoMode>(
                                value: mode,
                                child: Text(
                                  _qgcModeLabel(mode),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (mode) async {
                          if (mode == null) return;
                          await _applyQgcVideoMode(mode);
                        },
                      ),
                      const SizedBox(height: 6),
                      if (_rtspController.text.trim().isEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8.0),
                          child: Text(
                            AppLocalizations.of(context)!.rtspUrlEmptyHint,
                            style: TextStyle(
                              color: Colors.orange.shade400,
                              fontSize: AgcType.bodySmall,
                            ),
                          ),
                        )
                      else if (_rtspValidationError != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8.0),
                          child: Text(
                            _rtspValidationError!,
                            style: TextStyle(
                              color: Colors.orange.shade400,
                              fontSize: AgcType.bodySmall,
                            ),
                          ),
                        ),
                      if (isWide)
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _rtspController,
                                style: TextStyle(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurface),
                                decoration: InputDecoration(
                                  hintText: AppLocalizations.of(context)!
                                      .enterRtspStreamUrl,
                                  hintStyle: TextStyle(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(6),
                                    borderSide: BorderSide(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .outlineVariant
                                            .withValues(alpha: 0.3)),
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(6),
                                    borderSide: BorderSide(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .outlineVariant
                                            .withValues(alpha: 0.3)),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(6),
                                    borderSide: const BorderSide(
                                        color: AgcStatus.info, width: 2),
                                  ),
                                  filled: true,
                                  fillColor: _chipIdleFill(glass),
                                  contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 8),
                                ),
                                onChanged: (value) {
                                  setState(() {
                                    _qgcVideoMode = _inferQgcVideoMode(
                                        value, _videoEnabled);
                                  });
                                  _saveRtspUrl(value);
                                },
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: TextField(
                                controller: _thermalRtspController,
                                style: TextStyle(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurface),
                                decoration: InputDecoration(
                                  hintText: AppLocalizations.of(context)!
                                      .videoThermalRtspUrlHint,
                                  hintStyle: TextStyle(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(6),
                                    borderSide: BorderSide(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .outlineVariant
                                            .withValues(alpha: 0.3)),
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(6),
                                    borderSide: BorderSide(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .outlineVariant
                                            .withValues(alpha: 0.3)),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(6),
                                    borderSide: const BorderSide(
                                        color: AgcStatus.warning, width: 2),
                                  ),
                                  filled: true,
                                  fillColor: _chipIdleFill(glass),
                                  contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 8),
                                ),
                                onChanged: _saveThermalRtspUrl,
                              ),
                            ),
                          ],
                        )
                      else ...[
                        TextField(
                          controller: _rtspController,
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.onSurface),
                          decoration: InputDecoration(
                            hintText: AppLocalizations.of(context)!
                                .enterRtspStreamUrl,
                            hintStyle: TextStyle(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(6),
                              borderSide: BorderSide(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .outlineVariant
                                      .withValues(alpha: 0.3)),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(6),
                              borderSide: BorderSide(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .outlineVariant
                                      .withValues(alpha: 0.3)),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(6),
                              borderSide: const BorderSide(
                                  color: AgcStatus.info, width: 2),
                            ),
                            filled: true,
                            fillColor: _chipIdleFill(glass),
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 8),
                          ),
                          onChanged: (value) {
                            setState(() {
                              _qgcVideoMode =
                                  _inferQgcVideoMode(value, _videoEnabled);
                            });
                            _saveRtspUrl(value);
                          },
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _thermalRtspController,
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.onSurface),
                          decoration: InputDecoration(
                            hintText: AppLocalizations.of(context)!
                                .videoThermalRtspUrlHint,
                            hintStyle: TextStyle(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(6),
                              borderSide: BorderSide(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .outlineVariant
                                      .withValues(alpha: 0.3)),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(6),
                              borderSide: BorderSide(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .outlineVariant
                                      .withValues(alpha: 0.3)),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(6),
                              borderSide: const BorderSide(
                                  color: AgcStatus.warning, width: 2),
                            ),
                            filled: true,
                            fillColor: _chipIdleFill(glass),
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 8),
                          ),
                          onChanged: _saveThermalRtspUrl,
                        ),
                      ],
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              AppLocalizations.of(context)!
                                  .videoThermalPipEnable,
                              style: TextStyle(
                                  color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
                            ),
                          ),
                          Switch(
                            value: _thermalPipEnabled,
                            onChanged: (v) async {
                              setState(() => _thermalPipEnabled = v);
                              await _saveThermalPipEnabled(v);
                            },
                            activeColor: glass.onSurface,
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              AppLocalizations.of(context)!
                                  .videoRtspAutoTelemetry,
                              style: TextStyle(
                                  color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
                            ),
                          ),
                          Switch(
                            value: _rtspAutoTelemetryEnabled,
                            onChanged: (v) async {
                              setState(() => _rtspAutoTelemetryEnabled = v);
                              await _saveRtspAutoTelemetryEnabled(v);
                            },
                            activeThumbColor: glass.onSurface,
                          ),
                        ],
                      ),
                      Padding(
                        padding: const EdgeInsets.only(right: 56),
                        child: Text(
                          AppLocalizations.of(context)!
                              .videoRtspAutoTelemetryOffHint,
                          style: TextStyle(
                            color:
                                glass.onSurfaceVariant.withValues(alpha: 0.72),
                            fontSize: 11,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Text(
                            AppLocalizations.of(context)!.rtspTimeoutSeconds,
                            style: TextStyle(
                                color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
                          ),
                          const SizedBox(width: 12),
                          DropdownButton<int>(
                            value: _rtspTimeoutOptions.contains(_rtspTimeout)
                                ? _rtspTimeout
                                : 8,
                            items: _rtspTimeoutOptions
                                .map((s) => DropdownMenuItem(
                                    value: s, child: Text('${s}s')))
                                .toList(),
                            onChanged: (v) {
                              if (v != null) {
                                setState(() => _rtspTimeout = v);
                                _saveRtspTimeout(v);
                              }
                            },
                            style:
                                TextStyle(color: glass.onSurface, fontSize: 13),
                            dropdownColor:
                                AppTheme.dropdownMenuBackground(context),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      // 视频后端选择（高级选项）
                      if (Platform.isAndroid ||
                          Platform.isWindows ||
                          Platform.isIOS ||
                          Platform.isMacOS) ...[
                        Row(
                          children: [
                            Text(
                              AppLocalizations.of(context)!.videoBackendLabel,
                              style: TextStyle(
                                  color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
                            ),
                            const SizedBox(width: 12),
                            DropdownButton<VideoBackendType>(
                              value: _dropdownSafeVideoBackend(),
                              items: [
                                DropdownMenuItem(
                                  value: VideoBackendType.auto,
                                  child: Text(AppLocalizations.of(context)!
                                      .videoBackendAutoRecommended),
                                ),
                                if (!Platform.isWindows &&
                                    !Platform.isAndroid &&
                                    !Platform.isIOS &&
                                    !Platform.isMacOS)
                                  DropdownMenuItem(
                                    value: VideoBackendType.vlc,
                                    child: Text(AppLocalizations.of(context)!
                                        .videoBackendVlcCompatible),
                                  ),
                                if (Platform.isAndroid || Platform.isWindows)
                                  DropdownMenuItem(
                                    value: VideoBackendType.gstreamer,
                                    child: Text(AppLocalizations.of(context)!
                                        .videoBackendGstreamerNative),
                                  ),
                                if (Platform.isIOS || Platform.isMacOS)
                                  const DropdownMenuItem(
                                    value: VideoBackendType.iosNative,
                                    child: Text('Apple Native (AVFoundation)'),
                                  ),
                              ],
                              onChanged: (v) {
                                if (v != null) {
                                  setState(() => _videoBackend = v);
                                  _saveVideoBackend(v);
                                }
                              },
                              style: TextStyle(
                                  color: glass.onSurface, fontSize: 13),
                              dropdownColor:
                                  AppTheme.dropdownMenuBackground(context),
                            ),
                          ],
                        ),
                        if (Platform.isAndroid)
                          Builder(builder: (context) {
                            final effective = VideoManagerProvider()
                                .getEffectiveBackendType();
                            final gstReady = VideoManagerProvider
                                .androidGstreamerRuntimeAvailable;
                            final gstCompiled = VideoManagerProvider
                                .androidGstreamerCompiledInApk;
                            final gstErr = VideoManagerProvider
                                .androidGstreamerRuntimeError;
                            final configured = _videoBackend;
                            final mismatch =
                                configured == VideoBackendType.gstreamer &&
                                    effective != VideoBackendType.gstreamer;
                            final isZh = AppLocalizations.of(context)!
                                .localeName
                                .toLowerCase()
                                .startsWith('zh');
                            String statusLine;
                            if (!gstCompiled) {
                              statusLine = isZh
                                  ? '${AppText.ui('实际后端: ')}${effective.storageValue}${AppText.ui(' · GStreamer: 本 APK 为桩构建（未编入）')}'
                                  : 'Effective: ${effective.storageValue} · GStreamer: stub APK (not compiled in)';
                            } else if (gstReady) {
                              statusLine = isZh
                                  ? '${AppText.ui('实际后端: ')}${effective.storageValue}${AppText.ui(' · GStreamer: 可用')}'
                                  : 'Effective: ${effective.storageValue} · GStreamer: available';
                            } else {
                              statusLine = isZh
                                  ? '${AppText.ui('实际后端: ')}${effective.storageValue}${AppText.ui(' · GStreamer: 已编入但初始化失败')}'
                                  : 'Effective: ${effective.storageValue} · GStreamer: compiled but init failed';
                            }
                            return Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                statusLine +
                                    (mismatch
                                        ? (isZh
                                            ? (gstCompiled
                                                ? AppText.ui('（已编入，请查看 logcat RtspGstreamerAndroid）')
                                                : AppText.ui('（请安装含 GStreamer 的 release APK，约 220MB+）'))
                                            : (gstCompiled
                                                ? ' (see logcat RtspGstreamerAndroid)'
                                                : ' (install GStreamer release APK ~220MB+)'))
                                        : '') +
                                    (gstErr != null && gstErr.isNotEmpty
                                        ? '\n$gstErr'
                                        : ''),
                                style: TextStyle(
                                  color: mismatch
                                      ? Colors.orange.shade700
                                      : glass.onSurfaceVariant,
                                  fontSize: 11,
                                ),
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                              ),
                            );
                          }),
                        // 与 QGC 对比：QGC 使用 GStreamer 低延迟管线，延迟几乎不可见；VLC 通常有 2–3s 延迟
                        if (_videoBackend == VideoBackendType.vlc)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              AppLocalizations.of(context)!
                                  .videoBackendVlcLatencyHint,
                              style: TextStyle(
                                  color: Colors.orange.shade700, fontSize: 11),
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        if (Platform.isAndroid &&
                            !VideoManagerProvider
                                .androidGstreamerCompiledInApk &&
                            (_videoBackend == VideoBackendType.gstreamer ||
                                _videoBackend == VideoBackendType.auto))
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              AppLocalizations.of(context)!
                                      .localeName
                                      .toLowerCase()
                                      .startsWith('zh')
                                  ? '当前 APK 未编入 GStreamer，RTSP 无法按 QGC 方式播放。请在 android/local.properties 设置 gstreamer.android.root 后重新打 APK（见 docs/AGC_视频_QGC完全对齐_实施计划.md）。'
                                  : 'This APK has no GStreamer runtime; RTSP cannot play the QGC way. Set gstreamer.android.root in local.properties and rebuild the APK.',
                              style: TextStyle(
                                  color: Colors.orange.shade700, fontSize: 11),
                              maxLines: 4,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        const SizedBox(height: 6),
                      ],
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              AppLocalizations.of(context)!
                                  .videoForceRtspOverTcpHint,
                              style: TextStyle(
                                  color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
                            ),
                          ),
                          Switch(
                            value: _rtspForceTcp,
                            onChanged: (v) {
                              setState(() => _rtspForceTcp = v);
                              _saveRtspForceTcp(v);
                            },
                            activeColor: glass.onSurface,
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: _isTestingRtspConnection
                              ? null
                              : _testRtspConnection,
                          icon: _isTestingRtspConnection
                              ? SizedBox(
                                  width: 16,
                                  height: 16,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2),
                                )
                              : Icon(Icons.link,
                                  size: 18, color: glass.onSurface),
                          label: Text(
                              AppLocalizations.of(context)!.testConnection),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: glass.onSurface,
                            side: BorderSide(color: glass.outlineVariant),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

              const SizedBox(height: 8),

              // OpenIpc设置（仅在选择OpenIpc时显示，且平台支持 WFB-NG）
              if (_supportsOpenIpc &&
                  _videoSourceType == VideoSourceType.openipc)
                _buildFoldSection(
                  title: AppLocalizations.of(context)!.openIpcSettings,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 信道选择
                      Text(
                        AppLocalizations.of(context)!.channelSelection,
                        style: TextStyle(
                            color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
                      ),
                      const SizedBox(height: 4),
                      DropdownButtonFormField<int>(
                        value: _selectedChannel,
                        decoration: InputDecoration(
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(6),
                            borderSide: BorderSide(
                                color: glass.outlineVariant
                                    .withValues(alpha: 0.3)),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(6),
                            borderSide: BorderSide(
                                color: glass.outlineVariant
                                    .withValues(alpha: 0.3)),
                          ),
                          filled: true,
                          // 黑色UI下下拉框本体背景不要透明
                          fillColor:
                              Theme.of(context).brightness == Brightness.dark
                                  ? AppTheme.darkDropdownFieldBackground
                                  : _chipIdleFill(glass),
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 8),
                        ),
                        // 下拉菜单弹出层背景：暗色模式下必须不透明
                        dropdownColor: AppTheme.dropdownMenuBackground(context),
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.onSurface),
                        items: _channels.map((channel) {
                          return DropdownMenuItem<int>(
                            value: channel,
                            child: Text(
                                '${AppLocalizations.of(context)!.channel} $channel'),
                          );
                        }).toList(),
                        onChanged: (value) {
                          if (value != null) {
                            setState(() {
                              _selectedChannel = value;
                            });
                            _saveOpenIpcChannel(value);
                          }
                        },
                      ),

                      const SizedBox(height: 6),

                      // 编解码器选择（H264/H265）
                      Text(
                        AppLocalizations.of(context)!.codec,
                        style: TextStyle(
                            color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: GestureDetector(
                              onTap: () {
                                setState(() {
                                  _selectedCodec = 'h265';
                                });
                                _saveOpenIpcCodec('h265');
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    vertical: 8, horizontal: 8),
                                decoration: BoxDecoration(
                                  color: _selectedCodec == 'h265'
                                      ? AgcStatus.info.withValues(alpha: 0.3)
                                      : _chipIdleFill(glass),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: _selectedCodec == 'h265'
                                        ? AgcStatus.info
                                        : glass.outlineVariant
                                            .withValues(alpha: 0.3),
                                    width: _selectedCodec == 'h265' ? 2 : 1,
                                  ),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Radio<String>(
                                      value: 'h265',
                                      groupValue: _selectedCodec,
                                      onChanged: (value) {
                                        if (value != null) {
                                          setState(() {
                                            _selectedCodec = value;
                                          });
                                          _saveOpenIpcCodec(value);
                                        }
                                      },
                                      activeColor: AgcStatus.info,
                                    ),
                                    Text(
                                      'H265',
                                      style: TextStyle(
                                        color: _choiceFg(
                                          glass,
                                          _selectedCodec == 'h265',
                                        ),
                                        fontSize: 14,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: GestureDetector(
                              onTap: () {
                                setState(() {
                                  _selectedCodec = 'h264';
                                });
                                _saveOpenIpcCodec('h264');
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    vertical: 8, horizontal: 8),
                                decoration: BoxDecoration(
                                  color: _selectedCodec == 'h264'
                                      ? AgcStatus.info.withValues(alpha: 0.3)
                                      : _chipIdleFill(glass),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: _selectedCodec == 'h264'
                                        ? AgcStatus.info
                                        : glass.outlineVariant
                                            .withValues(alpha: 0.3),
                                    width: _selectedCodec == 'h264' ? 2 : 1,
                                  ),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Radio<String>(
                                      value: 'h264',
                                      groupValue: _selectedCodec,
                                      onChanged: (value) {
                                        if (value != null) {
                                          setState(() {
                                            _selectedCodec = value;
                                          });
                                          _saveOpenIpcCodec(value);
                                        }
                                      },
                                      activeColor: AgcStatus.info,
                                    ),
                                    Text(
                                      'H264',
                                      style: TextStyle(
                                        color: _choiceFg(
                                          glass,
                                          _selectedCodec == 'h264',
                                        ),
                                        fontSize: 14,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 6),

                      // MAVLink数据开关
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  AppLocalizations.of(context)!.mavlinkData,
                                  style: TextStyle(
                                    color: glass.onSurface,
                                    fontSize: AgcType.bodySmall,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  AppLocalizations.of(context)!
                                      .autoReceiveMavlinkData,
                                  style: TextStyle(
                                    color: glass.onSurfaceVariant,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Switch(
                            value: _openIpcMavlinkEnabled,
                            onChanged: (value) {
                              setState(() {
                                _openIpcMavlinkEnabled = value;
                              });
                              _saveOpenIpcMavlinkEnabled(value);
                            },
                            activeColor: AgcStatus.info,
                          ),
                        ],
                      ),

                      const SizedBox(height: 6),

                      // 频宽设置
                      Text(
                        AppLocalizations.of(context)!.bandwidthSettings,
                        style: TextStyle(
                            color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
                      ),
                      const SizedBox(height: 6),
                      DropdownButtonFormField<String>(
                        value: _selectedBandwidth,
                        decoration: InputDecoration(
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(6),
                            borderSide: BorderSide(
                                color: glass.outlineVariant
                                    .withValues(alpha: 0.3)),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(6),
                            borderSide: BorderSide(
                                color: glass.outlineVariant
                                    .withValues(alpha: 0.3)),
                          ),
                          filled: true,
                          // 黑色UI下下拉框本体背景不要透明
                          fillColor:
                              Theme.of(context).brightness == Brightness.dark
                                  ? AppTheme.darkDropdownFieldBackground
                                  : _chipIdleFill(glass),
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 8),
                        ),
                        // 下拉菜单弹出层背景：暗色模式下必须不透明
                        dropdownColor: AppTheme.dropdownMenuBackground(context),
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.onSurface),
                        items: [
                          DropdownMenuItem<String>(
                            value: '20Mhz',
                            child: const Text('20 MHz'),
                          ),
                          DropdownMenuItem<String>(
                            value: '40Mhz',
                            child: const Text('40 MHz'),
                          ),
                        ],
                        onChanged: (value) {
                          if (value != null) {
                            setState(() {
                              _selectedBandwidth = value;
                            });
                            _saveOpenIpcBandwidth(value);
                          }
                        },
                      ),

                      const SizedBox(height: 6),

                      // 重新初始化 USB 网卡按钮
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: () async {
                            // 调用重新初始化
                            await _restartWfbNgLink();
                          },
                          icon: const Icon(Icons.refresh, size: 18),
                          label: Text(AppLocalizations.of(context)!
                              .reinitializeUsbNetworkCard),
                          style: ElevatedButton.styleFrom(
                            backgroundColor:
                                AgcStatus.warning.withValues(alpha: 0.8),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                        ),
                      ),

                      const SizedBox(height: 10),

                      // 链路体检：丢包/FEC/收包速率（读 WfbNgLink 接收统计）
                      const WfbLinkStatsCard(),
                    ],
                  ),
                ),

              const SizedBox(height: 8),

              if (_videoSourceType == VideoSourceType.uvc &&
                  UvcInputManager.isSupported)
                _buildFoldSection(
                  title: _isZhLocale ? 'USB 视频采集' : 'USB Video Capture',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 只有还没选中设备时才提示；选中后不再显示（避免与下拉框内容自相矛盾）。
                      if (_selectedUvcDeviceId == null &&
                          _uvcDiagnostic != null &&
                          _uvcDiagnostic!.symptom != UvcSymptom.readyToConnect) ...[
                        const SizedBox(height: 6),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: _uvcDiagnostic!.symptom ==
                                    UvcSymptom.readyToConnect
                                ? AgcStatus.success.withValues(alpha: 0.12)
                                : AgcStatus.warning.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: _uvcDiagnostic!.symptom ==
                                      UvcSymptom.readyToConnect
                                  ? AgcStatus.success.withValues(alpha: 0.35)
                                  : AgcStatus.warning.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Text(
                            _uvcDiagnostic!.hint(isZh: _isZhLocale),
                            style: TextStyle(
                              color: glass.onSurfaceVariant,
                              fontSize: 11,
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: _uvcDevicesLoading
                                ? const LinearProgressIndicator(minHeight: 2)
                                : DropdownButtonFormField<String>(
                                    value: _uvcManager.devices.value.any(
                                            (d) => d.id == _selectedUvcDeviceId)
                                        ? _selectedUvcDeviceId
                                        : null,
                                    decoration: InputDecoration(
                                      // 不再用 label：浮动标签会顶到上方诊断框上，且多一行字。
                                      isDense: true,
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                              horizontal: 10, vertical: 12),
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                    ),
                                    hint: Text(_isZhLocale
                                        ? AppText.ui('未检测到')
                                        : 'None'),
                                    items: _uvcManager.devices.value
                                        .map(
                                          (d) => DropdownMenuItem<String>(
                                            value: d.id,
                                            child: Text(
                                              d.name,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        )
                                        .toList(),
                                    onChanged: (value) {
                                      if (value == null) return;
                                      setState(
                                          () => _selectedUvcDeviceId = value);
                                    },
                                  ),
                          ),
                          const SizedBox(width: 8),
                          IconButton(
                            tooltip: _isZhLocale ? AppText.tr('刷新设备', 'Refresh devices') : 'Refresh devices',
                            onPressed: _uvcDevicesLoading
                                ? null
                                : () => unawaited(_refreshUvcDevices()),
                            icon: const Icon(Icons.refresh),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: _uvcDevicesLoading
                              ? null
                              : () => unawaited(_connectUvcVideo()),
                          icon: const Icon(Icons.play_arrow, size: 18),
                          label: Text(
                              _isZhLocale ? '连接' : 'Connect'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AgcStatus.info,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

              const SizedBox(height: 8),

              // 视频录制控制区域
              _buildFoldSection(
                title: AppLocalizations.of(context)!.videoRecording,
                trailing: Switch(
                  value: _isRecording,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  onChanged: (value) async {
                    if (value) {
                      // 开始录制
                      try {
                        final success =
                            await _recordingService.startRecording();
                        if (!mounted || !context.mounted) return;
                        if (!success) {
                          final backendReason =
                              _recordingService.lastFailureReason;
                          // 检查视频是否启用
                          final isVideoEnabled =
                              _storageService.isVideoEnabled();
                          final videoSourceType = _videoSourceType;

                          String errorMessage = AppLocalizations.of(context)!
                              .recordingStartFailedGeneral;
                          if (!isVideoEnabled) {
                            errorMessage = AppLocalizations.of(context)!
                                .recordingStartFailedVideoNotEnabled;
                          } else if (videoSourceType !=
                              VideoSourceType.openipc) {
                            errorMessage = AppLocalizations.of(context)!
                                .recordingStartFailedVideoSourceNotSupported;
                          } else {
                            errorMessage = AppLocalizations.of(context)!
                                .recordingStartFailedVideoNotConnected;
                          }
                          if (backendReason != null &&
                              backendReason.isNotEmpty) {
                            errorMessage = '$errorMessage\n$backendReason';
                          }

                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(errorMessage),
                              backgroundColor: AgcStatus.danger,
                              duration: const Duration(seconds: 3),
                            ),
                          );
                        }
                      } catch (e) {
                        if (mounted && context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(AppLocalizations.of(context)!
                                  .recordingStartFailed(e.toString())),
                              backgroundColor: AgcStatus.danger,
                              duration: const Duration(seconds: 3),
                            ),
                          );
                        }
                      }
                    } else {
                      // 停止录制
                      final savedPath = await _recordingService.stopRecording();
                      if (!mounted || !context.mounted) return;
                      if (savedPath != null) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(AppLocalizations.of(context)!
                                .recordingStoppedFileSaved(savedPath)),
                            backgroundColor: AgcStatus.success,
                            duration: const Duration(seconds: 4),
                          ),
                        );
                      }
                    }
                  },
                  activeColor: AgcStatus.info,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_isRecording) ...[
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AgcStatus.danger.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: AgcStatus.danger.withValues(alpha: 0.3),
                            width: 1,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: const BoxDecoration(
                                    color: AgcStatus.danger,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  AppLocalizations.of(context)!
                                      .recordingInProgress,
                                  style: const TextStyle(
                                    color: AgcStatus.danger,
                                    fontSize: AgcType.bodySmall,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  '${AppLocalizations.of(context)!.duration}: ${_recordingService.formatDuration(_recordingDuration)}',
                                  style: TextStyle(
                                    color: glass.onSurfaceVariant,
                                    fontSize: AgcType.bodySmall,
                                  ),
                                ),
                                Text(
                                  '${AppLocalizations.of(context)!.size}: ${_recordingService.formatFileSize(_recordingFileSize)}',
                                  style: TextStyle(
                                    color: glass.onSurfaceVariant,
                                    fontSize: AgcType.bodySmall,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                    Text(
                      _isZhLocale ? '保存到' : 'Save to',
                      style: TextStyle(
                        color: glass.onSurfaceVariant,
                        fontSize: 11,
                      ),
                    ),
                    const SizedBox(height: 2),
                    if (_saveDirectoryPath != null)
                      Text(
                        _saveDirectoryPath!,
                        style: TextStyle(
                          color: glass.onSurfaceVariant,
                          fontSize: 11,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      )
                    else
                      Text(
                        AppLocalizations.of(context)!.loading,
                        style: TextStyle(
                          color: glass.onSurfaceVariant,
                          fontSize: 11,
                        ),
                      ),
                    if (_saveDirectoryPath != null) ...[
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed:
                                  _isRecording ? null : _pickSaveDirectory,
                              icon: const Icon(Icons.folder_outlined, size: 16),
                              label: Text(_isZhLocale ? AppText.tr('选择路径', 'Select path') : 'Choose Path'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: glass.onSurfaceVariant,
                                side: BorderSide(
                                    color: glass.outlineVariant
                                        .withValues(alpha: 0.3)),
                                padding:
                                    const EdgeInsets.symmetric(vertical: 6),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _openSaveDirectory,
                              icon: const Icon(Icons.folder_open, size: 16),
                              label: Text(
                                  AppLocalizations.of(context)!.openFolder),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: glass.onSurfaceVariant,
                                side: BorderSide(
                                    color: glass.outlineVariant
                                        .withValues(alpha: 0.3)),
                                padding:
                                    const EdgeInsets.symmetric(vertical: 6),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (widget.fullscreenMode) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Scrollbar(
              controller: scrollController,
              thumbVisibility: true,
              child: FrostedGlassContainer(
                borderRadius: BorderRadius.circular(AgcRadius.md),
                showBorder: true,
                borderColor: FrostedGlassTheme.of(context)
                    .panelBorder
                    .withValues(alpha: 0.8),
                backgroundColor: FrostedGlassTheme.of(context).buttonBackground,
                child: content,
              ),
            ),
          ),
        ),
      );
    }

    // HUD 侧栏外层已有 FrostedGlassContainer；再套 94% 实色面板会把磨砂盖死。
    if (widget.embedded) {
      return Material(
        color: Colors.transparent,
        child: Scrollbar(
          controller: scrollController,
          thumbVisibility: isWide,
          child: content,
        ),
      );
    }

    return Scrollbar(
      controller: scrollController,
      thumbVisibility: isWide,
      child: FrostedGlassContainer(
        borderRadius: BorderRadius.circular(AgcRadius.md),
        showBorder: true,
        borderColor:
            FrostedGlassTheme.of(context).panelBorder.withValues(alpha: 0.8),
        backgroundColor: FrostedGlassTheme.of(context).buttonBackground,
        child: content,
      ),
    );
  }

  void _enterFullscreenSettings() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => VideoSettingsScreen(
          fullscreenMode: true,
          onBack: () => Navigator.of(context).pop(),
        ),
      ),
    );
  }

  Color _chipIdleFill(ColorScheme scheme) {
    if (!widget.embedded) return scheme.surfaceContainerHighest;
    final frost = FrostedGlassTheme.of(context);
    if (frost.lowPerformanceMode) return scheme.surfaceContainerHighest;
    return frost.controlBackground;
  }

  Widget _buildFoldSection({
    required String title,
    Widget? trailing,
    Widget? child,
  }) {
    final ColorScheme glass = _panelColors;
    final frost = FrostedGlassTheme.of(context);
    final titleRow = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              color: glass.onSurface,
              fontSize: AgcType.bodySmall,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        if (trailing != null) trailing,
      ],
    );
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        titleRow,
        if (child != null) ...[
          const SizedBox(height: 6),
          child,
        ],
      ],
    );

    // 侧栏外层已有与顶栏相同的毛玻璃；条目再套 BackdropFilter 会叠层发灰、和顶栏对不上。
    if (widget.embedded) {
      TelemetryHudTheme.applyBrightness(Theme.of(context).brightness);
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(AgcRadius.sm),
          border: Border.all(
            color: TelemetryHudTheme.chipBorder.withValues(alpha: 0.8),
          ),
        ),
        child: body,
      );
    }

    final sectionFill = frost.lowPerformanceMode
        ? glass.surface.withValues(alpha: 0.28)
        : frost.controlBackground;
    return FrostedGlassContainer(
      borderRadius: BorderRadius.circular(AgcRadius.sm),
      backgroundColor: sectionFill,
      showBorder: true,
      borderColor: glass.outlineVariant.withValues(alpha: 0.35),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: body,
    );
  }

  /// 重新初始化 WfbNgLink（通过视频窗口组件）
  Future<void> _restartWfbNgLink() async {
    try {
      // 导入 MethodChannel
      const openIpcChannel = MethodChannel('com.agc.groundcontrol/openipc');

      // 调用 Android 端重新初始化（加超时，避免 WfbNgLink 初始化异常时 UI 长时间无响应）
      final success = await openIpcChannel
          .invokeMethod<bool>('restartWfbNgLink')
          .timeout(const Duration(seconds: 10));

      if (success == true) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content:
                  Text(AppLocalizations.of(context)!.videoUsbNicReinitSuccess),
              backgroundColor: AgcStatus.success,
              duration: Duration(seconds: 2),
            ),
          );
        }

        // 关键：如果视频开关开启，等待一小段时间后触发视频重新启动
        // 等待时间：1.5秒（让 WfbNgLink 完全启动，但比定时器检查间隔2秒稍快）
        // 注意：视频窗口组件有定时器（每2秒检查一次）会自动检测到状态变化并启动视频
        // 这里等待后触发，可以更快地响应，但即使不触发，定时器也会在2秒内检测到
        if (_videoEnabled && _videoSourceType == VideoSourceType.openipc) {
          await Future.delayed(const Duration(milliseconds: 1500));
          // 通过临时切换视频开关状态来触发视频窗口组件重新检查并启动视频
          // 这样可以确保视频窗口组件的定时器立即检测到状态变化
          // 注意：这种方式会触发两次状态变化（关闭→开启），但视频窗口组件会处理重复启动的情况
          try {
            // 临时关闭视频开关
            await _storageService.setVideoEnabled(false);
            await Future.delayed(const Duration(milliseconds: 100));
            // 重新开启视频开关
            await _storageService.setVideoEnabled(true);
            debugPrint('📹 [视频设置] 重置网卡后已触发视频重新启动（通过状态切换）');
          } catch (e) {
            debugPrint('⚠️ [视频设置] 重置网卡后触发视频重新启动失败: $e');
          }
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content:
                  Text(AppLocalizations.of(context)!.videoUsbNicReinitFailed),
              backgroundColor: AgcStatus.danger,
              duration: Duration(seconds: 2),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                '${AppLocalizations.of(context)!.reinitializeException}: $e'),
            backgroundColor: AgcStatus.danger,
            duration: const Duration(seconds: 2),
          ),
        );
      }
    }
  }
}
