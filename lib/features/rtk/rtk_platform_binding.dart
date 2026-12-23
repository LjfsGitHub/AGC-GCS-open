import 'package:flutter/material.dart';

import 'rtk_unified_settings_screen.dart';

/// RTK 功能与主工程的粘合层。
abstract class RtkPlatformBinding {
  static RtkPlatformBinding _instance = RtkPlatformBindingStub();

  static RtkPlatformBinding get instance => _instance;

  /// 仅由 [lib/main_windows.dart] 在 `runApp` 之前调用。
  static void register(RtkPlatformBinding impl) {
    _instance = impl;
  }

  bool get showInSystemSettings;

  /// 右侧设置面板内显示的 RTK 页（全高，自带返回）。
  Widget buildSettingsPanel({
    required VoidCallback onBack,
    bool embeddedInFlightControl = false,
    bool standalone = false,
  });
}

class RtkPlatformBindingStub implements RtkPlatformBinding {
  @override
  bool get showInSystemSettings => true;

  @override
  Widget buildSettingsPanel({
    required VoidCallback onBack,
    bool embeddedInFlightControl = false,
    bool standalone = false,
  }) {
    return RtkUnifiedSettingsScreen(
      onBack: onBack,
      embeddedInFlightControl: embeddedInFlightControl,
      standalone: standalone,
    );
  }
}
