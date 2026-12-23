import 'package:flutter/foundation.dart';

import 'storage_service.dart';

/// 启动时将虚拟/物理摇杆开关重置为关闭，用户需在设置中手动开启（当次会话有效）。
class RcInputAutoStartService {
  RcInputAutoStartService._();

  static Future<void>? _launchResetFuture;

  /// 与 [resetEnabledOnLaunch] 相同；可安全并发调用，仅执行一次。
  static Future<void> ensureLaunchResetDone() {
    return _launchResetFuture ??= _resetEnabledOnLaunchOnce();
  }

  /// 在 [runApp] 之后尽快调用（勿阻塞首帧）；摇杆 Bootstrap 应 await [ensureLaunchResetDone]。
  static Future<void> resetEnabledOnLaunch() => ensureLaunchResetDone();

  static Future<void> _resetEnabledOnLaunchOnce() async {
    final storage = StorageService();
    if (!storage.isInitialized) {
      await storage.init();
    }
    await storage.setVirtualJoystickEnabled(false);
    await storage.setPhysicalJoystickEnabled(false);
    debugPrint('💡 [RC输入] 启动已重置: virtual=false physical=false');
  }
}
