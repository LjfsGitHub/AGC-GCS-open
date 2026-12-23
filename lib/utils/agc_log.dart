import 'package:flutter/foundation.dart';

/// 统一日志入口：Release 静默，Debug 输出到控制台。
class AgcLog {
  AgcLog._();

  static bool get enabled => kDebugMode;

  /// 尽早调用，Release 下将 [debugPrint] 置为空操作。
  static void installReleaseSilence() {
    if (kReleaseMode) {
      debugPrint = (String? message, {int? wrapWidth}) {};
    }
  }

  static void d(String message) {
    if (kDebugMode) debugPrint(message);
  }

  static void dIf(bool condition, String message) {
    if (kDebugMode && condition) debugPrint(message);
  }

  static void w(String message) {
    if (kDebugMode) debugPrint('⚠️ $message');
  }

  static void e(String message) {
    if (kDebugMode) debugPrint('❌ $message');
  }
}
