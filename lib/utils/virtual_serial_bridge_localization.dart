import '../utils/app_text.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';

/// 将虚拟串口桥接原生/平台错误映射为用户可读文案。
String localizeVirtualSerialBridgeError(
  AppLocalizations l10n,
  String? code,
  String port,
) {
  switch (code) {
    case 'PORT_NOT_FOUND':
      return '${AppText.ui('未找到串口 ')}${port}${AppText.ui('（DTU 桥接）')}';
    case 'ACCESS_DENIED':
      return '${AppText.ui('串口 ')}${port}${AppText.ui(' 被占用或权限不足（DTU 桥接）')}';
    default:
      return l10n.dtu4gSerialBridgeStartFailed;
  }
}

/// 从 PlatformException message 推断错误码（兼容旧版原生层）。
String? inferVirtualSerialBridgeErrorCode(String? message) {
  if (message == null) return null;
  if (message.contains('failed: 2') ||
      message.contains('not found') ||
      message.contains('Win32 2')) {
    return 'PORT_NOT_FOUND';
  }
  if (message.contains('failed: 5') ||
      message.contains('access denied') ||
      message.contains('Win32 5')) {
    return 'ACCESS_DENIED';
  }
  return null;
}
