import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../utils/uvc_video_uri.dart';
import 'uvc_device_selection.dart';
import '../../utils/app_text.dart';

/// Android 直采 URI 前缀（libuvc / UVCAndroid，不经过 Camera HAL）。
const String kUvcDirectPlaybackPrefix = 'usb-direct:';

class UvcDeviceInfo {
  const UvcDeviceInfo({
    required this.id,
    required this.name,
    this.hasPermission = true,
    this.source,
  });

  final String id;
  final String name;
  final bool hasPermission;
  final String? source;

  bool get isUsbCaptureDevice =>
      id.startsWith('/dev/bus/usb') || source == 'usb';

  bool get isExternalCamera =>
      source == 'ahcsrc' &&
      (name.contains('USB') ||
          name.contains('外部') ||
          name.toLowerCase().contains('external'));

  bool get isBuiltinCamera =>
      source == 'ahcsrc' &&
      (name.contains('后置') ||
          name.contains('前置') ||
          name.toLowerCase().contains('back') ||
          name.toLowerCase().contains('front'));

  bool get isDirectCapturePlayback =>
      id.startsWith(kUvcDirectPlaybackPrefix);

  /// 连接时优先 USB 采集卡 / 外部摄像头，避免默认选中「后置摄像头 0」。
  static UvcDeviceInfo? pickPreferred(List<UvcDeviceInfo> devices) {
    if (devices.isEmpty) return null;
    for (final d in devices) {
      if (d.isUsbCaptureDevice) return d;
    }
    for (final d in devices) {
      if (d.isExternalCamera) return d;
    }
    return devices.first;
  }
}

class UvcInputManager {
  UvcInputManager._();
  static final UvcInputManager _instance = UvcInputManager._();
  factory UvcInputManager() => _instance;

  static const MethodChannel _channel = MethodChannel('com.agc.groundcontrol/uvc_input');
  final ValueNotifier<List<UvcDeviceInfo>> devices =
      ValueNotifier<List<UvcDeviceInfo>>([]);
  final ValueNotifier<String?> selectedDeviceId = ValueNotifier<String?>(null);
  String? lastPermissionErrorCode;

  static bool get isSupported => Platform.isAndroid || Platform.isWindows;

  Future<void> refreshDevices() async {
    if (!isSupported) {
      devices.value = const [];
      return;
    }
    try {
      final result = await _channel.invokeMethod<List<dynamic>>('listDevices');
      final list = (result ?? const <dynamic>[])
          .whereType<Map<dynamic, dynamic>>()
          .map(
            (e) => UvcDeviceInfo(
              id: (e['id'] ?? '').toString(),
              name: (e['name'] ?? 'UVC').toString(),
              hasPermission: e['hasPermission'] == true,
              source: e['source']?.toString(),
            ),
          )
          .where((d) => d.id.isNotEmpty)
          .toList();
      devices.value = list;
    } on PlatformException catch (e) {
      debugPrint('❌ [UVC] listDevices failed: ${e.message}');
      devices.value = const [];
    }
  }

  Future<UvcDeviceSelection?> selectDevice(String id) async {
    if (!isSupported) {
      return UvcDeviceSelection(playbackId: id);
    }
    lastPermissionErrorCode = null;
    try {
      final result =
          await _channel.invokeMethod<dynamic>('selectDevice', {'id': id});
      selectedDeviceId.value = id;
      if (result is Map) {
        final playbackId = result['playbackId']?.toString();
        final rawCandidates = result['playbackCandidates'];
        final candidates = <String>[];
        if (rawCandidates is List) {
          for (final item in rawCandidates) {
            final s = item?.toString().trim();
            if (s != null && s.isNotEmpty) {
              candidates.add(s);
            }
          }
        }
        if (playbackId != null && playbackId.isNotEmpty) {
          if (candidates.isEmpty) {
            candidates.add(playbackId);
          }
          return UvcDeviceSelection(
            playbackId: playbackId,
            playbackCandidates: candidates,
          );
        }
      }
      return UvcDeviceSelection(playbackId: id);
    } on PlatformException catch (e) {
      lastPermissionErrorCode = e.code;
      debugPrint(
        '❌ [UVC] selectDevice failed: code=${e.code} message=${e.message}',
      );
      return null;
    }
  }

  Future<bool> requestPermission(String id) async {
    if (!isSupported) return false;
    if (id.startsWith('/dev/video')) return true;
    lastPermissionErrorCode = null;
    try {
      final granted =
          await _channel.invokeMethod<bool>('requestPermission', {'id': id});
      return granted == true;
    } on PlatformException catch (e) {
      lastPermissionErrorCode = e.code;
      debugPrint(
        '❌ [UVC] requestPermission failed: code=${e.code} message=${e.message}',
      );
      return false;
    }
  }

  /// 将原生层错误码转为用户可读提示（用于 SnackBar）。
  String permissionDeniedMessage(String id, {required bool isZh}) {
    switch (lastPermissionErrorCode) {
      case 'DIALOG_TIMEOUT':
        return isZh
            ? AppText.ui('未出现 USB 授权弹窗或操作超时。\n') +
                AppText.ui('说明：这不是在「设置→应用→权限」里找的项，而是点击「连接 USB 视频」后屏幕中央弹出的「是否允许 AGC 访问 USB 设备」。\n') +
                AppText.ui('请保持 AGC 在前台、不要切到其他 App，拔掉采集卡再插入，然后立刻再点一次连接。')
            : 'USB authorization dialog timed out. It is a one-time system popup when you tap Connect—not a toggle in App permissions. Keep AGC in foreground, replug the capture card, and tap Connect again.';
      case 'IMMEDIATE_DENY':
        return isZh
            ? AppText.ui('系统未弹出 USB 授权窗口（部分平板会静默拒绝）。\n') +
                AppText.ui('请：① 保持 AGC 在前台 ② 拔掉绿联采集卡再插入 ③ 在视频设置里再点「连接 USB 视频」④ 若弹出窗口务必点「允许/确定」。')
            : 'USB authorization dialog did not appear. Keep AGC in foreground, replug the capture card, tap Connect USB Video again, and allow the system dialog.';
      case 'CAMERA_PERMISSION_DENIED':
        return isZh
            ? AppText.ui('需要「相机」权限才能使用 USB 视频采集卡。请在系统弹窗或 设置→应用→AGC→权限 中允许相机，然后重试')
            : 'Camera permission is required for USB video capture. Allow Camera for AGC in system settings, then retry.';
      case 'NOT_FOUND':
        return isZh
            ? AppText.ui('未找到 USB 视频设备，请重新插拔采集卡后在列表中刷新')
            : 'USB video device not found. Replug the capture device and refresh the list.';
      case 'NO_PLAYBACK_MAPPING':
        return isZh
            ? AppText.ui('系统未将该 USB 采集卡识别为摄像头。若已更新到最新版，将自动尝试 USB 直采；请重新插拔采集卡后重试')
            : 'System did not expose this capture card as a camera. Replug the device and retry.';
      case 'PERMISSION_DENIED':
      default:
        return isZh
            ? AppText.ui('USB 视频设备权限被拒绝。请在系统弹窗中点「确定/允许」；若未弹出，请拔掉采集卡重新插入后再试')
            : 'USB video permission denied. Tap Allow on the system dialog; if it did not appear, unplug and replug the capture device, then retry.';
    }
  }

  String buildPlaybackUrl(String deviceId) => UvcVideoUri.build(deviceId);
}
