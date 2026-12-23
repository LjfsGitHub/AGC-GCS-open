import 'dart:io' show Platform;

import 'package:agc_flutter/features/rtk/rtk_windows_binding.dart';

/// 在带 `dart:io` 的目标上：仅 Windows 注册 RTK，与 [lib/main_windows.dart] 行为一致。
/// 这样 `flutter run -d windows` 使用默认 [lib/main.dart] 时也能看到 RTK 入口。
void agcRegisterRtkBindingIfNeeded() {
  if (Platform.isWindows) {
    RtkWindowsInit.register();
  }
}
