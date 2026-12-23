import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:intl/intl.dart';
import '../utils/apple_native_video_platform.dart';
import '../widgets/vlc_player_stub.dart';
import 'storage_service.dart';
import 'video/video_backend_type.dart';
import 'video/video_manager_provider.dart';
import 'video/video_observability_service.dart';

/// 视频录制服务
/// 管理视频录制状态、文件路径和统计信息
class VideoRecordingService {
  static final VideoRecordingService _instance =
      VideoRecordingService._internal();
  factory VideoRecordingService() => _instance;
  VideoRecordingService._internal();

  // 录制状态
  bool _isRecording = false;
  DateTime? _recordingStartTime;
  Duration _recordingDuration = Duration.zero;
  String? _currentRecordingPath;
  int _fileSize = 0; // 文件大小（字节）
  String? _lastFailureReason;

  // 状态通知
  final ValueNotifier<bool> isRecordingNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<Duration> durationNotifier =
      ValueNotifier<Duration>(Duration.zero);
  final ValueNotifier<int> fileSizeNotifier = ValueNotifier<int>(0);
  final ValueNotifier<String?> recordingPathNotifier =
      ValueNotifier<String?>(null);

  // 定时器
  Timer? _durationTimer;
  Timer? _fileSizeTimer;

  // VLC控制器引用（用于RTSP源录制）
  VlcPlayerController? _vlcController;

  // MethodChannel for OpenIpc recording
  static const MethodChannel _openIpcChannel =
      MethodChannel('com.agc.groundcontrol/openipc');
  static const MethodChannel _gstreamerChannel =
      MethodChannel('com.agc.groundcontrol/rtsp_gstreamer');
  static MethodChannel get _appleNativeChannel =>
      MethodChannel(AppleNativeVideoPlatform.methodChannelName);

  // 视频源类型
  String? _videoSourceType; // 'rtsp' or 'openipc'
  final StorageService _storageService = StorageService();

  /// 设置VLC控制器（用于RTSP源录制）
  void setVlcController(VlcPlayerController? controller) {
    _vlcController = controller;
  }

  /// 设置视频源类型
  void setVideoSourceType(String? sourceType) {
    _videoSourceType = sourceType;
  }

  /// RTSP 是否应走 GStreamer 录制（与 [VideoManagerProvider.getEffectiveBackendType] 对齐）。
  bool _rtspUsesGstreamerRecording() {
    final effective = VideoManagerProvider().getEffectiveBackendType();
    return effective == VideoBackendType.gstreamer;
  }

  /// 当前会话是否可尝试 GStreamer 录制（需运行时可用且主路 RTSP 已在播放）。
  Future<bool> supportsRtspRecording() async {
    if (_videoSourceType == 'uvc') {
      return VideoManagerProvider().getEffectiveBackendType() ==
          VideoBackendType.gstreamer;
    }
    if (_videoSourceType != 'rtsp') {
      return false;
    }
    if (!_rtspUsesGstreamerRecording()) {
      return false;
    }
    try {
      final supported =
          await _gstreamerChannel.invokeMethod<bool>('supportsRecording');
      return supported == true;
    } catch (_) {
      return false;
    }
  }

  /// 获取录制状态
  bool get isRecording => _isRecording;

  /// 获取录制时长
  Duration get recordingDuration => _recordingDuration;

  /// 获取文件大小（字节）
  int get fileSize => _fileSize;

  /// 获取当前录制文件路径
  String? get currentRecordingPath => _currentRecordingPath;
  String? get lastFailureReason => _lastFailureReason;

  /// 获取默认视频保存目录（Documents/AGC_Videos 或 Android 外部存储）
  Future<Directory> getDefaultVideoSaveDirectory() async {
    if (Platform.isAndroid) {
      final directory = await getExternalStorageDirectory();
      if (directory != null) {
        final videoDir = Directory(p.join(directory.path, 'AGC_Videos'));
        if (!await videoDir.exists()) {
          await videoDir.create(recursive: true);
        }
        return videoDir;
      }
      final appDir = await getApplicationDocumentsDirectory();
      final videoDir = Directory(p.join(appDir.path, 'AGC_Videos'));
      if (!await videoDir.exists()) {
        await videoDir.create(recursive: true);
      }
      return videoDir;
    }
    final directory = await getApplicationDocumentsDirectory();
    final videoDir = Directory(p.join(directory.path, 'AGC_Videos'));
    if (!await videoDir.exists()) {
      await videoDir.create(recursive: true);
    }
    return videoDir;
  }

  /// 获取视频保存目录（优先用户自定义路径）
  Future<Directory> getVideoSaveDirectory() async {
    await _storageService.init();
    final custom = _storageService.getVideoRecordingSaveDir();
    if (custom != null && custom.trim().isNotEmpty) {
      final dir = Directory(custom.trim());
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      return dir;
    }
    return getDefaultVideoSaveDirectory();
  }

  /// 设置自定义保存目录；传 null 或空字符串恢复默认
  Future<Directory> setVideoSaveDirectory(String? dirPath) async {
    await _storageService.setVideoRecordingSaveDir(dirPath);
    return getVideoSaveDirectory();
  }

  /// 生成录制文件名
  String generateRecordingFileName() {
    final now = DateTime.now();
    final formatter = DateFormat('yyyyMMdd_HHmmss');
    return 'video_${formatter.format(now)}.mp4';
  }

  /// 开始录制
  Future<bool> startRecording() async {
    if (_isRecording) {
      debugPrint('⚠️ [视频录制] 已经在录制中');
      _lastFailureReason = 'Already recording';
      return false;
    }

    try {
      // 获取保存目录
      final saveDir = await getVideoSaveDirectory();
      final fileName = generateRecordingFileName();
      final filePath = p.join(saveDir.path, fileName);

      debugPrint('📹 [视频录制] 开始录制: $filePath');
      debugPrint('📹 [视频录制] 视频源类型: $_videoSourceType');

      bool success = false;
      _lastFailureReason = null;

      if (_videoSourceType == 'uvc') {
        if (!Platform.isWindows && !Platform.isAndroid) {
          debugPrint('❌ [视频录制] USB 视频录制仅支持 Windows / Android');
          _lastFailureReason =
              'USB video recording is only supported on Windows and Android';
          return false;
        }
        success = await _tryStartGstreamerRecording(filePath);
      } else if (_videoSourceType == 'rtsp') {
        await _storageService.init();
        final effective = VideoManagerProvider().getEffectiveBackendType();
        // RTSP：GStreamer 有效后端（含 auto→gstreamer）走 tee/第二条 pipeline 录制
        if (_rtspUsesGstreamerRecording()) {
          success = await _tryStartGstreamerRecording(filePath);
          if (success) {
            debugPrint('✅ [视频录制] GStreamer录制已启动');
          } else {
            debugPrint('⚠️ [视频录制] GStreamer录制启动失败');
          }
        } else if (effective == VideoBackendType.exoplayer) {
          _lastFailureReason =
              'RTSP recording requires GStreamer backend; ExoPlayer cannot record. '
              'Switch to GStreamer in video settings.';
          debugPrint('❌ [视频录制] $_lastFailureReason');
          return false;
        } else if (effective == VideoBackendType.iosNative) {
          try {
            await _appleNativeChannel
                .invokeMethod<void>('startRecording', {'path': filePath});
            success = true;
            debugPrint('✅ [视频录制] Apple Native 录制已启动');
          } catch (e) {
            debugPrint('⚠️ [视频录制] Apple Native 录制启动失败: $e');
            _lastFailureReason = 'Apple native recording failed: $e';
          }
        }

        if (!success &&
            _vlcController != null &&
            !Platform.isAndroid &&
            !Platform.isIOS &&
            !Platform.isMacOS) {
          try {
            await _vlcController!.startRecording(filePath);
            success = true;
            debugPrint('✅ [视频录制] RTSP源录制已启动');
          } catch (e) {
            debugPrint('❌ [视频录制] RTSP源录制启动失败: $e');
            _lastFailureReason = 'VLC recording failed: $e';
            return false;
          }
        } else if (!success) {
          debugPrint('❌ [视频录制] VLC控制器未设置，无法录制RTSP源');
          _lastFailureReason ??= 'No recording backend available for RTSP';
          return false;
        }
      } else if (_videoSourceType == 'openipc') {
        // OpenIpc源：通过MethodChannel调用Android原生录制
        try {
          final result = await _openIpcChannel.invokeMethod<bool>(
            'startVideoRecording',
            {'filePath': filePath},
          );
          success = result ?? false;
          if (success) {
            debugPrint('✅ [视频录制] OpenIpc源录制已启动');
          } else {
            debugPrint('❌ [视频录制] OpenIpc源录制启动失败');
            _lastFailureReason = 'OpenIPC recording start failed';
            return false;
          }
        } catch (e) {
          debugPrint('❌ [视频录制] OpenIpc源录制启动异常: $e');
          _lastFailureReason = 'OpenIPC recording exception: $e';
          return false;
        }
      } else {
        debugPrint('❌ [视频录制] 未知的视频源类型: $_videoSourceType');
        _lastFailureReason = 'Unknown video source type: $_videoSourceType';
        return false;
      }

      if (success) {
        // 更新状态
        _isRecording = true;
        _recordingStartTime = DateTime.now();
        _recordingDuration = Duration.zero;
        _currentRecordingPath = filePath;
        _fileSize = 0;

        // 通知状态变化
        isRecordingNotifier.value = true;
        durationNotifier.value = Duration.zero;
        fileSizeNotifier.value = 0;
        recordingPathNotifier.value = filePath;

        // 启动定时器
        _startDurationTimer();
        _startFileSizeTimer();

        debugPrint('✅ [视频录制] 录制已开始');
        VideoObservabilityService().emit(
          'video_recording_started',
          payload: {
            'source': _videoSourceType ?? 'unknown',
            'path': filePath,
          },
        );
        return true;
      }

      return false;
    } catch (e) {
      debugPrint('❌ [视频录制] 开始录制异常: $e');
      _lastFailureReason = 'Unexpected recording error: $e';
      return false;
    }
  }

  /// 停止录制；成功时返回已保存文件的完整路径
  Future<String?> stopRecording() async {
    if (!_isRecording) {
      debugPrint('⚠️ [视频录制] 当前未在录制');
      return null;
    }

    try {
      debugPrint('📹 [视频录制] 停止录制');

      bool success = false;

      if (_videoSourceType == 'uvc' || _videoSourceType == 'rtsp') {
        await _storageService.init();
        final effective = VideoManagerProvider().getEffectiveBackendType();
        final useGstreamer =
            _videoSourceType == 'uvc' || _rtspUsesGstreamerRecording();
        if (useGstreamer) {
          try {
            await _gstreamerChannel.invokeMethod<void>('stopRecording');
            success = true;
            debugPrint('✅ [视频录制] GStreamer录制已停止');
          } catch (e) {
            debugPrint('⚠️ [视频录制] GStreamer停止失败，尝试VLC: $e');
          }
        } else if (_videoSourceType == 'rtsp' &&
            effective == VideoBackendType.iosNative) {
          try {
            await _appleNativeChannel.invokeMethod<void>('stopRecording');
            success = true;
            debugPrint('✅ [视频录制] Apple Native 录制已停止');
          } catch (e) {
            debugPrint('⚠️ [视频录制] Apple Native 停止失败: $e');
          }
        }

        // RTSP源：使用VLC控制器停止录制
        if (!success &&
            _vlcController != null &&
            !Platform.isAndroid &&
            !Platform.isIOS &&
            !Platform.isMacOS) {
          try {
            await _vlcController!.stopRecording();
            success = true;
            debugPrint('✅ [视频录制] RTSP源录制已停止');
          } catch (e) {
            debugPrint('❌ [视频录制] RTSP源录制停止失败: $e');
            // 即使失败也继续清理状态
            success = true;
          }
        } else if (!success) {
          debugPrint('⚠️ [视频录制] VLC控制器未设置，直接清理状态');
          success = true;
        }
      } else if (_videoSourceType == 'openipc') {
        // OpenIpc源：通过MethodChannel调用Android原生停止录制
        try {
          final result =
              await _openIpcChannel.invokeMethod<bool>('stopVideoRecording');
          success = result ?? false;
          if (success) {
            debugPrint('✅ [视频录制] OpenIpc源录制已停止');
          } else {
            debugPrint('⚠️ [视频录制] OpenIpc源录制停止失败，但继续清理状态');
            success = true; // 即使失败也继续清理状态
          }
        } catch (e) {
          debugPrint('❌ [视频录制] OpenIpc源录制停止异常: $e');
          // 即使异常也继续清理状态
          success = true;
        }
      } else {
        debugPrint('⚠️ [视频录制] 未知的视频源类型，直接清理状态');
        success = true;
      }

      // 停止定时器
      _stopDurationTimer();
      _stopFileSizeTimer();

      // 更新状态
      final finalPath = _currentRecordingPath;
      final finalSize = _fileSize;
      final finalDuration = _recordingDuration;

      _isRecording = false;
      _recordingStartTime = null;
      _currentRecordingPath = null;

      // 通知状态变化
      isRecordingNotifier.value = false;
      recordingPathNotifier.value = null;

      // 延迟清理时长和文件大小，以便UI可以显示最终值
      Future.delayed(const Duration(milliseconds: 500), () {
        durationNotifier.value = Duration.zero;
        fileSizeNotifier.value = 0;
      });

      debugPrint('✅ [视频录制] 录制已停止');
      VideoObservabilityService().emit(
        'video_recording_stopped',
        payload: {
          'source': _videoSourceType ?? 'unknown',
          'durationMs': finalDuration.inMilliseconds,
          'fileSize': finalSize,
          if (finalPath != null) 'path': finalPath,
        },
      );
      debugPrint(
          '📊 [视频录制] 最终统计: 时长=${formatDuration(finalDuration)}, 大小=${formatFileSize(finalSize)}');
      if (finalPath != null) {
        debugPrint('📁 [视频录制] 文件路径: $finalPath');
      }

      return success ? finalPath : null;
    } catch (e) {
      debugPrint('❌ [视频录制] 停止录制异常: $e');
      // 即使异常也清理状态
      _isRecording = false;
      _recordingStartTime = null;
      _currentRecordingPath = null;
      isRecordingNotifier.value = false;
      _stopDurationTimer();
      _stopFileSizeTimer();
      return null;
    }
  }

  Future<bool> _tryStartGstreamerRecording(String filePath) async {
    try {
      final supported =
          await _gstreamerChannel.invokeMethod<bool>('supportsRecording');
      if (supported != true) {
        _lastFailureReason =
            'GStreamer recording unavailable (runtime missing or no active RTSP stream). '
            'Ensure video is playing before recording.';
        return false;
      }
      await _gstreamerChannel
          .invokeMethod<void>('startRecording', {'path': filePath});
      return true;
    } catch (e) {
      _lastFailureReason = 'GStreamer recording failed: $e';
      return false;
    }
  }

  /// 启动时长统计定时器
  void _startDurationTimer() {
    _stopDurationTimer();
    _durationTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_recordingStartTime != null) {
        _recordingDuration = DateTime.now().difference(_recordingStartTime!);
        durationNotifier.value = _recordingDuration;
      }
    });
  }

  /// 停止时长统计定时器
  void _stopDurationTimer() {
    _durationTimer?.cancel();
    _durationTimer = null;
  }

  /// 启动文件大小统计定时器
  void _startFileSizeTimer() {
    _stopFileSizeTimer();
    _fileSizeTimer = Timer.periodic(const Duration(seconds: 1), (timer) async {
      if (_currentRecordingPath != null) {
        try {
          final file = File(_currentRecordingPath!);
          if (await file.exists()) {
            final size = await file.length();
            _fileSize = size;
            fileSizeNotifier.value = size;
          }
        } catch (e) {
          // 忽略文件读取错误
        }
      }
    });
  }

  /// 停止文件大小统计定时器
  void _stopFileSizeTimer() {
    _fileSizeTimer?.cancel();
    _fileSizeTimer = null;
  }

  /// 格式化时长（HH:MM:SS）
  String _formatDuration(Duration duration) {
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    final seconds = duration.inSeconds.remainder(60);
    return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  /// 格式化文件大小
  String formatFileSize(int bytes) {
    if (bytes < 1024) {
      return '$bytes B';
    } else if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(2)} KB';
    } else if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
    } else {
      return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
    }
  }

  /// 格式化时长（公开方法）
  String formatDuration(Duration duration) {
    return _formatDuration(duration);
  }

  /// 清理资源
  void dispose() {
    if (_isRecording) {
      stopRecording();
    }
    _stopDurationTimer();
    _stopFileSizeTimer();
    isRecordingNotifier.dispose();
    durationNotifier.dispose();
    fileSizeNotifier.dispose();
    recordingPathNotifier.dispose();
  }
}
