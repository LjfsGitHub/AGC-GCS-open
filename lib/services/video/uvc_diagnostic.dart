import 'dart:io' show Platform;

import 'video_manager_provider.dart';
import 'uvc_input_manager.dart';
import '../../utils/app_text.dart';

/// USB 视频移动端故障现象（与计划中的排查清单对应）。
enum UvcSymptom {
  /// 当前平台不支持（如 iOS）。
  unsupportedPlatform,

  /// GStreamer 未编入 APK（Android）。
  gstreamerUnavailable,

  /// 未检测到任何 UVC / 摄像头设备。
  noDevices,

  /// 仅有手机内置摄像头，无 USB 采集卡。
  builtinCameraOnly,

  /// USB 设备在列表中，但系统未识别为外部摄像头（需直采）。
  usbWithoutExternalCamera,

  /// 权限可能被 ROM 拦截（USB 设备存在但未授权）。
  permissionLikelyBlocked,

  /// 配置看起来正常，若仍无画面多为信号/制式或 ahcsrc 索引问题。
  readyToConnect,

  /// 未知 / 待连接后确认。
  unknown,
}

class UvcDiagnosticReport {
  const UvcDiagnosticReport({
    required this.symptom,
    required this.platform,
    required this.isSupported,
    required this.deviceCount,
    required this.usbDeviceCount,
    required this.externalCameraCount,
    required this.builtinCameraCount,
    required this.androidGstreamerAvailable,
    required this.recommendedDeviceId,
    required this.hintZh,
    required this.hintEn,
  });

  final UvcSymptom symptom;
  final String platform;
  final bool isSupported;
  final int deviceCount;
  final int usbDeviceCount;
  final int externalCameraCount;
  final int builtinCameraCount;
  final bool androidGstreamerAvailable;
  final String? recommendedDeviceId;
  final String hintZh;
  final String hintEn;

  String hint({required bool isZh}) => isZh ? hintZh : hintEn;
}

/// 视频设置页：根据设备列表与平台能力推断移动端 USB 视频故障类型。
class UvcDiagnostic {
  UvcDiagnostic._();

  static Future<UvcDiagnosticReport> analyze({
    required UvcInputManager manager,
    bool isZh = true,
  }) async {
    final platform = _platformLabel();
    final supported = UvcInputManager.isSupported;

    if (!supported) {
      return UvcDiagnosticReport(
        symptom: UvcSymptom.unsupportedPlatform,
        platform: platform,
        isSupported: false,
        deviceCount: 0,
        usbDeviceCount: 0,
        externalCameraCount: 0,
        builtinCameraCount: 0,
        androidGstreamerAvailable: false,
        recommendedDeviceId: null,
        hintZh: Platform.isIOS || Platform.isMacOS
            ? AppText.ui('iOS/iPad 当前未实现 USB 视频采集，请使用 Android 平板/手机或 Windows 地面站。')
            : AppText.ui('当前平台不支持 USB 视频采集。'),
        hintEn: Platform.isIOS || Platform.isMacOS
            ? 'USB video capture is not implemented on iOS/iPad. Use Android or Windows.'
            : 'USB video capture is not supported on this platform.',
      );
    }

    await manager.refreshDevices();
    final devices = manager.devices.value;

    final usbDevices = devices.where((d) => d.isUsbCaptureDevice).toList();
    final externalCameras = devices.where((d) => d.isExternalCamera).toList();
    final builtinCameras = devices.where((d) => d.isBuiltinCamera).toList();

    final gstOk = !Platform.isAndroid ||
        VideoManagerProvider.androidGstreamerRuntimeAvailable;
    final gstCompiled = !Platform.isAndroid ||
        VideoManagerProvider.androidGstreamerCompiledInApk;

    final recommended = UvcDeviceInfo.pickPreferred(devices)?.id;

    // 列表里的 USB 采集卡走 usb-direct（libuvc），不依赖 ahcsrc。
    // 即使同时枚举到外部摄像头，也不能因此宣称 USB 视频无法播放。
    final canDirectCapture = usbDevices.isNotEmpty;
    if (Platform.isAndroid && !gstOk && !canDirectCapture && devices.isNotEmpty) {
      final hintZh = gstCompiled
          ? AppText.ui('GStreamer 已编入 APK，但运行时初始化失败，外部摄像头（ahcsrc）无法播放。')
          : AppText.ui('当前 APK 未编入 GStreamer（ahcsrc），外部摄像头无法播放。请使用官方 Release 构建。');
      final hintEn = gstCompiled
          ? 'GStreamer is compiled in, but runtime init failed. External camera (ahcsrc) cannot play.'
          : 'This APK was built without GStreamer (ahcsrc). External camera playback needs an official release build.';
      return UvcDiagnosticReport(
        symptom: UvcSymptom.gstreamerUnavailable,
        platform: platform,
        isSupported: true,
        deviceCount: devices.length,
        usbDeviceCount: usbDevices.length,
        externalCameraCount: externalCameras.length,
        builtinCameraCount: builtinCameras.length,
        androidGstreamerAvailable: false,
        recommendedDeviceId: recommended,
        hintZh: hintZh,
        hintEn: hintEn,
      );
    }

    if (devices.isEmpty) {
      return UvcDiagnosticReport(
        symptom: UvcSymptom.noDevices,
        platform: platform,
        isSupported: true,
        deviceCount: 0,
        usbDeviceCount: 0,
        externalCameraCount: 0,
        builtinCameraCount: 0,
        androidGstreamerAvailable: gstOk,
        recommendedDeviceId: null,
        hintZh: '未检测到 USB 设备：检查 OTG 连接与采集卡供电后点刷新。',
        hintEn: 'No USB video device detected. Check OTG cable, power, then refresh the list.',
      );
    }

    if (usbDevices.isEmpty && externalCameras.isEmpty) {
      return UvcDiagnosticReport(
        symptom: UvcSymptom.builtinCameraOnly,
        platform: platform,
        isSupported: true,
        deviceCount: devices.length,
        usbDeviceCount: 0,
        externalCameraCount: 0,
        builtinCameraCount: builtinCameras.length,
        androidGstreamerAvailable: gstOk,
        recommendedDeviceId: recommended,
        hintZh: '仅识别到内置摄像头：重新插拔采集卡，并保持 AGC 在前台。',
        hintEn: 'Only built-in cameras listed. Replug the capture card with AGC in foreground.',
      );
    }

    if (usbDevices.isNotEmpty && externalCameras.isEmpty) {
      final needsPerm = usbDevices.any((d) => !d.hasPermission);
      return UvcDiagnosticReport(
        symptom: needsPerm
            ? UvcSymptom.permissionLikelyBlocked
            : UvcSymptom.usbWithoutExternalCamera,
        platform: platform,
        isSupported: true,
        deviceCount: devices.length,
        usbDeviceCount: usbDevices.length,
        externalCameraCount: 0,
        builtinCameraCount: builtinCameras.length,
        androidGstreamerAvailable: gstOk,
        recommendedDeviceId: recommended,
        hintZh: needsPerm
            ? AppText.ui('已识别 USB 采集卡。请点击「连接 USB 视频」，在系统弹出的 USB/相机授权窗口中点「允许」（请保持 AGC 在前台）。')
            : AppText.ui('系统未将采集卡识别为「外部摄像头」，将使用 USB 直采（libuvc）。请选择采集卡名称（非后置摄像头 0）后连接。'),
        hintEn: needsPerm
            ? 'Capture card detected. Tap Connect USB Video and allow the system USB/Camera dialog (keep AGC in foreground).'
            : 'Capture card not exposed as external camera; direct USB capture (libuvc) will be used.',
      );
    }

    return UvcDiagnosticReport(
      symptom: UvcSymptom.readyToConnect,
      platform: platform,
      isSupported: true,
      deviceCount: devices.length,
      usbDeviceCount: usbDevices.length,
      externalCameraCount: externalCameras.length,
      builtinCameraCount: builtinCameras.length,
      androidGstreamerAvailable: gstOk,
      recommendedDeviceId: recommended,
      hintZh: '选择采集卡后点「连接」；无画面时检查视频源是否有信号。',
      hintEn: 'Select the USB/external camera or capture card, then tap Connect USB Video.',
    );
  }

  static String _platformLabel() {
    if (Platform.isAndroid) return 'android';
    if (Platform.isWindows) return 'windows';
    if (Platform.isIOS) return 'ios';
    if (Platform.isMacOS) return 'macos';
    return 'unknown';
  }
}
