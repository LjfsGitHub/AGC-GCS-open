import 'package:flutter/material.dart';

import 'rtk_ntrip_settings_screen.dart';

/// 统一 RTK 设置页入口（兼容旧命名的 NTRIP 页面实现）。
class RtkUnifiedSettingsScreen extends StatelessWidget {
  const RtkUnifiedSettingsScreen({
    super.key,
    required this.onBack,
    this.embeddedInFlightControl = false,
    this.standalone = false,
  });

  final VoidCallback onBack;
  final bool embeddedInFlightControl;
  /// Hub 工具页全屏：由 [HubToolPageShell] 提供 AppBar 与高度约束。
  final bool standalone;

  @override
  Widget build(BuildContext context) {
    return RtkNtripInjectScreen(
      onBack: onBack,
      embeddedInFlightControl: embeddedInFlightControl,
      standalone: standalone,
    );
  }
}
