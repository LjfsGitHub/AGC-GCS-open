import 'package:flutter/foundation.dart';

/// 设置界面输入框焦点全局标志。
/// 当任意设置页（快速/输出/失控/电源等）的输入框获得焦点时设为 true，
/// 全部失去焦点时设为 false。TelemetryProvider 在此为 true 时对 notifyListeners
/// 做节流，避免主线程被高频遥测刷新占满导致 Android 上点击输入框 ANR/崩溃。
class SettingsInputFocusScope {
  SettingsInputFocusScope._();

  static final ValueNotifier<bool> hasFocus = ValueNotifier<bool>(false);
}
