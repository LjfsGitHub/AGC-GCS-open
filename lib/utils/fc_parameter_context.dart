import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../firmware/firmware_plugin_registry.dart';
import '../providers/telemetry_provider.dart';

/// 飞控设置页获取当前连接固件上下文（元数据 / 参数绑定）。
abstract final class FcParameterContext {
  static int autopilotType(BuildContext context) {
    try {
      final p = Provider.of<TelemetryProvider>(context, listen: false);
      final ap = p.telemetryData.autopilotType;
      if (ap != 0) return ap;
    } catch (_) {}
    return FirmwarePluginRegistry.autopilotType;
  }

  static int mavType(BuildContext context) {
    try {
      return Provider.of<TelemetryProvider>(context, listen: false)
          .telemetryData
          .mavType;
    } catch (_) {
      return 0;
    }
  }
}
