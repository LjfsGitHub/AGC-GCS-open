import 'package:flutter/material.dart';

import 'rtk_platform_binding.dart';
import 'rtk_unified_settings_screen.dart';

/// 在 [lib/main_windows.dart] 中于 `runApp` 之前调用。
class RtkWindowsInit {
  static void register() {
    RtkPlatformBinding.register(RtkWindowsPlatformBinding());
  }
}

class RtkWindowsPlatformBinding extends RtkPlatformBinding {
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
