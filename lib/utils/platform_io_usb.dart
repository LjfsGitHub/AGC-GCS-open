import 'dart:io';

import 'package:flutter/foundation.dart';

/// Windows / Linux / macOS：通过 flutter_libserialport 或 Win 桥接访问串口。
bool get supportsDesktopSerialUsb =>
    !kIsWeb &&
    (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

/// Android：通过 com.agc.groundcontrol/usb_serial MethodChannel 访问 USB 串口。
///
/// iOS 不提供：本 App 未通过 MFi 认证，Info.plist 也没有
/// UISupportedExternalAccessoryProtocols，ExternalAccessory 永远枚举不到配件。
/// 保留入口会让审核员点进去只看到空列表（Guideline 2.1），故直接关闭。
bool get supportsNativeUsbMethodChannel => !kIsWeb && Platform.isAndroid;

/// 原生 STM32 USB DFU（Android / Windows / macOS）。
bool get supportsDfuNative =>
    !kIsWeb &&
    (Platform.isAndroid || Platform.isWindows || Platform.isMacOS);

/// iOS 无法访问 STM32 USB DFU 模式。
bool get supportsDfuOnCurrentPlatform => supportsDfuNative;
