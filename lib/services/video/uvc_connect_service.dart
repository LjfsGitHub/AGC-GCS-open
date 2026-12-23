import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../storage_service.dart';
import 'uvc_input_manager.dart';
import 'video_backend_type.dart';
import '../../utils/app_text.dart';

class UvcConnectResult {
  const UvcConnectResult({
    required this.success,
    this.errorMessage,
  });

  final bool success;
  final String? errorMessage;
}

/// USB 视频采集一键连接（权限 → 选设备 → 保存配置 → 启用视频）。
class UvcConnectService {
  UvcConnectService._();
  static final UvcConnectService instance = UvcConnectService._();

  static const MethodChannel _rtspGstreamerChannel =
      MethodChannel('com.agc.groundcontrol/rtsp_gstreamer');

  final UvcInputManager _uvcManager = UvcInputManager();

  Future<UvcConnectResult> connect({
    required StorageService storage,
    required String deviceId,
    required bool isZh,
    int permissionAttempts = 2,
  }) async {
    if (!UvcInputManager.isSupported) {
      return UvcConnectResult(
        success: false,
        errorMessage: isZh
            ? AppText.ui('当前平台不支持 USB 视频采集')
            : 'USB video capture is not supported on this platform',
      );
    }

    final trimmedId = deviceId.trim();
    if (trimmedId.isEmpty) {
      return UvcConnectResult(
        success: false,
        errorMessage: isZh ? '未选择 USB 视频设备' : 'No USB video device selected',
      );
    }

    await _uvcManager.refreshDevices();

    if (Platform.isAndroid) {
      try {
        await _rtspGstreamerChannel.invokeMethod<void>('stop');
      } catch (_) {}
    }

    var connectDeviceId = trimmedId;
    if (Platform.isAndroid && connectDeviceId.startsWith('/dev/bus/usb')) {
      final listed = _uvcManager.devices.value;
      if (!listed.any((d) => d.id == connectDeviceId)) {
        final byName = listed.where((d) => d.isUsbCaptureDevice).toList();
        if (byName.length == 1) {
          connectDeviceId = byName.first.id;
          debugPrint('🔄 [UVC] 设备路径已变化，改用 ${byName.first.id}');
        }
      }
    }

    var granted = false;
    for (var attempt = 0; attempt < permissionAttempts; attempt++) {
      granted = await _uvcManager.requestPermission(connectDeviceId);
      if (granted) break;
      final code = _uvcManager.lastPermissionErrorCode;
      if ((code == 'IMMEDIATE_DENY' || code == 'DIALOG_TIMEOUT') &&
          attempt + 1 < permissionAttempts) {
        debugPrint(
          '🔄 [UVC] USB 授权未完成，${800 * (attempt + 1)}ms 后重试 (${attempt + 1}/$permissionAttempts)',
        );
        await Future<void>.delayed(
            Duration(milliseconds: 800 * (attempt + 1)));
        continue;
      }
      break;
    }

    if (!granted) {
      return UvcConnectResult(
        success: false,
        errorMessage:
            _uvcManager.permissionDeniedMessage(connectDeviceId, isZh: isZh),
      );
    }

    final selection = await _uvcManager.selectDevice(connectDeviceId);
    if (selection == null || selection.playbackId.isEmpty) {
      return UvcConnectResult(
        success: false,
        errorMessage: _uvcManager.lastPermissionErrorCode != null
            ? _uvcManager.permissionDeniedMessage(connectDeviceId, isZh: isZh)
            : (isZh
                ? AppText.ui('无法选择 USB 视频设备，请重新插拔采集卡')
                : 'Failed to select USB video device. Replug the capture card.'),
      );
    }

    await storage.setUvcDeviceId(connectDeviceId);
    await storage.setUvcPlaybackDeviceId(selection.playbackId);
    await storage.setUvcPlaybackCandidates(selection.playbackCandidates);
    await storage.setVideoSourceType('uvc');
    if (Platform.isWindows || Platform.isAndroid) {
      await storage.setVideoBackend(VideoBackendType.gstreamer.storageValue);
    }
    await storage.setVideoEnabled(true);

    debugPrint(
      '✅ [UVC] 已连接 device=$connectDeviceId playback=${selection.playbackId} '
      'candidates=${selection.playbackCandidates}',
    );
    return const UvcConnectResult(success: true);
  }
}
